--[[
    GUI Library V4
    ------------------------------------------------------------------
    Structure:  Library -> Window -> Section -> Tab -> Group -> Elements

    Config is built in:
      * Every Toggle / Slider / Dropdown / Input / Keybind / ColorPicker
        loads its saved value on creation (falls back to Default) and
        saves itself automatically whenever its value changes.
      * The file is <ConfigFolder>/<UniverseId>/<UserId>.json (one per game, one per account).
      * The save key is "<Tab>/<Group>/<Name>" unless you pass Flag = "...".
      * Pass Save = false to keep an element out of the config.
      * Callbacks fire once on load with the loaded value
        (turn off per element with CallOnLoad = false, or for everything
        with Library:Window({ CallbackOnLoad = false })).
      * Read any value anywhere: Library.Flags["Auto Farm"]
        Change it from code:     Library.Options["Auto Farm"]:Set(true)

    Option checks (StrictCheck, on by default):
      * Wrong types, missing names, typos in option names and bad values
        (e.g. Default not in Options) are reported with warn() in the F9
        console. The bad value is ignored; the script keeps running.
      * Turn off with Library:Window({ StrictCheck = false }).

    Mobile:
      * Auto scale, sidebar becomes a drawer on narrow screens,
        two-column groups stack into one column, draggable floating
        toggle button, touch dragging for window / sliders / colors.

    Quick start:
      local Library = loadstring(game:HttpGet(URL))()
      local Window  = Library:Window({ Title = "Kitsune Hub", SubTitle = "Anime Adventures" })
      local Main    = Window:Section("Workspace")
      local Tab     = Main:Tab({ Name = "Overview", Icon = 1234567 })
      local Group   = Tab:Group({ Title = "Farm", Side = "Left" })
      Group:Toggle({ Name = "Auto Farm", Default = false, Callback = function(v) end })
]]

local Players          = game:GetService("Players")
local TweenService     = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local HttpService      = game:GetService("HttpService")
local CoreGui          = game:GetService("CoreGui")
local LocalPlayer      = Players.LocalPlayer

--@types-begin ---------------------------------------------------------
-- Luau type annotations for editor autocomplete (luau-lsp / Roblox Studio).
-- They are removed when the script compiles and change nothing at runtime.

type Icon = number | string
type VoidCallback = () -> ()
type Callback<T> = (value: T) -> ()

---------------------------------------------------------------- options
type WindowOptions = {
    Title: string?,
    SubTitle: string?,
    Logo: Icon?,
    Footer: string?,
    Accent: Color3?,
    Theme: { [string]: Color3 }?,
    Size: Vector2?,                  -- default 740 x 520
    ToggleKey: (EnumItem | string)?, -- default RightControl
    ConfigFolder: string?,           -- default = Title; file: <ConfigFolder>/<UniverseId>/<ConfigName>.json
    ConfigName: string?,             -- default = LocalPlayer.UserId
    SaveConfig: boolean?,            -- default true
    CallbackOnLoad: boolean?,        -- default true
    AntiAFK: boolean?,               -- default true
    FloatButton: boolean?,           -- default: on for touch devices
    Settings: boolean?,              -- built-in Settings tab, default true
    StrictCheck: boolean?,           -- warn about wrong option types, default true
}

type NotifyOptions = {
    Title: string?,
    Text: string?,
    Duration: number?,
    Type: ("Info" | "Success" | "Warning" | "Error")?,
}

type DialogButton = { Text: string?, Primary: boolean?, Callback: VoidCallback? }
type DialogOptions = { Title: string?, Text: string?, Buttons: { DialogButton }? }

type TabOptions = { Name: string, Icon: Icon? }
type GroupOptions = {
    Title: string?,
    Icon: Icon?,
    Side: ("Left" | "Right" | "Full" | "Auto")?,
    Columns: number?,                -- max Stat cards per row
}

-- fields shared by every element that saves its value
type SaveFields = {
    Flag: string?,          -- save key, default "<Tab>/<Group>/<Name>"
    Save: boolean?,         -- false = keep out of the config
    CallOnLoad: boolean?,   -- fire Callback once with the loaded value
}

type ToggleOptions = SaveFields & {
    Name: string,
    Default: boolean?,
    Description: string?,
    Callback: Callback<boolean>?,
}
type ButtonOptions = {
    Name: string,
    Style: ("Primary" | "Default")?,
    Callback: VoidCallback?,
}
type SliderOptions = SaveFields & {
    Name: string,
    Min: number?,
    Max: number?,
    Default: number?,
    Step: number?,
    Increment: number?,
    Suffix: string?,
    Callback: Callback<number>?,
}
type DropdownOptions = SaveFields & {
    Name: string?,
    Options: { any }?,
    Values: { any }?,
    Default: any,                    -- a value, or { values } when Multi
    Multi: boolean?,
    Search: boolean?,                -- default: on when more than 8 options
    AllowNone: boolean?,
    Placeholder: string?,
    Callback: Callback<any>?,
}
type InputOptions = SaveFields & {
    Name: string?,
    Default: (string | number)?,
    Placeholder: string?,
    Numeric: boolean?,
    ClearOnFocus: boolean?,
    Callback: Callback<any>?,
}
type KeybindOptions = SaveFields & {
    Name: string,
    Default: (EnumItem | string)?,
    Callback: Callback<EnumItem>?,       -- key pressed
    Changed: ((key: EnumItem?) -> ())?,  -- key rebound
}
type ColorPickerOptions = SaveFields & {
    Name: string,
    Default: Color3?,
    Callback: Callback<Color3>?,
}
type StatOptions = { Title: string?, Name: string?, Value: any, Icon: Icon?, IconColor: Color3? }
type InfoOptions = { Title: string?, Name: string?, Value: any }
type LabelOptions = { Text: string?, Color: Color3?, RichText: boolean? }
type ParagraphOptions = { Title: string?, Text: string? }

type ToggleArg = ToggleOptions | string
type ButtonArg = ButtonOptions | string
type InfoArg = InfoOptions | string
type LabelArg = LabelOptions | string
type ParagraphArg = ParagraphOptions | string
type TabArg = TabOptions | string
type GroupArg = GroupOptions | string
type NotifyArg = NotifyOptions | string

---------------------------------------------------------------- elements
type Element = {
    Frame: GuiObject,
    Name: string,
    Flag: string?,
    SetVisible: (self: any, visible: boolean) -> (),
    Destroy: (self: any) -> (),
}
type Toggle = Element & {
    Default: boolean,
    Get: (self: any) -> boolean,
    Set: (self: any, value: boolean, silent: boolean?) -> (),
    Reset: (self: any) -> (),
}
type Button = Element & {
    SetText: (self: any, text: string) -> (),
    Fire: (self: any) -> (),
}
type Slider = Element & {
    Default: number,
    Get: (self: any) -> number,
    Set: (self: any, value: number, silent: boolean?) -> (),
    Reset: (self: any) -> (),
}
type Dropdown = Element & {
    Get: (self: any) -> any,
    Set: (self: any, value: any, silent: boolean?) -> (),
    Reset: (self: any) -> (),
    Open: (self: any) -> (),
    Close: (self: any) -> (),
    GetOptions: (self: any) -> { any },
    Refresh: (self: any, options: { any }, keepMissing: boolean?) -> (),
}
type Input = Element & {
    Get: (self: any) -> any,
    Set: (self: any, value: any, silent: boolean?) -> (),
    Reset: (self: any) -> (),
}
type Keybind = Element & {
    Get: (self: any) -> EnumItem?,
    Set: (self: any, key: (EnumItem | string)?, silent: boolean?) -> (),
    Reset: (self: any) -> (),
}
type ColorPicker = Element & {
    Default: Color3,
    Get: (self: any) -> Color3,
    Set: (self: any, color: Color3, silent: boolean?) -> (),
    Reset: (self: any) -> (),
}
type Stat = Element & {
    Set: (self: any, value: any) -> (),
    SetTitle: (self: any, title: string) -> (),
    SetIcon: (self: any, icon: Icon) -> (),
}
type Info = Element & {
    Set: (self: any, value: any) -> (),
    SetColor: (self: any, color: Color3) -> (),
}
type Label = Element & {
    Set: (self: any, text: string) -> (),
    SetColor: (self: any, color: Color3) -> (),
}
type Paragraph = Element & {
    Set: (self: any, title: string?, text: string?) -> (),
}

---------------------------------------------------------------- containers
type Group = {
    Title: string,
    Container: Frame,
    Toggle: (self: Group, o: ToggleArg, callback: Callback<boolean>?) -> Toggle,
    Button: (self: Group, o: ButtonArg, callback: VoidCallback?) -> Button,
    Slider: (self: Group, o: SliderOptions) -> Slider,
    Dropdown: (self: Group, o: DropdownOptions) -> Dropdown,
    Input: (self: Group, o: InputOptions) -> Input,
    Keybind: (self: Group, o: KeybindOptions) -> Keybind,
    ColorPicker: (self: Group, o: ColorPickerOptions) -> ColorPicker,
    Stat: (self: Group, o: StatOptions) -> Stat,
    Info: (self: Group, o: InfoArg, value: any?) -> Info,
    Label: (self: Group, o: LabelArg) -> Label,
    Paragraph: (self: Group, o: ParagraphArg) -> Paragraph,
    Divider: (self: Group) -> Element,
}
type Tab = {
    Name: string,
    SectionName: string,
    Page: ScrollingFrame,
    Group: (self: Tab, o: GroupArg) -> Group,
    Select: (self: Tab) -> (),
}
type Section = {
    Name: string,
    Tabs: { Tab },
    Collapsed: boolean,
    Tab: (self: Section, o: TabArg) -> Tab,
    SetCollapsed: (self: Section, collapsed: boolean) -> (),
}
type DialogHandle = { Close: () -> () }
type Window = {
    Title: string,
    Tabs: { Tab },
    Sections: { Section },
    Visible: boolean,
    Maximized: boolean,
    ToggleKey: EnumItem?,
    ActiveTab: Tab?,
    SettingsTab: Tab?,
    Section: (self: Window, name: string?) -> Section,
    Tab: (self: Window, o: TabArg) -> Tab,
    SelectTab: (self: Window, tab: Tab) -> (),
    SetVisible: (self: Window, visible: boolean) -> (),
    Toggle: (self: Window) -> (),
    SetSidebar: (self: Window, open: boolean) -> (),
    SetMaximized: (self: Window, maximized: boolean) -> (),
    SetTitle: (self: Window, text: string) -> (),
    SetSubTitle: (self: Window, text: string) -> (),
    SetFooter: (self: Window, text: string) -> (),
    Dialog: (self: Window, o: DialogOptions) -> DialogHandle,
}
--@types-end -----------------------------------------------------------

local GUI_NAME = "GuiLibV4"

local Library = {
    Version        = "4.0.0",
    Flags          = {},   -- flag -> current value
    Options        = {},   -- flag -> element object
    Unloaded       = false,
    AutoSave       = true,
    CallbackOnLoad = true,
    StrictCheck    = true,   -- warn about wrong option types (see Check)
    IsMobile       = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled,
    Theme = {
        Accent        = Color3.fromRGB(236, 142, 74),
        Background    = Color3.fromRGB(22, 17, 26),
        Sidebar       = Color3.fromRGB(27, 20, 31),
        Card          = Color3.fromRGB(35, 26, 40),
        CardStroke    = Color3.fromRGB(62, 47, 68),
        Element       = Color3.fromRGB(46, 35, 52),
        ElementStroke = Color3.fromRGB(74, 58, 80),
        Text          = Color3.fromRGB(242, 234, 244),
        SubText       = Color3.fromRGB(170, 154, 174),
        Muted         = Color3.fromRGB(122, 107, 126),
        Good          = Color3.fromRGB(96, 200, 120),
        Warn          = Color3.fromRGB(236, 190, 80),
        Bad           = Color3.fromRGB(232, 88, 88),
    },
    _connections = {},
    _accentHooks = {},
    _none        = {},
    _savedRaw    = {},
    _onUnload    = {},
    _bindEnd     = 0,
}

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------
local function New(class, props, children)
    local inst = Instance.new(class)
    local parent
    if props then
        for k, v in pairs(props) do
            if k == "Parent" then parent = v else inst[k] = v end
        end
    end
    if children then
        for _, c in ipairs(children) do c.Parent = inst end
    end
    if parent then inst.Parent = parent end
    return inst
end

local function Corner(r) return New("UICorner", { CornerRadius = UDim.new(0, r or 8) }) end
local function Round() return New("UICorner", { CornerRadius = UDim.new(1, 0) }) end

local function Stroke(color, transparency, thickness)
    return New("UIStroke", {
        Color = color, Transparency = transparency or 0, Thickness = thickness or 1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    })
end

local function Padding(t, r, b, l)
    t = t or 0; r = r or t; b = b or t; l = l or r
    return New("UIPadding", {
        PaddingTop = UDim.new(0, t), PaddingRight = UDim.new(0, r),
        PaddingBottom = UDim.new(0, b), PaddingLeft = UDim.new(0, l),
    })
