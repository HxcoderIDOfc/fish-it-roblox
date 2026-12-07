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
    AutoFavoriteActive = false,
    AutoTradeActive = false,
    AutoAcceptTrade = false,
    TradeTargetPlayer = "",
    AutoEnchant1Active = false,
    AutoEnchant2Active = false,
    AutoBattlepassActive = false,
    MFSMode = false,
    SafeMode = true, -- Lynx-style anti-detect ON by default
    IsFishingBusy = false,
    FishingMode = "Instant",
    FishingConfig = {
        CompleteDelay = 0.85,
        CancelDelay = 0.25,
        OneSecondFiveFish = false,
    },
    SelectedWeathers = {}, -- Max 3 slots (Storm, Wind, Fog, Shiny, Treasure Hunt)
    MaxWeatherSlots = 3,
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
    Trade = { "Trade", "AcceptTrade", "SendTrade", "TradeRequest" },
    Favorite = { "Favorite", "ToggleFavorite", "LockItem" },
    Enchant = { "Enchant", "RollEnchant", "ApplyEnchant" },
    Battlepass = { "ClaimBattlepass", "Battlepass", "ClaimReward" },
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

local NetFolderCache = nil
local function GetSleitnickNetFolder()
    if NetFolderCache and NetFolderCache.Parent then
        return NetFolderCache
    end
    local Packages = ReplicatedStorage:FindFirstChild("Packages")
    if Packages then
        local Index = Packages:FindFirstChild("_Index")
        if Index then
            for _, Child in ipairs(Index:GetChildren()) do
                if string.find(string.lower(Child.Name), "sleitnick_net", 1, true) then
                    local Net = Child:FindFirstChild("net")
                    if Net then
                        NetFolderCache = Net
                        return Net
                    end
                end
            end
        end
        local DirectNet = Packages:FindFirstChild("Net")
        if DirectNet then
            NetFolderCache = DirectNet
            return DirectNet
        end
    end
    return nil
end

local function GetNetRemote(ExactName)
    local Net = GetSleitnickNetFolder()
    if Net then
        local Found = Net:FindFirstChild(ExactName)
        if Found then return Found end
    end
    return nil
end

local function FindRemote(HintList)
    local Net = GetSleitnickNetFolder()
    if Net then
        for _, Desc in ipairs(Net:GetChildren()) do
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

local function ClickGuiButton(Btn)
    if not Btn or not Btn:IsA("GuiButton") then return false end
    if type(firesignal) == "function" then
        pcall(firesignal, Btn.MouseButton1Click)
        pcall(firesignal, Btn.Activated)
        return true
    end
    if type(getconnections) == "function" then
        local Clicked = false
        for _, Conn in ipairs(getconnections(Btn.MouseButton1Click)) do
            pcall(function() Conn:Fire() end)
            Clicked = true
        end
        for _, Conn in ipairs(getconnections(Btn.Activated)) do
            pcall(function() Conn:Fire() end)
            Clicked = true
        end
        if Clicked then return true end
    end
    return false
end

local function EnsureRodEquipped()
    local EquipRemote = GetNetRemote("RE/EquipToolFromHotbar")
    if EquipRemote then
        InvokeRemote(EquipRemote, 1)
    end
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
    if Rod then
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
    end
    local CastRemote = FindRemote(RemoteHints.Cast)
    if CastRemote then InvokeRemote(CastRemote) end
end

local function HumanJitter(MinSec, MaxSec)
    return MinSec + (math.random() * (MaxSec - MinSec))
end

local function SmoothMoveTo(TargetCFrame)
    if not RootPart then return end
    if not AutomationModule.SafeMode then
        RootPart.CFrame = TargetCFrame
        return
    end
    local Dist = (TargetCFrame.Position - RootPart.Position).Magnitude
    if Dist < 8 then
        RootPart.CFrame = TargetCFrame
        return
    end
    local Duration = math.clamp(Dist / 75, 0.15, 2.5)
    local Tween = TweenService:Create(
        RootPart,
        TweenInfo.new(Duration, Enum.EasingStyle.Linear),
        { CFrame = TargetCFrame }
    )
    Tween:Play()
    Tween.Completed:Wait()
end

function AutomationModule.UpdateFishing()
    if not AutomationModule.FishingActive then return end

    if AutomationModule.SafeMode then
        if AutomationModule.IsFishingBusy then return end
        AutomationModule.IsFishingBusy = true
        task.spawn(function()
            local Ok = pcall(function()
                local Rod = EnsureRodEquipped()
                local ChargeRemote = GetNetRemote("RF/ChargeFishingRod")
                local MinigameRemote = GetNetRemote("RF/RequestFishingMinigameStarted")
                local CompleteRemote = GetNetRemote("RE/FishingCompleted")

                if ChargeRemote and MinigameRemote and CompleteRemote then
                    InvokeRemote(ChargeRemote, nil, nil, Workspace:GetServerTimeNow(), nil)
                    task.wait(HumanJitter(0.18, 0.35))
                    if not AutomationModule.FishingActive or not ScriptEnabled then return end
                    InvokeRemote(MinigameRemote, 0, 0)

                    local WaitSec = (AutomationModule.FishingMode == "Legit")
                        and HumanJitter(1.6, 2.6)
                        or HumanJitter(0.65, 1.15)
                    task.wait(WaitSec)
                    if not AutomationModule.FishingActive or not ScriptEnabled then return end
                    InvokeRemote(CompleteRemote)
                else
                    if Rod then TriggerRod(Rod) end
                    task.wait(HumanJitter(0.8, 1.4))
                    local CatchRemote = FindRemote(RemoteHints.Catch)
                    if CatchRemote then InvokeRemote(CatchRemote, true) end
                end
                task.wait(HumanJitter(0.25, 0.55))
            end)
            if not Ok then task.wait(0.5) end
            AutomationModule.IsFishingBusy = false
        end)
        return
    end

    local Delay = AutomationModule.FishingConfig.CompleteDelay or 0.1
    if AutomationModule.FishingMode == "Legit" then
        Delay = math.max(0.5, Delay)
    elseif AutomationModule.FishingMode == "Blatant" or AutomationModule.MFSMode then
        Delay = (AutomationModule.FishingConfig.OneSecondFiveFish or AutomationModule.MFSMode) and 0.2 or 0.05
    end

    if not CooldownReady("Fishing", Delay) then return end

    local Rod = EnsureRodEquipped()

    -- Fish It Sleitnick Net remotes
    local ChargeRemote = GetNetRemote("RF/ChargeFishingRod")
    local MinigameRemote = GetNetRemote("RF/RequestFishingMinigameStarted")
    local CompleteRemote = GetNetRemote("RE/FishingCompleted")

    local Repeats = (AutomationModule.FishingMode == "Blatant" or AutomationModule.MFSMode) and 3 or 1
    for _ = 1, Repeats do
        if ChargeRemote and MinigameRemote and CompleteRemote then
            InvokeRemote(ChargeRemote, nil, nil, Workspace:GetServerTimeNow(), nil)
            InvokeRemote(MinigameRemote, 0, 0)
            if AutomationModule.FishingMode ~= "Legit" then
                InvokeRemote(CompleteRemote)
            end
        else
            if not Rod then return end
            TriggerRod(Rod)
            if AutomationModule.FishingMode ~= "Legit" then
                local CatchRemote = FindRemote(RemoteHints.Catch)
                if CatchRemote then InvokeRemote(CatchRemote, true) end
            end
        end
    end
end

function AutomationModule.AutoSell()
    local SellAllRemote = GetNetRemote("RF/SellAllItems")
    if SellAllRemote then
        InvokeRemote(SellAllRemote)
        return
    end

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
                SmoothMoveTo(Item.CFrame + Vector3.new(0, 3, 0))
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
                SmoothMoveTo(Part.CFrame + Vector3.new(0, 3, 0))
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

