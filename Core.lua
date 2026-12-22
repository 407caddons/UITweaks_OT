local addonName, addonTable = ...

-- OptionalDeps makes an enabled Ellesmere tracker load before this addon.
-- Stand down before registering events, bindings, or configuration panels;
-- do not change the saved enabled preference or touch Blizzard's tracker.
local IsAddOnLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or _G.IsAddOnLoaded
addonTable.disabledByEllesmere = IsAddOnLoaded and IsAddOnLoaded("EllesmereUIQuestTracker") or false
if addonTable.disabledByEllesmere then
    -- A previously saved toggle binding may still invoke this global.
    function LunaUITweaks_ToggleTracker() end
    function LunaUITweaks_SuperTrackNearest() end
    function LunaUITweaks_SuperTrackNext() end
    return
end

addonTable.Core = {}
addonTable.ObjectiveTracker = {}

-- ============================================================
-- Key Binding display names
-- Uses the same binding names as the main addon for keybind compatibility.
-- ============================================================
BINDING_HEADER_LUNAOBJTRACKER = "Luna's Objective Tracker"
_G["BINDING_NAME_CLICK LunaQuestItemButton:LeftButton"] = "Use Quest Item (Super Tracked)"
_G["BINDING_NAME_LUNAUITWEAKS_TOGGLE_TRACKER"] = "Toggle Objective Tracker"
_G["BINDING_NAME_LUNAUITWEAKS_SUPERTRACK_NEAREST"] = "Super-Track Nearest Quest"
_G["BINDING_NAME_LUNAUITWEAKS_SUPERTRACK_NEXT"] = "Super-Track Next Tracked Quest"

-- ============================================================
-- Utilities
-- ============================================================

function addonTable.Core.SafeAfter(delay, func)
    if not func then return end
    if C_Timer and C_Timer.After then
        C_Timer.After(delay, function()
            local ok, err = pcall(func)
            if not ok then
                local message = addonTable.Secret.CanAccessValue(err) and tostring(err) or "inaccessible error value"
                print("|cffff0000LunaUITweaks error:|r " .. message)
            end
        end)
    end
end

function addonTable.Core.Log(module, msg, level)
    level = level or 1
    if level < 1 then return end
    local colors = { [0] = "888888", [1] = "00FF00", [2] = "FFFF00", [3] = "FF0000" }
    local prefix = string.format("|cFF%s[Luna %s]|r", colors[level] or "FFFFFF", module or "Tracker")
    print(prefix .. " " .. tostring(msg))
end

-- ============================================================
-- Defaults
-- ============================================================

local DEFAULTS = {
    locked = true,
    enabled = true,
    width = 300,
    height = 500,
    font = "Fonts\\FRIZQT__.TTF",
    fontSize = 12,
    headerFont = "Fonts\\FRIZQT__.TTF",
    headerFontSize = 14,
    detailFont = "Fonts\\FRIZQT__.TTF",
    detailFontSize = 12,
    sectionHeaderFont = "Fonts\\FRIZQT__.TTF",
    sectionHeaderFontSize = 14,
    sectionHeaderColor = { r = 1, g = 0.82, b = 0, a = 1 },
    questPadding = 2,
    sectionSpacing = 10,
    itemSpacing = 5,
    sectionOrderList = {
        "scenarios",
        "tempObjectives",
        "travelersLog",
        "worldQuests",
        "quests",
        "achievements"
    },
    onlyActiveWorldQuests = false,
    activeQuestColor = { r = 0, g = 1, b = 0, a = 1 },
    x = -20,
    y = -250,
    point = "TOPRIGHT",
    showBorder = false,
    borderColor = { r = 0, g = 0, b = 0, a = 1 },
    showBackground = false,
    hideInCombat = false,
    hideInMPlus = false,
    hideInRaid = false,
    autoTrackQuests = false,
    rightClickMenu = true,
    shiftClickUntrack = true,
    clickOpenQuest = true,
    shiftClickLink = true,
    middleClickShare = true,
    backgroundColor = { r = 0, g = 0, b = 0, a = 0.5 },
    strata = "LOW",
    showWorldQuestTimer = true,
    showQuestCountdown = true,
    hideCompletedSubtasks = false,
    groupQuestsByZone = true,
    groupQuestsByCampaign = false,
    worldQuestSortBy = "time",
    showQuestDistance = true,
    showQuestXP = true,
    sortQuestsByDistance = false,
    showTooltipPreview = true,
    hideHeader = false,
    questNameColor = { r = 1, g = 1, b = 1, a = 1 },
    objectiveColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
    completedObjectiveCheckmark = true,
    highlightCampaignQuests = true,
    campaignQuestColor = { r = 0.9, g = 0.7, b = 0.2, a = 1 },
    showQuestTypeIndicators = true,
    showQuestLevel = true,
    showQuestReputation = true,
    showUntrackedQuests = false,
    showQuestLineProgress = true,
    questCompletionSound = true,
    questCompletionSoundID = 6199,
    objectiveCompletionSound = false,
    objectiveCompletionSoundID = 6197,
    showWQRewardIcons = true,
    showQuestRewardIcons = true,
    showAllObjectiveProgress = false,
    showBonusProgressBars = true,
    menuShowOnMap = true,
    configScroll = 0,
    questSortBy = "none",
    hideRepeatableQuests = false,
    hideTrivialQuests = false,
    hideAccountQuests = false,
    fadeWhenIdle = false,
    fadeOpacity = 35,
    fadeFullInCombat = true,
    arrowEnabled = false,
    arrowSize = 48,
    arrowShowDistance = true,
    arrowPoint = "CENTER",
    arrowX = 0,
    arrowY = -120,
    progressBarHeight = 3,
    distanceUpdateInterval = 0,
    soundChannel = "Master",
    muteDefaultQuestSounds = false,
    restoreSuperTrack = true,
}

