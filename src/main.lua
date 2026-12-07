--[[ 
    FISH IT - Modular Entry Script
    Game: Fish It (Roblox)
    PlaceId: 121864768012064
    Support: Volcano, Delta
    Version: 1.0.1
]]

-- Services
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")

local GitHubRawURL = "https://raw.githubusercontent.com/HxcoderIDOfc/fish-it-roblox/main"
local GameVersion = "1.0.1"
local ScriptEnabled = true

-- Core Variables
local LocalPlayer = Players.LocalPlayer or Players:WaitForChild("LocalPlayer")
local Character = LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait()
local Humanoid = Character:FindFirstChildOfClass("Humanoid")
local RootPart = Character:FindFirstChild("HumanoidRootPart")

-- Load Module helper (works on executors via HttpGet + loadstring, or Studio via require)
local function LoadModule(Path, FallbackInstance)
    if FallbackInstance then
        local Ok, Mod = pcall(require, FallbackInstance)
        if Ok and Mod then
            return Mod
        end
    end

    local Ok, Source = pcall(function()
        return game:HttpGet(GitHubRawURL .. Path)
    end)
    if Ok and Source then
        local Fn, Err = loadstring(Source)
        if Fn then
            local ExecOk, Mod = pcall(Fn)
            if ExecOk and type(Mod) == "table" then
                return Mod
            end
        else
            warn("Failed to compile module " .. Path .. ":", Err)
        end
    end
    return {}
end

local UIModule = LoadModule("/src/modules/ui/UIModule.lua")
local AutomationModule = LoadModule("/src/modules/automation/AutomationModule.lua")
local WebhookModule = LoadModule("/src/modules/webhook/WebhookModule.lua")
local ConfigModule = LoadModule("/src/modules/config/ConfigModule.lua")

local function ShowNotification(Title, Message, Duration)
    pcall(function()
        StarterGui:SetCore("SendNotification", {
            Title = Title,
            Text = Message,
            Duration = Duration or 3,
        })
    end)
end

-- Update Script Loop (defined BEFORE SetupConnections)
local function UpdateScript()
    if AutomationModule.UpdateAll then
        AutomationModule.UpdateAll()
    else
        if AutomationModule.FishingActive and AutomationModule.UpdateFishing then
            AutomationModule.UpdateFishing()
        end
        if AutomationModule.FarmingActive and AutomationModule.UpdateFarming then
            AutomationModule.UpdateFarming()
        end
        if AutomationModule.TotemActive and AutomationModule.UpdateTotemCollection then
            AutomationModule.UpdateTotemCollection()
        end
    end
end

-- Handle Input (defined BEFORE SetupConnections)
local function HandleInput(KeyCode)
    if KeyCode == Enum.KeyCode.F1 and UIModule.ToggleUI then
        UIModule.ToggleUI()
    end
end

-- Setup connections (defined BEFORE Initialize)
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
        HandleInput(Input.KeyCode)
    end)
end

-- Initialize Script
local function Initialize()
    ShowNotification("Fish It Script", "Script Loaded v" .. GameVersion, 3)

    if ConfigModule.Load then
        local SavedConfig = ConfigModule.Load("default")
        if SavedConfig and SavedConfig.WebhookSettings and WebhookModule.SetWebhookURL then
            WebhookModule.SetWebhookURL(SavedConfig.WebhookSettings.WebhookURL or "")
        end
    end

    if UIModule.Initialize then
        UIModule.Initialize({
            Automation = AutomationModule,
            Config = ConfigModule,
            Webhook = WebhookModule,
        })
    end

    SetupConnections()
end

task.wait(1)
local Success, Error = pcall(Initialize)
if not Success then
    warn("❌ Fish It main.lua error:", Error)
end
