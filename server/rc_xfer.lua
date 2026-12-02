--[[
	rc_xfer.lua - file transfer job for the remote console (script/rc.py pull / push / ls).

	Not loaded by the game on its own: rc.py sends this file as a job, after one line that sets XFER:
	    local XFER = { mode = "pull" | "push" | "ls", path = "...", token = "...", parts = n, size = bytes }
	Self-contained (base64 in Luau buffers, the console URL from getgenv().RoWorldRC), so it works with any copy of
	rc.lua already running - on a phone the same as on MuMu, no adb.

	pull: every file under path (a file or a folder) -> POST /rc/file in base64 parts (game:HttpPost)
	push: GET /rc/fileget parts -> writefile(path) (folders made as needed)
	ls:   the entries of a folder with their sizes
]]
local XFER = XFER or error("rc_xfer.lua: run it through script/rc.py (XFER is not set)")

local A = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local ENC, DEC = {}, {}
for i = 0, 63 do
	ENC[i] = string.byte(A, i + 1)
	DEC[string.byte(A, i + 1)] = i
end

local function b64e(s)
	local n = #s
	local out = buffer.create(((n + 2) // 3) * 4)
	local o, i = 0, 1
	while i <= n - 2 do
		local a, b, c = string.byte(s, i, i + 2)
		local v = a * 65536 + b * 256 + c
		buffer.writeu8(out, o, ENC[v // 262144])
		buffer.writeu8(out, o + 1, ENC[(v // 4096) % 64])
		buffer.writeu8(out, o + 2, ENC[(v // 64) % 64])
		buffer.writeu8(out, o + 3, ENC[v % 64])
		o += 4
		i += 3
	end
	local r = n - i + 1
	if r > 0 then
		local a = string.byte(s, i)
		local b = r == 2 and string.byte(s, i + 1) or 0
		local v = a * 65536 + b * 256
		buffer.writeu8(out, o, ENC[v // 262144])
		buffer.writeu8(out, o + 1, ENC[(v // 4096) % 64])
		buffer.writeu8(out, o + 2, r == 2 and ENC[(v // 64) % 64] or 61)
		buffer.writeu8(out, o + 3, 61)
	end
	return buffer.tostring(out)
end

local function b64d(s)
	s = string.gsub(s, "[^%w%+/]", "")
	local n = #s
	local out = buffer.create((n * 3) // 4 + 3)
	local o, i = 0, 1
	while i <= n - 3 do
		local a, b, c, d = string.byte(s, i, i + 3)
		local v = DEC[a] * 262144 + DEC[b] * 4096 + DEC[c] * 64 + DEC[d]
		buffer.writeu8(out, o, v // 65536)
		buffer.writeu8(out, o + 1, (v // 256) % 256)
		buffer.writeu8(out, o + 2, v % 256)
		o += 3
		i += 4
	end
	local r = n - i + 1
	if r >= 2 then
		local v = DEC[string.byte(s, i)] * 262144 + DEC[string.byte(s, i + 1)] * 4096
			+ (r == 3 and DEC[string.byte(s, i + 2)] * 64 or 0)
		buffer.writeu8(out, o, v // 65536)
		o += 1
		if r == 3 then
			buffer.writeu8(out, o, (v // 256) % 256)
			o += 1
		end
	end
	return buffer.readstring(out, 0, o)
end

local RC = getgenv().RoWorldRC
local URL = (RC and RC.url) or getgenv().RW_RC_URL or "http://192.168.1.34:8767"
local function enc(s)
	return (string.gsub(s, "[^%w%-_%.~/]", function(c)
		return string.format("%%%02X", string.byte(c))
	end))
end
local function norm(p)
	return (string.gsub(p, "\\", "/"))
end

if XFER.mode == "pull" then
	local CH = 196608                     -- raw bytes per part (256 KB of base64)
	local root = string.gsub(norm(XFER.path), "/+$", "")
	local parent = string.match(root, "^(.*)/[^/]*$") or ""
	local files = {}
	local function walk(p)
		if isfolder(p) then
			for _, c in listfiles(p) do
				walk(norm(c))
			end
		elseif isfile(p) then
			table.insert(files, p)
		end
	end
	walk(root)
	if #files == 0 then
		error("nothing at " .. XFER.path .. " (not a file, not a folder)")
	end
	local total = 0
	for _, f in files do
		local data = readfile(f)
		local rel = parent ~= "" and string.sub(f, #parent + 2) or f
		local parts = math.max(1, math.ceil(#data / CH))
		for k = 0, parts - 1 do
			local body = b64e(string.sub(data, k * CH + 1, (k + 1) * CH))
			local q = "/rc/file?t=" .. XFER.token .. "&f=" .. enc(rel) .. "&k=" .. k .. "&n=" .. parts
			local ok, res = false, nil
			for try = 1, 3 do
				ok, res = pcall(function()
					return game:HttpPost(URL .. q, body, "text/plain")
				end)
				if ok and type(res) == "string" and string.find(res, '"ok"', 1, true) then
					break
				end
				ok = false
				task.wait(0.5 * try)
			end
			if not ok then
				error("upload failed: " .. rel .. " part " .. k .. ": " .. tostring(res))
			end
		end
		total += #data
		print(string.format("%10d  %s", #data, rel))
	end
	return #files .. " file(s), " .. total .. " bytes"
elseif XFER.mode == "push" then
	local chunks = {}
	for k = 0, XFER.parts - 1 do
		local ok, part = false, nil
		for try = 1, 3 do
			ok, part = pcall(function()
				return game:HttpGet(URL .. "/rc/fileget?t=" .. XFER.token .. "&k=" .. k)
			end)
			if ok then
				break
			end
			task.wait(0.5 * try)
		end
		if not ok then
			error("download failed at part " .. k .. ": " .. tostring(part))
		end
		table.insert(chunks, part)
	end
	local data = b64d(table.concat(chunks))
	if #data ~= XFER.size then
		error("got " .. #data .. " bytes, expected " .. XFER.size)
	end
	local dir = string.match(norm(XFER.path), "^(.*)/[^/]*$")
	if dir then
		local acc = ""
		for seg in string.gmatch(dir, "[^/]+") do
			acc = acc == "" and seg or (acc .. "/" .. seg)
			if not isfolder(acc) then
				makefolder(acc)
			end
		end
	end
	writefile(XFER.path, data)
	return "wrote " .. XFER.path .. " (" .. #data .. " bytes)"
elseif XFER.mode == "ls" then
	local rows = {}
	for _, c in listfiles(XFER.path) do
		c = norm(c)
		if isfolder(c) then
			table.insert(rows, { c .. "/", "<dir>" })
		else
			local ok, d = pcall(readfile, c)
			table.insert(rows, { c, ok and tostring(#d) or "?" })
		end
	end
	table.sort(rows, function(a, b)
		return a[1] < b[1]
	end)
	for _, r in rows do
		print(string.format("%10s  %s", r[2], r[1]))
	end
	return #rows .. " entries in " .. (XFER.path == "" and "the workspace" or XFER.path)
end
error("rc_xfer.lua: unknown mode " .. tostring(XFER.mode))