function AutomationModule.AutoFavorite()
    if not CooldownReady("Favorite", 2.0) then return end
    local Backpack = LocalPlayer:FindFirstChild("Backpack")
    if not Backpack then return end
    local FavRemote = GetNetRemote("RE/FavoriteItem") or FindRemote(RemoteHints.Favorite)

    for _, Item in ipairs(Backpack:GetChildren()) do
        local Rarity = Item:GetAttribute("Rarity")
        if (Rarity == "Rare" or Rarity == "Legendary" or Rarity == "Mythical" or Rarity == "Secret") and not Item:GetAttribute("Favorited") then
            if FavRemote then
                InvokeRemote(FavRemote, Item)
            else
                Item:SetAttribute("Favorited", true)
            end
        end
    end
end

local function FindPlayerByQuery(Query)
    if not Query or Query == "" then return nil end
    local LowerQuery = string.lower(Query)
    for _, Plr in ipairs(Players:GetPlayers()) do
        if Plr ~= LocalPlayer then
            if string.find(string.lower(Plr.Name), LowerQuery, 1, true) or string.find(string.lower(Plr.DisplayName), LowerQuery, 1, true) then
                return Plr
            end
        end
    end
    return nil
end

local function TryAutoClickTradeAccept()
    local PlayerGui = LocalPlayer:FindFirstChild("PlayerGui")
    if not PlayerGui then return false end

    for _, Gui in ipairs(PlayerGui:GetChildren()) do
        if Gui:IsA("ScreenGui") and Gui.Enabled and Gui.Name ~= "FishItGui" then
            for _, Desc in ipairs(Gui:GetDescendants()) do
                if Desc:IsA("TextLabel") and Desc.Visible then
                    local Txt = string.lower(Desc.Text or "")
                    if string.find(Txt, "trade request", 1, true) or (string.find(Txt, "trade", 1, true) and string.find(Txt, "accept", 1, true)) then
                        local Container = Desc.Parent
                        if Container then
                            for _, Child in ipairs(Container:GetDescendants()) do
                                if Child:IsA("TextButton") and Child.Visible then
                                    local BtnTxt = string.lower(Child.Text or "")
                                    if BtnTxt == "yes" or BtnTxt == "accept" or BtnTxt == "ya" or BtnTxt == "terima" then
                                        if ClickGuiButton(Child) then
                                            return true
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return false
end

function AutomationModule.UpdateTrade()
    if AutomationModule.AutoAcceptTrade and CooldownReady("TradeAccept", 0.35) then
        local AcceptedGui = TryAutoClickTradeAccept()
        if not AcceptedGui then
            local AcceptRemote = GetNetRemote("RF/AcceptTrade") or GetNetRemote("RE/AcceptTrade")
            if AcceptRemote then InvokeRemote(AcceptRemote, true) end
        end
    end

    if AutomationModule.AutoTradeActive and CooldownReady("TradeSend", 1.5) then
        local Target = FindPlayerByQuery(AutomationModule.TradeTargetPlayer)
        if Target then
            -- Ensure an item is held if required by game
            local EquippedTool = Character and Character:FindFirstChildOfClass("Tool")
            if not EquippedTool then
                local Backpack = LocalPlayer:FindFirstChild("Backpack")
                if Backpack and Humanoid then
                    for _, Item in ipairs(Backpack:GetChildren()) do
                        if Item:IsA("Tool") and not (Item.Name:find("Rod") or Item.Name:find("rod")) then
                            pcall(function() Humanoid:EquipTool(Item) end)
                            EquippedTool = Item
                            break
                        end
                    end
                end
            end

            local InitTrade = GetNetRemote("RF/InitiateTrade")
            if InitTrade then
                local ItemUuid = EquippedTool and (EquippedTool:GetAttribute("UUID") or EquippedTool:GetAttribute("Id") or EquippedTool.Name)
                InvokeRemote(InitTrade, Target.UserId, ItemUuid)
            else
                local TradeRemote = FindRemote(RemoteHints.Trade)
                if TradeRemote then
                    InvokeRemote(TradeRemote, Target)
                end
            end
        end
    end
end

function AutomationModule.UpdateWeather()
    if not AutomationModule.AutoWeatherActive then return end
    if not CooldownReady("Weather", 5.0) then return end

    local WeatherRemote = GetNetRemote("RF/PurchaseWeatherEvent") or FindRemote(RemoteHints.Weather)
    if not WeatherRemote then return end

    local Count = 0
    for WeatherName, Selected in pairs(AutomationModule.SelectedWeathers) do
        if Selected then
            Count = Count + 1
            if Count <= AutomationModule.MaxWeatherSlots then
                InvokeRemote(WeatherRemote, WeatherName)
            end
        end
    end
end

-- ===================== INFINITE YIELD FE MODULE =====================
local TeleportService = game:GetService("TeleportService")
local VirtualUser = game:GetService("VirtualUser")

local IYModule = {
    Flying = false,
    FlySpeed = 50,
    Noclip = false,
    InfJump = false,
    ESPEnabled = false,
    Fullbright = false,
    AntiAFK = true,
    WalkSpeed = 16,
    WalkSpeedEnabled = false,
    JumpPower = 50,
    JumpPowerEnabled = false,
    Spectating = nil,
}

local FlyBV, FlyBG, FlyConn, NoclipConn, InfJumpConn, AntiAFKConn, ESPConn
local SavedLighting = nil
local ESPFolder = nil

function IYModule.StopFly()
    IYModule.Flying = false
    if FlyConn then pcall(function() FlyConn:Disconnect() end) FlyConn = nil end
    if FlyBV then pcall(function() FlyBV:Destroy() end) FlyBV = nil end
    if FlyBG then pcall(function() FlyBG:Destroy() end) FlyBG = nil end
    if Humanoid then pcall(function() Humanoid.PlatformStand = false end) end
end

function IYModule.StartFly(Speed)
    IYModule.StopFly()
    if Speed then IYModule.FlySpeed = Speed end
    if not RootPart or not Humanoid then return end
    IYModule.Flying = true

    FlyBG = Instance.new("BodyGyro")
    FlyBG.P = 9e4
    FlyBG.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
    FlyBG.CFrame = RootPart.CFrame
    FlyBG.Parent = RootPart

    FlyBV = Instance.new("BodyVelocity")
    FlyBV.Velocity = Vector3.zero
    FlyBV.MaxForce = Vector3.new(9e9, 9e9, 9e9)
    FlyBV.Parent = RootPart

    Humanoid.PlatformStand = true

    FlyConn = RunService.RenderStepped:Connect(function()
        if not IYModule.Flying or not RootPart or not Humanoid or Humanoid.Health <= 0 then
            IYModule.StopFly()
            return
        end
        local Cam = Workspace.CurrentCamera
        if not Cam then return end
        local MoveDir = Humanoid.MoveDirection
        if MoveDir.Magnitude > 0 then
            -- Camera-relative flight (works on both PC WASD & Mobile thumbstick)
            local Look = Cam.CFrame.LookVector
            local Right = Cam.CFrame.RightVector
            local FlatLook = Vector3.new(Look.X, 0, Look.Z)
            local FlatRight = Vector3.new(Right.X, 0, Right.Z)
            local ForwardAmt = FlatLook.Magnitude > 0 and MoveDir:Dot(FlatLook.Unit) or 0
            local RightAmt = FlatRight.Magnitude > 0 and MoveDir:Dot(FlatRight.Unit) or 0
            local Vel = (Look * ForwardAmt + Right * RightAmt)
            if Vel.Magnitude > 0 then
                FlyBV.Velocity = Vel.Unit * IYModule.FlySpeed
            else
                FlyBV.Velocity = Vector3.zero
            end
        else
            FlyBV.Velocity = Vector3.zero
        end
        FlyBG.CFrame = Cam.CFrame
    end)