end

local function List(pad, dir, halign, valign)
    return New("UIListLayout", {
        Padding = UDim.new(0, pad or 0),
        FillDirection = dir or Enum.FillDirection.Vertical,
        SortOrder = Enum.SortOrder.LayoutOrder,
        HorizontalAlignment = halign or Enum.HorizontalAlignment.Left,
        VerticalAlignment = valign or Enum.VerticalAlignment.Top,
    })
end

local function Tween(inst, props, time, style, dir)
    local tw = TweenService:Create(inst,
        TweenInfo.new(time or 0.2, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out), props)
    tw:Play()
    return tw
end

local function Connect(signal, fn)
    local c = signal:Connect(fn)
    table.insert(Library._connections, c)
    return c
end

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then return end
    local args = table.pack(...)
    task.spawn(function()
        local ok, err = pcall(fn, table.unpack(args, 1, args.n))
        if not ok then warn("[GuiLibV4] callback error: " .. tostring(err)) end
    end)
end

local function ToIcon(icon)
    if icon == nil or icon == "" then return nil end
    if type(icon) == "number" then return "rbxassetid://" .. icon end
    icon = tostring(icon)
    if icon:match("^%d+$") then return "rbxassetid://" .. icon end
    return icon
end

local function IsPointer(input)
    return input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch
end

-- true when `input` is a move of the pointer that started with `down`
local function IsSamePointerMove(down, input)
    if down.UserInputType == Enum.UserInputType.Touch then return input == down end
    return input.UserInputType == Enum.UserInputType.MouseMovement
end

local function IsSamePointerEnd(down, input)
    if down.UserInputType == Enum.UserInputType.Touch then return input == down end
    return input.UserInputType == Enum.UserInputType.MouseButton1
end

local function FormatNumber(n)
    if type(n) ~= "number" then return tostring(n) end
    local neg = n < 0
    n = math.abs(n)
    local int = math.floor(n)
    local frac = n - int
    local s = string.format("%d", int):reverse():gsub("(%d%d%d)", "%1,"):reverse()
    s = s:gsub("^,", "")
    if frac > 0.0001 then s = s .. string.format("%.2f", frac):sub(2) end
    return (neg and "-" or "") .. s
end

local function CopyArray(t)
    local o = {}
    if type(t) == "table" then for i, v in ipairs(t) do o[i] = v end end
    return o
end

local function ToKey(k)
    if typeof(k) == "EnumItem" then return k end
    if type(k) == "string" and k ~= "" then
        local ok, r = pcall(function() return Enum.KeyCode[k] end)
        if ok and r then return r end
        ok, r = pcall(function() return Enum.UserInputType[k] end)
        if ok and r then return r end
    end
    return nil
end

local function BindingActive()
    return Library._binding or (os.clock() - Library._bindEnd) < 0.2
end

local function OnAccent(fn)
    table.insert(Library._accentHooks, fn)
    pcall(fn, Library.Theme.Accent)
end

local function TextLbl(props)
    local base = {
        BackgroundTransparency = 1,
        Font = Enum.Font.GothamMedium,
        TextSize = 13,
        TextColor3 = Library.Theme.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = "",
    }
    for k, v in pairs(props) do base[k] = v end
    return New("TextLabel", base)
end

local function Hover(btn, onEnter, onLeave)
    btn.MouseEnter:Connect(function() if not Library.IsMobile then onEnter() end end)
    btn.MouseLeave:Connect(onLeave)
end

-- Drag `target` from any of `handles`; tap without moving calls onClick.
local function Draggable(handles, target, onClick, canDrag)
    local down, startInput, startPos, moved
    for _, h in ipairs(handles) do
        h.InputBegan:Connect(function(input)
            if down or not IsPointer(input) then return end
            if canDrag and not canDrag() then
                if onClick then down = input; moved = false; startInput = input.Position; startPos = nil end
                return
            end
            down, startInput, startPos, moved = input, input.Position, target.Position, false
        end)
    end
    Connect(UserInputService.InputChanged, function(input)
        if not down or not IsSamePointerMove(down, input) then return end
        local d = input.Position - startInput
        if not moved and math.abs(d.X) + math.abs(d.Y) < 6 then return end
        moved = true
        if startPos then
            target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)
    Connect(UserInputService.InputEnded, function(input)
        if not down or not IsSamePointerEnd(down, input) then return end
        if not moved and onClick then onClick() end
        down = nil
    end)
end

-- Press-and-drag area (sliders, color picker). onMove(position)
local function DragArea(hit, page, onMove, onEnd)
    local active
    hit.InputBegan:Connect(function(input)
        if active or not IsPointer(input) then return end
        active = input
        if page then page.ScrollingEnabled = false end
        onMove(input.Position)
    end)
    Connect(UserInputService.InputChanged, function(input)
        if active and IsSamePointerMove(active, input) then onMove(input.Position) end
    end)
    Connect(UserInputService.InputEnded, function(input)
        if active and IsSamePointerEnd(active, input) then
            active = nil
            if page then page.ScrollingEnabled = true end
            if onEnd then onEnd() end
        end
    end)
end

local function Mount(gui)
    local okH, hui = pcall(function() return gethui() end)
    if okH and typeof(hui) == "Instance" then gui.Parent = hui return end
    pcall(function() if syn and syn.protect_gui then syn.protect_gui(gui) end end)
    if pcall(function() gui.Parent = CoreGui end) then return end
    gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
end

local function RemoveOld()
    local places = {}
    pcall(function() table.insert(places, gethui()) end)
    pcall(function() table.insert(places, CoreGui) end)
    pcall(function() table.insert(places, LocalPlayer:FindFirstChild("PlayerGui")) end)
    for _, p in ipairs(places) do
        pcall(function()
            local old = p:FindFirstChild(GUI_NAME)
            if old then old:Destroy() end
        end)
    end
end

------------------------------------------------------------------------
-- Runtime option checks (StrictCheck)
-- Warns in the console (F9) when an option has the wrong type, a required
-- option is missing, or an option name is unknown (typo). Never errors:
-- the bad value is ignored and the element keeps working with its default.
------------------------------------------------------------------------
-- spec: "string", "number|string", "!string" (= required), "any",
--       "icon" (asset id number or string), "key" (EnumItem or key name),
--       or a list of allowed values { "Left", "Right" }.
local SAVE = { Flag = "string", Save = "boolean", CallOnLoad = "boolean" }
local function WithSave(t)
    for k, v in pairs(SAVE) do t[k] = v end
    return t
end

local Schemas = {
    Window = {
        Title = "string", SubTitle = "string", Logo = "icon", Footer = "string",
        Accent = "Color3", Theme = "table", Size = "Vector2", ToggleKey = "key",
        ConfigFolder = "string", ConfigName = "string|number", SaveConfig = "boolean",
        CallbackOnLoad = "boolean", AntiAFK = "boolean", FloatButton = "boolean",
        Settings = "boolean", StrictCheck = "boolean",
    },
    Notify = {
        Title = "string", Text = "string", Duration = "number",
        Type = { "Info", "Success", "Warning", "Error" },
    },
    Dialog = { Title = "string", Text = "string", Buttons = "table" },
    DialogButton = { Text = "string", Primary = "boolean", Callback = "function" },
    Tab = { Name = "!string|number", Icon = "icon" },
    Group = {
        Title = "string|number", Icon = "icon", Columns = "number",
        Side = { "Left", "Right", "Full", "Auto" },
    },
    Toggle = WithSave({ Name = "!string|number", Default = "boolean", Description = "string", Callback = "function" }),
    Button = { Name = "!string|number", Style = { "Primary", "Default" }, Callback = "function" },
    Slider = WithSave({
        Name = "!string|number", Min = "number", Max = "number", Default = "number",
        Step = "number", Increment = "number", Suffix = "string", Callback = "function",
    }),
    Dropdown = WithSave({
        Name = "string|number", Options = "table", Values = "table", Default = "any",
        Multi = "boolean", Search = "boolean", AllowNone = "boolean", Placeholder = "string",
        Callback = "function",
    }),
    Input = WithSave({
        Name = "string|number", Default = "string|number", Placeholder = "string",
        Numeric = "boolean", ClearOnFocus = "boolean", Callback = "function",
    }),
    Keybind = WithSave({ Name = "!string|number", Default = "key", Callback = "function", Changed = "function" }),
    ColorPicker = WithSave({ Name = "!string|number", Default = "Color3", Callback = "function" }),
    Stat = { Title = "string|number", Name = "string|number", Value = "any", Icon = "icon", IconColor = "Color3" },
    Info = { Title = "string|number", Name = "string|number", Value = "any" },
    Label = { Text = "any", Color = "Color3", RichText = "boolean" },
    Paragraph = { Title = "string|number", Text = "string|number" },
}

local function Warn(msg)
    warn("[GuiLibV4] " .. msg)
end

local function SpecText(spec)
    if type(spec) == "table" then
        local parts = {}
        for i, v in ipairs(spec) do parts[i] = string.format("%q", v) end
        return table.concat(parts, " | ")
    end
    return (spec:gsub("^!", ""):gsub("|", " or "))
end

local function Matches(v, spec)
    if type(spec) == "table" then return table.find(spec, v) ~= nil end
    for t in spec:gsub("^!", ""):gmatch("[^|]+") do
        if t == "any" then return true end
        if t == "icon" and (type(v) == "number" or type(v) == "string") then return true end
        if t == "key" and (typeof(v) == "EnumItem" or type(v) == "string") then return true end
        if typeof(v) == t then return true end
    end
    return false
end

