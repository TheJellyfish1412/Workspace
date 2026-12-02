--[[
	RoWorld remote console (client side) - a debug channel of our own, no dashboard needed.

	The PC runs `python server/rc.py serve` (port 8767; server/start_rc.bat does it). This script asks it for work
	twice a second, runs the Luau it gets and sends back everything the code logs, its return values and any error.
	Transport is game:HttpGet only (the executor's POST cannot reach the PC), so output travels in the URL.

	The same client is built into template/Template_v4.lua (System > Connection > Remote Console toggle).
	This file is the standalone version, e.g. for the executor's autoexecute folder, or loaded from the PC:
	       getgenv().RW_RC_URL = "http://<PC IP>:8767"   -- optional, before loading
	       loadstring(game:HttpGet("http://<PC IP>:8767/lua/rc.lua"))()
	Stop:  getgenv().RoWorldRC.stop()
	Loading it again replaces the running copy.

	Inside the code sent from the PC:
	  Log(...), Log.info / .success / .warn / .error / .debug(...)   -> output on the PC (tables pretty-printed)
	  print(...), warn(...)                                          -> the same
	  return a, b                                                    -> shown as "=> a b"
	  Log.format(...)                                                -> the text, not sent
	Globals the code sets are its own; use getgenv() to keep something between runs.
]]

local URL = getgenv().RW_RC_URL or "http://192.168.1.34:8767"
local CHUNK = 6000            -- bytes of output per request (percent-encoded: 18 KB at worst, URLs of 60 KB work)
local MAX_PENDING = 400000    -- bytes of output waiting to be sent; more is dropped (a runaway loop)
local POLL_S = 0.5

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local gen = (getgenv().__RW_RC_GEN or 0) + 1
getgenv().__RW_RC_GEN = gen

-- from the autoexecute folder this runs before the game has loaded: wait for the player
if not game:IsLoaded() then
	game.Loaded:Wait()
end
local lp = Players.LocalPlayer
while not lp do
	task.wait(0.2)
	lp = Players.LocalPlayer
end
local cid = tostring(lp and lp.UserId or 0)
local cname = lp and lp.Name or "?"
local nonce = 0

local function enc(s)
	return (string.gsub(s, "[^%w%-_%.~]", function(c)
		return string.format("%%%02X", string.byte(c))
	end))
end

local function get(path)
	nonce += 1
	return pcall(function()
		return game:HttpGet(URL .. path .. "&z=" .. nonce)
	end)
end

-- ---------------------------------------------------------------------------------------------------
-- values -> text
-- ---------------------------------------------------------------------------------------------------
local function key_less(a, b)
	local ta, tb = type(a), type(b)
	if ta ~= tb then
		return ta < tb
	end
	if ta == "number" or ta == "string" then
		return a < b
	end
	return tostring(a) < tostring(b)
end

local function fmt(v, depth, seen, top)
	local t = typeof(v)
	if t == "string" then
		return top and v or string.format("%q", v)
	elseif t == "table" then
		if seen[v] then
			return "{ <cycle> }"
		end
		if depth >= 6 then
			return "{ ... }"
		end
		seen[v] = true
		local keys = {}
		for k in pairs(v) do
			table.insert(keys, k)
		end
		pcall(table.sort, keys, key_less)
		if #keys == 0 then
			seen[v] = nil
			return "{}"
		end
		local pad = string.rep("  ", depth + 1)
		local out = {}
		for i, k in ipairs(keys) do
			if i > 200 then
				table.insert(out, pad .. "... " .. (#keys - 200) .. " more")
				break
			end
			local ks = type(k) == "string" and k or ("[" .. fmt(k, depth + 1, seen, false) .. "]")
			table.insert(out, pad .. ks .. " = " .. fmt(v[k], depth + 1, seen, false))
		end
		seen[v] = nil
		return "{\n" .. table.concat(out, ",\n") .. "\n" .. string.rep("  ", depth) .. "}"
	elseif t == "Instance" then
		local ok, full = pcall(v.GetFullName, v)
		return v.ClassName .. "(" .. (ok and full or "?") .. ")"
	elseif t == "number" or t == "boolean" or t == "nil" then
		return tostring(v)
	elseif t == "function" or t == "thread" or t == "userdata" or t == "buffer" then
		return tostring(v)
	end
	return t .. "(" .. tostring(v) .. ")"
end

local function join(...)
	local n = select("#", ...)
	local parts = table.create(n)
	for i = 1, n do
		parts[i] = fmt((select(i, ...)), 0, {}, true)
	end
	return table.concat(parts, " ")
end

-- ---------------------------------------------------------------------------------------------------
-- one job = one piece of code from the PC
-- ---------------------------------------------------------------------------------------------------
local function run_job(id, code)
	local job = { buf = {}, pending = 0, dropped = 0, sending = false, scheduled = false, finished = false, sent_end = false, ok = false }

	-- one sender at a time, so chunks arrive in order
	local function flush()
		if job.sending then
			return
		end
		job.sending = true
		while true do
			local final = job.finished and not job.sent_end
			if #job.buf == 0 and not final then
				break
			end
			local text = table.concat(job.buf)
			job.buf, job.pending = {}, 0
			if job.dropped > 0 then
				text ..= "[rc] " .. job.dropped .. " lines dropped (too much output)\n"
				job.dropped = 0
			end
			local i = 1
			repeat
				local part = string.sub(text, i, i + CHUNK - 1)
				i += CHUNK
				local last = i > #text
				local q = "/rc/out?c=" .. cid .. "&id=" .. id .. "&d=" .. enc(part)
				if last and final then
					q ..= "&end=1&ok=" .. (job.ok and "1" or "0")
				end
				for try = 1, 3 do
					if get(q) then
						break
					end
					task.wait(0.5 * try)
				end
			until last
			if final then
				job.sent_end = true
			end
		end
		job.sending = false
	end

	local function emit(level, ...)
		local ok, text = pcall(join, ...)
		local line = (level ~= "info" and ("[" .. level .. "] ") or "") .. (ok and text or ("<unprintable: " .. tostring(text) .. ">")) .. "\n"
		if job.pending + #line > MAX_PENDING then
			job.dropped += 1
			return
		end
		table.insert(job.buf, line)
		job.pending += #line
		if not job.scheduled then
			job.scheduled = true
			task.delay(0.2, function()
				job.scheduled = false
				flush()
			end)
		end
	end

	local LogT = setmetatable({
		info = function(...) emit("info", ...) end,
		success = function(...) emit("success", ...) end,
		warn = function(...) emit("warn", ...) end,
		error = function(...) emit("error", ...) end,
		debug = function(...) emit("debug", ...) end,
		format = join,
	}, { __call = function(_, ...) emit("info", ...) end })
	local function p(...) emit("info", ...) end
	local function w(...) emit("warn", ...) end

	-- Log / print / warn reach the code as locals (same first line, so error line numbers are the code's own)
	local fn, cerr = loadstring("local Log, print, warn = ...; " .. code, "=rc" .. id)
	if not fn then
		emit("error", "compile error: " .. tostring(cerr))
	else
		local res = table.pack(xpcall(fn, function(e)
			return debug.traceback(tostring(e), 2)
		end, LogT, p, w))
		job.ok = res[1]
		if not res[1] then
			emit("error", res[2])
		elseif res.n > 1 then
			emit("info", "=>", table.unpack(res, 2, res.n))
		end
	end
	job.finished = true
	flush()
end

-- ---------------------------------------------------------------------------------------------------
-- ask the PC for work
-- ---------------------------------------------------------------------------------------------------
task.spawn(function()
	local fails = 0
	while getgenv().__RW_RC_GEN == gen do
		local wait_s = POLL_S
		local ok, body = get("/rc/poll?c=" .. cid .. "&n=" .. enc(cname) .. "&p=" .. enc(tostring(game.JobId)))
		if ok then
			fails = 0
			local okj, job = pcall(HttpService.JSONDecode, HttpService, body)
			if okj and type(job) == "table" and job.id and type(job.code) == "string" then
				task.spawn(run_job, tostring(job.id), job.code)
				wait_s = 0.1
			end
		else
			-- the PC is not answering: ask less often (up to every 10 s)
			fails += 1
			wait_s = math.min(10, POLL_S * fails)
		end
		task.wait(wait_s)
	end
end)

getgenv().RoWorldRC = {
	url = URL,
	gen = gen,
	stop = function()
		if getgenv().__RW_RC_GEN == gen then
			getgenv().__RW_RC_GEN = gen + 1
		end
	end,
}
print("[RoWorld] rc.lua: remote console polling " .. URL)
