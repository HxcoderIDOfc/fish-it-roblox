--[[ 
    Automation Module - Fish It Script
    Handle all automation features with non-blocking cooldowns
]]

local AutomationModule = {}
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer

-- Module State
AutomationModule.FishingActive = false
AutomationModule.FarmingActive = false
AutomationModule.TotemActive = false
AutomationModule.TradeActive = false
AutomationModule.QuestActive = false
AutomationModule.AutoFavoriteActive = false
AutomationModule.AutoSellActive = false
AutomationModule.AutoEnchant1Active = false
AutomationModule.AutoEnchant2Active = false
AutomationModule.AutoBattlepassActive = false
AutomationModule.AutoWeatherActive = false
AutomationModule.NightHuntActive = false
AutomationModule.EventHuntActive = false
AutomationModule.ActiveQuests = {
    Lever = false,
    Ruin = false,
    Ghostfinn = false,
    Element = false,
}

AutomationModule.FishingMode = "Instant" -- Instant, Legit, Blatant
AutomationModule.FishingConfig = {
    CompleteDelay = 0.1,
    CancelDelay = 0.1,
    OneSecondFiveFish = false,
}

-- Optional remote name overrides (if the game uses custom remote names)
AutomationModule.RemoteHints = {
    Cast = { "Cast", "StartFish", "FishCast", "FishingCast" },
    Catch = { "Catch", "CompleteFish", "FishComplete", "Reel", "FinishFish" },
    Sell = { "Sell", "SellFish", "SellAll", "SellItem" },
    Buy = { "Buy", "Purchase", "BuyItem", "BuyRod", "BuyBait", "BuyBobber" },
    Favorite = { "Favorite", "ToggleFavorite", "LockItem" },
    Battlepass = { "ClaimBattlepass", "Battlepass", "ClaimReward" },
    Enchant = { "Enchant", "RollEnchant", "ApplyEnchant" },
    Weather = { "Weather", "ChangeWeather", "SetWeather" },
    Trade = { "Trade", "AcceptTrade", "SendTrade" },
    Quest = { "Quest", "CompleteQuest", "ClaimQuest", "Interact" },
}

-- Internal cooldown timestamps (prevents Heartbeat thread spam)
local LastRun = {
    Fishing = 0,
    Totem = 0,
    Sell = 0,
    Favorite = 0,
    Battlepass = 0,
    Enchant = 0,
    Trade = 0,
    Quest = 0,
    Weather = 0,
    Hunt = 0,
}

local function CooldownReady(Key, Interval)
    local Now = os.clock()
    if Now - (LastRun[Key] or 0) >= Interval then
        LastRun[Key] = Now
        return true
    end
    return false
end

-- Helper: Safe fire ClickDetector
local function SafeFireClick(ClickDetector)
    if ClickDetector and ClickDetector:IsA("ClickDetector") and type(fireclickdetector) == "function" then
        pcall(fireclickdetector, ClickDetector)
        return true
    end
    return false
end

-- Helper: Safe fire ProximityPrompt
local function SafeFirePrompt(Prompt)
    if Prompt and Prompt:IsA("ProximityPrompt") and type(fireproximityprompt) == "function" then
        pcall(fireproximityprompt, Prompt)
        return true
    end
    return false
end

-- Helper: Safe touch BasePart
local function SafeTouch(Part, RootPart)
    if Part and RootPart and type(firetouchinterest) == "function" then
        pcall(firetouchinterest, RootPart, Part, 0)
        pcall(firetouchinterest, RootPart, Part, 1)
        return true
    end
    return false
end