local function Distance(a, b)
    a, b = a:lower(), b:lower()
    if a == b then return 0 end
    local prev = {}
    for j = 0, #b do prev[j] = j end
    for i = 1, #a do
        local cur = { [0] = i }
        for j = 1, #b do
            local cost = a:sub(i, i) == b:sub(j, j) and 0 or 1
            cur[j] = math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
        end
        prev = cur
    end
    return prev[#b]
end

local function Suggest(key, schema)
    local best, bestD = nil, 3
    for k in pairs(schema) do
        local d = Distance(key, k)
        if d < bestD then best, bestD = k, d end
    end
    return best
end

-- Checks `o` against Schemas[kind]. Returns a table to use (an empty table when
-- `o` was not a table) and removes values that have the wrong type, so the
-- element falls back to its default instead of breaking.
local function Check(kind, o)
    if o == nil then o = {} end
    if type(o) ~= "table" then
        if Library.StrictCheck then
            Warn(kind .. ": options should be a table, got " .. typeof(o))
        end
        return {}
    end
    if not Library.StrictCheck then return o end
    local schema = Schemas[kind]
    if not schema then return o end

    local name = o.Name or o.Title
    local label = kind .. (name ~= nil and (' "' .. tostring(name) .. '"') or "")

    for key, spec in pairs(schema) do
        local v = rawget(o, key)
        if v == nil then
            if type(spec) == "string" and spec:sub(1, 1) == "!" then
                Warn(label .. ": missing " .. key .. " (" .. SpecText(spec) .. ")")
            end
        elseif not Matches(v, spec) then
            Warn(label .. ": " .. key .. " should be " .. SpecText(spec)
                .. ", got " .. (type(v) == "string" and string.format("%q", v) or typeof(v)) .. " (ignored)")
            o[key] = nil
        end
    end
    for key in pairs(o) do
        if type(key) ~= "string" then
            Warn(label .. ": options table has a non-name key [" .. tostring(key) .. "]")
        elseif schema[key] == nil then
            local hint = Suggest(key, schema)
            Warn(label .. ": unknown option " .. key .. (hint and (", did you mean " .. hint .. "?") or ""))
        end
    end
    return o
end

-- extra value checks that types alone cannot catch
local function CheckSlider(o)
    if not Library.StrictCheck then return end
    local label = 'Slider "' .. tostring(o.Name) .. '"'
    local min, max = o.Min or 0, o.Max or 100
    if max <= min then Warn(label .. ": Max (" .. max .. ") should be bigger than Min (" .. min .. ")") end
    if o.Default and (o.Default < min or o.Default > max) then
        Warn(label .. ": Default " .. o.Default .. " is outside " .. min .. " - " .. max .. " (clamped)")
    end
    local step = o.Step or o.Increment
    if step and step <= 0 then Warn(label .. ": Step should be bigger than 0") end
end

local function CheckDropdown(o)
    if not Library.StrictCheck then return end
    local label = 'Dropdown "' .. tostring(o.Name) .. '"'
    local options = o.Options or o.Values
    if options == nil then return end
    local function has(v) return table.find(options, v) ~= nil end
    if o.Multi then
        if o.Default ~= nil and type(o.Default) ~= "table" then
            Warn(label .. ": Default should be a list when Multi = true")
        elseif type(o.Default) == "table" then
            for _, v in ipairs(o.Default) do
                if not has(v) then Warn(label .. ": Default value " .. tostring(v) .. " is not in Options") end
            end
        end
    elseif o.Default ~= nil then
        if type(o.Default) == "table" then
            Warn(label .. ": Default is a list but Multi is not true")
        elseif not has(o.Default) then
            Warn(label .. ": Default " .. tostring(o.Default) .. " is not in Options")
        end
    end
end

local function CheckKey(kind, o)
    if not Library.StrictCheck or type(o.Default) ~= "string" then return end
    if not ToKey(o.Default) then
        Warn(kind .. ' "' .. tostring(o.Name) .. '": "' .. o.Default .. '" is not a key name (e.g. "F", "RightControl")')
    end
end

local function CheckFn(kind, name, v)
    if v ~= nil and type(v) ~= "function" and Library.StrictCheck then
        Warn(kind .. ' "' .. tostring(name) .. '": callback should be function, got ' .. typeof(v) .. " (ignored)")
        return nil
    end
    return v
end

------------------------------------------------------------------------
-- Config (built in)
------------------------------------------------------------------------
local FS = {
    write    = writefile,
    read     = readfile,
    isfile   = isfile,
    isfolder = isfolder,
    mkdir    = makefolder,
    del      = delfile,
}
local HasFS = type(FS.write) == "function" and type(FS.read) == "function" and type(FS.isfile) == "function"

local function Encode(v)
    local t = typeof(v)
    if t == "Color3" then return { __t = "Color3", r = v.R, g = v.G, b = v.B } end
    if t == "EnumItem" then return { __t = "Enum", e = tostring(v.EnumType), n = v.Name } end
    if t == "table" then
        local o = {}
        for k, x in pairs(v) do o[k] = Encode(x) end
        return o
    end
    return v
end

local function Decode(v)
    if type(v) ~= "table" then return v end
    if v.__t == "Color3" then return Color3.new(v.r or 1, v.g or 1, v.b or 1) end
    if v.__t == "Enum" then
        local ok, r = pcall(function() return Enum[v.e][v.n] end)
        return ok and r or nil
    end
    local o = {}
    for k, x in pairs(v) do o[k] = Decode(x) end
    return o
end

function Library:ConfigPath(): string
    return (self._cfgFolder or GUI_NAME) .. "/" .. (self._cfgName or "default") .. ".json"
end

function Library:_ensureFolder()
    if type(FS.mkdir) ~= "function" then return end
    local path = ""
    for part in (self._cfgFolder or GUI_NAME):gmatch("[^/]+") do
        path = path == "" and part or (path .. "/" .. part)
        local exists = false
        pcall(function() exists = FS.isfolder and FS.isfolder(path) end)
        if not exists then pcall(FS.mkdir, path) end
    end
end

function Library:LoadConfig(): boolean
    self._savedRaw = {}
    if not (HasFS and self._cfgEnabled) then return false end
    local path = self:ConfigPath()
    local ok, data = pcall(function()
        if FS.isfile(path) then return HttpService:JSONDecode(FS.read(path)) end
    end)
    if ok and type(data) == "table" then
        self._savedRaw = data
        return true
    end
    return false
end

function Library:SaveConfig(): boolean
    if not (HasFS and self._cfgEnabled) then return false end
    local out = {}
    for k, v in pairs(self._savedRaw) do out[k] = v end           -- keep keys not created this run
    for flag, v in pairs(self.Flags) do out[flag] = Encode(v) end
    for flag in pairs(self._none) do out[flag] = { __t = "none" } end
    self:_ensureFolder()
    local ok, err = pcall(function() FS.write(self:ConfigPath(), HttpService:JSONEncode(out)) end)
    if not ok then warn("[GuiLibV4] save failed: " .. tostring(err)) return false end
    self._savedRaw = out
    return true
end

function Library:_queueSave()
    if self.Unloaded or not self.AutoSave then return end
    self._saveToken = (self._saveToken or 0) + 1
    local token = self._saveToken
    task.delay(0.5, function()
        if token == self._saveToken and not self.Unloaded then self:SaveConfig() end
    end)
end

-- returns saved value for flag, or default
function Library:_load(flag, default)
    if not flag then return default end
    local raw = self._savedRaw[flag]
    if raw == nil then return default end
    if type(raw) == "table" and raw.__t == "none" then return nil end
    local v = Decode(raw)
    if v == nil then return default end
    return v
end

function Library:_set(flag, value)
    if not flag then return end
    if value == nil then
        self.Flags[flag] = nil
        self._none[flag] = true
    else
        self.Flags[flag] = value
        self._none[flag] = nil
    end
    self:_queueSave()
end

function Library:ResetConfig()
    for flag, el in pairs(self.Options) do
        if el.Reset and flag:sub(1, 5) ~= "__ui/" then el:Reset() end
    end
    self:SaveConfig()
end

function Library:SetAccent(color: Color3)
    if typeof(color) ~= "Color3" then return end
    self.Theme.Accent = color
    for _, fn in ipairs(self._accentHooks) do pcall(fn, color) end
end

function Library:OnUnload(fn: VoidCallback)
    table.insert(self._onUnload, fn)
end

function Library:Destroy()
    if self.Unloaded then return end
    pcall(function() self:SaveConfig() end)
    self.Unloaded = true
    for _, fn in ipairs(self._onUnload) do pcall(fn) end
    for _, c in ipairs(self._connections) do pcall(function() c:Disconnect() end) end
    self._connections = {}
    if self._gui then self._gui:Destroy() end
end

------------------------------------------------------------------------
-- Notifications
------------------------------------------------------------------------
function Library:Notify(o: NotifyArg, text: string?, duration: number?)
    if type(o) ~= "table" then o = { Title = tostring(o), Text = text, Duration = duration } end
    o = Check("Notify", o)
    local holder = self._notifyHolder
    if not holder or self.Unloaded then return end
    local Theme = self.Theme
    local colors = { Info = Theme.Accent, Success = Theme.Good, Warning = Theme.Warn, Error = Theme.Bad }
    local color = colors[o.Type or "Info"] or Theme.Accent
    local dur = o.Duration or 4

    self._notifyCount = (self._notifyCount or 0) + 1
    local wrap = New("Frame", {
        BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), LayoutOrder = self._notifyCount,
        AutomaticSize = Enum.AutomaticSize.Y, Parent = holder,
    })
    local card = New("TextButton", {
        Text = "", AutoButtonColor = false, BackgroundColor3 = Theme.Card,
        Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        Position = UDim2.new(1, 30, 0, 0), Parent = wrap,
    }, { Corner(10), Stroke(Theme.CardStroke), Padding(12, 14, 12, 14), List(6) })

    local head = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 1, Parent = card })
    New("Frame", {
        BackgroundColor3 = color, AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(8, 8), Parent = head,
    }, { Round() })
    TextLbl({
        Text = o.Title or "Notice", Font = Enum.Font.GothamBold, TextSize = 13,
        Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -16, 1, 0),
        TextTruncate = Enum.TextTruncate.AtEnd, Parent = head,
    })
    if o.Text and o.Text ~= "" then
        TextLbl({
            Text = o.Text, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = Theme.SubText,
            TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0),
            LayoutOrder = 2, Parent = card,
        })
    end
    local track = New("Frame", {
        BackgroundColor3 = Theme.Element, BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 2), LayoutOrder = 3, Parent = card,
    })
    local fill = New("Frame", { BackgroundColor3 = color, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Parent = track })

    local closed = false
    local function close()
        if closed then return end
        closed = true
        local tw = Tween(card, { Position = UDim2.new(1, 30, 0, 0) }, 0.25)
        tw.Completed:Connect(function() wrap:Destroy() end)
    end
    card.MouseButton1Click:Connect(close)
    Tween(card, { Position = UDim2.new(0, 0, 0, 0) }, 0.35)
    Tween(fill, { Size = UDim2.fromScale(0, 1) }, dur, Enum.EasingStyle.Linear)
    task.delay(dur, close)
end

------------------------------------------------------------------------
-- Tab / Group classes
------------------------------------------------------------------------
local Tab = {}
Tab.__index = Tab

local Group = {}
Group.__index = Group

local function CallOnLoad(o)
    if o.CallOnLoad ~= nil then return o.CallOnLoad end
    return Library.CallbackOnLoad
end

function Tab:Select()
    self.Window:SelectTab(self)
end

function Tab:_nextOrder()
    self._order = self._order + 1
    return self._order
end

function Tab:Group(o: GroupArg): Group
    if type(o) == "string" or type(o) == "number" then o = { Title = o } end
    o = Check("Group", o)
    local Theme = Library.Theme
    local side = o.Side or "Auto"
    local parent
    if side == "Full" then
        self._row = nil
        parent = self.Page
    else
        if not self._row then self._row = self.Window._makeColumns(self.Page, self:_nextOrder()) end
        local row = self._row
        if side == "Auto" then side = (row.count % 2 == 0) and "Left" or "Right" end
        row.count = row.count + 1
        parent = side == "Right" and row.R or row.L
    end

    local frame = New("Frame", {
        Name = "Group", BackgroundColor3 = Theme.Card, Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = self:_nextOrder(), Parent = parent,
    }, { Corner(12), Stroke(Theme.CardStroke), Padding(12, 14, 14, 14), List(8) })

    local g = setmetatable({
        Tab = self, Window = self.Window, Title = o.Title or ("Group" .. self._order),
        Container = frame, Frame = frame, _order = 0, Columns = o.Columns,
    }, Group)

    if o.Title then
        local head = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = 0, Parent = frame })
        local x = 0
        if o.Icon then
            local box = New("Frame", { BackgroundColor3 = Theme.Element, Size = UDim2.fromOffset(26, 26), Parent = head }, { Corner(7) })
            local img = New("ImageLabel", {
                BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromOffset(15, 15), Image = ToIcon(o.Icon), Parent = box,
            })
            OnAccent(function(c) img.ImageColor3 = c end)
            x = 34
        end
        g.TitleLabel = TextLbl({
            Text = o.Title, Position = UDim2.fromOffset(x, 0), Size = UDim2.new(1, -x, 1, 0),
            TextTruncate = Enum.TextTruncate.AtEnd, Parent = head,
        })
    end
    return g
end

function Group:_next()
    self._order = self._order + 1
    return self._order
end

function Group:_flag(o)
    if o.Save == false then return nil end
    if o.Flag then return o.Flag end
    return self.Tab.Name .. "/" .. self.Title .. "/" .. tostring(o.Name or o.Title or self._order)
end

function Group:_element(frame, name, flag)
    local el = { Frame = frame, Name = name or "", Flag = flag, _visible = true }
    function el:SetVisible(v)
        self._visible = v and true or false
        frame.Visible = self._visible
    end
    function el:Destroy()
        frame:Destroy()
        if flag then Library.Options[flag] = nil end
    end
    table.insert(self.Tab._elements, el)
    if flag then Library.Options[flag] = el end
    return el
end