end

function IYModule.SetNoclip(State)
    IYModule.Noclip = State
    if NoclipConn then pcall(function() NoclipConn:Disconnect() end) NoclipConn = nil end
    if State then
        NoclipConn = RunService.Stepped:Connect(function()
            if not IYModule.Noclip or not Character then return end
            for _, Part in ipairs(Character:GetDescendants()) do
                if Part:IsA("BasePart") and Part.CanCollide then
                    Part.CanCollide = false
                end
            end
        end)
    elseif Character then
        for _, Part in ipairs(Character:GetDescendants()) do
            if Part:IsA("BasePart") then
                Part.CanCollide = true
            end
        end
    end
end

function IYModule.SetInfJump(State)
    IYModule.InfJump = State
    if InfJumpConn then pcall(function() InfJumpConn:Disconnect() end) InfJumpConn = nil end
    if State then
        InfJumpConn = UserInputService.JumpRequest:Connect(function()
            if IYModule.InfJump and Humanoid then
                Humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
            end
        end)
    end
end

local function AddESPToPlayer(Plr)
    if Plr == LocalPlayer or not ESPFolder then return end
    local function Attach(Char)
        if not IYModule.ESPEnabled or not ESPFolder then return end
        local Head = Char:WaitForChild("Head", 5) or Char:FindFirstChild("HumanoidRootPart")
        if not Head then return end
        local Old = ESPFolder:FindFirstChild("ESP_" .. Plr.Name)
        if Old then Old:Destroy() end

        local BB = Instance.new("BillboardGui")
        BB.Name = "ESP_" .. Plr.Name
        BB.Adornee = Head
        BB.Size = UDim2.new(0, 140, 0, 36)
        BB.StudsOffset = Vector3.new(0, 2.5, 0)
        BB.AlwaysOnTop = true
        BB.Parent = ESPFolder

        local Lbl = Instance.new("TextLabel")
        Lbl.BackgroundTransparency = 1
        Lbl.Size = UDim2.new(1, 0, 1, 0)
        Lbl.TextColor3 = Plr.TeamColor and Plr.TeamColor.Color or Color3.fromRGB(255, 123, 28)
        Lbl.TextStrokeTransparency = 0.3
        Lbl.TextSize = 11
        Lbl.Font = Enum.Font.GothamBold
        Lbl.Text = Plr.DisplayName
        Lbl.Parent = BB

        local HL = Instance.new("Highlight")
        HL.FillColor = Color3.fromRGB(255, 123, 28)
        HL.FillTransparency = 0.75
        HL.OutlineColor = Color3.fromRGB(255, 255, 255)
        HL.Adornee = Char
        HL.Parent = BB
    end
    if Plr.Character then task.spawn(Attach, Plr.Character) end
    Plr.CharacterAdded:Connect(Attach)
end

function IYModule.SetESP(State)
    IYModule.ESPEnabled = State
    if ESPConn then pcall(function() ESPConn:Disconnect() end) ESPConn = nil end
    if ESPFolder then pcall(function() ESPFolder:Destroy() end) ESPFolder = nil end

    if State then
        ESPFolder = Instance.new("Folder")
        ESPFolder.Name = "IY_ESP"
        ESPFolder.Parent = LocalPlayer:FindFirstChild("PlayerGui")
        for _, Plr in ipairs(Players:GetPlayers()) do
            AddESPToPlayer(Plr)
        end
        ESPConn = Players.PlayerAdded:Connect(AddESPToPlayer)
    end
end

function IYModule.SetFullbright(State)
    IYModule.Fullbright = State
    if State then
        if not SavedLighting then
            SavedLighting = {
                Brightness = Lighting.Brightness,
                ClockTime = Lighting.ClockTime,
                FogEnd = Lighting.FogEnd,
                GlobalShadows = Lighting.GlobalShadows,
                Ambient = Lighting.Ambient,
            }
        end
        Lighting.Brightness = 2
        Lighting.ClockTime = 14
        Lighting.FogEnd = 100000
        Lighting.GlobalShadows = false
        Lighting.Ambient = Color3.fromRGB(200, 200, 200)
    elseif SavedLighting then
        Lighting.Brightness = SavedLighting.Brightness
        Lighting.ClockTime = SavedLighting.ClockTime
        Lighting.FogEnd = SavedLighting.FogEnd
        Lighting.GlobalShadows = SavedLighting.GlobalShadows
        Lighting.Ambient = SavedLighting.Ambient
    end
end

function IYModule.SetAntiAFK(State)
    IYModule.AntiAFK = State
    if AntiAFKConn then pcall(function() AntiAFKConn:Disconnect() end) AntiAFKConn = nil end
    if State then
        AntiAFKConn = LocalPlayer.Idled:Connect(function()
            pcall(function()
                VirtualUser:CaptureController()
                VirtualUser:ClickButton2(Vector2.new())
            end)
        end)
    end
end

function IYModule.GotoPlayer(Query)
    local Target = FindPlayerByQuery(Query)
    if Target and Target.Character and Target.Character:FindFirstChild("HumanoidRootPart") and RootPart then
        SmoothMoveTo(Target.Character.HumanoidRootPart.CFrame * CFrame.new(0, 2, 3))
        return true, Target.DisplayName
    end
    return false
end

function IYModule.SpectatePlayer(Query)
    local Cam = Workspace.CurrentCamera
    if not Cam then return false end
    if not Query or Query == "" or IYModule.Spectating == Query then
        IYModule.Spectating = nil
        if Humanoid then Cam.CameraSubject = Humanoid end
        return false, "Stopped"
    end
    local Target = FindPlayerByQuery(Query)
    if Target and Target.Character and Target.Character:FindFirstChildOfClass("Humanoid") then
        IYModule.Spectating = Query
        Cam.CameraSubject = Target.Character:FindFirstChildOfClass("Humanoid")
        return true, Target.DisplayName
    end
    return false
end

function IYModule.Rejoin()
    pcall(function()
        TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
    end)
end

function IYModule.ServerHop()
    local Ok, Raw = pcall(function()
        return game:HttpGet("https://games.roblox.com/v1/games/" .. tostring(game.PlaceId) .. "/servers/Public?sortOrder=Asc&limit=100")
    end)
    if not Ok or not Raw then return false end
    local DecOk, Data = pcall(function() return HttpService:JSONDecode(Raw) end)
    if DecOk and Data and Data.data then
        for _, Srv in ipairs(Data.data) do
            if Srv.id ~= game.JobId and Srv.playing < Srv.maxPlayers then
                TeleportService:TeleportToPlaceInstance(game.PlaceId, Srv.id, LocalPlayer)
                return true
            end
        end
    end
    return false
end

-- ===================== UI MODULE & HELPERS (LYNX-STYLE DARK UI) =====================
local TweenService = game:GetService("TweenService")
local UIModule = {}
UIModule.UIVisible = true
UIModule.CurrentMode = "full"
UIModule.CurrentTab = "Main"

local Theme = {
    Accent = Color3.fromRGB(255, 123, 28),      -- Lynx warm orange
    AccentDim = Color3.fromRGB(190, 88, 18),
    Background = Color3.fromRGB(18, 18, 22),    -- Deep obsidian
    Sidebar = Color3.fromRGB(23, 23, 29),       -- Sidebar dark
    Card = Color3.fromRGB(30, 30, 38),          -- Row card
    CardHover = Color3.fromRGB(38, 38, 48),
    Border = Color3.fromRGB(48, 48, 60),
    TextPrimary = Color3.fromRGB(242, 242, 247),
    TextMuted = Color3.fromRGB(145, 145, 160),
    ToggleOff = Color3.fromRGB(58, 58, 70),
    Danger = Color3.fromRGB(220, 68, 68),
}

