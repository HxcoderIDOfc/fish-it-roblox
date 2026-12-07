--[[ 
    Config Module - Fish It Script
    Save/Load profiles and configurations
]]

local ConfigModule = {}
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local CONFIG_FOLDER = "FishItConfigs"

-- Helper: Deep copy (defined before use)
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

-- Helper: Serialize Vector3 values for JSON storage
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

-- Helper: Deserialize Vector3 values from JSON storage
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

local function EnsureFolder()
    if type(isfolder) == "function" and type(makefolder) == "function" then
        if not isfolder(CONFIG_FOLDER) then
            pcall(makefolder, CONFIG_FOLDER)
        end
        return true
    end
    return false
end

local function GetConfigFilePath(ConfigName)
    return CONFIG_FOLDER .. "/" .. (ConfigName or "default") .. ".json"
end

-- Default config structure
local LocalPlayer = Players.LocalPlayer
local DefaultConfig = {
    Version = "1.0.0",
    Player = LocalPlayer and LocalPlayer.Name or "Unknown",

    -- Local Player Settings
    PlayerSettings = {
        WalkSpeed = 16,
        JumpPower = 50,
        FreezePosition = false,
    },

    -- Fishing Settings
    FishingSettings = {
        Mode = "Instant",
        CompleteDelay = 0.1,
        CancelDelay = 0.1,
        OneSecondFiveFish = false,
    },

    -- Automation Settings
    AutomationSettings = {
        FarmingEnabled = false,
        TotemCollectionEnabled = false,
        QuestAutoEnabled = false,
        TradeAutoEnabled = false,
        EnchantAutoEnabled = false,
    },

    -- Saved Locations
    SavedLocations = {
        CustomSpot = Vector3.new(0, 0, 0),
    },

    -- Shop Settings
    ShopSettings = {
        TargetRod = "Basic Rod",
        TargetBait = "Worms",
        MinimumRodConfig = "None",
    },

    -- Webhook Settings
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

    -- Performance Settings
    PerformanceSettings = {
        NotificationsEnabled = true,
        FPSUnlocked = false,
        LowGraphics = false,
    },
}

-- Stored configs
local Configs = {}
Configs["default"] = DeepCopy(DefaultConfig)

-- Get config
function ConfigModule.Get(ConfigName)
    local Name = ConfigName or "default"
    if not Configs[Name] then
        ConfigModule.Load(Name)
    end
    return Configs[Name]
end

-- Set config value
function ConfigModule.Set(ConfigName, Path, Value)
    local Name = ConfigName or "default"
    local Config = Configs[Name]
    if not Config then
        Config = DeepCopy(DefaultConfig)
        Configs[Name] = Config
    end

    -- Parse path (e.g., "FishingSettings.Mode")
    local Keys = {}
    for Key in string.gmatch(Path, "[^.]+") do
        table.insert(Keys, Key)
    end

    if #Keys == 0 then
        return false
    end

    -- Navigate to the location
    local Current = Config
    for i = 1, #Keys - 1 do
        if type(Current[Keys[i]]) ~= "table" then
            Current[Keys[i]] = {}
        end
        Current = Current[Keys[i]]
    end

    -- Set the value
    Current[Keys[#Keys]] = Value
    return true
end

-- Save config to executor filesystem (falls back to memory if unavailable)
function ConfigModule.Save(ConfigName)
    local Name = ConfigName or "default"
    local Config = Configs[Name]

    if not Config then
        return false
    end

    local Ok, JsonData = pcall(function()
        return HttpService:JSONEncode(SerializeForJson(Config))
    end)
    if not Ok or not JsonData then
        return false
    end

    if type(writefile) == "function" then
        EnsureFolder()
        local WriteOk = pcall(writefile, GetConfigFilePath(Name), JsonData)
        return WriteOk
    end

    -- In-memory fallback when executor file APIs are unavailable
    return true
end

-- Load config from executor filesystem or create from default
function ConfigModule.Load(ConfigName)
    local Name = ConfigName or "default"

    if type(readfile) == "function" and type(isfile) == "function" then
        local FilePath = GetConfigFilePath(Name)
        if isfile(FilePath) then
            local ReadOk, Raw = pcall(readfile, FilePath)
            if ReadOk and Raw and Raw ~= "" then
                local DecodeOk, Decoded = pcall(function()
                    return HttpService:JSONDecode(Raw)
                end)
                if DecodeOk and type(Decoded) == "table" then
                    Configs[Name] = DeserializeFromJson(Decoded)
                    return Configs[Name]
                end
            end
        end
    end

    if Configs[Name] then
        return Configs[Name]
    end

    Configs[Name] = DeepCopy(DefaultConfig)
    return Configs[Name]
end

-- Delete config
function ConfigModule.Delete(ConfigName)
    local Name = ConfigName or "default"
    if Name == "default" then
        return false -- Cannot delete default config
    end

    Configs[Name] = nil
    if type(delfile) == "function" and type(isfile) == "function" then
        local FilePath = GetConfigFilePath(Name)
        if isfile(FilePath) then
            pcall(delfile, FilePath)
        end
    end
    return true
end

-- List all configs
function ConfigModule.ListConfigs()
    local ConfigList = {}
    for ConfigName, _ in pairs(Configs) do
        table.insert(ConfigList, ConfigName)
    end
    return ConfigList
end

-- Export config
function ConfigModule.Export(ConfigName)
    local Name = ConfigName or "default"
    local Config = Configs[Name]

    if not Config then
        return nil
    end

    local Ok, Encoded = pcall(function()
        return HttpService:JSONEncode(SerializeForJson(Config))
    end)
    return Ok and Encoded or nil
end

-- Import config
function ConfigModule.Import(ConfigName, JsonData)
    local Success, Config = pcall(function()
        return HttpService:JSONDecode(JsonData)
    end)

    if Success and type(Config) == "table" then
        Configs[ConfigName or "default"] = DeserializeFromJson(Config)
        return true
    end

    return false
end

-- Save location
function ConfigModule.SaveLocation(LocationName, Position)
    local Config = ConfigModule.Get("default")
    if not Config.SavedLocations then
        Config.SavedLocations = {}
    end

    Config.SavedLocations[LocationName] = Position
    ConfigModule.Save("default")
    return true
end

-- Load location
function ConfigModule.LoadLocation(LocationName)
    local Config = ConfigModule.Get("default")
    if Config and Config.SavedLocations then
        return Config.SavedLocations[LocationName]
    end
    return nil
end

-- Delete location
function ConfigModule.DeleteLocation(LocationName)
    local Config = ConfigModule.Get("default")
    if Config and Config.SavedLocations and Config.SavedLocations[LocationName] ~= nil then
        Config.SavedLocations[LocationName] = nil
        ConfigModule.Save("default")
        return true
    end
    return false
end

-- List saved locations
function ConfigModule.ListLocations()
    local Config = ConfigModule.Get("default")
    local Locations = {}

    if Config and Config.SavedLocations then
        for LocationName, Position in pairs(Config.SavedLocations) do
            table.insert(Locations, {
                Name = LocationName,
                Position = Position,
            })
        end
    end

    return Locations
end

-- Reset config to default
function ConfigModule.Reset(ConfigName)
    local Name = ConfigName or "default"
    Configs[Name] = DeepCopy(DefaultConfig)
    ConfigModule.Save(Name)
    return true
end

-- Initialize
ConfigModule.Load("default")

return ConfigModule