---------------------------------------------------------------- Toggle
function Group:Toggle(o: ToggleArg, callback: Callback<boolean>?): Toggle
    if type(o) == "string" or type(o) == "number" then o = { Name = o, Callback = CheckFn("Toggle", o, callback) } end
    o = Check("Toggle", o)
    local Theme = Library.Theme
    local flag = self:_flag(o)
    local default = o.Default == true
    local value = Library:_load(flag, default)
    if type(value) ~= "boolean" then value = default end

    local h = o.Description and 46 or 36
    local row = New("TextButton", {
        Text = "", AutoButtonColor = false, BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, h), LayoutOrder = self:_next(), Parent = self.Container,
    })
    TextLbl({
        Text = o.Name or "Toggle", Position = UDim2.fromOffset(0, o.Description and 5 or 0),
        Size = UDim2.new(1, -56, 0, o.Description and 18 or h), TextTruncate = Enum.TextTruncate.AtEnd, Parent = row,
    })
    if o.Description then
        TextLbl({
            Text = o.Description, Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = Theme.Muted,
            Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, -56, 0, 16),
            TextTruncate = Enum.TextTruncate.AtEnd, Parent = row,
        })
    end
    local switch = New("Frame", {
        AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0),
        Size = UDim2.fromOffset(40, 22), BackgroundColor3 = Theme.Element, Parent = row,
    }, { Round() })
    local sStroke = Stroke(Theme.ElementStroke)
    sStroke.Parent = switch
    local knob = New("Frame", {
        AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 3, 0.5, 0),
        Size = UDim2.fromOffset(16, 16), BackgroundColor3 = Theme.SubText, Parent = switch,
    }, { Round() })

    local function render(t)
        t = t or 0
        local on = value
        local props1 = { BackgroundColor3 = on and Theme.Accent or Theme.Element }
        local props2 = {
            Position = on and UDim2.new(1, -19, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
            BackgroundColor3 = on and Color3.new(1, 1, 1) or Theme.SubText,
        }
        if t > 0 then
            Tween(switch, props1, t); Tween(knob, props2, t)
        else
            for k, v in pairs(props1) do switch[k] = v end
            for k, v in pairs(props2) do knob[k] = v end
        end
        sStroke.Color = on and Theme.Accent or Theme.ElementStroke
    end

    local el = self:_element(row, o.Name, flag)
    el.Default = default
    function el:Get() return value end
    function el:Set(v, silent)
        v = v and true or false
        local changed = v ~= value
        value = v
        render(0.18)
        Library:_set(flag, value)
        if not silent and changed then SafeCall(o.Callback, value) end
    end
    function el:Reset() self:Set(default) end

    row.MouseButton1Click:Connect(function() el:Set(not value) end)
    OnAccent(function() render(0) end)
    render(0)
    if flag then Library.Flags[flag] = value end
    if CallOnLoad(o) then SafeCall(o.Callback, value) end
    return el
end

---------------------------------------------------------------- Button
function Group:Button(o: ButtonArg, callback: VoidCallback?): Button
    if type(o) == "string" or type(o) == "number" then o = { Name = o, Callback = CheckFn("Button", o, callback) } end
    o = Check("Button", o)
    local Theme = Library.Theme
    local primary = o.Style == "Primary"
    local btn = New("TextButton", {
        Text = "", AutoButtonColor = false, BackgroundColor3 = primary and Theme.Accent or Theme.Element,
        Size = UDim2.new(1, 0, 0, 36), LayoutOrder = self:_next(), Parent = self.Container,
    }, { Corner(8) })
    local st = Stroke(primary and Theme.Accent or Theme.ElementStroke)
    st.Parent = btn
    local lbl = TextLbl({
        Text = o.Name or "Button", Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -40, 1, 0),
        TextColor3 = primary and Color3.new(1, 1, 1) or Theme.Text,
        TextTruncate = Enum.TextTruncate.AtEnd, Parent = btn,
    })
    TextLbl({
        Text = ">", Font = Enum.Font.GothamBold, AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(12, 14),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextColor3 = primary and Color3.new(1, 1, 1) or Theme.SubText, Parent = btn,
    })
    if primary then OnAccent(function(c) btn.BackgroundColor3 = c; st.Color = c end) end

    Hover(btn, function()
        if not primary then Tween(st, { Color = Theme.Accent }, 0.15) end
    end, function()
        if not primary then Tween(st, { Color = Theme.ElementStroke }, 0.15) end
    end)

    local el = self:_element(btn, o.Name, nil)
    btn.MouseButton1Click:Connect(function()
        local base = primary and Theme.Accent or Theme.Element
        btn.BackgroundColor3 = base:Lerp(Color3.new(1, 1, 1), 0.15)
        Tween(btn, { BackgroundColor3 = base }, 0.25)
        SafeCall(o.Callback)
    end)
    function el:SetText(t) lbl.Text = tostring(t); self.Name = tostring(t) end
    function el:Fire() SafeCall(o.Callback) end
    return el
end

