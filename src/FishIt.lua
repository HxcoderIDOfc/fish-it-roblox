--[[ 
    FISH IT - Main Executor Script
    Game: Fish It (Roblox)
    PlaceId: 121864768012064
    Version: 1.0.1

    USAGE: Paste this entire script in Volcano, Delta, or other executors
]]

local GameVersion = "1.0.1"
local ScriptEnabled = true

-- Services
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local StarterGui = game:GetService("StarterGui")

-- Local Player
local LocalPlayer = Players.LocalPlayer or Players:WaitForChild("LocalPlayer")
local Character = LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait()
local Humanoid = Character:FindFirstChildOfClass("Humanoid")
local RootPart = Character:FindFirstChild("HumanoidRootPart")

-- ===================== CONFIG MODULE =====================
local ConfigModule = {}
local Configs = {}
local CONFIG_FOLDER = "FishItConfigs"

local function DeepCopy(Table)
    local Copy = {}
    for Key, Value in pairs(Table) do
        if type(Value) == "table" then
            Copy[Key] = DeepCopy(Value)
        else
            Copy[Key] = Value
        end
    end
    return Copy
end

local function SerializeForJson(Value)
    if typeof(Value) == "Vector3" then
        return { __type = "Vector3", X = Value.X, Y = Value.Y, Z = Value.Z }
    elseif type(Value) == "table" then
        local Result = {}
        for K, V in pairs(Value) do
            Result[K] = SerializeForJson(V)
        end
        return Result
    end
    return Value
end

local function DeserializeFromJson(Value)
    if type(Value) == "table" then
        if Value.__type == "Vector3" and Value.X and Value.Y and Value.Z then
            return Vector3.new(Value.X, Value.Y, Value.Z)
        end
        local Result = {}
        for K, V in pairs(Value) do
            Result[K] = DeserializeFromJson(V)
        end
        return Result
    end
    return Value
end

local DefaultConfig = {
    Version = GameVersion,
    Player = LocalPlayer.Name,
    PlayerSettings = {
        WalkSpeed = 16,
        WalkSpeedEnabled = false,
        JumpPower = 50,
        JumpPowerEnabled = false,
        FreezePosition = false,
    },
    FishingSettings = {
        Mode = "Instant",
        CompleteDelay = 0.1,
        CancelDelay = 0.1,
        OneSecondFiveFish = false,
    },
    SavedLocations = {},
    ShopSettings = {
        TargetRod = "Basic Rod",
        TargetBait = "Worms",
        MinimumRodConfig = "None",
    },
    WebhookSettings = {
        WebhookURL = "",
        RarityFilter = {
            Common = true,
            Uncommon = true,
            Rare = true,
            Legendary = true,
            Mythical = true,
            Secret = true,
        },
    },
    PerformanceSettings = {
        NotificationsEnabled = true,
        FPSUnlocked = false,
        LowGraphics = false,
    },
}

Configs["default"] = DeepCopy(DefaultConfig)

function ConfigModule.Get(ConfigName)
    local Name = ConfigName or "default"
    if not Configs[Name] then
        ConfigModule.Load(Name)
    end
    return Configs[Name]
end

