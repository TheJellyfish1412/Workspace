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

-- Saved values load and save by themselves.
-- File: <ConfigFolder>/<UniverseId>/<UserId>.json   Key: "<Tab>/<Group>/<Name>" (or Flag = "...")
local Window = Library:Window({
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
local Workspace = Window:Section("Workspace")
local Home      = Workspace:Tab({ Name = "Home" })   -- Icon = rbxassetid number

local Stats = Home:Group({ Title = "Currencies", Side = "Full" })
local Gems  = Stats:Stat({ Title = "Gems", Value = 0 })
local Gold  = Stats:Stat({ Title = "Gold", Value = 0 })

local Farm = Home:Group({ Title = "Farm", Side = "Left" })

Farm:Toggle({
    Name = "Test",
    Default = false,
    Callback = function(toggle)
        print("Test:", toggle)
    end,
})

Farm:Slider({
    Name = "Walk Speed",
    Min = 1, Max = 30, Default = 17, Step = 1,
    Callback = function(value)
        -- LocalPlayer.Character.Humanoid.WalkSpeed = value
        print("Walk Speed:", value)
    end,
})

local BuildDrop = Farm:Dropdown({
    Name = "Select Build",
    Options = { "Option 1", "Option 2", "Option 3" },
    Callback = function(selected)
        print("Selected:", selected)
    end,
})
-- BuildDrop:Refresh({ "New 1", "New 2" })

local Info = Home:Group({ Title = "Player", Side = "Right" })
local Level = Info:Info({ Title = "Player Level", Value = 1 })

-- read any saved value from anywhere:
-- Library.Flags["Home/Farm/Test"]

----------------------------------------------------------------- Misc
local System = Window:Section("System")
local Misc   = System:Tab({ Name = "Misc" })
local Tools  = Misc:Group({ Title = "Tools", Side = "Left" })

Tools:Button({ Name = "Update UI", Callback = function()
    writefile(CACHE, game:HttpGet(URL))
    Library:Notify({ Title = "Update", Text = "Re-execute to load the new UI.", Type = "Success" })
end })

local Protect = Misc:Group({ Title = "Protection", Side = "Right" })
Protect:Toggle({
    Name = "Anti AFK", Default = true,
    Callback = function(v) Protection.AntiAFK = v end,
})
Protect:Toggle({
    Name = "Auto Reconnect", Default = true,
    Description = "Rejoins when you get disconnected",
    Callback = function(v) Protection.AutoReconnect = v end,
})

Tools:Button({ Name = "Rejoin", Callback = function()
    TeleportService:Teleport(game.PlaceId)
end })

Tools:Button({ Name = "Send Webhook", Callback = function()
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

----------------------------------------------------------------- loops
task.spawn(function()
    while not Library.Unloaded do
        Gems:Set(LocalPlayer:GetAttribute("gems") or 0)
        Gold:Set(LocalPlayer:GetAttribute("gold") or 0)
        Level:Set(LocalPlayer:GetAttribute("level") or 1)
        task.wait(1)
    end
end)

----------------------------------------------------------------- anti-afk + auto reconnect
SetupAntiAFK()
SetupAutoReconnect()

getgenv().Loaded = true