---------------------------------------------------------------- Slider
function Group:Slider(o: SliderOptions): Slider
    o = Check("Slider", o)
    CheckSlider(o)
    local Theme = Library.Theme
    local min, max = o.Min or 0, o.Max or 100
    if max <= min then max = min + 1 end
    local step = o.Step or o.Increment or 1
    if step <= 0 then step = 1 end
    local decimals = 0
    do
        local d = tostring(step):match("%.(%d+)$")
        decimals = d and #d or 0
    end
    local function snap(v)
        v = math.clamp(tonumber(v) or min, min, max)
        v = min + math.floor((v - min) / step + 0.5) * step
        v = math.clamp(v, min, max)
        return tonumber(string.format("%." .. decimals .. "f", v))
    end
    local flag = self:_flag(o)
    local default = snap(o.Default or min)
    local value = snap(Library:_load(flag, default))
    local suffix = o.Suffix or ""

    local frame = New("Frame", {
        BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 52),
        LayoutOrder = self:_next(), Parent = self.Container,
    })
    TextLbl({
        Text = o.Name or "Slider", Size = UDim2.new(1, -84, 0, 22),
        TextTruncate = Enum.TextTruncate.AtEnd, Parent = frame,
    })
    local box = New("TextBox", {
        AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(72, 22),
        BackgroundColor3 = Theme.Element, Font = Enum.Font.GothamMedium, TextSize = 12,
        TextColor3 = Theme.Text, ClearTextOnFocus = false, Text = "", Parent = frame,
    }, { Corner(6), Stroke(Theme.ElementStroke) })
    local track = New("Frame", {
        BackgroundColor3 = Theme.Element, Position = UDim2.new(0, 0, 0, 36),
        Size = UDim2.new(1, 0, 0, 6), Parent = frame,
    }, { Round() })
    local fill = New("Frame", { BackgroundColor3 = Theme.Accent, Size = UDim2.fromScale(0, 1), Parent = track }, { Round() })
    local knob = New("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(14, 14),
        BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 2, Parent = track,
    }, { Round() })
    local kStroke = Stroke(Theme.Accent, 0, 2)
    kStroke.Parent = knob
    local hit = New("TextButton", {
        Text = "", BackgroundTransparency = 1, Position = UDim2.new(0, -8, 0, 24),
        Size = UDim2.new(1, 16, 0, 28), ZIndex = 3, Parent = frame,
    })
    OnAccent(function(c) fill.BackgroundColor3 = c; kStroke.Color = c end)

    local function render(t)
        local rel = (value - min) / (max - min)
        if t and t > 0 then
            Tween(fill, { Size = UDim2.fromScale(rel, 1) }, t)
            Tween(knob, { Position = UDim2.fromScale(rel, 0.5) }, t)
        else
            fill.Size = UDim2.fromScale(rel, 1)
            knob.Position = UDim2.fromScale(rel, 0.5)
        end
        if not box:IsFocused() then box.Text = tostring(value) .. suffix end
    end

    local el = self:_element(frame, o.Name, flag)
    el.Default = default
    function el:Get() return value end
    function el:Set(v, silent)
        v = snap(v)
        local changed = v ~= value
        value = v
        render(0.08)
        Library:_set(flag, value)
        if not silent and changed then SafeCall(o.Callback, value) end
    end
    function el:Reset() self:Set(default) end

    DragArea(hit, self.Tab.Page, function(pos)
        local rel = math.clamp((pos.X - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
        el:Set(min + rel * (max - min))
    end)
    box.Focused:Connect(function() box.Text = tostring(value) end)
    box.FocusLost:Connect(function()
        local n = tonumber((box.Text:gsub("[^%d%.%-]", "")))
        if n then el:Set(n) end
        box.Text = tostring(value) .. suffix
    end)

    render()
    if flag then Library.Flags[flag] = value end
    if CallOnLoad(o) then SafeCall(o.Callback, value) end
    return el
end

---------------------------------------------------------------- Dropdown
function Group:Dropdown(o: DropdownOptions): Dropdown
    o = Check("Dropdown", o)
    CheckDropdown(o)
    local Theme = Library.Theme
    local multi = o.Multi == true
    local options = CopyArray(o.Options or o.Values or {})
    local flag = self:_flag(o)

    local default
    if multi then
        default = type(o.Default) == "table" and CopyArray(o.Default) or (o.Default ~= nil and { o.Default } or {})
    else
        default = o.Default
    end
    local value = Library:_load(flag, default)
    if multi then
        value = type(value) == "table" and CopyArray(value) or CopyArray(default)
    elseif value ~= nil and type(value) ~= "string" and type(value) ~= "number" then
        value = default
    end

    local top = o.Name and 24 or 0
    local closedH = top + 36
    local frame = New("Frame", {
        BackgroundTransparency = 1, ClipsDescendants = true, Size = UDim2.new(1, 0, 0, closedH),
        LayoutOrder = self:_next(), Parent = self.Container,
    })
    if o.Name then
        TextLbl({ Text = o.Name, Size = UDim2.new(1, 0, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd, Parent = frame })
    end
    local box = New("TextButton", {
        Text = "", AutoButtonColor = false, BackgroundColor3 = Theme.Element,
        Position = UDim2.fromOffset(0, top), Size = UDim2.new(1, 0, 0, 36), Parent = frame,
    }, { Corner(8) })
    local boxStroke = Stroke(Theme.ElementStroke)
    boxStroke.Parent = box
    local display = TextLbl({
        Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -40, 1, 0),
        TextTruncate = Enum.TextTruncate.AtEnd, Parent = box,
    })
    local chev = TextLbl({
        Text = ">", Font = Enum.Font.GothamBold, Rotation = 90, AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(12, 12),
        TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = Theme.SubText, Parent = box,
    })
    local panel = New("Frame", {
        BackgroundColor3 = Theme.Element, Position = UDim2.fromOffset(0, top + 42),
        Size = UDim2.new(1, 0, 0, 0), Parent = frame,
    }, { Corner(8), Stroke(Theme.ElementStroke) })
    local search = New("TextBox", {
        BackgroundColor3 = Theme.Card, Position = UDim2.fromOffset(6, 6), Size = UDim2.new(1, -12, 0, 28),
        Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = Theme.Text, PlaceholderText = "Search...",
        PlaceholderColor3 = Theme.Muted, Text = "", ClearTextOnFocus = false,
        TextXAlignment = Enum.TextXAlignment.Left, Visible = false, Parent = panel,
    }, { Corner(6), Padding(0, 10, 0, 10) })
    local scroll = New("ScrollingFrame", {
        BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(6, 6),
        Size = UDim2.new(1, -12, 1, -12), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 2,
        ScrollBarImageColor3 = Theme.Accent, Parent = panel,
    }, { List(2) })
    OnAccent(function(c) scroll.ScrollBarImageColor3 = c end)

    local open = false
    local items = {}   -- { opt = , btn = , mark = , lbl = }

    local function isSel(opt)
        if multi then return table.find(value, opt) ~= nil end
        return value == opt
    end

    local function paint(it)
        local sel = isSel(it.opt)
        it.btn.BackgroundTransparency = sel and 0.85 or 1
        it.btn.BackgroundColor3 = Theme.Accent
        it.mark.Visible = sel
        it.mark.BackgroundColor3 = Theme.Accent
        it.lbl.TextColor3 = sel and Theme.Accent or Theme.Text
    end

    local function updateDisplay()
        local txt
        if multi then
            if #value > 0 then
                local parts = {}
                for i, v in ipairs(value) do parts[i] = tostring(v) end
                txt = table.concat(parts, ", ")
            end
        elseif value ~= nil then
            txt = tostring(value)
        end
        display.Text = txt or (o.Placeholder or (multi and "None" or "Select..."))
        display.TextColor3 = txt and Theme.Text or Theme.Muted
        for _, it in ipairs(items) do paint(it) end
    end

    local function visibleCount()
        local n = 0
        for _, it in ipairs(items) do if it.btn.Visible then n = n + 1 end end
        return n
    end

    local function panelHeight()
        local useSearch = search.Visible
        local listTop = useSearch and 40 or 6
        local n = math.max(visibleCount(), 1)
        return listTop + math.min(n * 32, 192) + 6, listTop
    end

    local function resize(t)
        local ph, listTop = panelHeight()
        scroll.Position = UDim2.fromOffset(6, listTop)
        scroll.Size = UDim2.new(1, -12, 1, -(listTop + 6))
        panel.Size = UDim2.new(1, 0, 0, ph)
        Tween(frame, { Size = UDim2.new(1, 0, 0, open and (closedH + 6 + ph) or closedH) }, t or 0.2)
    end

    local function filter()
        local q = search.Text:lower()
        for _, it in ipairs(items) do
            it.btn.Visible = q == "" or tostring(it.opt):lower():find(q, 1, true) ~= nil
        end
        if open then resize(0.1) end
    end

    local el = self:_element(frame, o.Name, flag)
    el.Default = multi and CopyArray(default) or default

    local function choose(opt)
        if multi then
            local t = CopyArray(value)
            local idx = table.find(t, opt)
            if idx then table.remove(t, idx) else table.insert(t, opt) end
            el:Set(t)
        else
            if value == opt and o.AllowNone then el:Set(nil) else el:Set(opt) end
            el:Close()
        end
    end

    local function rebuild()
        for _, it in ipairs(items) do it.btn:Destroy() end
        items = {}
        for i, opt in ipairs(options) do
            local b = New("TextButton", {
                Text = "", AutoButtonColor = false, BackgroundColor3 = Theme.Accent, BackgroundTransparency = 1,
                Size = UDim2.new(1, -4, 0, 30), LayoutOrder = i, Parent = scroll,
            }, { Corner(6) })
            local mark = New("Frame", {
                AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 6, 0.5, 0),
                Size = UDim2.fromOffset(3, 14), BackgroundColor3 = Theme.Accent, Visible = false, Parent = b,
            }, { Round() })
            local lbl = TextLbl({
                Text = tostring(opt), Font = Enum.Font.Gotham, Position = UDim2.fromOffset(16, 0),
                Size = UDim2.new(1, -20, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd, Parent = b,
            })
            local it = { opt = opt, btn = b, mark = mark, lbl = lbl }
            table.insert(items, it)
            b.MouseButton1Click:Connect(function() choose(opt) end)
            Hover(b, function() if not isSel(opt) then b.BackgroundTransparency = 0.93 end end,
                function() paint(it) end)
            paint(it)
        end
        search.Visible = o.Search == true or (o.Search ~= false and #options > 8)
        filter()
    end

    function el:Get() return multi and CopyArray(value) or value end
    function el:Set(v, silent)
        if multi then
            if type(v) == "table" then value = CopyArray(v) elseif v ~= nil then value = { v } else value = {} end
        else
            value = v
        end
        updateDisplay()
        Library:_set(flag, multi and CopyArray(value) or value)
        if not silent then SafeCall(o.Callback, multi and CopyArray(value) or value) end
    end
    function el:Reset() self:Set(multi and CopyArray(default) or default) end
    function el:Open() open = true; resize(); Tween(chev, { Rotation = -90 }, 0.2); boxStroke.Color = Theme.Accent end
    function el:Close() open = false; resize(); Tween(chev, { Rotation = 90 }, 0.2); boxStroke.Color = Theme.ElementStroke end
    function el:GetOptions() return CopyArray(options) end
    -- Replace the option list; selections that are no longer in the list are dropped.
    function el:Refresh(newOptions, keepMissing)
        options = CopyArray(newOptions or {})
        if not keepMissing then
            if multi then
                local t = {}
                for _, v in ipairs(value) do if table.find(options, v) then table.insert(t, v) end end
                if #t ~= #value then value = t; Library:_set(flag, CopyArray(value)) end
            elseif value ~= nil and not table.find(options, value) then
                value = nil
                Library:_set(flag, nil)
            end
        end
        rebuild()
        updateDisplay()
    end

    box.MouseButton1Click:Connect(function() if open then el:Close() else el:Open() end end)
    search:GetPropertyChangedSignal("Text"):Connect(filter)

    rebuild()
    updateDisplay()
    if flag then Library._none[flag] = nil; if value ~= nil then Library.Flags[flag] = multi and CopyArray(value) or value end end
    if CallOnLoad(o) then SafeCall(o.Callback, multi and CopyArray(value) or value) end
    return el
end

---------------------------------------------------------------- Input
function Group:Input(o: InputOptions): Input
    o = Check("Input", o)
    local Theme = Library.Theme
    local flag = self:_flag(o)
    local default = o.Default
    if default == nil then default = o.Numeric and 0 or "" end
    local value = Library:_load(flag, default)
    if o.Numeric then value = tonumber(value) or default else value = tostring(value) end

    local top = o.Name and 24 or 0
    local frame = New("Frame", {
        BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, top + 36),
        LayoutOrder = self:_next(), Parent = self.Container,
    })
    if o.Name then
        TextLbl({ Text = o.Name, Size = UDim2.new(1, 0, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd, Parent = frame })
    end
    local box = New("TextBox", {
        BackgroundColor3 = Theme.Element, Position = UDim2.fromOffset(0, top), Size = UDim2.new(1, 0, 0, 36),
        Font = Enum.Font.Gotham, TextSize = 13, TextColor3 = Theme.Text,
        PlaceholderText = o.Placeholder or "", PlaceholderColor3 = Theme.Muted,
        Text = tostring(value), TextXAlignment = Enum.TextXAlignment.Left,
        ClearTextOnFocus = o.ClearOnFocus == true, TextTruncate = Enum.TextTruncate.AtEnd, Parent = frame,
    }, { Corner(8), Padding(0, 12, 0, 12) })
    local st = Stroke(Theme.ElementStroke)
    st.Parent = box

    local el = self:_element(frame, o.Name, flag)
    el.Default = default
    function el:Get() return value end
    function el:Set(v, silent)
        if o.Numeric then v = tonumber(v); if v == nil then box.Text = tostring(value) return end
        else v = tostring(v or "") end
        local changed = v ~= value
        value = v
        box.Text = tostring(value)
        Library:_set(flag, value)
        if not silent and changed then SafeCall(o.Callback, value) end
    end
    function el:Reset() self:Set(default) end

    if o.Numeric then
        box:GetPropertyChangedSignal("Text"):Connect(function()
            local clean = box.Text:gsub("[^%d%.%-]", "")
            if clean ~= box.Text then box.Text = clean end
        end)
    end
    box.Focused:Connect(function() st.Color = Theme.Accent end)
    box.FocusLost:Connect(function()
        st.Color = Theme.ElementStroke
        el:Set(box.Text)
    end)

    if flag then Library.Flags[flag] = value end
    if CallOnLoad(o) then SafeCall(o.Callback, value) end
    return el
end

---------------------------------------------------------------- Keybind
-- Callback fires when the key is pressed. Changed fires when the key is rebound.
function Group:Keybind(o: KeybindOptions): Keybind
    o = Check("Keybind", o)
    CheckKey("Keybind", o)
    local Theme = Library.Theme
    local flag = self:_flag(o)
    local default = ToKey(o.Default)
    local value = Library:_load(flag, default)
    if value ~= nil and typeof(value) ~= "EnumItem" then value = default end

    local row = New("Frame", {
        BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 36),
        LayoutOrder = self:_next(), Parent = self.Container,
    })
    TextLbl({ Text = o.Name or "Keybind", Size = UDim2.new(1, -100, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd, Parent = row })
    local kb = New("TextButton", {
        AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0),
        Size = UDim2.fromOffset(0, 26), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = Theme.Element,
        Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = Theme.Text, Text = "", Parent = row,
    }, { Corner(6), Padding(0, 10, 0, 10) })
    local st = Stroke(Theme.ElementStroke)
    st.Parent = kb

    local listening = false
    local function keyName(k)
        if not k then return "None" end
        return (k.Name:gsub("^MouseButton", "MB"))
    end
    local function render() kb.Text = listening and "..." or keyName(value) end

    local el = self:_element(row, o.Name, flag)
    el.Default = default
    function el:Get() return value end
    function el:Set(k, silent)
        value = ToKey(k)
        render()
        Library:_set(flag, value)
        if not silent then SafeCall(o.Changed, value) end
    end
    function el:Reset() self:Set(default) end

    kb.MouseButton1Click:Connect(function()
        listening = true
        Library._binding = true
        st.Color = Theme.Accent
        render()
    end)
    Connect(UserInputService.InputBegan, function(input, gp)
        if listening then
            local k
            if input.UserInputType == Enum.UserInputType.Keyboard then
                k = input.KeyCode
            elseif input.UserInputType == Enum.UserInputType.MouseButton2
                or input.UserInputType == Enum.UserInputType.MouseButton3 then
                k = input.UserInputType
            else
                return
            end
            if k == Enum.KeyCode.Escape or k == Enum.KeyCode.Backspace then k = nil end
            listening = false
            Library._binding = false
            Library._bindEnd = os.clock()
            st.Color = Theme.ElementStroke
            el:Set(k)
            return
        end
        if gp or BindingActive() or not value then return end
        if input.KeyCode == value or input.UserInputType == value then
            SafeCall(o.Callback, value)
        end
    end)

    render()
    if flag then
        if value ~= nil then Library.Flags[flag] = value else Library._none[flag] = nil end
    end
    return el
end

---------------------------------------------------------------- ColorPicker
function Group:ColorPicker(o: ColorPickerOptions): ColorPicker
    o = Check("ColorPicker", o)
    local Theme = Library.Theme
    local flag = self:_flag(o)
    local default = typeof(o.Default) == "Color3" and o.Default or Color3.new(1, 1, 1)
    local value = Library:_load(flag, default)
    if typeof(value) ~= "Color3" then value = default end
    local h, s, v = value:ToHSV()

    local PANEL = 166
    local frame = New("Frame", {
        BackgroundTransparency = 1, ClipsDescendants = true, Size = UDim2.new(1, 0, 0, 36),
        LayoutOrder = self:_next(), Parent = self.Container,
    })
    local row = New("TextButton", {
        Text = "", AutoButtonColor = false, BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 36), Parent = frame,
    })
    TextLbl({ Text = o.Name or "Color", Size = UDim2.new(1, -60, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd, Parent = row })
    local swatch = New("Frame", {
        AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0),
        Size = UDim2.fromOffset(42, 22), BackgroundColor3 = value, Parent = row,
    }, { Corner(6), Stroke(Theme.ElementStroke) })

    local panel = New("Frame", {
        BackgroundColor3 = Theme.Element, Position = UDim2.fromOffset(0, 42),
        Size = UDim2.new(1, 0, 0, PANEL), Parent = frame,
    }, { Corner(8), Stroke(Theme.ElementStroke) })
    local sv = New("Frame", {
        Position = UDim2.fromOffset(8, 8), Size = UDim2.new(1, -46, 0, 112),
        BackgroundColor3 = Color3.fromHSV(h, 1, 1), Parent = panel,
    }, { Corner(6) })
    New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(1, 1), Parent = sv }, {
        Corner(6), New("UIGradient", { Transparency = NumberSequence.new(0, 1) }),
    })
    New("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), Size = UDim2.fromScale(1, 1), Parent = sv }, {
        Corner(6), New("UIGradient", { Transparency = NumberSequence.new(1, 0), Rotation = 90 }),
    })
    local cursor = New("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(10, 10),
        BackgroundTransparency = 1, ZIndex = 3, Parent = sv,
    }, { Round(), Stroke(Color3.new(1, 1, 1), 0, 2) })
    local svHit = New("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = sv })

    local hueKeys = {}
    for i = 0, 6 do table.insert(hueKeys, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i / 6, 1, 1))) end
    local hue = New("Frame", {
        AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 8), Size = UDim2.fromOffset(22, 112),
        BackgroundColor3 = Color3.new(1, 1, 1), Parent = panel,
    }, { Corner(6), New("UIGradient", { Color = ColorSequence.new(hueKeys), Rotation = 90 }) })
    local hueCursor = New("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(1, 4, 0, 4),
        BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 3, Parent = hue,
    }, { Corner(2), Stroke(Color3.new(0, 0, 0), 0.5, 1) })
    local hueHit = New("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = hue })
    local hex = New("TextBox", {
        BackgroundColor3 = Theme.Card, Position = UDim2.fromOffset(8, 128), Size = UDim2.new(1, -16, 0, 28),
        Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = Theme.Text, ClearTextOnFocus = false,
        Text = "", Parent = panel,
    }, { Corner(6) })

    local open = false
    local function render()
        local c = Color3.fromHSV(h, s, v)
        swatch.BackgroundColor3 = c
        sv.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
        cursor.Position = UDim2.fromScale(s, 1 - v)
        hueCursor.Position = UDim2.new(0.5, 0, h, 0)
        if not hex:IsFocused() then hex.Text = "#" .. c:ToHex():upper() end
    end

    local el = self:_element(frame, o.Name, flag)
    el.Default = default
    function el:Get() return value end
    function el:Set(c, silent)
        if typeof(c) ~= "Color3" then return end
        value = c
        h, s, v = c:ToHSV()
        render()
        Library:_set(flag, value)
        if not silent then SafeCall(o.Callback, value) end
    end
    function el:Reset() self:Set(default) end

    local function commit()
        value = Color3.fromHSV(h, s, v)
        render()
        Library:_set(flag, value)
        SafeCall(o.Callback, value)
    end
    DragArea(svHit, self.Tab.Page, function(pos)
        s = math.clamp((pos.X - sv.AbsolutePosition.X) / math.max(sv.AbsoluteSize.X, 1), 0, 1)
        v = 1 - math.clamp((pos.Y - sv.AbsolutePosition.Y) / math.max(sv.AbsoluteSize.Y, 1), 0, 1)
        commit()
    end)
    DragArea(hueHit, self.Tab.Page, function(pos)
        h = math.clamp((pos.Y - hue.AbsolutePosition.Y) / math.max(hue.AbsoluteSize.Y, 1), 0, 1)
        commit()
    end)
    hex.FocusLost:Connect(function()
        local ok, c = pcall(function() return Color3.fromHex(hex.Text) end)
        if ok and c then el:Set(c) else render() end
    end)
    row.MouseButton1Click:Connect(function()
        open = not open
        Tween(frame, { Size = UDim2.new(1, 0, 0, open and (42 + PANEL + 2) or 36) }, 0.2)
    end)

    render()
    if flag then Library.Flags[flag] = value end
    if CallOnLoad(o) then SafeCall(o.Callback, value) end
    return el
end

---------------------------------------------------------------- Stat (big number card)
function Group:Stat(o: StatOptions): Stat
    o = Check("Stat", o)
    local Theme = Library.Theme
    local win = self.Window
    if not self._grid then
        local gridFrame = New("Frame", {
            BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0),
            LayoutOrder = self:_next(), Parent = self.Container,
        })
        local grid = { frame = gridFrame, items = {}, maxCols = self.Columns or 4 }
        function grid.layout()
            local gap, minW, H = 10, 140, 92
            local w = gridFrame.AbsoluteSize.X / math.max(win.Scale or 1, 0.01)
            local cols = math.clamp(math.floor((w + gap) / (minW + gap)), 1, grid.maxCols)
            local n = #grid.items
            local rows = math.ceil(n / cols)
            for i, card in ipairs(grid.items) do
                local r = math.floor((i - 1) / cols)
                local c = (i - 1) % cols
                local inRow = (r == rows - 1) and (n - r * cols) or cols
                card.Size = UDim2.new(1 / inRow, -gap * (inRow - 1) / inRow, 0, H)
                card.Position = UDim2.new(c / inRow, c * gap / inRow, 0, r * (H + gap))
            end
            gridFrame.Size = UDim2.new(1, 0, 0, rows > 0 and (rows * H + (rows - 1) * gap) or 0)
        end
        gridFrame:GetPropertyChangedSignal("AbsoluteSize"):Connect(grid.layout)
        self._grid = grid
    end
    local grid = self._grid

    local card = New("Frame", { BackgroundColor3 = Theme.Element, Parent = grid.frame }, { Corner(10), Stroke(Theme.ElementStroke) })
    local bar = New("Frame", {
        BackgroundColor3 = Theme.Accent, BorderSizePixel = 0,
        Position = UDim2.fromOffset(14, 0), Size = UDim2.fromOffset(34, 2), Parent = card,
    })
    local x = 14
    local iconImg
    if o.Icon then
        local ib = New("Frame", {
            BackgroundColor3 = Theme.Card, Position = UDim2.fromOffset(12, 14),
            Size = UDim2.fromOffset(32, 32), Parent = card,
        }, { Corner(8) })
        iconImg = New("ImageLabel", {
            BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(20, 20), Image = ToIcon(o.Icon), ImageColor3 = o.IconColor or Color3.new(1, 1, 1),
            Parent = ib,
        })
        x = 52
    end
    local title = TextLbl({
        Text = o.Title or o.Name or "Stat", TextSize = 12, Position = UDim2.fromOffset(x, 14),
        Size = UDim2.new(1, -(x + 10), 0, 32), TextTruncate = Enum.TextTruncate.AtEnd, Parent = card,
    })
    local val = TextLbl({
        Text = FormatNumber(o.Value or 0), Font = Enum.Font.GothamBold, TextSize = 24,
        Position = UDim2.fromOffset(14, 52), Size = UDim2.new(1, -28, 0, 28),
        TextTruncate = Enum.TextTruncate.AtEnd, Parent = card,
    })
    OnAccent(function(c)
        bar.BackgroundColor3 = c
        title.TextColor3 = c:Lerp(Color3.new(1, 1, 1), 0.35)
    end)

    table.insert(grid.items, card)
    grid.layout()

    local el = self:_element(card, o.Title or o.Name, nil)
    function el:Set(v2) val.Text = FormatNumber(v2) end
    function el:SetTitle(t) title.Text = tostring(t) end
    function el:SetIcon(i) if iconImg then iconImg.Image = ToIcon(i) end end
    function el:Destroy()
        local idx = table.find(grid.items, card)
        if idx then table.remove(grid.items, idx) end
        card:Destroy()
        grid.layout()
    end
    return el