local function AddStroke(Parent, Color, Thickness)
    local Stroke = Instance.new("UIStroke")
    Stroke.Color = Color or Theme.Border
    Stroke.Thickness = Thickness or 1
    Stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    Stroke.Parent = Parent
    return Stroke
end

local function AddCorner(Parent, Radius)
    local Corner = Instance.new("UICorner")
    Corner.CornerRadius = UDim.new(0, Radius or 8)
    Corner.Parent = Parent
    return Corner
end

local function CreateSectionLabel(Parent, Text)
    local Label = Instance.new("TextLabel")
    Label.Text = string.upper(Text)
    Label.BackgroundTransparency = 1
    Label.TextColor3 = Theme.Accent
    Label.TextSize = 11
    Label.Font = Enum.Font.GothamBold
    Label.Size = UDim2.new(1, 0, 0, 22)
    Label.TextXAlignment = Enum.TextXAlignment.Left
    Label.Parent = Parent
    return Label
end

local function CreateToggleButton(Parent, Label, Callback, Subtitle, DefaultState)
    local Card = Instance.new("Frame")
    Card.BackgroundColor3 = Theme.Card
    Card.BorderSizePixel = 0
    Card.Size = UDim2.new(1, 0, 0, Subtitle and 46 or 38)
    Card.Parent = Parent
    AddCorner(Card, 8)
    AddStroke(Card, Theme.Border, 1)

    local TitleLabel = Instance.new("TextLabel")
    TitleLabel.Text = Label
    TitleLabel.BackgroundTransparency = 1
    TitleLabel.TextColor3 = Theme.TextPrimary
    TitleLabel.TextSize = 12
    TitleLabel.Font = Enum.Font.GothamMedium
    TitleLabel.Size = UDim2.new(1, -64, 0, 18)
    TitleLabel.Position = UDim2.new(0, 12, 0, Subtitle and 6 or 10)
    TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
    TitleLabel.Parent = Card

    if Subtitle then
        local SubLabel = Instance.new("TextLabel")
        SubLabel.Text = Subtitle
        SubLabel.BackgroundTransparency = 1
        SubLabel.TextColor3 = Theme.TextMuted
        SubLabel.TextSize = 10
        SubLabel.Font = Enum.Font.Gotham
        SubLabel.Size = UDim2.new(1, -64, 0, 14)
        SubLabel.Position = UDim2.new(0, 12, 0, 25)
        SubLabel.TextXAlignment = Enum.TextXAlignment.Left
        SubLabel.Parent = Card
    end

    local State = DefaultState == true

    -- Pill switch
    local Switch = Instance.new("TextButton")
    Switch.Text = ""
    Switch.AutoButtonColor = false
    Switch.BackgroundColor3 = State and Theme.Accent or Theme.ToggleOff
    Switch.BorderSizePixel = 0
    Switch.Size = UDim2.new(0, 40, 0, 20)
    Switch.Position = UDim2.new(1, -50, 0.5, -10)
    Switch.Parent = Card
    AddCorner(Switch, 10)

    local Knob = Instance.new("Frame")
    Knob.BackgroundColor3 = Theme.TextPrimary
    Knob.BorderSizePixel = 0
    Knob.Size = UDim2.new(0, 14, 0, 14)
    Knob.Position = State and UDim2.new(1, -17, 0.5, -7) or UDim2.new(0, 3, 0.5, -7)
    Knob.Parent = Switch
    AddCorner(Knob, 7)

    Switch.MouseButton1Click:Connect(function()
        State = not State
        local TargetBg = State and Theme.Accent or Theme.ToggleOff
        local TargetPos = State and UDim2.new(1, -17, 0.5, -7) or UDim2.new(0, 3, 0.5, -7)
        pcall(function()
            TweenService:Create(Switch, TweenInfo.new(0.15, Enum.EasingStyle.Quad), { BackgroundColor3 = TargetBg }):Play()
            TweenService:Create(Knob, TweenInfo.new(0.15, Enum.EasingStyle.Quad), { Position = TargetPos }):Play()
        end)
        if Callback then
            pcall(Callback, State)
        end
    end)
    return Card
end

local function CreateActionButton(Parent, Label, Callback, IsAccent)
    local Btn = Instance.new("TextButton")
    Btn.Text = Label
    Btn.BackgroundColor3 = IsAccent and Theme.Accent or Theme.Card
    Btn.TextColor3 = Theme.TextPrimary
    Btn.TextSize = 12
    Btn.Font = Enum.Font.GothamBold
    Btn.Size = UDim2.new(1, 0, 0, 34)
    Btn.BorderSizePixel = 0
    Btn.Parent = Parent
    AddCorner(Btn, 8)
    if not IsAccent then
        AddStroke(Btn, Theme.Border, 1)
    end

    Btn.MouseButton1Click:Connect(function()
        if Callback then
            pcall(Callback)
        end
    end)
    return Btn
end

local function CreateTextBox(Parent, Placeholder, OnLost)
    local Box = Instance.new("TextBox")
    Box.BackgroundColor3 = Theme.Card
    Box.TextColor3 = Theme.TextPrimary
    Box.PlaceholderColor3 = Theme.TextMuted
    Box.PlaceholderText = Placeholder
    Box.Text = ""
    Box.ClearTextOnFocus = false
    Box.TextSize = 11
    Box.Font = Enum.Font.Gotham
    Box.TextXAlignment = Enum.TextXAlignment.Left
    Box.Size = UDim2.new(1, 0, 0, 34)
    Box.BorderSizePixel = 0
    Box.Parent = Parent
    AddCorner(Box, 8)
    AddStroke(Box, Theme.Border, 1)

    local Pad = Instance.new("UIPadding")
    Pad.PaddingLeft = UDim.new(0, 10)
    Pad.PaddingRight = UDim.new(0, 10)
    Pad.Parent = Box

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
    Layout.Padding = UDim.new(0, 7)
    Layout.Parent = Tab
    return Tab
end

local ActiveConnections = {}

local function UnloadScript()
    ScriptEnabled = false
    AutomationModule.FishingActive = false
    AutomationModule.FarmingActive = false
    AutomationModule.TotemActive = false
    AutomationModule.AutoSellActive = false
    AutomationModule.AutoWeatherActive = false
    AutomationModule.AutoFavoriteActive = false
    AutomationModule.AutoTradeActive = false
    AutomationModule.AutoAcceptTrade = false
    AutomationModule.AutoEnchant1Active = false
    AutomationModule.AutoEnchant2Active = false
    AutomationModule.AutoBattlepassActive = false
    AutomationModule.MFSMode = false
    for K in pairs(AutomationModule.ActiveQuests) do
        AutomationModule.ActiveQuests[K] = false
    end

    for _, Conn in ipairs(ActiveConnections) do
        pcall(function() Conn:Disconnect() end)
    end
    ActiveConnections = {}

    IYModule.StopFly()
    IYModule.SetNoclip(false)
    IYModule.SetInfJump(false)
    IYModule.SetESP(false)
    IYModule.SetFullbright(false)
    IYModule.SetAntiAFK(false)
    if Workspace.CurrentCamera and Humanoid then
        pcall(function() Workspace.CurrentCamera.CameraSubject = Humanoid end)
    end

    if UIModule.GUI and UIModule.GUI.ScreenGui then
        pcall(function() UIModule.GUI.ScreenGui:Destroy() end)
    end
    UIModule.GUI = nil
    UIModule.UIVisible = false
end

local function ToggleMode(Mode)
    UIModule.CurrentMode = Mode
    local GUI = UIModule.GUI
    if not GUI then return end
    if Mode == "close" then
        UnloadScript()
    elseif Mode == "minimize" then
        GUI.MainFrame.Visible = false
        GUI.FloatingBtn.Visible = true
        UIModule.UIVisible = false
    elseif Mode == "full" then
        GUI.MainFrame.Visible = true
        GUI.FloatingBtn.Visible = false
        GUI.ScreenGui.Enabled = true
        UIModule.UIVisible = true
    end