-- Helper: Find matching RemoteEvent / RemoteFunction in ReplicatedStorage
local function FindRemote(HintList)
    local Containers = {
        ReplicatedStorage:FindFirstChild("Events"),
        ReplicatedStorage:FindFirstChild("Remotes"),
        ReplicatedStorage:FindFirstChild("Packages"),
        ReplicatedStorage,
    }
    for _, Container in ipairs(Containers) do
        if Container then
            for _, Descendant in ipairs(Container:GetDescendants()) do
                if Descendant:IsA("RemoteEvent") or Descendant:IsA("RemoteFunction") then
                    local LowerName = string.lower(Descendant.Name)
                    for _, Hint in ipairs(HintList) do
                        if string.find(LowerName, string.lower(Hint), 1, true) then
                            return Descendant
                        end
                    end
                end
            end
        end
    end
    return nil
end

local function InvokeRemote(Remote, ...)
    if not Remote then
        return false
    end
    if Remote:IsA("RemoteEvent") then
        local Args = { ... }
        return pcall(function()
            Remote:FireServer(table.unpack(Args))
        end)
    elseif Remote:IsA("RemoteFunction") then
        local Args = { ... }
        return pcall(function()
            return Remote:InvokeServer(table.unpack(Args))
        end)
    end
    return false
end

-- Helper function: Find equipped rod (defined BEFORE UpdateFishing)
local function FindEquippedRod()
    local Character = LocalPlayer and LocalPlayer.Character
    if not Character then return nil end

    for _, Item in ipairs(Character:GetChildren()) do
        if Item:IsA("Tool") and (Item.Name:find("Rod") or Item.Name:find("rod")) then
            return Item
        end
    end
    return nil
end

-- Helper function: Equip rod from Backpack if not equipped
local function EnsureRodEquipped()
    local Equipped = FindEquippedRod()
    if Equipped then return Equipped end

    local Character = LocalPlayer and LocalPlayer.Character
    local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
    local Backpack = LocalPlayer and LocalPlayer:FindFirstChild("Backpack")
    if not Humanoid or not Backpack then return nil end

    for _, Item in ipairs(Backpack:GetChildren()) do
        if Item:IsA("Tool") and (Item.Name:find("Rod") or Item.Name:find("rod")) then
            pcall(function()
                Humanoid:EquipTool(Item)
            end)
            return Item
        end
    end
    return nil
end

-- Helper: Trigger rod cast/reel
local function TriggerRod(Rod)
    if not Rod then return end

    pcall(function()
        if Rod:IsA("Tool") then
            Rod:Activate()
        end
    end)

    local Handle = Rod:FindFirstChild("Handle")
    if Handle then
        SafeFireClick(Handle:FindFirstChildOfClass("ClickDetector"))
    end

    local RodRemote = Rod:FindFirstChildOfClass("RemoteEvent")
    if RodRemote then
        InvokeRemote(RodRemote)
    end

    local CastRemote = FindRemote(AutomationModule.RemoteHints.Cast)
    if CastRemote then
        InvokeRemote(CastRemote)
    end
end

local function FishInstantMode(Rod)
    TriggerRod(Rod)
    local CatchRemote = FindRemote(AutomationModule.RemoteHints.Catch)
    if CatchRemote then
        InvokeRemote(CatchRemote, true)
    end
end

local function FishLegitMode(Rod)
    TriggerRod(Rod)
end

local function FishBlatantMode(Rod)
    local Repeats = AutomationModule.FishingConfig.OneSecondFiveFish and 5 or 3
    for _ = 1, Repeats do
        TriggerRod(Rod)
        local CatchRemote = FindRemote(AutomationModule.RemoteHints.Catch)
        if CatchRemote then
            InvokeRemote(CatchRemote, true)
        end
    end
end

-- Auto Fishing
function AutomationModule.StartFishing(Mode)
    AutomationModule.FishingMode = Mode or AutomationModule.FishingMode or "Instant"
    AutomationModule.FishingActive = true
end

function AutomationModule.StopFishing()
    AutomationModule.FishingActive = false
end

