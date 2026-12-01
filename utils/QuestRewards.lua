-- Quest reward readers: reputation text, reward icons for regular quests and the
-- world-quest reward icon. Pure data readers with their own caches; the tracker
-- only asks for strings. Every Blizzard query goes through the Secret facades.
local _, addonTable = ...
if addonTable.disabledByEllesmere then return end

local Secret = addonTable.Secret
local QuestRewards = {}
addonTable.QuestRewards = QuestRewards

-- Read-only local facade: the real C_QuestLog is never modified.
local C_QuestLog = Secret.QueryAPI(_G.C_QuestLog)

local RewardAPI = {
    NumRewards = Secret.WrapQuery(GetNumQuestLogRewards, 0),
    Money = Secret.WrapQuery(GetQuestLogRewardMoney, 0),
    RewardInfo = Secret.WrapQuery(GetQuestLogRewardInfo),
    NumChoices = Secret.WrapQuery(GetNumQuestLogChoices, 0),
    ChoiceInfo = Secret.WrapQuery(GetQuestLogChoiceInfo),
    NumCurrencies = Secret.WrapQuery(GetNumQuestLogRewardCurrencies, 0),
    CurrencyInfo = Secret.WrapQuery(GetQuestLogRewardCurrencyInfo),
}

-- Seconds before an empty result is read again: reward data can arrive after the quest.
local RECHECK_EMPTY = 300
QuestRewards.RECHECK_EMPTY = RECHECK_EMPTY

local repCache = {}
local rewardIconCache = {}

-- Several reward APIs read the quest selected in the quest log (on Forever
-- they ignore any questID argument). Select the quest briefly, run reader and
-- restore the previous selection. Out of combat only; callers cache results
-- because rewards never change. Returns nil if the reader errors.
local function WithSelectedQuest(questID, reader)
    local logIndex = C_QuestLog.GetLogIndexForQuestID(questID)
    if not logIndex or logIndex == 0 or not C_QuestLog.SetSelectedQuest then return nil end
    local previous = C_QuestLog.GetSelectedQuest and C_QuestLog.GetSelectedQuest()
    local switched = previous ~= questID
    if switched then C_QuestLog.SetSelectedQuest(questID) end
    local ok, result = pcall(reader, questID)
    if switched and previous and previous ~= 0 then C_QuestLog.SetSelectedQuest(previous) end
    if ok then return result end
end
QuestRewards.WithSelectedQuest = WithSelectedQuest

-- Shared cache policy: a failed or empty read is cached too (and rechecked after
-- RECHECK_EMPTY), so nothing re-selects a quest on every render. In combat the
-- cache is all there is.
local function CachedRead(cache, questID, reader)
    local entry = cache[questID]
    if entry and (entry.text ~= "" or GetTime() - entry.time < RECHECK_EMPTY) then return entry.text end
    if InCombatLockdown() then return entry and entry.text or "" end
    local text = WithSelectedQuest(questID, reader) or ""
    cache[questID] = { text = text, time = GetTime() }
    return text
end

-- ============================================================
-- Reputation rewards
-- ============================================================
-- Measured on Forever (interface 16001): GetNumQuestLogRewardFactions() and
-- GetQuestLogRewardFactionInfo(i) read the quest selected in the quest log (their
-- extra arguments are ignored) and return factionID, rewardValue, where
-- rewardValue is 100x the amount the quest window shows (10000 -> +100).
local REP_VALUE_DIVISOR = 100
local REP_MAX_ENTRIES = 8

local function GetFactionNameByID(factionID)
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local ok, data = pcall(C_Reputation.GetFactionDataByID, factionID)
        if ok and type(data) == "table" and Secret.CanAccessValue(data.name) and type(data.name) == "string" then
            return data.name
        end
    end
    if GetFactionInfoByID then
        local ok, name = pcall(GetFactionInfoByID, factionID)
        if ok and Secret.CanAccessValue(name) and type(name) == "string" then return name end
    end
    return "Faction " .. factionID
end

