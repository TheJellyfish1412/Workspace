-- if game.PlaceId ~= 102669100769936 and game.PlaceId ~= 97689234675651 then return end
local CACHE = "guiV3_cache.lua"
local URL   = "https://raw.githubusercontent.com/TheJellyfish1412/Workspace/refs/heads/main/src/guiV3.lua"

if not isfile(CACHE) then
    writefile(CACHE, game:HttpGet(URL))
end

local create, func_RFM = loadstring(readfile(CACHE))()

local LocalPlayer = game.Players.LocalPlayer
local TeleportService = game:GetService("TeleportService")

local Window = create:Win("Plasma", 11390492777)

local Setting = Window:Taps("Settings")
local Setting_1 = Setting:newpage()

Setting_1:Button("Update UI", function()
  writefile(CACHE, game:HttpGet(URL))
end)

Setting_1:Button("Rejoin", function()
    TeleportService:Teleport(game.PlaceId)
end)

Setting_1:Toggle("Test", getgenv().RFManager["Test"], true, function(toggle)
  if getgenv().RFManager["Test"] ~= toggle then
    getgenv().RFManager["Test"] = toggle
    func_RFM:Store()
  end

  print(toggle)
end)

Setting_1:Slider("Walk Speed", false,false, 1, 30, 17, 5, false, function(value)
  -- LocalPlayer.Character.Humanoid.WalkSpeed = value
  print(value)
end)

Setting_1:Button("Send Webhook", function()
    local webhook = func_RFM.Webhook:create("PUT_WEBHOOK_URL_HERE")
    webhook:setUsername("Bot Name")
    webhook:setAvatarUrl("https://i.imgur.com/xxx.png")
    webhook:setContent("@here new report!")
    webhook:setTitle("Gem Report")
    webhook:setDescription("Player gem summary")
    webhook:setUrl("https://example.com")
    webhook:setColor(14177041)
    webhook:setTimestamp(true)
    webhook:setAuthor(LocalPlayer.Name, nil, "https://i.imgur.com/avatar.png")
    webhook:setThumbnail("https://i.imgur.com/thumb.png")
    webhook:setImage("https://i.imgur.com/banner.png")
    webhook:setFooter("Game Server", "https://i.imgur.com/icon.png")
    webhook:addField("Gems",   tostring(LocalPlayer:GetAttribute("gems")), true)
    webhook:addField("Level",  tostring(LocalPlayer:GetAttribute("level")), true)
    webhook:addField("Server", game.JobId, false)
    webhook:send()
end)

Setting_1:Drop("Select Build", "", {"Option 1", "Option 2", "Option 3"}, function(selected)
    print("Selected:", selected)
end, false)

repeat task.wait() until game:IsLoaded() and game.CoreGui:FindFirstChild("RobloxPromptGui")
local promptOverlay = game.CoreGui.RobloxPromptGui.promptOverlay
promptOverlay.ChildAdded:Connect(function(child)
  if child.Name == "ErrorPrompt" then
    task.wait(1)
    while true do
      pcall(function()
        TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId)
      end)
      task.wait(4)
      -- fallback to any server
      pcall(function()
        TeleportService:Teleport(game.PlaceId)
      end)
      task.wait(3)
    end
  end
end)

getgenv().Loaded = true