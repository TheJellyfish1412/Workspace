"""Remote console: run Luau in the live client and read what it logs, without the dashboard.

    python server/rc.py serve [--port 8767]          the server the game talks to (keep it running)
    python server/rc.py run file.lua                 run a file in the game, print its output
    python server/rc.py run -e "Log(game.JobId)"     run one piece of code
    python server/rc.py run < file.lua               the same, code from stdin
    python server/rc.py clients                      who is connected
    python server/rc.py pull <path> [--out <dir>]    copy a file or a whole folder of the game's workspace to the PC
    python server/rc.py push <local file> <path>     write a PC file into the game's workspace
    python server/rc.py ls [<path>]                  list a workspace folder (sizes)

The game side is the Connection tab of template/Template_v4.lua (or server/rc.lua, served at /lua/rc.lua). Transport from the game is
game:HttpGet only, so the game polls for work and sends its output in the URL.

    game:  GET /lua/rc.lua
           GET /rc/poll?c=<userId>&n=<name>&p=<jobId>          -> {"id": n, "code": "..."} or {}
           GET /rc/out?c=&id=&d=<text>[&end=1&ok=0|1]           -> {}
    PC only (127.0.0.1):
           POST /rc/run[?c=<userId>]   body = code              -> {"id": n, "client": "..."}
           GET  /rc/result?id=&from=<byte>&wait=<s>             -> {"text", "next", "done", "ok"}
           GET  /rc/clients                                     -> [{"id", "name", "place", "age"}]
    files (2026-11-26; a phone works the same as MuMu, no adb): the job code itself moves the bytes
    game:  POST /rc/file?t=<token>&f=<rel path>&k=<part>&n=<parts>   body = base64 (game:HttpPost may gzip it)
           GET  /rc/fileget?t=<token>&k=<part>                     -> base64 text of that part
    PC only: POST /rc/run?t=<token>&pull=<dir> | &push=1 registers the transfer with the job; the job code is
           in lua/rc_xfer.lua (self-contained, so it works with any rc.lua copy already running)
"""
import argparse
import base64
import gzip
import secrets
import json
import os
import sys
import threading
import time
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import unquote_to_bytes, urlparse

HERE = os.path.dirname(os.path.abspath(__file__))
RC_LUA = os.path.join(HERE, "rc.lua")          # standalone client script, next to this file
ALIVE_S = 15          # a client that asked for work this recently counts as connected
KEEP_JOBS = 100

COND = threading.Condition()
CLIENTS = {}          # userId -> {"name", "place", "seen", "queue": [job id]}
JOBS = {}             # id -> {"client", "code", "out": bytearray, "done", "ok", "taken"}
NEXT_ID = [0]
XFER = {}             # token -> {"dir": out folder (pull) | "data": base64 text (push), "files", "bytes"}
PUSH_PART = 512 * 1024          # base64 characters per /rc/fileget part
XFER_LUA = os.path.join(HERE, "rc_xfer.lua")
DATA_MARK = "\n--DATA--\n"


def safe_join(root, rel):
    """rel (a workspace path, / or \\ separators) under root; None when it would leave root"""
    parts = [p for p in rel.replace("\\", "/").split("/") if p not in ("", ".")]
    if not parts or any(p == ".." or ":" in p for p in parts):
        return None
    return os.path.join(root, *parts)


def query(raw):
    """Query string -> {key: bytes}. Output chunks can end inside a UTF-8 character, so values stay bytes."""
    q = {}
    for part in raw.split("&"):
        k, _, v = part.partition("=")
        if k:
            q[k] = unquote_to_bytes(v)
    return q


def text_of(q, k, default=""):
    return q[k].decode("utf-8", "replace") if k in q else default