function AutomationModule.UpdateFishing()
    if not AutomationModule.FishingActive then return end

    local Delay = AutomationModule.FishingConfig.CompleteDelay or 0.1
    if AutomationModule.FishingMode == "Legit" then
        Delay = math.max(0.5, Delay)
    elseif AutomationModule.FishingMode == "Blatant" then
        Delay = AutomationModule.FishingConfig.OneSecondFiveFish and 0.2 or 0.05
    end

    if not CooldownReady("Fishing", Delay) then return end

    local Rod = EnsureRodEquipped()
    if not Rod then return end

    if AutomationModule.FishingMode == "Instant" then
        FishInstantMode(Rod)
    elseif AutomationModule.FishingMode == "Legit" then
        FishLegitMode(Rod)
    elseif AutomationModule.FishingMode == "Blatant" then
        FishBlatantMode(Rod)
    end
end

-- Auto Farming
function AutomationModule.StartFarming()
    AutomationModule.FarmingActive = true
end

function AutomationModule.StopFarming()
    AutomationModule.FarmingActive = false
end

function AutomationModule.UpdateFarming()
    if not AutomationModule.FarmingActive then return end

    local Character = LocalPlayer and LocalPlayer.Character
    if not Character then return end

    -- Run fishing step and periodic sell check
    if not AutomationModule.FishingActive then
        AutomationModule.FishingActive = true
    end
    AutomationModule.UpdateFishing()

    if CooldownReady("Sell", 10) then
        AutomationModule.AutoSell()
    end
end

-- Auto Totem Collection
function AutomationModule.StartTotemCollection()
    AutomationModule.TotemActive = true
end

function AutomationModule.StopTotemCollection()
    AutomationModule.TotemActive = false
end

function AutomationModule.UpdateTotemCollection()
    if not AutomationModule.TotemActive then return end
    if not CooldownReady("Totem", 0.35) then return end

    local Character = LocalPlayer and LocalPlayer.Character
    local RootPart = Character and Character:FindFirstChild("HumanoidRootPart")
    if not RootPart then return end

    for _, Item in ipairs(Workspace:GetDescendants()) do
        if Item:IsA("BasePart") and (Item.Name:find("Totem") or Item.Name:find("totem")) then
            local Distance = (Item.Position - RootPart.Position).Magnitude
            if Distance < 150 then
                RootPart.CFrame = Item.CFrame + Vector3.new(0, 3, 0)
                SafeTouch(Item, RootPart)
                SafeFireClick(Item:FindFirstChildOfClass("ClickDetector"))
                SafeFirePrompt(Item:FindFirstChildOfClass("ProximityPrompt"))
                break
            end
        end
    end
end

-- Auto Trade
function AutomationModule.StartTrade()
    AutomationModule.TradeActive = true
end

function AutomationModule.StopTrade()
    AutomationModule.TradeActive = false
end

function AutomationModule.UpdateTrade()
    if not AutomationModule.TradeActive then return end
    if not CooldownReady("Trade", 1.5) then return end

    local TradeRemote = FindRemote(AutomationModule.RemoteHints.Trade)
    if TradeRemote then
        InvokeRemote(TradeRemote, "Accept")
    end
end

-- Auto Enchants
function AutomationModule.AutoEnchant1()
    if not CooldownReady("Enchant", 1.0) then return end
    local EnchantRemote = FindRemote(AutomationModule.RemoteHints.Enchant)
    if EnchantRemote then
        InvokeRemote(EnchantRemote, 1)
    end
end

function AutomationModule.AutoEnchant2()
    if not CooldownReady("Enchant", 1.0) then return end
    local EnchantRemote = FindRemote(AutomationModule.RemoteHints.Enchant)
    if EnchantRemote then
        InvokeRemote(EnchantRemote, 2)
    end
end

