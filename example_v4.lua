-- Example for guiV4 layout.
-- Run with:  loadstring(readfile("guiV4.lua"))()  or  loadstring(game:HttpGet(URL))()
local Library = loadstring(readfile("guiV4.lua"))()

local Window = Library:Window({
    Title    = "Kitsune Hub",
    SubTitle = "Anime Adventures",
    Footer   = "KITSUNE HUB // Made by thelastcat15",
})

------------------------------------------------------------ WORKSPACE
local Workspace = Window:Section("Workspace")
local Overview  = Workspace:Tab({ Name = "Overview" })

local Currencies = Overview:Group({ Title = "Currencies", Side = "Full", Columns = 3 })
local Gems   = Currencies:Stat({ Title = "Gems", Value = 210 })
Currencies:Stat({ Title = "Gold", Value = 0 })
Currencies:Stat({ Title = "April Coins", Value = 144 })
Currencies:Stat({ Title = "Legacy Gems", Value = 0 })

local Player = Overview:Group({ Title = "Player", Side = "Left" })
Player:Info({ Title = "Player Level", Value = 1 })
Player:Info({ Title = "Player XP", Value = 30 })
Player:Info({ Title = "Current Quests", Value = 11 })

local Inventory = Overview:Group({ Title = "Inventory", Side = "Right" })
Inventory:Info({ Title = "Owned Units", Value = "1 / 100" })
Inventory:Info({ Title = "Total Items", Value = "1 / 100" })
Inventory:Info({ Title = "Normal Item Types", Value = 1 })
Inventory:Info({ Title = "Unique Items", Value = 0 })

------------------------------------------------------------ MATCHES
local Matches  = Window:Section("Matches")
local AutoJoin = Matches:Tab({ Name = "Auto Joins" })

local Join = AutoJoin:Group({ Title = "Story", Side = "Left" })
Join:Toggle({ Name = "Auto Join Story", Description = "Joins the selected act", Callback = function(v) print("join", v) end })
Join:Dropdown({ Name = "Map", Options = { "Planet Namak", "Shiganshina", "Snowy Town" }, Default = "Planet Namak" })
Join:Dropdown({ Name = "Difficulty", Options = { "Normal", "Hard", "Nightmare" }, Default = "Normal" })

local Extra = AutoJoin:Group({ Title = "Raid", Side = "Right" })
Extra:Toggle({ Name = "Auto Join Raid" })
Extra:Dropdown({ Name = "Raids", Multi = true, Options = { "Raid 1", "Raid 2", "Raid 3" }, Default = { "Raid 1" } })

------------------------------------------------------------ AUTOMATION
local Automation = Window:Section("Automation")
local Macro      = Automation:Tab({ Name = "Macro" })
local AutoPlay   = Automation:Tab({ Name = "Auto Play" })

local Rec = Macro:Group({ Title = "Recorder", Side = "Left" })
Rec:Input({ Name = "Macro Name", Placeholder = "my_macro" })
Rec:Button({ Name = "Start Recording", Style = "Primary", Callback = function()
    Library:Notify({ Title = "Macro", Text = "Recording started", Type = "Success" })
end })
Rec:Keybind({ Name = "Stop Key", Default = Enum.KeyCode.F, Callback = function() print("stop") end })

local Play = AutoPlay:Group({ Title = "Placement", Side = "Full" })
Play:Toggle({ Name = "Auto Place" })
Play:Slider({ Name = "Place Delay", Min = 0, Max = 5, Step = 0.1, Default = 0.5, Suffix = "s" })
Play:ColorPicker({ Name = "Range Color", Default = Color3.fromRGB(255, 120, 60) })
Play:Paragraph({ Title = "Note", Text = "Every option on this page saves by itself." })

------------------------------------------------------------ live update
task.spawn(function()
    local n = 210
    while not Library.Unloaded do
        n = n + 1
        Gems:Set(n)
        task.wait(2)
    end
end)