end

---------------------------------------------------------------- Info (key / value row)
function Group:Info(o: InfoArg, value: any?): Info
    if type(o) == "string" or type(o) == "number" then o = { Title = o, Value = value } end
    o = Check("Info", o)
    local Theme = Library.Theme
    local row = New("Frame", {
        BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26),
        LayoutOrder = self:_next(), Parent = self.Container,
    })
    TextLbl({
        Text = o.Title or o.Name or "", Font = Enum.Font.Gotham, TextColor3 = Theme.SubText,
        Size = UDim2.new(0.6, 0, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd, Parent = row,
    })
    local val = TextLbl({
        Text = FormatNumber(o.Value == nil and "-" or o.Value), AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.4, 0, 1, 0),
        TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd, Parent = row,
    })
    local el = self:_element(row, o.Title or o.Name, nil)
    function el:Set(v2) val.Text = FormatNumber(v2) end
    function el:SetColor(c) val.TextColor3 = c end
    return el
end

---------------------------------------------------------------- Label / Paragraph / Divider
function Group:Label(o: LabelArg): Label
    if type(o) ~= "table" then o = { Text = o } end
    o = Check("Label", o)
    local lbl = TextLbl({
        Text = tostring(o.Text or ""), Font = Enum.Font.Gotham, TextColor3 = o.Color or Library.Theme.SubText,
        TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0),
        LayoutOrder = self:_next(), Parent = self.Container, RichText = o.RichText == true,
    })
    local el = self:_element(lbl, tostring(o.Text or ""), nil)
    function el:Set(t) lbl.Text = tostring(t); self.Name = tostring(t) end
    function el:SetColor(c) lbl.TextColor3 = c end
    return el
end

function Group:Paragraph(o: ParagraphArg): Paragraph
    if type(o) == "string" or type(o) == "number" then o = { Title = o } end
    o = Check("Paragraph", o)
    local Theme = Library.Theme
    local box = New("Frame", {
        BackgroundColor3 = Theme.Element, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = self:_next(), Parent = self.Container,
    }, { Corner(8), Padding(10, 12, 10, 12), List(4) })
    local title = TextLbl({ Text = o.Title or "", Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 1, Parent = box })
    local body = TextLbl({
        Text = o.Text or "", Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = Theme.SubText,
        TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0),
        LayoutOrder = 2, Parent = box,
    })
    local el = self:_element(box, o.Title, nil)
    function el:Set(t, b) if t then title.Text = tostring(t) end if b then body.Text = tostring(b) end end
    return el
end

function Group:Divider(): Element
    local line = New("Frame", {
        BackgroundColor3 = Library.Theme.CardStroke, BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 1), LayoutOrder = self:_next(), Parent = self.Container,
    })
    return self:_element(line, "", nil)
end