-- Auto Favorite/Unfavorite
function AutomationModule.AutoFavorite()
    if not CooldownReady("Favorite", 2.0) then return end
    local Backpack = LocalPlayer and LocalPlayer:FindFirstChild("Backpack")
    local FavRemote = FindRemote(AutomationModule.RemoteHints.Favorite)
    if not Backpack then return end

    for _, Item in ipairs(Backpack:GetChildren()) do
        local Rarity = Item:GetAttribute("Rarity")
        local IsHighRarity = Rarity == "Rare" or Rarity == "Legendary" or Rarity == "Mythical" or Rarity == "Secret"
        if IsHighRarity and not Item:GetAttribute("Favorited") then
            if FavRemote then
                InvokeRemote(FavRemote, Item)
            else
                Item:SetAttribute("Favorited", true)
            end
        end
    end
end

-- Auto Claim Battlepass
function AutomationModule.AutoClaimBattlepass()
    if not CooldownReady("Battlepass", 5.0) then return end
    local BpRemote = FindRemote(AutomationModule.RemoteHints.Battlepass)
    if BpRemote then
        InvokeRemote(BpRemote, "ClaimAll")
    end
end

-- Helper: Interact with quest objects matching keyword
local function RunQuestInteraction(Keyword)
    if not CooldownReady("Quest", 1.0) then return end
    local Character = LocalPlayer and LocalPlayer.Character
    local RootPart = Character and Character:FindFirstChild("HumanoidRootPart")
    if not RootPart then return end

    local LowerKey = string.lower(Keyword)
    for _, Obj in ipairs(Workspace:GetDescendants()) do
        if string.find(string.lower(Obj.Name), LowerKey, 1, true) then
            local TargetPart = Obj:IsA("BasePart") and Obj or Obj:FindFirstChildWhichIsA("BasePart")
            if TargetPart then
                RootPart.CFrame = TargetPart.CFrame + Vector3.new(0, 3, 0)
                SafeTouch(TargetPart, RootPart)
            end
            local Prompt = Obj:FindFirstChildOfClass("ProximityPrompt") or (TargetPart and TargetPart:FindFirstChildOfClass("ProximityPrompt"))
            local Click = Obj:FindFirstChildOfClass("ClickDetector") or (TargetPart and TargetPart:FindFirstChildOfClass("ClickDetector"))
            SafeFirePrompt(Prompt)
            SafeFireClick(Click)
            break
        end
    end

    local QuestRemote = FindRemote(AutomationModule.RemoteHints.Quest)
    if QuestRemote then
        InvokeRemote(QuestRemote, Keyword)
    end
end

-- Quest Automation
function AutomationModule.AutoQuestLeverTask()
    RunQuestInteraction("Lever")
end

function AutomationModule.AutoQuestRuinTask()
    RunQuestInteraction("Ruin")
end

function AutomationModule.AutoQuestGhostfinnRod()
    RunQuestInteraction("Ghostfinn")
end

function AutomationModule.AutoQuestElementRod()
    RunQuestInteraction("Element")
end

-- Auto Buy Rod
function AutomationModule.AutoBuyRod(RodName)
    local BuyRemote = FindRemote(AutomationModule.RemoteHints.Buy)
    if BuyRemote then
        InvokeRemote(BuyRemote, RodName or "Basic Rod")
    end
end

-- Auto Buy Bobbers
function AutomationModule.AutoBuyBobbers(BobberName)
    local BuyRemote = FindRemote(AutomationModule.RemoteHints.Buy)
    if BuyRemote then
        InvokeRemote(BuyRemote, BobberName or "Bobber")
    end
end

-- Auto Buy Traveling Merchant
function AutomationModule.AutoBuyTravelingMerchant()
    RunQuestInteraction("Merchant")
end

-- Auto Buy Tix Shop
function AutomationModule.AutoBuyTixShop()
    RunQuestInteraction("Tix")
end

