-- if game.PlaceId ~= 102669100769936 then return end
local CACHE = "guiV4_cache.lua"
local URL   = "https://raw.githubusercontent.com/TheJellyfish1412/Workspace/refs/heads/main/src/guiV4.lua"

if not isfile(CACHE) then
    writefile(CACHE, game:HttpGet(URL))
end

local Library = loadstring(readfile(CACHE))()

local Players         = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")
local GuiService      = game:GetService("GuiService")
local VirtualUser     = game:GetService("VirtualUser")
local LocalPlayer     = Players.LocalPlayer

----------------------------------------------------------------- protection (on by default)
-- The values are set by the "Anti AFK" / "Auto Reconnect" toggles in Misc > Protection.
local Protection = { AntiAFK = true, AutoReconnect = true }

local function SetupAntiAFK()
    LocalPlayer.Idled:Connect(function()
        if not Protection.AntiAFK or Library.Unloaded then return end
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.new())
    end)
end

local reconnecting = false
local function Reconnect(sameServer)
    if reconnecting or not Protection.AutoReconnect then return end
    reconnecting = true
    task.spawn(function()
        task.wait(1)
        while true do
            if sameServer then
                pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer) end)
                task.wait(4)
            end
            pcall(function() TeleportService:Teleport(game.PlaceId, LocalPlayer) end)
            task.wait(3)
        end
    end)
end

-- Errors that should NOT reconnect (kicked, banned, wrong version, ...).
-- Built by name so a missing Enum item does not break the script.
local NoReconnect = {}
for _, name in ipairs({
    "DisconnectLuaKick", "DisconnectSecurityKeyMismatch", "DisconnectNewSecurityKeyMismatch",
    "DisconnectDuplicateTicket", "DisconnectWrongVersion", "DisconnectProtocolMismatch",
    "DisconnectBadhash", "DisconnectIllegalTeleport", "DisconnectDuplicatePlayer",
    "DisconnectCloudEditKick", "DisconnectOnRemoteSysStats", "DisconnectRaknetErrors",
    "PlacelaunchFlooded", "PlacelaunchHashException", "PlacelaunchHashExpired",
    "PlacelaunchUnauthorized", "PlacelaunchUserLeft", "PlacelaunchRestricted",
}) do
    local ok, item = pcall(function() return Enum.ConnectionError[name] end)
    if ok and item then NoReconnect[item] = true end
end

local function SetupAutoReconnect()
    -- Method 1: GuiService error codes (skips kicks / bans)
    GuiService.ErrorMessageChanged:Connect(function()
        local okC, code = pcall(function() return GuiService:GetErrorCode() end)
        local okT, kind = pcall(function() return GuiService:GetErrorType() end)
        if okT and kind == Enum.ConnectionError.DisconnectErrors and not (okC and NoReconnect[code]) then
            Reconnect(true)
        end
    end)

    -- Method 2: RobloxPromptGui error popup (fallback)
    task.spawn(function()
        local prompt = game:GetService("CoreGui"):WaitForChild("RobloxPromptGui", 30)
        local overlay = prompt and prompt:WaitForChild("promptOverlay", 30)
        if not overlay then return end
        overlay.ChildAdded:Connect(function(child)
            if child.Name ~= "ErrorPrompt" then return end
            task.wait(0.5)
            local okC, code = pcall(function() return GuiService:GetErrorCode() end)
            if okC and NoReconnect[code] then return end
            Reconnect(false)
        end)
    end)
end