function ConfigModule.Set(ConfigName, Path, Value)
    local Name = ConfigName or "default"
    local Config = ConfigModule.Get(Name)
    local Keys = {}
    for Key in string.gmatch(Path, "[^.]+") do
        table.insert(Keys, Key)
    end
    if #Keys == 0 then return false end

    local Current = Config
    for i = 1, #Keys - 1 do
        if type(Current[Keys[i]]) ~= "table" then
            Current[Keys[i]] = {}
        end
        Current = Current[Keys[i]]
    end
    Current[Keys[#Keys]] = Value
    return true
end

function ConfigModule.Save(ConfigName)
    local Name = ConfigName or "default"
    local Config = Configs[Name]
    if not Config then return false end

    local Ok, JsonData = pcall(function()
        return HttpService:JSONEncode(SerializeForJson(Config))
    end)
    if not Ok or not JsonData then return false end

    if type(writefile) == "function" then
        if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder(CONFIG_FOLDER) then
            pcall(makefolder, CONFIG_FOLDER)
        end
        return pcall(writefile, CONFIG_FOLDER .. "/" .. Name .. ".json", JsonData)
    end
    return true
end

function ConfigModule.Load(ConfigName)
    local Name = ConfigName or "default"
    local Path = CONFIG_FOLDER .. "/" .. Name .. ".json"
    if type(readfile) == "function" and type(isfile) == "function" and isfile(Path) then
        local ReadOk, Raw = pcall(readfile, Path)
        if ReadOk and Raw and Raw ~= "" then
            local DecOk, Decoded = pcall(function()
                return HttpService:JSONDecode(Raw)
            end)
            if DecOk and type(Decoded) == "table" then
                Configs[Name] = DeserializeFromJson(Decoded)
                return Configs[Name]
            end
        end
    end
    if not Configs[Name] then
        Configs[Name] = DeepCopy(DefaultConfig)
    end
    return Configs[Name]
end

function ConfigModule.Reset(ConfigName)
    local Name = ConfigName or "default"
    Configs[Name] = DeepCopy(DefaultConfig)
    ConfigModule.Save(Name)
    return true
end

function ConfigModule.SaveLocation(LocationName, Position)
    local Config = ConfigModule.Get("default")
    Config.SavedLocations = Config.SavedLocations or {}
    Config.SavedLocations[LocationName] = Position
    ConfigModule.Save("default")
    return true
end

function ConfigModule.LoadLocation(LocationName)
    local Config = ConfigModule.Get("default")
    return Config.SavedLocations and Config.SavedLocations[LocationName] or nil
end

-- ===================== NOTIFICATION SYSTEM =====================
local function ShowNotification(Title, Message, Duration)
    local Config = ConfigModule.Get("default")
    if Config.PerformanceSettings and Config.PerformanceSettings.NotificationsEnabled == false then
        return
    end
    pcall(function()
        StarterGui:SetCore("SendNotification", {
            Title = Title,
            Text = Message,
            Duration = Duration or 4,
            Icon = "rbxasset://textures/Notification/In-Game-Notifications/Generic/Logo.png",
        })
    end)
end

-- ===================== WEBHOOK MODULE =====================
local WebhookModule = {}
WebhookModule.WebhookURL = ""
local LastWebhookTime = 0

local function GetHttpRequestFunction()
    if type(request) == "function" then return request
    elseif type(http_request) == "function" then return http_request
    elseif type(syn) == "table" and type(syn.request) == "function" then return syn.request
    elseif type(http) == "table" and type(http.request) == "function" then return http.request
    end
    return nil
end

function WebhookModule.SetWebhookURL(URL)
    WebhookModule.WebhookURL = URL or ""
    ConfigModule.Set("default", "WebhookSettings.WebhookURL", WebhookModule.WebhookURL)
end

function WebhookModule.Send(Title, Description, Color)
    if WebhookModule.WebhookURL == "" then return false end
    if tick() - LastWebhookTime < 1 then return false end
    LastWebhookTime = tick()

    local Payload = HttpService:JSONEncode({
        content = "",
        embeds = {{
            title = Title,
            description = Description,
            color = Color or 1752220,
            footer = { text = "Fish It v" .. GameVersion .. " | " .. LocalPlayer.Name },
            timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
        }},
    })

    local HttpReq = GetHttpRequestFunction()
    if HttpReq then
        local Ok = pcall(function()
            HttpReq({
                Url = WebhookModule.WebhookURL,
                Method = "POST",
                Headers = { ["Content-Type"] = "application/json" },
                Body = Payload,
            })
        end)
        return Ok
    end
    return false
end

-- ===================== AUTOMATION MODULE =====================
local AutomationModule = {
    FishingActive = false,
    FarmingActive = false,
    TotemActive = false,
    AutoSellActive = false,
    AutoWeatherActive = false,
    MFSMode = false,
    FishingMode = "Instant",
    FishingConfig = {
        CompleteDelay = 0.1,
        CancelDelay = 0.1,
        OneSecondFiveFish = false,
    },
    ActiveQuests = {
        Lever = false,
        Ruin = false,
        Ghostfinn = false,
        Element = false,
    },
    ShopToggles = {
        BuyRod = false,
        BuyBobbers = false,
    },
}

local RemoteHints = {
    Cast = { "Cast", "StartFish", "FishCast", "FishingCast" },
    Catch = { "Catch", "CompleteFish", "FishComplete", "Reel", "FinishFish" },
    Sell = { "Sell", "SellFish", "SellAll", "SellItem" },
    Buy = { "Buy", "Purchase", "BuyItem", "BuyRod", "BuyBait", "BuyBobber" },
    Weather = { "Weather", "ChangeWeather", "SetWeather" },
    Quest = { "Quest", "CompleteQuest", "ClaimQuest", "Interact" },
}

local LastRun = {}
local function CooldownReady(Key, Interval)
    local Now = os.clock()
    if Now - (LastRun[Key] or 0) >= Interval then
        LastRun[Key] = Now
        return true
    end
    return false
end

local function FindRemote(HintList)
    local Containers = {
        ReplicatedStorage:FindFirstChild("Events"),
        ReplicatedStorage:FindFirstChild("Remotes"),
        ReplicatedStorage:FindFirstChild("Packages"),
        ReplicatedStorage,
    }
    for _, Container in ipairs(Containers) do
        if Container then
            for _, Desc in ipairs(Container:GetDescendants()) do
                if Desc:IsA("RemoteEvent") or Desc:IsA("RemoteFunction") then
                    local LowerName = string.lower(Desc.Name)
                    for _, Hint in ipairs(HintList) do
                        if string.find(LowerName, string.lower(Hint), 1, true) then
                            return Desc
                        end
                    end
                end
            end
        end
    end
    return nil
end

local function InvokeRemote(Remote, ...)
    if not Remote then return false end
    local Args = { ... }
    if Remote:IsA("RemoteEvent") then
        return pcall(function() Remote:FireServer(table.unpack(Args)) end)
    elseif Remote:IsA("RemoteFunction") then
        return pcall(function() return Remote:InvokeServer(table.unpack(Args)) end)
    end
    return false
end

local function EnsureRodEquipped()
    if not Character then return nil end
    for _, Item in ipairs(Character:GetChildren()) do
        if Item:IsA("Tool") and (Item.Name:find("Rod") or Item.Name:find("rod")) then
            return Item
        end
    end
    local Backpack = LocalPlayer:FindFirstChild("Backpack")
    if Backpack and Humanoid then
        for _, Item in ipairs(Backpack:GetChildren()) do
            if Item:IsA("Tool") and (Item.Name:find("Rod") or Item.Name:find("rod")) then
                pcall(function() Humanoid:EquipTool(Item) end)
                return Item
            end
        end
    end
    return nil
end

local function TriggerRod(Rod)
    if not Rod then return end
    pcall(function() Rod:Activate() end)
    local Handle = Rod:FindFirstChild("Handle")
    if Handle then
        local CD = Handle:FindFirstChildOfClass("ClickDetector")
        if CD and type(fireclickdetector) == "function" then
            pcall(fireclickdetector, CD)
        end
    end
    local RodRemote = Rod:FindFirstChildOfClass("RemoteEvent")
    if RodRemote then InvokeRemote(RodRemote) end
    local CastRemote = FindRemote(RemoteHints.Cast)
    if CastRemote then InvokeRemote(CastRemote) end
end

function AutomationModule.UpdateFishing()
    if not AutomationModule.FishingActive then return end

    local Delay = AutomationModule.FishingConfig.CompleteDelay or 0.1
    if AutomationModule.FishingMode == "Legit" then
        Delay = math.max(0.5, Delay)
    elseif AutomationModule.FishingMode == "Blatant" or AutomationModule.MFSMode then
        Delay = (AutomationModule.FishingConfig.OneSecondFiveFish or AutomationModule.MFSMode) and 0.2 or 0.05
    end

    if not CooldownReady("Fishing", Delay) then return end

    local Rod = EnsureRodEquipped()
    if not Rod then return end

    local Repeats = (AutomationModule.FishingMode == "Blatant" or AutomationModule.MFSMode) and 3 or 1
    for _ = 1, Repeats do
        TriggerRod(Rod)
        if AutomationModule.FishingMode ~= "Legit" then
            local CatchRemote = FindRemote(RemoteHints.Catch)
            if CatchRemote then InvokeRemote(CatchRemote, true) end
        end
    end
end

function AutomationModule.AutoSell()
    local Backpack = LocalPlayer:FindFirstChild("Backpack")
    if not Backpack then return end
    local SellRemote = FindRemote(RemoteHints.Sell)
    if not SellRemote then return end

    local Sold = false
    for _, Item in ipairs(Backpack:GetChildren()) do
        if not Item:GetAttribute("Favorited") and (Item:FindFirstChild("SellValue") or Item:GetAttribute("SellValue")) then
            InvokeRemote(SellRemote, Item)
            Sold = true
        end
    end
    if not Sold then
        InvokeRemote(SellRemote, "All")
    end
end

function AutomationModule.UpdateTotems()
    if not AutomationModule.TotemActive or not RootPart then return end
    if not CooldownReady("Totem", 0.4) then return end

    for _, Item in ipairs(Workspace:GetDescendants()) do
        if Item:IsA("BasePart") and (Item.Name:find("Totem") or Item.Name:find("totem")) then
            if (Item.Position - RootPart.Position).Magnitude < 150 then
                RootPart.CFrame = Item.CFrame + Vector3.new(0, 3, 0)
                local Prompt = Item:FindFirstChildOfClass("ProximityPrompt")
                if Prompt and type(fireproximityprompt) == "function" then
                    pcall(fireproximityprompt, Prompt)
                end
                local CD = Item:FindFirstChildOfClass("ClickDetector")
                if CD and type(fireclickdetector) == "function" then
                    pcall(fireclickdetector, CD)
                end
                break
            end
        end
    end
end

function AutomationModule.RunQuest(Keyword)
    if not RootPart then return end
    local LowerKey = string.lower(Keyword)
    for _, Obj in ipairs(Workspace:GetDescendants()) do
        if string.find(string.lower(Obj.Name), LowerKey, 1, true) then
            local Part = Obj:IsA("BasePart") and Obj or Obj:FindFirstChildWhichIsA("BasePart")
            if Part then
                RootPart.CFrame = Part.CFrame + Vector3.new(0, 3, 0)
            end
            local Prompt = Obj:FindFirstChildOfClass("ProximityPrompt") or (Part and Part:FindFirstChildOfClass("ProximityPrompt"))
            if Prompt and type(fireproximityprompt) == "function" then
                pcall(fireproximityprompt, Prompt)
            end
            break
        end
    end
    local QuestRemote = FindRemote(RemoteHints.Quest)
    if QuestRemote then InvokeRemote(QuestRemote, Keyword) end
end

-- ===================== UI MODULE & HELPERS =====================
local UIModule = {}
UIModule.UIVisible = true
UIModule.CurrentMode = "full"
UIModule.CurrentTab = "Main"

local Theme = {
    Primary = Color3.fromRGB(26, 188, 156),
    Secondary = Color3.fromRGB(52, 73, 94),
    Background = Color3.fromRGB(44, 62, 80),
    TextColor = Color3.fromRGB(236, 240, 241),
    Danger = Color3.fromRGB(231, 76, 60),
    Success = Color3.fromRGB(39, 174, 96),
}

local function CreateHeaderButton(Parent, Text, Position, Color)
    local Button = Instance.new("TextButton")
    Button.Text = Text
    Button.BackgroundColor3 = Color
    Button.TextColor3 = Theme.TextColor
    Button.TextSize = Text == "✕" and 14 or 18
    Button.Font = Enum.Font.GothamBold
    Button.Size = UDim2.new(0.33, -2, 1, 0)
    Button.Position = UDim2.new(Position, 0, 0, 0)
    Button.BorderSizePixel = 0
    Button.Parent = Parent
    return Button
end

local function CreateToggleButton(Parent, Label, Callback)
    local Btn = Instance.new("TextButton")
    Btn.Text = Label .. ": OFF"
    Btn.BackgroundColor3 = Color3.fromRGB(192, 57, 43)
    Btn.TextColor3 = Theme.TextColor
    Btn.TextSize = 12
    Btn.Font = Enum.Font.GothamBold
    Btn.Size = UDim2.new(1, 0, 0, 35)
    Btn.BorderSizePixel = 0
    Btn.Parent = Parent

    local Corner = Instance.new("UICorner")
    Corner.CornerRadius = UDim.new(0, 6)
    Corner.Parent = Btn

    local State = false
    Btn.MouseButton1Click:Connect(function()
        State = not State
        Btn.Text = State and (Label .. ": ON") or (Label .. ": OFF")
        Btn.BackgroundColor3 = State and Theme.Success or Color3.fromRGB(192, 57, 43)
        if Callback then
            pcall(Callback, State)
        end
    end)
    return Btn
end

local function CreateActionButton(Parent, Label, Callback)
    local Btn = Instance.new("TextButton")
    Btn.Text = Label
    Btn.BackgroundColor3 = Theme.Primary
    Btn.TextColor3 = Theme.TextColor
    Btn.TextSize = 12
    Btn.Font = Enum.Font.GothamBold
    Btn.Size = UDim2.new(1, 0, 0, 35)
    Btn.BorderSizePixel = 0
    Btn.Parent = Parent

    local Corner = Instance.new("UICorner")
    Corner.CornerRadius = UDim.new(0, 6)
    Corner.Parent = Btn

    Btn.MouseButton1Click:Connect(function()
        if Callback then
            pcall(Callback)
        end
    end)
    return Btn
end

local function CreateSectionLabel(Parent, Text)
    local Label = Instance.new("TextLabel")
    Label.Text = Text
    Label.BackgroundColor3 = Theme.Secondary
    Label.TextColor3 = Theme.Primary
    Label.TextSize = 14
    Label.Font = Enum.Font.GothamBold
    Label.Size = UDim2.new(1, 0, 0, 30)
    Label.BorderSizePixel = 0
    Label.Parent = Parent

    local Corner = Instance.new("UICorner")
    Corner.CornerRadius = UDim.new(0, 6)
    Corner.Parent = Label
    return Label
end

local function CreateTextBox(Parent, Placeholder, OnLost)
    local Box = Instance.new("TextBox")
    Box.BackgroundColor3 = Theme.Secondary
    Box.TextColor3 = Theme.TextColor
    Box.PlaceholderText = Placeholder
    Box.Text = ""
    Box.ClearTextOnFocus = false
    Box.TextSize = 12
    Box.Font = Enum.Font.Gotham
    Box.Size = UDim2.new(1, 0, 0, 34)
    Box.BorderSizePixel = 0
    Box.Parent = Parent

    local Corner = Instance.new("UICorner")
    Corner.CornerRadius = UDim.new(0, 6)
    Corner.Parent = Box

    Box.FocusLost:Connect(function()
        if OnLost then
            pcall(OnLost, Box.Text)
        end
    end)
    return Box
end

local function CreateTabFrame(Parent, Name, Visible)
    local Tab = Instance.new("Frame")
    Tab.Name = Name
    Tab.BackgroundTransparency = 1
    Tab.Size = UDim2.new(1, 0, 0, 0)
    Tab.AutomaticSize = Enum.AutomaticSize.Y
    Tab.Visible = Visible or false
    Tab.Parent = Parent

    local Layout = Instance.new("UIListLayout")
    Layout.FillDirection = Enum.FillDirection.Vertical
    Layout.SortOrder = Enum.SortOrder.LayoutOrder
    Layout.Padding = UDim.new(0, 8)
    Layout.Parent = Tab
    return Tab
end

local function ToggleMode(Mode)
    UIModule.CurrentMode = Mode
    local GUI = UIModule.GUI
    if not GUI then return end
    if Mode == "close" then
        GUI.ScreenGui.Enabled = false
        UIModule.UIVisible = false
    elseif Mode == "minimize" then
        GUI.MainFrame.Size = UDim2.new(0, 500, 0, 80)
        GUI.ContentFrame.Visible = false
        GUI.TabContainer.Visible = false
    elseif Mode == "full" then
        GUI.MainFrame.Size = UDim2.new(0, 500, 0, 600)
        GUI.ContentFrame.Visible = true
        GUI.TabContainer.Visible = true
        GUI.ScreenGui.Enabled = true
        UIModule.UIVisible = true
    end
end

local function SwitchTab(TabName, TabContainer)
    local ContentFrame = TabContainer.Parent:FindFirstChild("ContentFrame")
    if not ContentFrame then return end

    for _, Tab in ipairs(ContentFrame:GetChildren()) do
        if Tab:IsA("Frame") then
            Tab.Visible = (Tab.Name == TabName .. "Tab")
        end
    end
    for _, Btn in ipairs(TabContainer:GetChildren()) do
        if Btn:IsA("TextButton") then
            Btn.BackgroundColor3 = (Btn.Name == TabName .. "Tab") and Theme.Primary or Theme.Secondary
        end
    end
end

-- ===================== TAB CONTENT BUILDERS =====================
local function CreateMainTabContent(Parent)
    local Tab = CreateTabFrame(Parent, "MainTab", true)

    CreateSectionLabel(Tab, "🎮 Local Player")
    CreateToggleButton(Tab, "WalkSpeed (35)", function(State)
        ConfigModule.Set("default", "PlayerSettings.WalkSpeedEnabled", State)
        ConfigModule.Set("default", "PlayerSettings.WalkSpeed", State and 35 or 16)
        if Humanoid then Humanoid.WalkSpeed = State and 35 or 16 end
    end)

    CreateToggleButton(Tab, "JumpPower (100)", function(State)
        ConfigModule.Set("default", "PlayerSettings.JumpPowerEnabled", State)
        ConfigModule.Set("default", "PlayerSettings.JumpPower", State and 100 or 50)
        if Humanoid then
            Humanoid.UseJumpPower = true
            Humanoid.JumpPower = State and 100 or 50
        end
    end)

    CreateToggleButton(Tab, "Freeze Position", function(State)
        ConfigModule.Set("default", "PlayerSettings.FreezePosition", State)
        if RootPart then RootPart.Anchored = State end
    end)

    CreateSectionLabel(Tab, "📍 Location & Recovery")
    CreateActionButton(Tab, "💾 Save Current Position", function()
        if RootPart then
            ConfigModule.SaveLocation("CustomSpot", RootPart.Position)
            ShowNotification("📍 Saved", "Current position saved!", 3)
        end
    end)

    CreateActionButton(Tab, "📤 Teleport to Saved Position", function()
        local Pos = ConfigModule.LoadLocation("CustomSpot")
        if Pos and RootPart then
            RootPart.CFrame = CFrame.new(Pos + Vector3.new(0, 3, 0))
            ShowNotification("📤 Teleported", "Moved to saved position!", 3)
        else
            ShowNotification("⚠️ Empty", "No saved position yet!", 3)
        end
    end)

    CreateActionButton(Tab, "🩹 Fix Stuck", function()
        if RootPart then
            RootPart.Anchored = false
            RootPart.CFrame = RootPart.CFrame + Vector3.new(0, 6, 0)
        end
    end)

    CreateSectionLabel(Tab, "🤖 Quick Automation")
    CreateToggleButton(Tab, "Auto Fishing", function(State)
        AutomationModule.FishingActive = State
    end)
    CreateToggleButton(Tab, "Auto Farming", function(State)
        AutomationModule.FarmingActive = State
    end)
    CreateToggleButton(Tab, "Auto Totems", function(State)
        AutomationModule.TotemActive = State
    end)
end

local function CreateAutomationTabContent(Parent)
    local Tab = CreateTabFrame(Parent, "AutomationTab", false)
    CreateSectionLabel(Tab, "🎣 Fishing Modes")

    for _, Mode in ipairs({ "Instant", "Legit", "Blatant" }) do
        CreateToggleButton(Tab, Mode .. " Mode", function(State)
            if State then
                AutomationModule.FishingMode = Mode
                AutomationModule.FishingActive = true
            else
                AutomationModule.FishingActive = false
            end
        end)
    end

    CreateToggleButton(Tab, "1 Second 5 Fish", function(State)
        AutomationModule.FishingConfig.OneSecondFiveFish = State
    end)
end

local function CreateQuestTabContent(Parent)
    local Tab = CreateTabFrame(Parent, "QuestTab", false)
    CreateSectionLabel(Tab, "📋 Quest Auto")

    local QuestMap = {
        { Label = "Lever Task", Key = "Lever" },
        { Label = "Ruin Task", Key = "Ruin" },
        { Label = "Ghostfinn Rod", Key = "Ghostfinn" },
        { Label = "Element Rod", Key = "Element" },
    }
    for _, Q in ipairs(QuestMap) do
        CreateToggleButton(Tab, Q.Label, function(State)
            AutomationModule.ActiveQuests[Q.Key] = State
        end)
    end
end

local function CreateShopTabContent(Parent)
    local Tab = CreateTabFrame(Parent, "ShopTab", false)
    CreateSectionLabel(Tab, "🛒 Shop Auto")

    CreateToggleButton(Tab, "Auto Buy Rod", function(State)
        AutomationModule.ShopToggles.BuyRod = State
        if State then
            local BuyRemote = FindRemote(RemoteHints.Buy)
            local Cfg = ConfigModule.Get("default")
            if BuyRemote then InvokeRemote(BuyRemote, Cfg.ShopSettings.TargetRod) end
        end
    end)

    CreateToggleButton(Tab, "Auto Buy Bobbers", function(State)
        AutomationModule.ShopToggles.BuyBobbers = State
        if State then
            local BuyRemote = FindRemote(RemoteHints.Buy)
            if BuyRemote then InvokeRemote(BuyRemote, "Bobber") end
        end
    end)

    CreateToggleButton(Tab, "Auto Sell Fish", function(State)
        AutomationModule.AutoSellActive = State
    end)

    CreateToggleButton(Tab, "Auto Weather", function(State)
        AutomationModule.AutoWeatherActive = State
    end)
end

local function CreatePremiumTabContent(Parent)
    local Tab = CreateTabFrame(Parent, "PremiumTab", false)
    CreateSectionLabel(Tab, "⭐ Premium Features")

    CreateTextBox(Tab, "Target Rod (e.g., Kings Rod)", function(Text)
        ConfigModule.Set("default", "ShopSettings.TargetRod", Text)
    end)

    CreateToggleButton(Tab, "MFS Mode", function(State)
        AutomationModule.MFSMode = State
        AutomationModule.FishingActive = State
    end)
end

local function CreateSettingsTabContent(Parent)
    local Tab = CreateTabFrame(Parent, "SettingsTab", false)
    CreateSectionLabel(Tab, "🔔 Discord Webhook")

    CreateTextBox(Tab, "https://discord.com/api/webhooks/...", function(Text)
        WebhookModule.SetWebhookURL(Text)
    end)

    CreateActionButton(Tab, "📨 Test Webhook", function()
        local Ok = WebhookModule.Send("✅ Fish It Test", "Webhook is working!", 3066993)
        ShowNotification(Ok and "✅ Sent" or "⚠️ Failed", Ok and "Test webhook sent!" or "Invalid URL or executor unsupported", 3)
    end)

    CreateSectionLabel(Tab, "⚙️ Performance & Config")

    CreateToggleButton(Tab, "Notifications", function(State)
        ConfigModule.Set("default", "PerformanceSettings.NotificationsEnabled", State)
    end)

    CreateToggleButton(Tab, "FPS Unlock", function(State)
        ConfigModule.Set("default", "PerformanceSettings.FPSUnlocked", State)
        if type(setfpscap) == "function" then
            setfpscap(State and 999 or 60)
        end
    end)

    CreateToggleButton(Tab, "Low Graphics", function(State)
        ConfigModule.Set("default", "PerformanceSettings.LowGraphics", State)
        pcall(function()
            Lighting.GlobalShadows = not State
            for _, Obj in ipairs(Workspace:GetDescendants()) do
                if Obj:IsA("ParticleEmitter") or Obj:IsA("Trail") or Obj:IsA("Beam") then
                    Obj.Enabled = not State
                end
            end
        end)
    end)

    CreateActionButton(Tab, "💾 Save Config", function()
        local Ok = ConfigModule.Save("default")
        ShowNotification(Ok and "✅ Saved" or "⚠️ Failed", Ok and "Config saved!" or "Failed to save config", 3)
    end)

    CreateActionButton(Tab, "🗑️ Reset Config", function()
        ConfigModule.Reset("default")
        ShowNotification("🗑️ Reset", "Config restored to default!", 3)
    end)
end

-- ===================== UI CREATION =====================
local function CreateUI()
    local UserGui = LocalPlayer:WaitForChild("PlayerGui", 5)
    if not UserGui then return nil end

    local ScreenGui = Instance.new("ScreenGui")
    ScreenGui.Name = "FishItGui"
    ScreenGui.ResetOnSpawn = false
    ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    ScreenGui.Parent = UserGui

    local MainFrame = Instance.new("Frame")
    MainFrame.Name = "MainFrame"
    MainFrame.BackgroundColor3 = Theme.Background
    MainFrame.BorderSizePixel = 0
    MainFrame.Size = UDim2.new(0, 500, 0, 600)
    MainFrame.Position = UDim2.new(0.5, -250, 0.5, -300)
    MainFrame.Parent = ScreenGui

    local UICorner = Instance.new("UICorner")
    UICorner.CornerRadius = UDim.new(0, 8)
    UICorner.Parent = MainFrame

    local Header = Instance.new("Frame")
    Header.BackgroundColor3 = Theme.Primary
    Header.BorderSizePixel = 0
    Header.Size = UDim2.new(1, 0, 0, 40)
    Header.Parent = MainFrame

    local HeaderCorner = Instance.new("UICorner")
    HeaderCorner.CornerRadius = UDim.new(0, 8)
    HeaderCorner.Parent = Header

    local Title = Instance.new("TextLabel")
    Title.Text = "🐟 FISH IT v" .. GameVersion
    Title.BackgroundTransparency = 1
    Title.TextColor3 = Theme.TextColor
    Title.TextSize = 14
    Title.Font = Enum.Font.GothamBold
    Title.Size = UDim2.new(0.7, 0, 1, 0)
    Title.Position = UDim2.new(0.02, 0, 0, 0)
    Title.TextXAlignment = Enum.TextXAlignment.Left
    Title.Parent = Header

    local ModeContainer = Instance.new("Frame")
    ModeContainer.BackgroundTransparency = 1
    ModeContainer.Size = UDim2.new(0.25, 0, 1, 0)
    ModeContainer.Position = UDim2.new(0.75, 0, 0, 0)
    ModeContainer.Parent = Header

    local MinButton = CreateHeaderButton(ModeContainer, "−", 0, Color3.fromRGB(149, 165, 166))
    local FullButton = CreateHeaderButton(ModeContainer, "⬜", 0.33, Theme.Success)
    local CloseButton = CreateHeaderButton(ModeContainer, "✕", 0.66, Theme.Danger)

    MinButton.MouseButton1Click:Connect(function() ToggleMode("minimize") end)
    FullButton.MouseButton1Click:Connect(function() ToggleMode("full") end)
    CloseButton.MouseButton1Click:Connect(function() ToggleMode("close") end)

    local TabContainer = Instance.new("Frame")
    TabContainer.Name = "TabContainer"
    TabContainer.BackgroundColor3 = Theme.Secondary
    TabContainer.BorderSizePixel = 0
    TabContainer.Size = UDim2.new(1, 0, 0, 35)
    TabContainer.Position = UDim2.new(0, 0, 0, 40)
    TabContainer.Parent = MainFrame

    local TabList = Instance.new("UIListLayout")
    TabList.FillDirection = Enum.FillDirection.Horizontal
    TabList.SortOrder = Enum.SortOrder.LayoutOrder
    TabList.Padding = UDim.new(0, 2)
    TabList.Parent = TabContainer

    local Tabs = { "Main", "Automation", "Quest", "Shop", "Premium", "Settings" }
    for i, TabName in ipairs(Tabs) do
        local TabButton = Instance.new("TextButton")
        TabButton.Name = TabName .. "Tab"
        TabButton.Text = TabName
        TabButton.BackgroundColor3 = i == 1 and Theme.Primary or Theme.Secondary
        TabButton.TextColor3 = Theme.TextColor
        TabButton.TextSize = 12
        TabButton.Font = Enum.Font.Gotham
        TabButton.Size = UDim2.new(1 / #Tabs, -2, 1, 0)
        TabButton.BorderSizePixel = 0
        TabButton.LayoutOrder = i
        TabButton.Parent = TabContainer

        TabButton.MouseButton1Click:Connect(function()
            SwitchTab(TabName, TabContainer)
        end)
    end

    local ContentFrame = Instance.new("ScrollingFrame")
    ContentFrame.Name = "ContentFrame"
    ContentFrame.BackgroundColor3 = Theme.Background
    ContentFrame.BorderSizePixel = 0
    ContentFrame.Size = UDim2.new(1, 0, 1, -75)
    ContentFrame.Position = UDim2.new(0, 0, 0, 75)
    ContentFrame.ScrollBarThickness = 8
    ContentFrame.ScrollBarImageColor3 = Theme.Primary
    ContentFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
    ContentFrame.Parent = MainFrame

    local ContentLayout = Instance.new("UIListLayout")
    ContentLayout.FillDirection = Enum.FillDirection.Vertical
    ContentLayout.SortOrder = Enum.SortOrder.LayoutOrder
    ContentLayout.Padding = UDim.new(0, 8)
    ContentLayout.Parent = ContentFrame

    local Padding = Instance.new("UIPadding")
    Padding.PaddingLeft = UDim.new(0, 10)
    Padding.PaddingRight = UDim.new(0, 10)
    Padding.PaddingTop = UDim.new(0, 10)
    Padding.PaddingBottom = UDim.new(0, 10)
    Padding.Parent = ContentFrame

    ContentLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        ContentFrame.CanvasSize = UDim2.new(0, 0, 0, ContentLayout.AbsoluteContentSize.Y + 20)
    end)

    CreateMainTabContent(ContentFrame)
    CreateAutomationTabContent(ContentFrame)
    CreateQuestTabContent(ContentFrame)
    CreateShopTabContent(ContentFrame)
    CreatePremiumTabContent(ContentFrame)
    CreateSettingsTabContent(ContentFrame)

    return {
        ScreenGui = ScreenGui,
        MainFrame = MainFrame,
        ContentFrame = ContentFrame,
        TabContainer = TabContainer,
    }
end

-- ===================== MAIN LOOP & INIT (CORRECT ORDER) =====================
local function UpdateScript()
    local Cfg = ConfigModule.Get("default")
    if Cfg.PlayerSettings.WalkSpeedEnabled and Humanoid then
        Humanoid.WalkSpeed = Cfg.PlayerSettings.WalkSpeed or 35
    end
    if Cfg.PlayerSettings.JumpPowerEnabled and Humanoid then
        Humanoid.UseJumpPower = true
        Humanoid.JumpPower = Cfg.PlayerSettings.JumpPower or 100
    end

    if AutomationModule.FishingActive then
        AutomationModule.UpdateFishing()
    end
    if AutomationModule.FarmingActive then
        if not AutomationModule.FishingActive then
            AutomationModule.FishingActive = true
        end
        AutomationModule.UpdateFishing()
        if CooldownReady("FarmSell", 10) then
            AutomationModule.AutoSell()
        end
    end
    if AutomationModule.TotemActive then
        AutomationModule.UpdateTotems()
    end
    if AutomationModule.AutoSellActive and CooldownReady("AutoSell", 5) then
        AutomationModule.AutoSell()
    end
    if AutomationModule.AutoWeatherActive and CooldownReady("Weather", 5) then
        local WeatherRemote = FindRemote(RemoteHints.Weather)
        if WeatherRemote then InvokeRemote(WeatherRemote, "Rain") end
    end

    for Key, Active in pairs(AutomationModule.ActiveQuests) do
        if Active and CooldownReady("Quest_" .. Key, 1.5) then
            AutomationModule.RunQuest(Key)
        end
    end
end

local function SetupConnections()
    LocalPlayer.CharacterAdded:Connect(function(NewCharacter)
        Character = NewCharacter
        Humanoid = Character:WaitForChild("Humanoid", 5)
        RootPart = Character:WaitForChild("HumanoidRootPart", 5)
    end)

    RunService.Heartbeat:Connect(function()
        if ScriptEnabled and Humanoid and Humanoid.Health > 0 then
            UpdateScript()
        end
    end)

    UserInputService.InputBegan:Connect(function(Input, GameProcessed)
        if GameProcessed then return end
        if Input.KeyCode == Enum.KeyCode.R and UIModule.GUI then
            UIModule.GUI.ScreenGui.Enabled = not UIModule.GUI.ScreenGui.Enabled
        end
    end)
end

local function Initialize()
    local Cfg = ConfigModule.Load("default")
    if Cfg and Cfg.WebhookSettings and Cfg.WebhookSettings.WebhookURL then
        WebhookModule.WebhookURL = Cfg.WebhookSettings.WebhookURL
    end

    UIModule.GUI = CreateUI()
    if UIModule.GUI then
        SetupConnections()
    end
end

task.wait(1)
local Success, Error = pcall(Initialize)
if Success then
    ShowNotification("✅ Script Ready", "Fish It v" .. GameVersion .. " Loaded Successfully!", 5)
else
    warn("❌ Script Error:", Error)
end