------------------------------------------------------------------------
-- Window
------------------------------------------------------------------------
function Library:Window(opts: WindowOptions?): Window
    if type(opts) == "table" and type(opts.StrictCheck) == "boolean" then self.StrictCheck = opts.StrictCheck end
    opts = Check("Window", opts)
    if opts.ToggleKey ~= nil and not ToKey(opts.ToggleKey) then
        Warn('Window: ToggleKey "' .. tostring(opts.ToggleKey) .. '" is not a key name (using RightControl)')
    end
    local Theme = self.Theme
    if type(opts.Theme) == "table" then for k, v in pairs(opts.Theme) do Theme[k] = v end end
    if typeof(opts.Accent) == "Color3" then Theme.Accent = opts.Accent end

    -- unload a previous copy of the library
    local env = (getgenv and getgenv()) or _G
    if env.__GuiLibV4 and env.__GuiLibV4 ~= self then pcall(function() env.__GuiLibV4:Destroy() end) end
    env.__GuiLibV4 = self
    RemoveOld()

    local title = tostring(opts.Title or "Hub")
    local folder = opts.ConfigFolder or (title:gsub("[^%w_%- ]", ""))
    if folder == "" then folder = GUI_NAME end
    -- <ConfigFolder>/<UniverseId>/<UserId>.json
    -- UniverseId (game.GameId) is shared by every place of the same game.
    local function clean(v) return (tostring(v):gsub("[^%w_%-%. ]", "_")) end
    local universe = (game.GameId ~= 0) and game.GameId or game.PlaceId
    self._cfgEnabled = opts.SaveConfig ~= false
    self._cfgFolder = folder .. "/" .. clean(universe)
    self._cfgName = clean(opts.ConfigName or LocalPlayer.UserId)    if opts.CallbackOnLoad ~= nil then self.CallbackOnLoad = opts.CallbackOnLoad end
    self:LoadConfig()

    if opts.AntiAFK ~= false then
        pcall(function()
            local VirtualUser = game:GetService("VirtualUser")
            Connect(LocalPlayer.Idled, function()
                VirtualUser:CaptureController()
                VirtualUser:ClickButton2(Vector2.new())
            end)
        end)
    end

    local SIDEBAR_W, TOPBAR_H, FOOTER_H = 190, 48, 26
    local BASE_W = opts.Size and opts.Size.X or 740
    local BASE_H = opts.Size and opts.Size.Y or 520

    local Window = {
        Title = title, Tabs = {}, Sections = {}, Visible = false, Maximized = false,
        SidebarOpen = true, Compact = false, Single = false, Scale = 1, UserScale = 1,
        ToggleKey = ToKey(opts.ToggleKey) or Enum.KeyCode.RightControl,
        _rows = {},
    }
    if opts.FloatButton ~= nil then Window.ShowFloat = opts.FloatButton else Window.ShowFloat = self.IsMobile end
    self.MainWindow = Window

    ------------------------------------------------------------ root
    local Gui = New("ScreenGui", {
        Name = GUI_NAME, ResetOnSpawn = false, IgnoreGuiInset = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 999,
    })
    Mount(Gui)
    self._gui = Gui

    local Main = New("Frame", {
        Name = "Main", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(BASE_W, BASE_H), BackgroundColor3 = Theme.Background,
        Active = true, ClipsDescendants = true, Visible = false, Parent = Gui,
    }, { Corner(12), Stroke(Theme.CardStroke) })
    local MainScale = New("UIScale", { Parent = Main })

    ------------------------------------------------------------ content
    local Content = New("Frame", {
        Name = "Content", BackgroundTransparency = 1, Position = UDim2.fromOffset(SIDEBAR_W, 0),
        Size = UDim2.new(1, -SIDEBAR_W, 1, 0), ZIndex = 1, Parent = Main,
    })
    local Topbar = New("Frame", { Name = "Topbar", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, TOPBAR_H), Parent = Content })
    New("Frame", {
        BackgroundColor3 = Theme.CardStroke, BackgroundTransparency = 0.3, BorderSizePixel = 0,
        Position = UDim2.fromOffset(0, TOPBAR_H - 1), Size = UDim2.new(1, 0, 0, 1), Parent = Content,
    })

    local function IconLine(parent, w, h, rot, pos, color)
        return New("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5), Position = pos or UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(w, h), Rotation = rot or 0, BackgroundColor3 = color,
            BorderSizePixel = 0, Parent = parent,
        }, { Corner(1) })
    end
    local function IconBox(parent, w, h, color, pos, radius)
        return New("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5), Position = pos or UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(w, h), BackgroundTransparency = 1, Parent = parent,
        }, { radius and Corner(radius) or Round(), Stroke(color, 0, 1.5) })
    end
    local function TopButton(parent, order, draw, hoverColor)
        local b = New("TextButton", {
            Text = "", AutoButtonColor = false, BackgroundColor3 = hoverColor or Theme.Element,
            BackgroundTransparency = 1, Size = UDim2.fromOffset(30, 30), LayoutOrder = order, Parent = parent,
        }, { Corner(8) })
        local holder = New("Frame", {
            BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(16, 16), Parent = b,
        })
        draw(holder, Theme.SubText)
        Hover(b, function() Tween(b, { BackgroundTransparency = 0 }, 0.15) end,
            function() Tween(b, { BackgroundTransparency = 1 }, 0.15) end)
        return b
    end

    local SidebarBtn = TopButton(Topbar, 0, function(hd, c)
        IconBox(hd, 15, 13, c, nil, 3)
        IconLine(hd, 1.5, 12, 0, UDim2.new(0.5, -3, 0.5, 0), c)
    end)
    SidebarBtn.Position = UDim2.new(0, 12, 0.5, 0)
    SidebarBtn.AnchorPoint = Vector2.new(0, 0.5)

    local Crumb = New("Frame", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(52, 0), Size = UDim2.new(1, -52 - 200, 1, 0),
        ClipsDescendants = true, Parent = Topbar,
    }, { List(10, Enum.FillDirection.Horizontal, nil, Enum.VerticalAlignment.Center) })
    local CrumbSection = TextLbl({
        Font = Enum.Font.Gotham, TextColor3 = Theme.SubText, Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 1, Parent = Crumb,
    })
    local CrumbSep = TextLbl({
        Text = ">", Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Theme.Muted,
        Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 2, Parent = Crumb,
    })
    local CrumbTab = TextLbl({
        Font = Enum.Font.GothamBold, Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 3, Parent = Crumb,
    })
    local SearchBox = New("TextBox", {
        AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 52, 0.5, 0), Size = UDim2.new(1, -52 - 200, 0, 30),
        BackgroundColor3 = Theme.Element, Font = Enum.Font.Gotham, TextSize = 13, TextColor3 = Theme.Text,
        PlaceholderText = "Search this tab...", PlaceholderColor3 = Theme.Muted, Text = "",
        ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left, Visible = false, Parent = Topbar,
    }, { Corner(8), Padding(0, 10, 0, 10), Stroke(Theme.ElementStroke) })

    local Buttons = New("Frame", {
        BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0),
        Size = UDim2.new(0, 0, 0, 30), AutomaticSize = Enum.AutomaticSize.X, Parent = Topbar,
    }, { List(4, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center) })

    local SettingsBtn = TopButton(Buttons, 1, function(hd, c)
        IconBox(hd, 13, 13, c)
        New("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(4, 4), BackgroundColor3 = c, Parent = hd,
        }, { Round() })
    end)
    local SearchBtn = TopButton(Buttons, 2, function(hd, c)
        IconBox(hd, 10, 10, c, UDim2.new(0.5, -2, 0.5, -2))
        IconLine(hd, 5, 1.5, 45, UDim2.new(0.5, 4, 0.5, 4), c)
    end)
    local MinBtn = TopButton(Buttons, 3, function(hd, c) IconLine(hd, 12, 1.5, 0, nil, c) end)
    local MaxBtn = TopButton(Buttons, 4, function(hd, c) IconBox(hd, 11, 11, c, nil, 2) end)
    local CloseBtn = TopButton(Buttons, 5, function(hd, c)
        IconLine(hd, 14, 1.5, 45, nil, c)
        IconLine(hd, 14, 1.5, -45, nil, c)
    end, Theme.Bad)

    local Pages = New("Frame", {
        Name = "Pages", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, TOPBAR_H),
        Size = UDim2.new(1, 0, 1, -TOPBAR_H - FOOTER_H), ClipsDescendants = true, Parent = Content,
    })
    local Footer = TextLbl({
        Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = Theme.Muted,
        AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -14, 1, -4), Size = UDim2.new(1, -28, 0, FOOTER_H - 6),
        TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd,
        Text = opts.Footer or title:upper(), Parent = Content,
    })

    ------------------------------------------------------------ sidebar
    local Dim = New("TextButton", {
        Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 5, Parent = Main,
    })
    local Sidebar = New("Frame", {
        Name = "Sidebar", BackgroundColor3 = Theme.Sidebar, Size = UDim2.new(0, SIDEBAR_W, 1, 0),
        ZIndex = 6, Parent = Main,
    }, { Corner(12) })
    New("Frame", {
        BackgroundColor3 = Theme.Sidebar, BorderSizePixel = 0, Position = UDim2.new(1, -12, 0, 0),
        Size = UDim2.new(0, 12, 1, 0), Parent = Sidebar,
    })
    New("Frame", {
        BackgroundColor3 = Theme.CardStroke, BackgroundTransparency = 0.3, BorderSizePixel = 0,
        Position = UDim2.new(1, -1, 0, 0), Size = UDim2.new(0, 1, 1, 0), ZIndex = 2, Parent = Sidebar,
    })
    local Header = New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 68), Parent = Sidebar })
    local LogoBox = New("Frame", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 16), Size = UDim2.fromOffset(36, 36), Parent = Header,
    })
    local function MakeLogo(parent, size)
        if opts.Logo then
            return New("ImageLabel", {
                BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromOffset(size, size), Image = ToIcon(opts.Logo),
                ScaleType = Enum.ScaleType.Fit, Parent = parent,
            })
        end
        local badge = TextLbl({
            Text = title:sub(1, 1):upper(), Font = Enum.Font.GothamBold, TextSize = math.floor(size * 0.5),
            TextColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0, AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(size, size),
            TextXAlignment = Enum.TextXAlignment.Center, Parent = parent,
        })
        Corner(math.floor(size / 3.5)).Parent = badge
        OnAccent(function(c) badge.BackgroundColor3 = c end)
        return badge
    end
    MakeLogo(LogoBox, 34)
    local TitleLabel = TextLbl({
        Text = title, Font = Enum.Font.GothamBold, TextSize = 16, Position = UDim2.fromOffset(58, 17),
        Size = UDim2.new(1, -66, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd, Parent = Header,
    })
    local SubLabel = TextLbl({
        Text = opts.SubTitle or "", Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = Theme.SubText,
        Position = UDim2.fromOffset(58, 37), Size = UDim2.new(1, -66, 0, 14),
        TextTruncate = Enum.TextTruncate.AtEnd, Parent = Header,
    })
    local SideScroll = New("ScrollingFrame", {
        BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 72),
        Size = UDim2.new(1, 0, 1, -72), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 2,
        ScrollBarImageColor3 = Theme.CardStroke, Parent = Sidebar,
    }, { Padding(4, 10, 14, 10), List(10) })

    ------------------------------------------------------------ notifications + floating button
    local NotifyHolder = New("Frame", {
        BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -16),
        Size = UDim2.new(0, 300, 1, -32), ZIndex = 50, Parent = Gui,
    }, { List(8, nil, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Bottom) })
    New("UIScale", { Scale = self.IsMobile and 0.85 or 1, Parent = NotifyHolder })
    self._notifyHolder = NotifyHolder

    local Float = New("TextButton", {
        Name = "Float", Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 16, 0.5, 0), Size = UDim2.fromOffset(48, 48),
        BackgroundColor3 = Theme.Card, ZIndex = 60, Visible = Window.ShowFloat, Parent = Gui,
    }, { Round() })
    local floatStroke = Stroke(Theme.Accent, 0, 1.5)
    floatStroke.Parent = Float
    OnAccent(function(c) floatStroke.Color = c end)
    MakeLogo(Float, 28)

    ------------------------------------------------------------ layout
    function Window._makeColumns(page, order)
        local row = New("Frame", {
            BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order, Parent = page,
        })
        local layout = List(12, Enum.FillDirection.Horizontal)
        layout.Parent = row
        local L = New("Frame", {
            BackgroundTransparency = 1, Size = UDim2.new(0.5, -6, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1, Parent = row,
        }, { List(12) })
        local R = New("Frame", {
            BackgroundTransparency = 1, Size = UDim2.new(0.5, -6, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, Parent = row,
        }, { List(12) })
        local obj = { L = L, R = R, count = 0 }
        function obj.apply(single)
            layout.FillDirection = single and Enum.FillDirection.Vertical or Enum.FillDirection.Horizontal
            local size = single and UDim2.new(1, 0, 0, 0) or UDim2.new(0.5, -6, 0, 0)
            L.Size = size
            R.Size = size
        end
        obj.apply(Window.Single)
        table.insert(Window._rows, obj)
        return obj
    end

    local prevCompact
    local function ApplyLayout(anim)
        local vp = Gui.AbsoluteSize
        if vp.X < 50 or vp.Y < 50 then return end
        local margin = Window.Maximized and 0 or 16
        local scale = (Library.IsMobile and 0.8 or 1) * Window.UserScale
        scale = math.min(scale, (vp.Y - margin) / 330, (vp.X - margin) / 320)
        scale = math.max(scale, 0.4)
        local W, H
        if Window.Maximized then
            W, H = vp.X / scale, vp.Y / scale
        else
            W = math.min(BASE_W, (vp.X - margin) / scale)
            H = math.min(BASE_H, (vp.Y - margin) / scale)
        end
        W, H = math.floor(W), math.floor(H)
        Window.Scale = scale
        if not Window._animating then MainScale.Scale = scale end
        Main.Size = UDim2.fromOffset(W, H)

        if Window.Maximized then
            Main.Position = UDim2.fromScale(0.5, 0.5)
        else
            local p = Main.Position
            local cx = p.X.Scale * vp.X + p.X.Offset
            local cy = p.Y.Scale * vp.Y + p.Y.Offset
            local hw, hh = W * scale / 2, H * scale / 2
            local nx = math.clamp(cx, hw, math.max(hw, vp.X - hw))
            local ny = math.clamp(cy, hh, math.max(hh, vp.Y - hh))
            if math.abs(nx - cx) > 0.5 or math.abs(ny - cy) > 0.5 then Main.Position = UDim2.fromOffset(nx, ny) end
        end

        local compact = W < 600
        if compact ~= prevCompact then
            if prevCompact ~= nil or compact then Window.SidebarOpen = not compact end
            prevCompact = compact
        end
        Window.Compact = compact

        local open = Window.SidebarOpen
        local t = anim and 0.25 or 0
        local sbPos = UDim2.fromOffset(open and 0 or -(SIDEBAR_W + 2), 0)
        local cPos, cSize
        if compact then
            cPos, cSize = UDim2.fromOffset(0, 0), UDim2.fromScale(1, 1)
        else
            cPos = UDim2.fromOffset(open and SIDEBAR_W or 0, 0)
            cSize = UDim2.new(1, open and -SIDEBAR_W or 0, 1, 0)
        end
        if t > 0 then
            Tween(Sidebar, { Position = sbPos }, t)
            Tween(Content, { Position = cPos, Size = cSize }, t)
        else
            Sidebar.Position = sbPos
            Content.Position = cPos
            Content.Size = cSize
        end
        if compact and open then
            Dim.Visible = true
            Tween(Dim, { BackgroundTransparency = 0.5 }, math.max(t, 0.01))
        else
            Dim.BackgroundTransparency = 1
            Dim.Visible = false
        end

        local contentW = compact and W or (W - (open and SIDEBAR_W or 0))
        Window.Single = contentW < 540
        for _, row in ipairs(Window._rows) do row.apply(Window.Single) end
    end
    Window._applyLayout = ApplyLayout

    ------------------------------------------------------------ window methods
    function Window:SetVisible(v: boolean)
        Window.Visible = v and true or false
        Window._animating = true
        if Window.Visible then
            Main.Visible = true
            MainScale.Scale = Window.Scale * 0.92
            Tween(MainScale, { Scale = Window.Scale }, 0.3, Enum.EasingStyle.Back).Completed:Connect(function()
                Window._animating = false
                MainScale.Scale = Window.Scale
            end)
        else
            Tween(MainScale, { Scale = Window.Scale * 0.92 }, 0.15).Completed:Connect(function()
                Window._animating = false
                if not Window.Visible then Main.Visible = false end
            end)
        end
    end
    function Window:Toggle() Window:SetVisible(not Window.Visible) end

    function Window:SetSidebar(open: boolean)
        Window.SidebarOpen = open and true or false
        ApplyLayout(true)
    end

    function Window:SetMaximized(v: boolean)
        Window.Maximized = v and true or false
        if not Window.Maximized then Main.Position = UDim2.fromScale(0.5, 0.5) end
        ApplyLayout()
    end

    function Window:SetTitle(t: string) TitleLabel.Text = tostring(t) end
    function Window:SetSubTitle(t: string) SubLabel.Text = tostring(t) end
    function Window:SetFooter(t: string) Footer.Text = tostring(t) end

    function Window:Dialog(o: DialogOptions): DialogHandle
        o = Check("Dialog", o)
        if o.Buttons then
            for i, b in ipairs(o.Buttons) do o.Buttons[i] = Check("DialogButton", b) end
        end
        local overlay = New("TextButton", {
            Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1,
            Size = UDim2.fromScale(1, 1), ZIndex = 20, Parent = Main,
        })
        local box = New("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.new(0, math.min(340, Main.Size.X.Offset - 32), 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundColor3 = Theme.Card, Parent = overlay,
        }, { Corner(12), Stroke(Theme.CardStroke), Padding(18), List(10) })
        local boxScale = New("UIScale", { Scale = 0.9, Parent = box })
        TextLbl({
            Text = o.Title or "Confirm", Font = Enum.Font.GothamBold, TextSize = 15,
            Size = UDim2.new(1, 0, 0, 20), LayoutOrder = 1, Parent = box,
        })
        TextLbl({
            Text = o.Text or "", Font = Enum.Font.Gotham, TextColor3 = Theme.SubText, TextWrapped = true,
            AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 2, Parent = box,
        })
        local row = New("Frame", {
            BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 3, Parent = box,
        }, { List(8, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center) })
        local closing = false
        local function close()
            if closing then return end
            closing = true
            Tween(overlay, { BackgroundTransparency = 1 }, 0.15)
            Tween(boxScale, { Scale = 0.9 }, 0.15)
            task.delay(0.16, function() overlay:Destroy() end)
        end
        for i, b in ipairs(o.Buttons or { { Text = "OK", Primary = true } }) do
            local btn = New("TextButton", {
                AutoButtonColor = false, Text = b.Text or "OK", Font = Enum.Font.GothamMedium, TextSize = 13,
                TextColor3 = b.Primary and Color3.new(1, 1, 1) or Theme.Text,
                BackgroundColor3 = b.Primary and Theme.Accent or Theme.Element,
                Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = i, Parent = row,
            }, { Corner(8), Padding(0, 16, 0, 16) })
            btn.MouseButton1Click:Connect(function() close(); SafeCall(b.Callback) end)
        end
        Tween(overlay, { BackgroundTransparency = 0.45 }, 0.2)
        Tween(boxScale, { Scale = 1 }, 0.25, Enum.EasingStyle.Back)
        return { Close = close }
    end

    ------------------------------------------------------------ search
    local function ApplySearch()
        local q = SearchBox.Text:lower()
        local tab = Window.ActiveTab
        if not tab then return end
        for _, el in ipairs(tab._elements) do
            if el.Frame.Parent then
                local match = q == "" or el.Name:lower():find(q, 1, true) ~= nil
                el.Frame.Visible = el._visible and match
            end
        end
    end
    local function SetSearch(on)
        SearchBox.Visible = on
        Crumb.Visible = not on
        if on then
            SearchBox:CaptureFocus()
        else
            SearchBox.Text = ""
            ApplySearch()
        end
    end
    SearchBox:GetPropertyChangedSignal("Text"):Connect(ApplySearch)
    SearchBox.FocusLost:Connect(function() if SearchBox.Text == "" then SetSearch(false) end end)

    ------------------------------------------------------------ tabs
    function Window:SelectTab(tab: Tab)
        if Window.ActiveTab ~= tab then
            if Window.ActiveTab then
                Window.ActiveTab.Page.Visible = false
                Window.ActiveTab:_render(false)
            end
            if SearchBox.Visible then SetSearch(false) end
            Window.ActiveTab = tab
            tab.Page.Visible = true
            tab.Page.Position = UDim2.fromOffset(0, 10)
            Tween(tab.Page, { Position = UDim2.fromOffset(0, 0) }, 0.25)
            tab:_render(true)
            CrumbSection.Text = tab.SectionName or ""
            CrumbSep.Visible = (tab.SectionName or "") ~= ""
            CrumbTab.Text = tab.Name
        end
        if Window.Compact and Window.SidebarOpen then Window:SetSidebar(false) end
    end

    local function CreateTab(o, section, body)
        if type(o) == "string" or type(o) == "number" then o = { Name = o } end
        o = Check("Tab", o)
        local name = tostring(o.Name or ("Tab" .. (#Window.Tabs + 1)))
        local page = New("ScrollingFrame", {
            Name = name, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
            CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
            ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 3,
            ScrollBarImageColor3 = Theme.Accent, Visible = false, Parent = Pages,
        }, { Padding(14, 16, 16, 16), List(12) })
        OnAccent(function(c) page.ScrollBarImageColor3 = c end)

        local tab = setmetatable({
            Window = Window, Name = name, SectionName = section and section.Name or "",
            Page = page, _elements = {}, _order = 0,
        }, Tab)

        if body then
            local btn = New("TextButton", {
                Text = "", AutoButtonColor = false, BackgroundColor3 = Theme.Accent, BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 36), LayoutOrder = #section.Tabs + 1, Parent = body,
            }, { Corner(8) })
            local bStroke = Stroke(Theme.Accent, 1)
            bStroke.Parent = btn
            local icon
            if o.Icon then
                icon = New("ImageLabel", {
                    BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0),
                    Size = UDim2.fromOffset(16, 16), Image = ToIcon(o.Icon), ImageColor3 = Theme.SubText, Parent = btn,
                })
            end
            local lbl = TextLbl({
                Text = name, Position = UDim2.fromOffset(icon and 38 or 14, 0),
                Size = UDim2.new(1, -(icon and 44 or 20), 1, 0), TextColor3 = Theme.SubText,
                TextTruncate = Enum.TextTruncate.AtEnd, Parent = btn,
            })
            function tab:_render(active, instant)
                local t = instant and 0 or 0.2
                local function set(inst, props)
                    if t > 0 then Tween(inst, props, t) else for k, v in pairs(props) do inst[k] = v end end
                end
                set(btn, { BackgroundTransparency = active and 0.84 or 1 })
                set(bStroke, { Transparency = active and 0.55 or 1 })
                set(lbl, { TextColor3 = active and Theme.Text or Theme.SubText })
                if icon then set(icon, { ImageColor3 = active and Theme.Accent or Theme.SubText }) end
            end
            OnAccent(function(c)
                btn.BackgroundColor3 = c
                bStroke.Color = c
                tab:_render(Window.ActiveTab == tab, true)
            end)
            Hover(btn, function()
                if Window.ActiveTab ~= tab then Tween(btn, { BackgroundTransparency = 0.94 }, 0.15) end
            end, function()
                if Window.ActiveTab ~= tab then Tween(btn, { BackgroundTransparency = 1 }, 0.15) end
            end)
            btn.MouseButton1Click:Connect(function() Window:SelectTab(tab) end)
            tab.Button = btn
            table.insert(section.Tabs, tab)
            table.insert(Window.Tabs, tab)
            if not Window.ActiveTab then Window:SelectTab(tab) end
        else
            function tab:_render() end
        end
        return tab
    end

    function Window:Section(name: string?): Section
        local Section = { Name = name or "", Tabs = {}, Collapsed = false }
        local holder = New("Frame", {
            BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = #Window.Sections + 1, Parent = SideScroll,
        }, { List(4) })
        local body = New("Frame", {
            BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 1, Parent = holder,
        }, { List(3) })
        if name and name ~= "" then
            local head = New("TextButton", {
                Text = "", AutoButtonColor = false, BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 0, Parent = holder,
            })
            TextLbl({
                Text = tostring(name):upper(), Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Theme.Muted,
                Position = UDim2.fromOffset(6, 0), Size = UDim2.new(1, -30, 1, 0), Parent = head,
            })
            local chev = TextLbl({
                Text = ">", Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Theme.Muted, Rotation = 90,
                AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), Size = UDim2.fromOffset(12, 12),
                TextXAlignment = Enum.TextXAlignment.Center, Parent = head,
            })
            function Section:SetCollapsed(v)
                Section.Collapsed = v and true or false
                body.Visible = not Section.Collapsed
                Tween(chev, { Rotation = Section.Collapsed and 0 or 90 }, 0.2)
            end
            head.MouseButton1Click:Connect(function() Section:SetCollapsed(not Section.Collapsed) end)
        else
            function Section:SetCollapsed() end
        end
        function Section:Tab(o: TabArg): Tab return CreateTab(o, Section, body) end
        table.insert(Window.Sections, Section)
        return Section
    end

    -- Tab without a section header
    function Window:Tab(o: TabArg): Tab
        if not Window._defaultSection then Window._defaultSection = Window:Section(nil) end
        return Window._defaultSection:Tab(o)
    end

    ------------------------------------------------------------ wiring
    Draggable({ Topbar, Header }, Main, nil, function() return not Window.Maximized end)
    Draggable({ Float }, Float, function() Window:Toggle() end)

    SidebarBtn.MouseButton1Click:Connect(function() Window:SetSidebar(not Window.SidebarOpen) end)
    Dim.MouseButton1Click:Connect(function() Window:SetSidebar(false) end)
    SearchBtn.MouseButton1Click:Connect(function() SetSearch(not SearchBox.Visible) end)
    MinBtn.MouseButton1Click:Connect(function()
        Window:SetVisible(false)
        if not Float.Visible and Window.ToggleKey then
            Library:Notify({ Title = title, Text = "Hidden. Press " .. Window.ToggleKey.Name .. " to open.", Duration = 3 })
        end
    end)
    MaxBtn.MouseButton1Click:Connect(function() Window:SetMaximized(not Window.Maximized) end)
    local function ConfirmClose()
        Window:Dialog({
            Title = "Close " .. title .. "?",
            Text = "This unloads the UI. Your settings are already saved.",
            Buttons = {
                { Text = "Cancel" },
                { Text = "Close", Primary = true, Callback = function() Library:Destroy() end },
            },
        })
    end
    CloseBtn.MouseButton1Click:Connect(ConfirmClose)
    Connect(Gui:GetPropertyChangedSignal("AbsoluteSize"), function() ApplyLayout() end)
    Connect(UserInputService.InputBegan, function(input, gp)
        if gp or BindingActive() or not Window.ToggleKey then return end
        if input.KeyCode == Window.ToggleKey or input.UserInputType == Window.ToggleKey then Window:Toggle() end
    end)

    ------------------------------------------------------------ built-in settings tab
    if opts.Settings ~= false then
        local st = CreateTab({ Name = "Settings" }, { Name = "System" }, nil)
        Window.SettingsTab = st
        SettingsBtn.MouseButton1Click:Connect(function() Window:SelectTab(st) end)

        local ui = st:Group({ Title = "Interface", Side = "Left" })
        local keyEl = ui:Keybind({
            Name = "Toggle UI", Flag = "__ui/togglekey", Default = Window.ToggleKey,
            Changed = function(k) Window.ToggleKey = k end,
        })
        Window.ToggleKey = keyEl:Get()
        local scaleEl = ui:Slider({
            Name = "UI Scale", Flag = "__ui/scale", Min = 50, Max = 150, Default = 100, Step = 5, Suffix = "%",
            CallOnLoad = false, Callback = function(v) Window.UserScale = v / 100; ApplyLayout() end,
        })
        Window.UserScale = scaleEl:Get() / 100
        local accEl = ui:ColorPicker({
            Name = "Accent Color", Flag = "__ui/accent", Default = Theme.Accent,
            CallOnLoad = false, Callback = function(c) Library:SetAccent(c) end,
        })
        Library:SetAccent(accEl:Get())
        local floatEl = ui:Toggle({
            Name = "Floating Button", Flag = "__ui/float", Default = Window.ShowFloat,
            CallOnLoad = false, Callback = function(v) Window.ShowFloat = v; Float.Visible = v end,
        })
        Window.ShowFloat = floatEl:Get()
        Float.Visible = Window.ShowFloat

        local cfg = st:Group({ Title = "Configuration", Side = "Right" })
        cfg:Info({ Title = "File", Value = HasFS and Library:ConfigPath() or "not supported" })
        local autoEl = cfg:Toggle({
            Name = "Auto Save", Flag = "__ui/autosave", Default = true,
            CallOnLoad = false, Callback = function(v) Library.AutoSave = v end,
        })
        Library.AutoSave = autoEl:Get()
        cfg:Button({
            Name = "Save Now", Callback = function()
                local ok = Library:SaveConfig()
                Library:Notify({ Title = "Config", Text = ok and "Saved." or "Saving is not supported here.", Type = ok and "Success" or "Error" })
            end,
        })
        cfg:Button({
            Name = "Reset to Defaults", Callback = function()
                Window:Dialog({
                    Title = "Reset settings?", Text = "Every option goes back to its default value.",
                    Buttons = {
                        { Text = "Cancel" },
                        { Text = "Reset", Primary = true, Callback = function()
                            Library:ResetConfig()
                            Library:Notify({ Title = "Config", Text = "Reset to defaults.", Type = "Success" })
                        end },
                    },
                })
            end,
        })
        cfg:Button({ Name = "Unload UI", Callback = ConfirmClose })
    end

    ApplyLayout()
    task.defer(function()
        ApplyLayout()
        Window:SetVisible(true)
    end)
    return Window
end

------------------------------------------------------------------------
-- Webhook (Discord embed builder, not tied to the UI)
------------------------------------------------------------------------
local Webhook = {}
Webhook.__index = Webhook
Library.Webhook = Webhook

function Webhook.new(url)
    return setmetatable({ url = url, payload = {}, embed = {}, fields = {} }, Webhook)
end
Webhook.create = function(_, url) return Webhook.new(url) end   -- Library.Webhook:create(url)

function Webhook:setUsername(v) self.payload.username = v return self end
function Webhook:setAvatarUrl(v) self.payload.avatar_url = v return self end
function Webhook:setContent(v) self.payload.content = v return self end
function Webhook:setTitle(v) self.embed.title = v return self end
function Webhook:setDescription(v) self.embed.description = v return self end
function Webhook:setUrl(v) self.embed.url = v return self end
function Webhook:setColor(v)
    if typeof(v) == "Color3" then v = tonumber(v:ToHex(), 16) end
    self.embed.color = v
    return self
end
function Webhook:setTimestamp(v)
    if v == true then v = DateTime.now():ToIsoDate() end
    self.embed.timestamp = v or nil
    return self
end
function Webhook:setAuthor(name, url, icon) self.embed.author = { name = name, url = url, icon_url = icon } return self end
function Webhook:setFooter(text, icon) self.embed.footer = { text = text, icon_url = icon } return self end
function Webhook:setImage(url) self.embed.image = { url = url } return self end
function Webhook:setThumbnail(url) self.embed.thumbnail = { url = url } return self end
function Webhook:addField(name, value, inline)
    table.insert(self.fields, { name = tostring(name), value = tostring(value), inline = inline == true })
    return self
end
function Webhook:clearFields() self.fields = {} return self end
function Webhook:build()
    local body = {}
    for k, v in pairs(self.payload) do body[k] = v end
    local embed = {}
    for k, v in pairs(self.embed) do embed[k] = v end
    if #self.fields > 0 then embed.fields = self.fields end
    if next(embed) then body.embeds = { embed } end
    return body
end
function Webhook:send()
    local req = (syn and syn.request) or (http and http.request) or http_request or request
    if not req then warn("[GuiLibV4] no http request function") return false end
    local ok, res = pcall(req, {
        Url = self.url, Method = "POST",
        Headers = { ["Content-Type"] = "application/json" },
        Body = HttpService:JSONEncode(self:build()),
    })
    return ok and res and (res.StatusCode == 200 or res.StatusCode == 204), res
end

return Library