-- Auto Sell
function AutomationModule.AutoSell()
    local Backpack = LocalPlayer and LocalPlayer:FindFirstChild("Backpack")
    if not Backpack then return end

    local SellRemote = FindRemote(AutomationModule.RemoteHints.Sell)
    local SoldAny = false

    for _, Item in ipairs(Backpack:GetChildren()) do
        if not Item:GetAttribute("Favorited") and (Item:FindFirstChild("SellValue") or Item:GetAttribute("SellValue")) then
            if SellRemote then
                InvokeRemote(SellRemote, Item)
                SoldAny = true
            end
        end
    end

    if not SoldAny and SellRemote then
        InvokeRemote(SellRemote, "All")
    end
end

-- Auto Sell Enchant Stone
function AutomationModule.AutoSellEnchantStone()
    local Backpack = LocalPlayer and LocalPlayer:FindFirstChild("Backpack")
    if not Backpack then return end

    local SellRemote = FindRemote(AutomationModule.RemoteHints.Sell)
    for _, Item in ipairs(Backpack:GetChildren()) do
        if Item.Name:find("Enchant Stone") and not Item:GetAttribute("Favorited") then
            if SellRemote then
                InvokeRemote(SellRemote, Item)
            end
        end
    end
end

-- Auto Weather
function AutomationModule.AutoWeather(WeatherType)
    if not CooldownReady("Weather", 5.0) then return end
    local WeatherRemote = FindRemote(AutomationModule.RemoteHints.Weather)
    if WeatherRemote then
        InvokeRemote(WeatherRemote, WeatherType or "Rain")
    end
end

-- Auto Night Hunt
function AutomationModule.StartNightHunt()
    AutomationModule.NightHuntActive = true
    if CooldownReady("Hunt", 1.5) then
        RunQuestInteraction("Night")
    end
end

-- Auto Event Hunt
function AutomationModule.StartEventHunt()
    AutomationModule.EventHuntActive = true
    if CooldownReady("Hunt", 1.5) then
        RunQuestInteraction("Event")
    end
end

-- Auto Fix Stuck
function AutomationModule.FixStuck()
    local Character = LocalPlayer and LocalPlayer.Character
    local RootPart = Character and Character:FindFirstChild("HumanoidRootPart")
    if RootPart then
        RootPart.Anchored = false
        RootPart.AssemblyLinearVelocity = Vector3.zero
        RootPart.CFrame = RootPart.CFrame + Vector3.new(0, 6, 0)
    end
end

-- Unified tick update called from main loop
function AutomationModule.UpdateAll()
    if AutomationModule.FishingActive then
        AutomationModule.UpdateFishing()
    end
    if AutomationModule.FarmingActive then
        AutomationModule.UpdateFarming()
    end
    if AutomationModule.TotemActive then
        AutomationModule.UpdateTotemCollection()
    end
    if AutomationModule.TradeActive then
        AutomationModule.UpdateTrade()
    end
    if AutomationModule.AutoFavoriteActive then
        AutomationModule.AutoFavorite()
    end
    if AutomationModule.AutoSellActive and CooldownReady("Sell", 5) then
        AutomationModule.AutoSell()
    end
    if AutomationModule.AutoEnchant1Active then
        AutomationModule.AutoEnchant1()
    end
    if AutomationModule.AutoEnchant2Active then
        AutomationModule.AutoEnchant2()
    end
    if AutomationModule.AutoBattlepassActive then
        AutomationModule.AutoClaimBattlepass()
    end
    if AutomationModule.AutoWeatherActive then
        AutomationModule.AutoWeather()
    end
    if AutomationModule.ActiveQuests.Lever then
        AutomationModule.AutoQuestLeverTask()
    end
    if AutomationModule.ActiveQuests.Ruin then
        AutomationModule.AutoQuestRuinTask()
    end
    if AutomationModule.ActiveQuests.Ghostfinn then
        AutomationModule.AutoQuestGhostfinnRod()
    end
    if AutomationModule.ActiveQuests.Element then
        AutomationModule.AutoQuestElementRod()
    end
end

return AutomationModule