class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def _send(self, obj, code=200, ctype="application/json"):
        b = obj if isinstance(obj, bytes) else json.dumps(obj, separators=(",", ":")).encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def _local(self):
        return self.client_address[0] in ("127.0.0.1", "::1")

    def do_GET(self):
        u = urlparse(self.path)
        q = query(u.query)
        if u.path == "/lua/rc.lua":
            return self._send(open(RC_LUA, "rb").read(), ctype="text/plain; charset=utf-8")
        if u.path == "/rc/poll":
            cid = text_of(q, "c", "0")
            with COND:
                c = CLIENTS.setdefault(cid, {"queue": []})
                c.update(name=text_of(q, "n"), place=text_of(q, "p"), seen=time.time())
                if c["queue"]:
                    jid = c["queue"].pop(0)
                    JOBS[jid]["taken"] = True
                    return self._send({"id": jid, "code": JOBS[jid]["code"]})
            return self._send({})
        if u.path == "/rc/fileget":
            x = XFER.get(text_of(q, "t"))
            if not x or "data" not in x:
                return self._send({"error": "unknown transfer"}, 404)
            k = int(text_of(q, "k", "0") or 0)
            return self._send(x["data"][k * PUSH_PART:(k + 1) * PUSH_PART].encode("ascii"), ctype="text/plain")
        if u.path == "/rc/out":
            with COND:
                j = JOBS.get(int(text_of(q, "id", "0") or 0))
                if j:
                    j["out"] += q.get("d", b"")
                    if text_of(q, "end") == "1":
                        j["done"], j["ok"] = True, text_of(q, "ok") == "1"
                    COND.notify_all()
            return self._send({})
        if not self._local():
            return self._send({"error": "PC only"}, 403)
        if u.path == "/rc/clients":
            now = time.time()
            with COND:
                rows = [{"id": k, "name": c.get("name"), "place": c.get("place"), "age": round(now - c.get("seen", 0), 1)}
                        for k, c in CLIENTS.items()]
            return self._send(rows)
        if u.path == "/rc/result":
            jid, start = int(text_of(q, "id", "0") or 0), int(text_of(q, "from", "0") or 0)
            end = time.time() + min(60.0, float(text_of(q, "wait", "0") or 0))
            with COND:
                j = JOBS.get(jid)
                if not j:
                    return self._send({"error": "unknown id"}, 404)
                while len(j["out"]) <= start and not j["done"] and time.time() < end:
                    COND.wait(max(0.01, end - time.time()))
                out = bytes(j["out"][start:])
                res = {"text": out.decode("utf-8", "replace"), "next": start + len(out), "done": j["done"], "ok": j["ok"],
                       "taken": j["taken"]}
            return self._send(res)
        return self._send({"error": "unknown path"}, 404)

    def do_POST(self):
        u = urlparse(self.path)
        if u.path == "/rc/file":
            return self._file(u)
        if u.path != "/rc/run":
            return self._send({"error": "unknown path"}, 404)
        if not self._local():
            return self._send({"error": "PC only"}, 403)
        code = self.rfile.read(int(self.headers.get("Content-Length") or 0)).decode("utf-8")
        rq = query(u.query)
        want = text_of(rq, "c")
        if "t" in rq:
            # a file transfer this job makes: pull -> into that folder, push -> the bytes after DATA_MARK
            x = {"files": [], "bytes": 0}
            if "pull" in rq:
                x["dir"] = text_of(rq, "pull")
            if "push" in rq:
                code, _, x["data"] = code.partition(DATA_MARK)
            XFER[text_of(rq, "t")] = x
        now = time.time()
        with COND:
            alive = {k: c for k, c in CLIENTS.items() if now - c.get("seen", 0) <= ALIVE_S}
            if want:
                cid = want if want in alive else next((k for k, c in alive.items() if c.get("name") == want), None)
            else:
                cid = max(alive, key=lambda k: alive[k]["seen"]) if alive else None
            if cid is None:
                return self._send({"error": "no client connected" if not want else f"client {want} is not connected",
                                   "clients": sorted(alive)}, 409)
            NEXT_ID[0] += 1
            jid = NEXT_ID[0]
            JOBS[jid] = {"client": cid, "code": code, "out": bytearray(), "done": False, "ok": None, "taken": False}
            CLIENTS[cid]["queue"].append(jid)
            for old in [k for k in JOBS if k <= jid - KEEP_JOBS]:
                del JOBS[old]
        return self._send({"id": jid, "client": cid})

    def _file(self, u):
        """one part of a file from the game (pull): base64 body, maybe gzipped by game:HttpPost"""
        q = query(u.query)
        x = XFER.get(text_of(q, "t"))
        if not x or "dir" not in x:
            return self._send({"error": "unknown transfer"}, 404)
        body = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        if body[:2] == b"\x1f\x8b" or "gzip" in (self.headers.get("Content-Encoding") or ""):
            try:
                body = gzip.decompress(body)
            except OSError:
                pass
        try:
            data = base64.b64decode(body.strip())
        except ValueError as e:
            return self._send({"error": f"bad base64: {e}"}, 400)
        rel = text_of(q, "f")
        path = safe_join(x["dir"], rel)
        if path is None:
            return self._send({"error": "bad path"}, 400)
        k = int(text_of(q, "k", "0") or 0)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb" if k == 0 else "ab") as f:
            f.write(data)
        with COND:
            x["bytes"] += len(data)
            if k == 0:
                x["files"].append(rel)
        return self._send({"ok": True, "got": len(data)})

    def log_message(self, *a):
        pass


def serve(a):
    print(f"rc server on 0.0.0.0:{a.port}, client script {RC_LUA}", flush=True)
    ThreadingHTTPServer(("0.0.0.0", a.port), H).serve_forever()


def call(a, path, body=None):
    req = urllib.request.Request(f"http://127.0.0.1:{a.port}{path}", data=body, method="POST" if body is not None else "GET")
    try:
        with urllib.request.urlopen(req, timeout=90) as r:
            return json.loads(r.read())
    except urllib.error.HTTPError as e:
        return json.loads(e.read())
    except urllib.error.URLError as e:
        sys.exit(f"rc server not reachable on port {a.port} ({e.reason}): start it with  python server/rc.py serve")