local function ReadQuestReputations()
    local parts = {}
    local num = GetNumQuestLogRewardFactions()
    if type(num) ~= "number" or not Secret.CanAccessValue(num) then return "" end
    for i = 1, math.min(num, REP_MAX_ENTRIES) do
        local factionID, value = GetQuestLogRewardFactionInfo(i)
        if type(factionID) == "number" and type(value) == "number"
            and Secret.CanAccessValue(factionID) and Secret.CanAccessValue(value)
            and factionID > 0 and value ~= 0 then
            local amount = math.floor(value / REP_VALUE_DIVISOR + 0.5)
            local color = amount < 0 and "FFFF6666" or "FF66CC66"
            parts[#parts + 1] = string.format("|c%s%+d|r %s", color, amount, GetFactionNameByID(factionID))
        end
    end
    return table.concat(parts, ", ")
end

-- "+250 Faction, -10 Other" for the quest's reputation rewards, or "".
function QuestRewards.GetReputationText(questID)
    if not addonTable.db.showQuestReputation then return "" end
    if not (GetNumQuestLogRewardFactions and GetQuestLogRewardFactionInfo and C_QuestLog.SetSelectedQuest) then
        return ""
    end
    return CachedRead(repCache, questID, ReadQuestReputations)
end

-- ============================================================
-- Reward icons for regular quests
-- ============================================================
-- Shows the first reward item's own icon (then a choice item, then currency,
-- then gold). The questID is passed for Retail; Forever reads the selection.
local function TextureIcon(texture)
    if (type(texture) == "number" or type(texture) == "string") and texture ~= "" and texture ~= 0 then
        return "|T" .. texture .. ":0|t "
    end
end

local function ReadQuestRewardIcon(questID)
    if RewardAPI.RewardInfo and RewardAPI.NumRewards and (RewardAPI.NumRewards(questID) or 0) > 0 then
        local icon = TextureIcon(select(2, RewardAPI.RewardInfo(1, questID)))
        if icon then return icon end
    end
    if RewardAPI.ChoiceInfo and RewardAPI.NumChoices and (RewardAPI.NumChoices(questID) or 0) > 0 then
        local icon = TextureIcon(select(2, RewardAPI.ChoiceInfo(1)))
        if icon then return icon end
    end
    if C_QuestLog.GetQuestRewardCurrencies then
        local currencies = C_QuestLog.GetQuestRewardCurrencies(questID)
        local first = type(currencies) == "table" and currencies[1]
        if first then return TextureIcon(first.texture) or "|TInterface\\Minimap\\Tracking\\Auctioneer:0|t " end
    elseif RewardAPI.CurrencyInfo and RewardAPI.NumCurrencies and (RewardAPI.NumCurrencies() or 0) > 0 then
        return TextureIcon(select(2, RewardAPI.CurrencyInfo(1)))
            or "|TInterface\\Minimap\\Tracking\\Auctioneer:0|t "
    end
    if RewardAPI.Money and (RewardAPI.Money(questID) or 0) > 0 then return "|TInterface\\MoneyFrame\\UI-GoldIcon:0|t " end
    return ""
end

-- Icon markup (with a trailing space) for a regular quest's reward, or "".
function QuestRewards.GetIcon(questID)
    if not addonTable.db.showQuestRewardIcons then return "" end
    return CachedRead(rewardIconCache, questID, ReadQuestRewardIcon)
end

-- ============================================================
-- World quest reward icon
-- ============================================================
-- A generic marker by reward kind (item, currency, gold); needs no selection.
function QuestRewards.GetWorldQuestIcon(questID)
    if not addonTable.db.showWQRewardIcons then return "" end
    local ok, numRewards = pcall(function() return RewardAPI.NumRewards(questID) end)
    numRewards = ok and numRewards or 0
    local currencies = {}
    if C_QuestLog.GetQuestRewardCurrencies then
        local cOk, result = pcall(C_QuestLog.GetQuestRewardCurrencies, questID)
        if cOk and result then currencies = result end
    end
    local goldReward = 0
    if RewardAPI.Money then
        local gOk, result = pcall(RewardAPI.Money, questID)
        if gOk and result then goldReward = result end
    end
    if numRewards > 0 then return "|TInterface\\Minimap\\Tracking\\Banker:0|t " end
    if #currencies > 0 then return "|TInterface\\Minimap\\Tracking\\Auctioneer:0|t " end
    if goldReward > 0 then return "|TInterface\\MoneyFrame\\UI-GoldIcon:0|t " end
    return ""
end

-- Drop cached reads for a quest that was removed from the log.
function QuestRewards.Forget(questID)
    repCache[questID] = nil
    rewardIconCache[questID] = nil
end