-- Per-character state (LunaObjectiveTrackerCharDB): what this character has
-- favorited, which groups it collapsed and which filter chip it uses.
local CHAR_DEFAULTS = {
    favoriteQuests = {},
    collapsed = {},
    zoneFilter = "all",
}
-- These keys were account-wide before the per-character DB existed.
local MIGRATED_CHAR_KEYS = { "favoriteQuests", "collapsed", "zoneFilter" }

addonTable.Core.DEFAULTS = { tracker = DEFAULTS, character = CHAR_DEFAULTS }

local function ApplyDefaults(db, defaults)
    for key, value in pairs(defaults) do
        if type(value) == "table" and not value.r then
            db[key] = db[key] or {}
            ApplyDefaults(db[key], value)
        elseif db[key] == nil then
            -- Colour tables are edited in place by the pickers, so give the DB its
            -- own copy. Sharing DEFAULTS' table would also change what Reset restores.
            if type(value) == "table" then
                db[key] = { r = value.r, g = value.g, b = value.b, a = value.a }
            else
                db[key] = value
            end
        end
    end
end

-- ============================================================
-- Integration detection & settings binding
-- ============================================================

-- db is the live account-wide settings table used by all modules; charDB holds
-- the per-character state. Both are set on ADDON_LOADED.
addonTable.db = nil
addonTable.charDB = nil

-- The first character to load after the per-character DB was added takes over
-- the old account-wide values; they are then removed from the account file so
-- other characters start fresh. Runs once per character.
local function MigrateCharacterState(accountDB, charDB)
    if charDB.migrated then return end
    for _, key in ipairs(MIGRATED_CHAR_KEYS) do
        if charDB[key] == nil and accountDB[key] ~= nil then charDB[key] = accountDB[key] end
        accountDB[key] = nil
    end
    charDB.migrated = true
end

local function OnEvent(self, event, loadedName)
    if event ~= "ADDON_LOADED" or loadedName ~= addonName then return end

    -- Always use our own saved variable — main LunaUITweaks no longer owns the
    -- tracker DB. Settings migrated from main's old UIThingsDB.tracker persist
    -- here from prior sessions (they were continuously synced in older versions).
    LunaObjectiveTrackerDB = LunaObjectiveTrackerDB or {}
    LunaObjectiveTrackerCharDB = LunaObjectiveTrackerCharDB or {}
    MigrateCharacterState(LunaObjectiveTrackerDB, LunaObjectiveTrackerCharDB)
    -- "Sort Quests by Distance" became the Quest Sort dropdown.
    if LunaObjectiveTrackerDB.questSortBy == nil and LunaObjectiveTrackerDB.sortQuestsByDistance then
        LunaObjectiveTrackerDB.questSortBy = "distance"
    end
    ApplyDefaults(LunaObjectiveTrackerDB, DEFAULTS)
    ApplyDefaults(LunaObjectiveTrackerCharDB, CHAR_DEFAULTS)
    addonTable.db = LunaObjectiveTrackerDB
    addonTable.charDB = LunaObjectiveTrackerCharDB

    -- If the LunaUITweaks config API is available, inject our panel as a tab
    -- in the main config window. Works the same way as the Chat History and
    -- Unit Frames companions.
    if LunaUITweaksAPI and LunaUITweaksAPI.RegisterConfigPanel
       and addonTable.ConfigSetup and addonTable.ConfigSetup.Tracker then
        LunaUITweaksAPI.RegisterConfigPanel(
            "tracker",
            "Tracker",
            "Interface\\Icons\\Inv_Misc_Book_09",
            addonTable.ConfigSetup.Tracker
        )
    end

    self:UnregisterEvent("ADDON_LOADED")
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:SetScript("OnEvent", OnEvent)