def run(a):
    if a.e is not None:
        code = a.e
    elif a.file:
        code = open(a.file, encoding="utf-8").read()
    else:
        code = sys.stdin.read()
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    r = call(a, "/rc/run" + (f"?c={a.client}" if a.client else ""), code.encode("utf-8"))
    if "error" in r:
        sys.exit(f"{r['error']} (connected: {r.get('clients')})")
    jid, pos, end = r["id"], 0, time.time() + a.timeout
    while True:
        r = call(a, f"/rc/result?id={jid}&from={pos}&wait={max(0.1, min(20, end - time.time())):.1f}")
        if "error" in r:
            sys.exit(r["error"])
        sys.stdout.write(r["text"])
        sys.stdout.flush()
        pos = r["next"]
        if r["done"]:
            sys.exit(0 if r["ok"] else 1)
        if time.time() >= end:
            sys.exit(f"[rc] no result after {a.timeout:.0f} s ({'still running in the game' if r['taken'] else 'the game never took it'})")


def lua_str(s):
    return json.dumps(s, ensure_ascii=False)    # raw UTF-8 + \" \\ \n escapes: a valid Luau string literal


def _start(a, code, extra=""):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    q = "&".join(x for x in ((f"c={a.client}" if a.client else ""), extra) if x)
    r = call(a, "/rc/run" + (f"?{q}" if q else ""), code.encode("utf-8"))
    if "error" in r:
        sys.exit(f"{r['error']} (connected: {r.get('clients')})")
    return r["id"]


def _wait(a, jid):
    pos, end = 0, time.time() + a.timeout
    while True:
        r = call(a, f"/rc/result?id={jid}&from={pos}&wait={max(0.1, min(20, end - time.time())):.1f}")
        if "error" in r:
            sys.exit(r["error"])
        sys.stdout.write(r["text"])
        sys.stdout.flush()
        pos = r["next"]
        if r["done"]:
            return r["ok"]
        if time.time() >= end:
            sys.exit(f"[rc] no result after {a.timeout:.0f} s ({'still running in the game' if r['taken'] else 'the game never took it'})")


def _xfer_code(**fields):
    head = "local XFER = {" + ", ".join(f"{k} = {lua_str(v) if isinstance(v, str) else v}" for k, v in fields.items()) + "}\n"
    return head + open(XFER_LUA, encoding="utf-8").read()


def pull(a):
    from urllib.parse import quote
    out = os.path.abspath(a.out or os.path.join(HERE, "pulled"))
    os.makedirs(out, exist_ok=True)
    tok = secrets.token_hex(8)
    ok = _wait(a, _start(a, _xfer_code(mode="pull", path=a.path, token=tok), f"t={tok}&pull={quote(out)}"))
    print(f"[rc] saved under {out}")
    sys.exit(0 if ok else 1)


def push(a):
    data = open(a.local, "rb").read()
    b = base64.b64encode(data).decode("ascii")
    tok = secrets.token_hex(8)
    code = _xfer_code(mode="push", path=a.path, token=tok, parts=max(1, -(-len(b) // PUSH_PART)), size=len(data))
    sys.exit(0 if _wait(a, _start(a, code + DATA_MARK + b, f"t={tok}&push=1")) else 1)


def ls(a):
    sys.exit(0 if _wait(a, _start(a, _xfer_code(mode="ls", path=a.path))) else 1)


def clients(a):
    for c in call(a, "/rc/clients"):
        print(f"{c['id']}  {c['name']}  place {c['place']}  last asked {c['age']} s ago{'' if c['age'] <= ALIVE_S else '  (gone)'}")


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--port", type=int, default=8767)
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("serve")
    r = sub.add_parser("run")
    r.add_argument("file", nargs="?")
    r.add_argument("-e", help="code to run")
    r.add_argument("--client", help="userId or name (default: the one that asked most recently)")
    r.add_argument("--timeout", type=float, default=60)
    sub.add_parser("clients")
    pl = sub.add_parser("pull", help="copy a workspace file / folder from the game to the PC")
    pl.add_argument("path", help="workspace path, e.g. RoWorld/v3/main.lua or RoWorldRecord/<folder>")
    pl.add_argument("--out", help="PC folder (default server/pulled); the path's last part is kept")
    ps = sub.add_parser("push", help="write a PC file into the game's workspace")
    ps.add_argument("local")
    ps.add_argument("path", help="workspace path to write")
    lsp = sub.add_parser("ls", help="list a workspace folder with sizes")
    lsp.add_argument("path", nargs="?", default="")
    for sp in (pl, ps, lsp):
        sp.add_argument("--client", help="userId or name (default: the one that asked most recently)")
        sp.add_argument("--timeout", type=float, default=600)
    a = ap.parse_args()
    {"serve": serve, "run": run, "clients": clients, "pull": pull, "push": push, "ls": ls}[a.cmd](a)


if __name__ == "__main__":
    main()
