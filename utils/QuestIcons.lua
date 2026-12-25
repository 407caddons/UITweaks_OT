-- Quest title icons, chosen the way Blizzard's QuestUtil does it but from C APIs only.
-- Do NOT call QuestUtil/QuestUtils_*/QuestCache here or anywhere else in the addon:
-- they are Lua, and looking a quest up stores an addon-tainted entry in the shared
-- QuestCache. The map reads that entry, taints itself, and then errors in combat
-- (Button:SetPassThroughButtons() blocked). pcall and the Secret facades do not help.
local _, addonTable = ...
if addonTable.disabledByEllesmere then return end

local Secret = addonTable.Secret
local QuestIcons = {}
addonTable.QuestIcons = QuestIcons

-- Read-only local facades: the real namespaces are never modified.
local C_QuestLog = Secret.QueryAPI(_G.C_QuestLog)
local C_QuestInfoSystem = Secret.QueryAPI(_G.C_QuestInfoSystem)
local C_CampaignInfo = Secret.QueryAPI(_G.C_CampaignInfo)

local CLASS_NAMES = { "Campaign", "Calling", "Legendary", "Important", "Meta" }

local function GetClassification(questID)
    local classes = Enum and Enum.QuestClassification
    if classes and C_QuestInfoSystem and C_QuestInfoSystem.GetQuestClassification then
        local value = C_QuestInfoSystem.GetQuestClassification(questID)
        if value == nil then return nil end
        for _, name in ipairs(CLASS_NAMES) do
            if value == classes[name] then return name end
        end
    elseif C_CampaignInfo and C_CampaignInfo.IsCampaignQuest and C_CampaignInfo.IsCampaignQuest(questID) then
        return "Campaign"
    end
end

local function IsRecurring(questID)
    local kinds = Enum and Enum.QuestFrequency
    if not kinds then return false end
    local logIndex = C_QuestLog.GetLogIndexForQuestID(questID)
    local info = logIndex and C_QuestLog.GetInfo(logIndex)
    local frequency = info and info.frequency
    return frequency ~= nil and (frequency == kinds.Daily or frequency == kinds.Weekly
        or frequency == kinds.ResetByScheduler)
end

local COMPLETE = {
    Campaign = "CampaignActiveQuestIcon",
    Calling = "CampaignActiveDailyQuestIcon",
    Recurring = "Recurringactivequesticon",
    Legendary = "legendaryactivequesticon",
    Important = "importantactivequesticon",
    Meta = "Wrapperactivequesticon",
}
local IN_PROGRESS = {
    Campaign = "CampaignInProgressQuestIcon",
    Calling = "CampaignInProgressQuestIcon",
    Recurring = "RepeatableInProgressquesticon",
    Legendary = "legendaryInProgressquesticon",
    Important = "importantInProgressquesticon",
    Meta = "WrapperInProgressquesticon",
}

-- Returns asset, isAtlas for a quest in the log.
function QuestIcons.Get(questID)
    local kind = GetClassification(questID)
    -- Blizzard's order: campaign and calling win over daily/weekly, which wins
    -- over the rest. Meta quests are never shown as recurring.
    if kind ~= "Campaign" and kind ~= "Calling" and kind ~= "Meta" and IsRecurring(questID) then
        kind = "Recurring"
    end
    if C_QuestLog.IsComplete(questID) then
        if kind then return COMPLETE[kind], true end
        return "Interface\\GossipFrame\\ActiveQuestIcon", false
    end
    return kind and IN_PROGRESS[kind] or "SideInProgressquesticon", true
end