end

local function SwitchTab(TabName, Sidebar, ContentFrame)
    UIModule.CurrentTab = TabName
    for _, Tab in ipairs(ContentFrame:GetChildren()) do
        if Tab:IsA("Frame") then
            Tab.Visible = (Tab.Name == TabName .. "Tab")
        end
    end
    for _, Item in ipairs(Sidebar:GetChildren()) do
        if Item:IsA("TextButton") then
            local Active = (Item.Name == TabName .. "Btn")
            Item.BackgroundColor3 = Active and Theme.Card or Theme.Sidebar
            Item.TextColor3 = Active and Theme.TextPrimary or Theme.TextMuted
            local Bar = Item:FindFirstChild("ActiveBar")
            if Bar then
                Bar.Visible = Active
            end
        end
    end
    ContentFrame.CanvasPosition = Vector2.new(0, 0)
end

-- ===================== TAB CONTENT BUILDERS =====================
local function CreateMainTabContent(Parent)
    local Tab = CreateTabFrame(Parent, "MainTab", true)

    CreateSectionLabel(Tab, "Local Player (Infinite Yield)")
    CreateTextBox(Tab, "Custom WalkSpeed (default 50)", function(Text)
        local Num = tonumber(Text)
        if Num and Num > 0 then
            IYModule.WalkSpeed = Num
            ConfigModule.Set("default", "PlayerSettings.WalkSpeed", Num)
            if IYModule.WalkSpeedEnabled and Humanoid then Humanoid.WalkSpeed = Num end
        end
    end)

    CreateToggleButton(Tab, "WalkSpeed (IY)", function(State)
        IYModule.WalkSpeedEnabled = State
        local Spd = State and (tonumber(ConfigModule.Get("default").PlayerSettings.WalkSpeed) or 50) or 16
        if Spd == 16 and State then Spd = 50 end
        ConfigModule.Set("default", "PlayerSettings.WalkSpeedEnabled", State)
        ConfigModule.Set("default", "PlayerSettings.WalkSpeed", Spd)
        if Humanoid then Humanoid.WalkSpeed = Spd end
    end, "Enforced WalkSpeed (default 50)")

    CreateToggleButton(Tab, "JumpPower (IY)", function(State)
        IYModule.JumpPowerEnabled = State
        ConfigModule.Set("default", "PlayerSettings.JumpPowerEnabled", State)
        ConfigModule.Set("default", "PlayerSettings.JumpPower", State and 100 or 50)
        if Humanoid then
            Humanoid.UseJumpPower = true
            Humanoid.JumpPower = State and 100 or 50
        end
    end, "Set jump power to 100")

    CreateToggleButton(Tab, "Fly (IY)", function(State)
        if State then
            IYModule.StartFly(IYModule.FlySpeed)
        else
            IYModule.StopFly()
        end
    end, "Camera-relative flight (PC & Mobile)")

    CreateToggleButton(Tab, "Noclip (IY)", function(State)
        IYModule.SetNoclip(State)
    end, "Walk through walls & barriers")

    CreateToggleButton(Tab, "Infinite Jump (IY)", function(State)
        IYModule.SetInfJump(State)
    end)

    CreateToggleButton(Tab, "Freeze Position", function(State)
        ConfigModule.Set("default", "PlayerSettings.FreezePosition", State)
        if RootPart then RootPart.Anchored = State end
    end)

    CreateSectionLabel(Tab, "Location & Recovery")
    CreateActionButton(Tab, "💾 Save Current Position", function()
        if RootPart then
            ConfigModule.SaveLocation("CustomSpot", RootPart.Position)
            ShowNotification("📍 Saved", "Current position saved!", 3)
        end
    end)

    CreateActionButton(Tab, "📤 Teleport to Saved Spot", function()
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

    CreateSectionLabel(Tab, "Quick Automation")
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
    CreateSectionLabel(Tab, "Anti-Detect & Safety")

    CreateToggleButton(Tab, "🛡️ Safe Mode (Anti-Detect)", function(State)
        AutomationModule.SafeMode = State
    end, "Humanized jitter & smooth tween move (ON)", true)

    CreateSectionLabel(Tab, "Fishing Modes")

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
    end, "Fast cast & reel interval")

    CreateSectionLabel(Tab, "Farming & Enchants")
    CreateToggleButton(Tab, "Auto Favorite (Rare+)", function(State)
        AutomationModule.AutoFavoriteActive = State
    end, "Protect Rare/Legendary/Mythical/Secret")

    CreateToggleButton(Tab, "Auto Enchant 1", function(State)
        AutomationModule.AutoEnchant1Active = State
    end)

    CreateToggleButton(Tab, "Auto Enchant 2", function(State)
        AutomationModule.AutoEnchant2Active = State
    end)

    CreateToggleButton(Tab, "Auto Claim Battlepass", function(State)
        AutomationModule.AutoBattlepassActive = State
    end)
end