----------------------------------------------------------------- remote console (Connection tab)
-- Client side of server/rc.py: asks the PC for Luau code twice a second, runs it and sends back
-- everything it logs, its return values and any error. Transport is game:HttpGet only, so output
-- travels in the URL. On the PC:  python server/rc.py serve   then   python server/rc.py run -e "Log(game.JobId)"
-- Inside the code from the PC: Log(...), Log.info/.success/.warn/.error/.debug(...), print, warn, return a, b
local RC = {
    Url       = "http://192.168.1.34:8767",   -- set by the "Server URL" input
    Running   = false,
    Status    = "Off",
    CHUNK     = 6000,     -- bytes of output per request
    MAX_PEND  = 400000,   -- bytes of output waiting to be sent; more is dropped
    POLL_S    = 0.5,
}
do
    local HttpService = game:GetService("HttpService")
    local nonce = 0

    local function enc(s)
        return (string.gsub(s, "[^%w%-_%.~]", function(c)
            return string.format("%%%02X", string.byte(c))
        end))
    end

    local function get(path)
        nonce += 1
        return pcall(function() return game:HttpGet(RC.Url .. path .. "&z=" .. nonce) end)
    end

    local function key_less(a, b)
        local ta, tb = type(a), type(b)
        if ta ~= tb then return ta < tb end
        if ta == "number" or ta == "string" then return a < b end
        return tostring(a) < tostring(b)
    end

    local function fmt(v, depth, seen, top)
        local t = typeof(v)
        if t == "string" then
            return top and v or string.format("%q", v)
        elseif t == "table" then
            if seen[v] then return "{ <cycle> }" end
            if depth >= 6 then return "{ ... }" end
            seen[v] = true
            local keys = {}
            for k in pairs(v) do table.insert(keys, k) end
            pcall(table.sort, keys, key_less)
            if #keys == 0 then seen[v] = nil return "{}" end
            local pad, out = string.rep("  ", depth + 1), {}
            for i, k in ipairs(keys) do
                if i > 200 then table.insert(out, pad .. "... " .. (#keys - 200) .. " more") break end
                local ks = type(k) == "string" and k or ("[" .. fmt(k, depth + 1, seen, false) .. "]")
                table.insert(out, pad .. ks .. " = " .. fmt(v[k], depth + 1, seen, false))
            end
            seen[v] = nil
            return "{\n" .. table.concat(out, ",\n") .. "\n" .. string.rep("  ", depth) .. "}"
        elseif t == "Instance" then
            local ok, full = pcall(v.GetFullName, v)
            return v.ClassName .. "(" .. (ok and full or "?") .. ")"
        elseif t == "number" or t == "boolean" or t == "nil" or t == "function"
            or t == "thread" or t == "userdata" or t == "buffer" then
            return tostring(v)
        end
        return t .. "(" .. tostring(v) .. ")"
    end

    local function join(...)
        local n = select("#", ...)
        local parts = table.create(n)
        for i = 1, n do parts[i] = fmt((select(i, ...)), 0, {}, true) end
        return table.concat(parts, " ")
    end

    -- one job = one piece of code from the PC
    local function run_job(cid, id, code)
        local job = { buf = {}, pending = 0, dropped = 0, sending = false, scheduled = false,
                      finished = false, sent_end = false, ok = false }

        local function flush()   -- one sender at a time, so chunks arrive in order
            if job.sending then return end
            job.sending = true
            while true do
                local final = job.finished and not job.sent_end
                if #job.buf == 0 and not final then break end
                local text = table.concat(job.buf)
                job.buf, job.pending = {}, 0
                if job.dropped > 0 then
                    text ..= "[rc] " .. job.dropped .. " lines dropped (too much output)\n"
                    job.dropped = 0
                end
                local i = 1
                repeat
                    local part = string.sub(text, i, i + RC.CHUNK - 1)
                    i += RC.CHUNK
                    local last = i > #text
                    local q = "/rc/out?c=" .. cid .. "&id=" .. id .. "&d=" .. enc(part)
                    if last and final then q ..= "&end=1&ok=" .. (job.ok and "1" or "0") end
                    for try = 1, 3 do
                        if get(q) then break end
                        task.wait(0.5 * try)
                    end
                until last
                if final then job.sent_end = true end
            end
            job.sending = false
        end

        local function emit(level, ...)
            local ok, text = pcall(join, ...)
            local line = (level ~= "info" and ("[" .. level .. "] ") or "")
                .. (ok and text or ("<unprintable: " .. tostring(text) .. ">")) .. "\n"
            if job.pending + #line > RC.MAX_PEND then job.dropped += 1 return end
            table.insert(job.buf, line)
            job.pending += #line
            if not job.scheduled then
                job.scheduled = true
                task.delay(0.2, function() job.scheduled = false flush() end)
            end
        end

        local LogT = setmetatable({
            info    = function(...) emit("info", ...) end,
            success = function(...) emit("success", ...) end,
            warn    = function(...) emit("warn", ...) end,
            error   = function(...) emit("error", ...) end,
            debug   = function(...) emit("debug", ...) end,
            format  = join,
        }, { __call = function(_, ...) emit("info", ...) end })

        -- Log / print / warn reach the code as locals (same first line, so line numbers match)
        local fn, cerr = loadstring("local Log, print, warn = ...; " .. code, "=rc" .. id)
        if not fn then
            emit("error", "compile error: " .. tostring(cerr))
        else
            local res = table.pack(xpcall(fn, function(e) return debug.traceback(tostring(e), 2) end,
                LogT, function(...) emit("info", ...) end, function(...) emit("warn", ...) end))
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

    local gen = 0
    function RC.Start()
        gen += 1
        local my = gen
        RC.Running, RC.Status = true, "Connecting..."
        local cid, cname = tostring(LocalPlayer.UserId), LocalPlayer.Name
        task.spawn(function()
            local fails = 0
            while gen == my and not Library.Unloaded do
                local wait_s = RC.POLL_S
                local ok, body = get("/rc/poll?c=" .. cid .. "&n=" .. enc(cname) .. "&p=" .. enc(tostring(game.JobId)))
                if ok then
                    fails, RC.Status = 0, "Connected"
                    local okj, job = pcall(HttpService.JSONDecode, HttpService, body)
                    if okj and type(job) == "table" and job.id and type(job.code) == "string" then
                        task.spawn(run_job, cid, tostring(job.id), job.code)
                        wait_s = 0.1
                    end
                else
                    -- the PC is not answering: ask less often (up to every 10 s)
                    fails += 1
                    RC.Status = "No answer (" .. fails .. ")"
                    wait_s = math.min(10, RC.POLL_S * fails)
                end
                task.wait(wait_s)
            end
        end)
    end

    function RC.Stop()
        gen += 1
        RC.Running, RC.Status = false, "Off"
    end
end

-- Saved values load and save by themselves.
-- File: <ConfigFolder>/<UniverseId>/<UserId>.json   Key: "<Tab>/<Group>/<Name>" (or Flag = "...")
-- every UI element lives in this one table, so adding more UI never adds locals
-- (Luau allows 200 locals per function)
local UI = {}
UI.Window = Library:Window({
    Title        = "Kitsune Hub",
    SubTitle     = "Game Name",
    -- Logo         = 11390492777,
    Footer       = "KITSUNE HUB // Made by thelastcat15",
    ConfigFolder = "KitsuneHub",
    AntiAFK      = false,   -- handled below so it can be toggled
    -- Accent    = Color3.fromRGB(236, 142, 74),
    -- ToggleKey = Enum.KeyCode.RightControl,
})

----------------------------------------------------------------- Main
UI.Workspace = UI.Window:Section("Workspace")
UI.Home      = UI.Workspace:Tab({ Name = "Home" })   -- Icon = rbxassetid number

UI.Stats = UI.Home:Group({ Title = "Currencies", Side = "Full" })
UI.Gems  = UI.Stats:Stat({ Title = "Gems", Value = 0 })
UI.Gold  = UI.Stats:Stat({ Title = "Gold", Value = 0 })

UI.Farm = UI.Home:Group({ Title = "Farm", Side = "Left" })

UI.Farm:Toggle({
    Name = "Test",
    Default = false,
    Callback = function(toggle)
        print("Test:", toggle)
    end,
})

UI.Farm:Slider({
    Name = "Walk Speed",
    Min = 1, Max = 30, Default = 17, Step = 1,
    Callback = function(value)
        -- LocalPlayer.Character.Humanoid.WalkSpeed = value
        print("Walk Speed:", value)
    end,
})

UI.BuildDrop = UI.Farm:Dropdown({
    Name = "Select Build",
    Options = { "Option 1", "Option 2", "Option 3" },
    Callback = function(selected)
        print("Selected:", selected)
    end,
})
-- BuildDrop:Refresh({ "New 1", "New 2" })

UI.Info = UI.Home:Group({ Title = "Player", Side = "Right" })
UI.Level = UI.Info:Info({ Title = "Player Level", Value = 1 })

-- read any saved value from anywhere:
-- Library.Flags["Home/Farm/Test"]

----------------------------------------------------------------- Misc
UI.System = UI.Window:Section("System")
UI.Misc   = UI.System:Tab({ Name = "Misc" })
UI.Tools  = UI.Misc:Group({ Title = "Tools", Side = "Left" })

UI.Tools:Button({ Name = "Update UI", Callback = function()
    writefile(CACHE, game:HttpGet(URL))
    Library:Notify({ Title = "Update", Text = "Re-execute to load the new UI.", Type = "Success" })
end })

UI.Protect = UI.Misc:Group({ Title = "Protection", Side = "Right" })
UI.Protect:Toggle({
    Name = "Anti AFK", Default = true,
    Callback = function(v) Protection.AntiAFK = v end,
})
UI.Protect:Toggle({
    Name = "Auto Reconnect", Default = true,
    Description = "Rejoins when you get disconnected",
    Callback = function(v) Protection.AutoReconnect = v end,
})

UI.Tools:Button({ Name = "Rejoin", Callback = function()
    TeleportService:Teleport(game.PlaceId)
end })

UI.Tools:Button({ Name = "Send Webhook", Callback = function()
    local webhook = Library.Webhook.new("PUT_WEBHOOK_URL_HERE")
    webhook:setUsername("Bot Name")
    webhook:setTitle("Gem Report")
    webhook:setDescription("Player gem summary")
    webhook:setColor(14177041)
    webhook:setTimestamp(true)
    webhook:setAuthor(LocalPlayer.Name)
    webhook:addField("Gems",   tostring(LocalPlayer:GetAttribute("gems")), true)
    webhook:addField("Level",  tostring(LocalPlayer:GetAttribute("level")), true)
    webhook:addField("Server", game.JobId, false)
    webhook:send()
end })

----------------------------------------------------------------- Connection
UI.Connection = UI.System:Tab({ Name = "Connection" })
UI.Console    = UI.Connection:Group({ Title = "Remote Console", Side = "Left" })

-- the input comes first: callbacks fire on load, so the URL is set before the toggle starts
UI.Console:Input({
    Name = "Server URL", Default = RC.Url, Placeholder = "http://<PC IP>:8767",
    Callback = function(v)
        RC.Url = (tostring(v):gsub("/+$", ""))
        if RC.Running then RC.Start() end   -- restart on the new address
    end,
})
UI.Console:Toggle({
    Name = "Remote Console", Default = false,
    Description = "Run code sent from server/rc.py on the PC",
    Callback = function(v)
        if v then RC.Start() else RC.Stop() end
    end,
})
UI.RCStatus = UI.Console:Info({ Title = "Status", Value = RC.Status })

UI.ConsoleHelp = UI.Connection:Group({ Title = "How to use", Side = "Right" })
UI.ConsoleHelp:Paragraph({
    Title = "PC side",
    Text = "server/start_rc.bat  (or: python server/rc.py serve)\n"
        .. "python server/rc.py run -e \"Log(game.JobId)\"\n"
        .. "python server/rc.py run file.lua\n"
        .. "python server/rc.py clients",
})

----------------------------------------------------------------- loops
task.spawn(function()
    while not Library.Unloaded do
        UI.RCStatus:Set(RC.Status)
        UI.Gems:Set(LocalPlayer:GetAttribute("gems") or 0)
        UI.Gold:Set(LocalPlayer:GetAttribute("gold") or 0)
        UI.Level:Set(LocalPlayer:GetAttribute("level") or 1)
        task.wait(1)
    end
end)

----------------------------------------------------------------- anti-afk + auto reconnect
SetupAntiAFK()
SetupAutoReconnect()

getgenv().Loaded = true