local function CreateTradeTabContent(Parent)
    local Tab = CreateTabFrame(Parent, "TradeTab", false)
    CreateSectionLabel(Tab, "Player Trade")

    local PlayerList = {}
    local PlayerIdx = 0
    local SelectBtn = CreateActionButton(Tab, "👤 Select Player: (None)", function() end)

    local function RefreshPlayers()
        PlayerList = {}
        for _, Plr in ipairs(Players:GetPlayers()) do
            if Plr ~= LocalPlayer then
                table.insert(PlayerList, Plr)
            end
        end
        if #PlayerList == 0 then
            PlayerIdx = 0
            AutomationModule.TradeTargetPlayer = ""
            SelectBtn.Text = "👤 Select Player: (No other players)"
        else
            PlayerIdx = ((PlayerIdx - 1) % #PlayerList) + 1
            local Picked = PlayerList[PlayerIdx]
            AutomationModule.TradeTargetPlayer = Picked.Name
            SelectBtn.Text = "👤 Target: " .. Picked.DisplayName .. " (@" .. Picked.Name .. ")"
        end
    end

    SelectBtn.MouseButton1Click:Connect(function()
        if #PlayerList == 0 then
            RefreshPlayers()
        else
            PlayerIdx = (PlayerIdx % #PlayerList) + 1
            local Picked = PlayerList[PlayerIdx]
            AutomationModule.TradeTargetPlayer = Picked.Name
            SelectBtn.Text = "👤 Target: " .. Picked.DisplayName .. " (@" .. Picked.Name .. ")"
        end
    end)

    CreateActionButton(Tab, "🔄 Refresh Player List", function()
        RefreshPlayers()
        ShowNotification("🔄 Players", "Found " .. tostring(#PlayerList) .. " player(s)", 2)
    end)

    CreateTextBox(Tab, "Or type username / display name...", function(Text)
        AutomationModule.TradeTargetPlayer = Text
        if Text ~= "" then
            SelectBtn.Text = "👤 Target: " .. Text
        end
    end)

    CreateToggleButton(Tab, "Auto Send Trade", function(State)
        AutomationModule.AutoTradeActive = State
    end, "Send trade request to selected player")

    CreateToggleButton(Tab, "Auto Accept Trade", function(State)
        AutomationModule.AutoAcceptTrade = State
    end, "Auto-click Yes on incoming trade popup")

    CreateSectionLabel(Tab, "Player Actions (IY)")
    CreateActionButton(Tab, "🚀 Goto Selected Player", function()
        local Ok, Name = IYModule.GotoPlayer(AutomationModule.TradeTargetPlayer)
        ShowNotification(Ok and "🚀 Teleported" or "⚠️ Not Found", Ok and ("Teleported to " .. tostring(Name)) or "Select a valid player first!", 2)
    end)

    CreateActionButton(Tab, "👁️ Spectate / Unspectate", function()
        local Ok, Info = IYModule.SpectatePlayer(AutomationModule.TradeTargetPlayer)
        if Ok then
            ShowNotification("👁️ Spectating", "Watching " .. tostring(Info), 2)
        else
            ShowNotification("👁️ Spectate", Info == "Stopped" and "Returned camera to you" or "Select a valid player first!", 2)
        end
    end)

    CreateSectionLabel(Tab, "Trade Safety")
    CreateToggleButton(Tab, "Auto Favorite Rare+", function(State)
        AutomationModule.AutoFavoriteActive = State
    end, "Keep rare fish locked during farming")
end

local function CreateToolsTabContent(Parent)
    local Tab = CreateTabFrame(Parent, "ToolsTab", false)
    CreateSectionLabel(Tab, "Infinite Yield Visuals & Utility")

    CreateToggleButton(Tab, "Player ESP (IY)", function(State)
        IYModule.SetESP(State)
    end, "Show player names & highlights")

    CreateToggleButton(Tab, "Fullbright (IY)", function(State)
        IYModule.SetFullbright(State)
    end, "Remove darkness & fog")

    CreateToggleButton(Tab, "Anti-AFK (IY)", function(State)
        IYModule.SetAntiAFK(State)
    end, "Prevent 20-min idle kick")

    CreateTextBox(Tab, "Fly Speed (default 50)", function(Text)
        local Num = tonumber(Text)
        if Num and Num > 0 then
            IYModule.FlySpeed = Num
        end
    end)

    CreateSectionLabel(Tab, "Server & Character")
    CreateActionButton(Tab, "🔄 Rejoin Server (IY)", function()
        IYModule.Rejoin()
    end)

    CreateActionButton(Tab, "🌐 Server Hop (IY)", function()
        ShowNotification("🌐 Server Hop", "Finding another server...", 2)
        if not IYModule.ServerHop() then
            ShowNotification("⚠️ Failed", "No available server found", 3)
        end
    end)

    CreateActionButton(Tab, "💀 Respawn Character", function()
        if Humanoid then Humanoid.Health = 0 end
    end)
end

local function CreateQuestTabContent(Parent)
    local Tab = CreateTabFrame(Parent, "QuestTab", false)
    CreateSectionLabel(Tab, "Quest Automation")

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
    CreateSectionLabel(Tab, "Shop & Sell")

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
    end, "Auto sell non-favorited fish")

    CreateActionButton(Tab, "💎 Auto Sell Enchant Stone", function()
        local Backpack = LocalPlayer:FindFirstChild("Backpack")
        local SellRemote = FindRemote(RemoteHints.Sell)
        if Backpack and SellRemote then
            for _, Item in ipairs(Backpack:GetChildren()) do
                if Item.Name:find("Enchant Stone") and not Item:GetAttribute("Favorited") then
                    InvokeRemote(SellRemote, Item)
                end
            end
        end
    end)

    CreateActionButton(Tab, "🧳 Buy Traveling Merchant", function()
        AutomationModule.RunQuest("Merchant")
    end)

    CreateActionButton(Tab, "🎟️ Buy Tix Shop", function()
        AutomationModule.RunQuest("Tix")
    end)

    CreateSectionLabel(Tab, "Weather Machine (Max 3 Slots)")

    local WeatherList = {
        { Label = "Storm (Badai)", Key = "Storm" },
        { Label = "Wind (Angin)", Key = "Wind" },
        { Label = "Fog (Kabut)", Key = "Fog" },
        { Label = "Shiny (Bersinar)", Key = "Shiny" },
        { Label = "Treasure Hunt", Key = "Treasure Hunt" },
    }
    for _, W in ipairs(WeatherList) do
        CreateToggleButton(Tab, "Slot: " .. W.Label, function(State)
            if State then
                local ActiveCount = 0
                for _, V in pairs(AutomationModule.SelectedWeathers) do
                    if V then ActiveCount = ActiveCount + 1 end
                end
                if ActiveCount >= AutomationModule.MaxWeatherSlots then
                    ShowNotification("⚠️ Max 3 Slots", "Weather Machine maksimal 3 slot!", 3)
                    AutomationModule.SelectedWeathers[W.Key] = false
                    return
                end
            end
            AutomationModule.SelectedWeathers[W.Key] = State
        end)
    end

    CreateToggleButton(Tab, "Auto Weather (Selected)", function(State)
        AutomationModule.AutoWeatherActive = State
    end, "Aktifkan maksimal 3 cuaca terpilih")
end

local function CreatePremiumTabContent(Parent)
    local Tab = CreateTabFrame(Parent, "PremiumTab", false)
    CreateSectionLabel(Tab, "Premium & Target")

    CreateTextBox(Tab, "Target Rod (e.g., Kings Rod)", function(Text)
        ConfigModule.Set("default", "ShopSettings.TargetRod", Text)
    end)

    CreateToggleButton(Tab, "MFS Mode", function(State)
        AutomationModule.MFSMode = State
        AutomationModule.FishingActive = State
    end, "Multi-Fish Sync aggressive mode")
end

local function CreateSettingsTabContent(Parent)
    local Tab = CreateTabFrame(Parent, "SettingsTab", false)
    CreateSectionLabel(Tab, "Discord Webhook")

    CreateTextBox(Tab, "https://discord.com/api/webhooks/...", function(Text)
        WebhookModule.SetWebhookURL(Text)
    end)

    CreateActionButton(Tab, "📨 Test Webhook", function()
        local Ok = WebhookModule.Send("✅ Fish It Test", "Webhook is working!", 16743196)
        ShowNotification(Ok and "✅ Sent" or "⚠️ Failed", Ok and "Test webhook sent!" or "Invalid URL or executor unsupported", 3)
    end, true)

    CreateSectionLabel(Tab, "Performance & Config")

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
local function MakeDraggable(DragHandle, TargetFrame)
    local Dragging = false
    local DragStart, StartPos
    DragHandle.InputBegan:Connect(function(Input)
        if Input.UserInputType == Enum.UserInputType.MouseButton1 or Input.UserInputType == Enum.UserInputType.Touch then
            Dragging = true
            DragStart = Input.Position
            StartPos = TargetFrame.Position
            Input.Changed:Connect(function()
                if Input.UserInputState == Enum.UserInputState.End then
                    Dragging = false
                end
            end)
        end
    end)
    UserInputService.InputChanged:Connect(function(Input)
        if Dragging and (Input.UserInputType == Enum.UserInputType.MouseMovement or Input.UserInputType == Enum.UserInputType.Touch) then
            local Delta = Input.Position - DragStart
            TargetFrame.Position = UDim2.new(StartPos.X.Scale, StartPos.X.Offset + Delta.X, StartPos.Y.Scale, StartPos.Y.Offset + Delta.Y)
        end
    end)
end

local function GetStealthGuiParent()
    if type(gethui) == "function" then
        local Ok, Hui = pcall(gethui)
        if Ok and Hui then return Hui end
    end
    local CoreOk, CoreGui = pcall(function() return game:GetService("CoreGui") end)
    if CoreOk and CoreGui then
        local TestOk = pcall(function() local _ = CoreGui.Name end)
        if TestOk then return CoreGui end
    end
    return LocalPlayer:WaitForChild("PlayerGui", 5)
end

local function CreateUI()
    local GuiParent = GetStealthGuiParent()
    if not GuiParent then return nil end

    -- Remove previous instance if re-executed
    if _G.__FishItGuiRef and _G.__FishItGuiRef.Parent then
        pcall(function() _G.__FishItGuiRef:Destroy() end)
    end
    local UserGui = LocalPlayer:FindFirstChild("PlayerGui")
    if UserGui then
        local Old = UserGui:FindFirstChild("FishItGui")
        if Old then Old:Destroy() end
    end

    local ScreenGui = Instance.new("ScreenGui")
    ScreenGui.Name = "RobloxSystemOverlay_" .. tostring(math.random(1000, 9999))
    ScreenGui.ResetOnSpawn = false
    ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    ScreenGui.Parent = GuiParent
    _G.__FishItGuiRef = ScreenGui

    -- Responsive size for both Desktop & Mobile/Cloud Phone
    local Camera = Workspace.CurrentCamera
    local Viewport = Camera and Camera.ViewportSize or Vector2.new(800, 600)
    local Width = math.clamp(math.floor(Viewport.X * 0.72), 380, 540)
    local Height = math.clamp(math.floor(Viewport.Y * 0.78), 260, 360)

    local MainFrame = Instance.new("Frame")
    MainFrame.Name = "MainFrame"
    MainFrame.BackgroundColor3 = Theme.Background
    MainFrame.BorderSizePixel = 0
    MainFrame.Size = UDim2.new(0, Width, 0, Height)
    MainFrame.Position = UDim2.new(0.5, -math.floor(Width / 2), 0.5, -math.floor(Height / 2))
    MainFrame.ClipsDescendants = true
    MainFrame.Parent = ScreenGui
    AddCorner(MainFrame, 10)
    AddStroke(MainFrame, Theme.Border, 1.2)

    -- Header Bar
    local Header = Instance.new("Frame")
    Header.Name = "Header"
    Header.BackgroundColor3 = Theme.Sidebar
    Header.BorderSizePixel = 0
    Header.Size = UDim2.new(1, 0, 0, 36)
    Header.Parent = MainFrame

    local HeaderLine = Instance.new("Frame")
    HeaderLine.BackgroundColor3 = Theme.Border
    HeaderLine.BorderSizePixel = 0
    HeaderLine.Size = UDim2.new(1, 0, 0, 1)
    HeaderLine.Position = UDim2.new(0, 0, 1, -1)
    HeaderLine.Parent = Header

    local Title = Instance.new("TextLabel")
    Title.Text = "🐟  FISH IT"
    Title.BackgroundTransparency = 1
    Title.TextColor3 = Theme.TextPrimary
    Title.TextSize = 13
    Title.Font = Enum.Font.GothamBold
    Title.Size = UDim2.new(0, 110, 1, 0)
    Title.Position = UDim2.new(0, 12, 0, 0)
    Title.TextXAlignment = Enum.TextXAlignment.Left
    Title.Parent = Header

    local VersionBadge = Instance.new("TextLabel")
    VersionBadge.Text = "v" .. GameVersion
    VersionBadge.BackgroundColor3 = Theme.Card
    VersionBadge.TextColor3 = Theme.Accent
    VersionBadge.TextSize = 10
    VersionBadge.Font = Enum.Font.GothamBold
    VersionBadge.Size = UDim2.new(0, 44, 0, 18)
    VersionBadge.Position = UDim2.new(0, 96, 0.5, -9)
    VersionBadge.BorderSizePixel = 0
    VersionBadge.Parent = Header
    AddCorner(VersionBadge, 5)

    local SearchBox = Instance.new("TextBox")
    SearchBox.Name = "SearchBox"
    SearchBox.BackgroundColor3 = Theme.Card
    SearchBox.TextColor3 = Theme.TextPrimary
    SearchBox.PlaceholderColor3 = Theme.TextMuted
    SearchBox.PlaceholderText = "🔍 Search..."
    SearchBox.Text = ""
    SearchBox.ClearTextOnFocus = false
    SearchBox.TextSize = 11
    SearchBox.Font = Enum.Font.Gotham
    SearchBox.TextXAlignment = Enum.TextXAlignment.Left
    SearchBox.Size = UDim2.new(0, 140, 0, 24)
    SearchBox.Position = UDim2.new(1, -210, 0.5, -12)
    SearchBox.BorderSizePixel = 0
    SearchBox.Parent = Header
    AddCorner(SearchBox, 6)
    AddStroke(SearchBox, Theme.Border, 1)

    local SearchPad = Instance.new("UIPadding")
    SearchPad.PaddingLeft = UDim.new(0, 8)
    SearchPad.PaddingRight = UDim.new(0, 8)
    SearchPad.Parent = SearchBox

    SearchBox:GetPropertyChangedSignal("Text"):Connect(function()
        local Query = string.lower(SearchBox.Text or "")
        local ContentFrame = MainFrame:FindFirstChild("ContentFrame")
        if not ContentFrame then return end
        for _, Tab in ipairs(ContentFrame:GetChildren()) do
            if Tab:IsA("Frame") and Tab.Visible then
                for _, Item in ipairs(Tab:GetChildren()) do
                    if Item:IsA("GuiObject") then
                        if Query == "" then
                            Item.Visible = true
                        else
                            local Match = false
                            if Item:IsA("TextButton") or Item:IsA("TextLabel") then
                                Match = string.find(string.lower(Item.Text or ""), Query, 1, true) ~= nil
                            else
                                for _, Sub in ipairs(Item:GetDescendants()) do
                                    if (Sub:IsA("TextLabel") or Sub:IsA("TextButton")) and string.find(string.lower(Sub.Text or ""), Query, 1, true) then
                                        Match = true
                                        break
                                    end
                                end
                            end
                            Item.Visible = Match
                        end
                    end
                end
            end
        end
    end)

    local MinBtn = Instance.new("TextButton")
    MinBtn.Text = "—"
    MinBtn.BackgroundColor3 = Theme.Card
    MinBtn.TextColor3 = Theme.TextPrimary
    MinBtn.TextSize = 12
    MinBtn.Font = Enum.Font.GothamBold
    MinBtn.Size = UDim2.new(0, 26, 0, 24)
    MinBtn.Position = UDim2.new(1, -62, 0.5, -12)
    MinBtn.BorderSizePixel = 0
    MinBtn.Parent = Header
    AddCorner(MinBtn, 6)

    local CloseBtn = Instance.new("TextButton")
    CloseBtn.Text = "✕"
    CloseBtn.BackgroundColor3 = Theme.Danger
    CloseBtn.TextColor3 = Theme.TextPrimary
    CloseBtn.TextSize = 12
    CloseBtn.Font = Enum.Font.GothamBold
    CloseBtn.Size = UDim2.new(0, 26, 0, 24)
    CloseBtn.Position = UDim2.new(1, -32, 0.5, -12)
    CloseBtn.BorderSizePixel = 0
    CloseBtn.Parent = Header
    AddCorner(CloseBtn, 6)

    MinBtn.MouseButton1Click:Connect(function() ToggleMode("minimize") end)
    CloseBtn.MouseButton1Click:Connect(function() ToggleMode("close") end)
    MakeDraggable(Header, MainFrame)

    -- Left Sidebar
    local SidebarWidth = 124
    local Sidebar = Instance.new("ScrollingFrame")
    Sidebar.Name = "Sidebar"
    Sidebar.BackgroundColor3 = Theme.Sidebar
    Sidebar.BorderSizePixel = 0
    Sidebar.Size = UDim2.new(0, SidebarWidth, 1, -36)
    Sidebar.Position = UDim2.new(0, 0, 0, 36)
    Sidebar.ScrollBarThickness = 0
    Sidebar.CanvasSize = UDim2.new(0, 0, 0, 0)
    Sidebar.AutomaticCanvasSize = Enum.AutomaticSize.Y
    Sidebar.Parent = MainFrame

    local SidebarLine = Instance.new("Frame")
    SidebarLine.BackgroundColor3 = Theme.Border
    SidebarLine.BorderSizePixel = 0
    SidebarLine.Size = UDim2.new(0, 1, 1, -36)
    SidebarLine.Position = UDim2.new(0, SidebarWidth, 0, 36)
    SidebarLine.Parent = MainFrame

    local SideLayout = Instance.new("UIListLayout")
    SideLayout.FillDirection = Enum.FillDirection.Vertical
    SideLayout.SortOrder = Enum.SortOrder.LayoutOrder
    SideLayout.Padding = UDim.new(0, 4)
    SideLayout.Parent = Sidebar

    local SidePad = Instance.new("UIPadding")
    SidePad.PaddingTop = UDim.new(0, 8)
    SidePad.PaddingLeft = UDim.new(0, 6)
    SidePad.PaddingRight = UDim.new(0, 6)
    SidePad.Parent = Sidebar

    -- Right Content Area
    local ContentFrame = Instance.new("ScrollingFrame")
    ContentFrame.Name = "ContentFrame"
    ContentFrame.BackgroundColor3 = Theme.Background
    ContentFrame.BorderSizePixel = 0
    ContentFrame.Size = UDim2.new(1, -(SidebarWidth + 1), 1, -36)
    ContentFrame.Position = UDim2.new(0, SidebarWidth + 1, 0, 36)
    ContentFrame.ScrollBarThickness = 4
    ContentFrame.ScrollBarImageColor3 = Theme.Accent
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

    local Tabs = {
        { Name = "Main", Icon = "🏠" },
        { Name = "Automation", Icon = "🤖" },
        { Name = "Trade", Icon = "🔄" },
        { Name = "Quest", Icon = "📋" },
        { Name = "Shop", Icon = "🛒" },
        { Name = "Tools", Icon = "🛠️" },
        { Name = "Premium", Icon = "⭐" },
        { Name = "Settings", Icon = "⚙️" },
    }
    for i, TabInfo in ipairs(Tabs) do
        local IsFirst = (i == 1)
        local TabBtn = Instance.new("TextButton")
        TabBtn.Name = TabInfo.Name .. "Btn"
        TabBtn.Text = "  " .. TabInfo.Icon .. "  " .. TabInfo.Name
        TabBtn.BackgroundColor3 = IsFirst and Theme.Card or Theme.Sidebar
        TabBtn.TextColor3 = IsFirst and Theme.TextPrimary or Theme.TextMuted
        TabBtn.TextSize = 11
        TabBtn.Font = Enum.Font.GothamBold
        TabBtn.TextXAlignment = Enum.TextXAlignment.Left
        TabBtn.Size = UDim2.new(1, 0, 0, 32)
        TabBtn.BorderSizePixel = 0
        TabBtn.LayoutOrder = i
        TabBtn.AutoButtonColor = false
        TabBtn.Parent = Sidebar
        AddCorner(TabBtn, 6)

        local ActiveBar = Instance.new("Frame")
        ActiveBar.Name = "ActiveBar"
        ActiveBar.BackgroundColor3 = Theme.Accent
        ActiveBar.BorderSizePixel = 0
        ActiveBar.Size = UDim2.new(0, 3, 0.6, 0)
        ActiveBar.Position = UDim2.new(0, 0, 0.2, 0)
        ActiveBar.Visible = IsFirst
        ActiveBar.Parent = TabBtn
        AddCorner(ActiveBar, 2)

        TabBtn.MouseButton1Click:Connect(function()
            SwitchTab(TabInfo.Name, Sidebar, ContentFrame)
        end)
    end

    CreateMainTabContent(ContentFrame)
    CreateAutomationTabContent(ContentFrame)
    CreateTradeTabContent(ContentFrame)
    CreateQuestTabContent(ContentFrame)
    CreateShopTabContent(ContentFrame)
    CreateToolsTabContent(ContentFrame)
    CreatePremiumTabContent(ContentFrame)
    CreateSettingsTabContent(ContentFrame)

    -- Floating reopen pill for mobile/minimized state
    local FloatingBtn = Instance.new("TextButton")
    FloatingBtn.Name = "FloatingReopen"
    FloatingBtn.Text = "🐟 Fish It"
    FloatingBtn.BackgroundColor3 = Theme.Sidebar
    FloatingBtn.TextColor3 = Theme.Accent
    FloatingBtn.TextSize = 12
    FloatingBtn.Font = Enum.Font.GothamBold
    FloatingBtn.Size = UDim2.new(0, 92, 0, 32)
    FloatingBtn.Position = UDim2.new(0, 14, 0.5, -16)
    FloatingBtn.Visible = false
    FloatingBtn.BorderSizePixel = 0
    FloatingBtn.Parent = ScreenGui
    AddCorner(FloatingBtn, 16)
    AddStroke(FloatingBtn, Theme.Accent, 1.5)
    MakeDraggable(FloatingBtn, FloatingBtn)
    FloatingBtn.MouseButton1Click:Connect(function()
        ToggleMode("full")
    end)

    return {
        ScreenGui = ScreenGui,
        MainFrame = MainFrame,
        ContentFrame = ContentFrame,
        Sidebar = Sidebar,
        FloatingBtn = FloatingBtn,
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
    if AutomationModule.AutoFavoriteActive then
        AutomationModule.AutoFavorite()
    end
    if AutomationModule.AutoTradeActive or AutomationModule.AutoAcceptTrade then
        AutomationModule.UpdateTrade()
    end
    if AutomationModule.AutoEnchant1Active and CooldownReady("Enchant1", 1.5) then
        local EnchantRemote = FindRemote(RemoteHints.Enchant)
        if EnchantRemote then InvokeRemote(EnchantRemote, 1) end
    end
    if AutomationModule.AutoEnchant2Active and CooldownReady("Enchant2", 1.5) then
        local EnchantRemote = FindRemote(RemoteHints.Enchant)
        if EnchantRemote then InvokeRemote(EnchantRemote, 2) end
    end
    if AutomationModule.AutoBattlepassActive and CooldownReady("Battlepass", 5) then
        local BpRemote = FindRemote(RemoteHints.Battlepass)
        if BpRemote then InvokeRemote(BpRemote, "ClaimAll") end
    end
    if AutomationModule.AutoWeatherActive then
        AutomationModule.UpdateWeather()
    end

    for Key, Active in pairs(AutomationModule.ActiveQuests) do
        if Active and CooldownReady("Quest_" .. Key, 1.5) then
            AutomationModule.RunQuest(Key)
        end
    end
end

local function SetupConnections()
    table.insert(ActiveConnections, LocalPlayer.CharacterAdded:Connect(function(NewCharacter)
        Character = NewCharacter
        Humanoid = Character:WaitForChild("Humanoid", 5)
        RootPart = Character:WaitForChild("HumanoidRootPart", 5)
    end))

    table.insert(ActiveConnections, RunService.Heartbeat:Connect(function()
        if ScriptEnabled and Humanoid and Humanoid.Health > 0 then
            UpdateScript()
        end
    end))

    table.insert(ActiveConnections, UserInputService.InputBegan:Connect(function(Input, GameProcessed)
        if GameProcessed then return end
        if Input.KeyCode == Enum.KeyCode.R and UIModule.GUI then
            ToggleMode(UIModule.UIVisible and "minimize" or "full")
        end
    end))
end

local function Initialize()
    local Cfg = ConfigModule.Load("default")
    if Cfg and Cfg.WebhookSettings and Cfg.WebhookSettings.WebhookURL then
        WebhookModule.WebhookURL = Cfg.WebhookSettings.WebhookURL
    end

    UIModule.GUI = CreateUI()
    if UIModule.GUI then
        SetupConnections()
        IYModule.SetAntiAFK(true)
    end
end

task.wait(1)
local Success, Error = pcall(Initialize)
if Success then
    ShowNotification("✅ Script Ready", "Fish It v" .. GameVersion .. " Loaded Successfully!", 5)
else
    warn("❌ Script Error:", Error)
end
