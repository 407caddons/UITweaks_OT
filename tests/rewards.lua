-- utils/QuestRewards.lua: reputation text, reward icons and their caches.
-- Loads a fresh module instance against temporary globals, restored afterwards.
local addon, setCombat, secret = ...

local names = { "C_QuestLog", "GetTime", "GetNumQuestLogRewardFactions", "GetQuestLogRewardFactionInfo",
    "GetFactionInfoByID", "GetNumQuestLogRewards", "GetQuestLogRewardInfo", "GetNumQuestLogChoices",
    "GetQuestLogChoiceInfo", "GetNumQuestLogRewardCurrencies", "GetQuestLogRewardCurrencyInfo",
    "GetQuestLogRewardMoney", "C_Reputation" }
local saved = {}
for _, name in ipairs(names) do saved[name] = _G[name] end

local now, selected, selections, logged = 100, 5, {}, { [11] = 1, [12] = 2, [13] = 3 }
local factions, items, choices, currencies, money = {}, {}, {}, nil, 0
local reads = 0
local combatBefore = InCombatLockdown()

function GetTime() return now end
C_Reputation = nil
C_QuestLog = {
    GetLogIndexForQuestID = function(id) return logged[id] or 0 end,
    GetSelectedQuest = function() return selected end,
    SetSelectedQuest = function(id) selected = id; selections[#selections + 1] = id end,
    GetQuestRewardCurrencies = function() return currencies end,
}
function GetNumQuestLogRewardFactions() reads = reads + 1; return #factions end
function GetQuestLogRewardFactionInfo(i) return factions[i][1], factions[i][2] end
function GetFactionInfoByID(id) return "Faction" .. id end
function GetNumQuestLogRewards() return #items end
function GetQuestLogRewardInfo(i) return "item", items[i] end
function GetNumQuestLogChoices() return #choices end
function GetQuestLogChoiceInfo(i) return "choice", choices[i] end
function GetNumQuestLogRewardCurrencies() return 0 end
function GetQuestLogRewardMoney() return money end

local rewardsAddon = { Secret = addon.Secret, db = { showQuestReputation = true, showQuestRewardIcons = true,
    showWQRewardIcons = true } }
assert(loadfile("utils/QuestRewards.lua"))("test", rewardsAddon)
local R = rewardsAddon.QuestRewards
local function reset()
    for i = #selections, 1, -1 do selections[i] = nil end
    selected, reads = 5, 0
end

-- Reputation: selects the quest, reads, restores the previous selection, formats the signed amount.
factions = { { 100, 25000 }, { 200, -1000 } }
local text = R.GetReputationText(11)
assert(text:find("+250", 1, true) and text:find("Faction100", 1, true), text)
assert(text:find("-10", 1, true) and text:find("Faction200", 1, true), text)
assert(text:find("FF66CC66", 1, true) and text:find("FFFF6666", 1, true), "gain green, loss red")
assert(selections[1] == 11 and selections[2] == 5 and selected == 5, "must restore the previous selection")

-- Cached: a repeat read neither selects nor re-reads.
reset()
assert(R.GetReputationText(11) == text and #selections == 0 and reads == 0, "second read must come from the cache")

-- Empty results are cached too and rechecked only after RECHECK_EMPTY.
factions = {}
reset()
assert(R.GetReputationText(12) == "" and reads == 1)
reset()
assert(R.GetReputationText(12) == "" and reads == 0, "empty result must not re-select every render")
factions = { { 300, 5000 } }
now = now + R.RECHECK_EMPTY - 1
assert(R.GetReputationText(12) == "" and reads == 0, "still inside the recheck window")
now = now + 2
assert(R.GetReputationText(12):find("+50", 1, true), "empty result is read again after the window")

-- Combat: never selects; returns the cached text, or "" when there is none.
setCombat(true)
reset()
assert(R.GetReputationText(11) == text and #selections == 0, "combat returns the cache")
assert(R.GetReputationText(13) == "" and #selections == 0 and reads == 0, "combat must not read uncached quests")
setCombat(false)
assert(R.GetReputationText(13) ~= "" and #selections == 2, "out of combat the read happens")

-- Setting off, unknown quest and secret values.
rewardsAddon.db.showQuestReputation = false
assert(R.GetReputationText(11) == "")
rewardsAddon.db.showQuestReputation = true
reset()
assert(R.GetReputationText(999) == "" and #selections == 0, "a quest not in the log is never selected")
factions = { { secret, 1000 }, { 400, secret }, { 0, 1000 }, { 500, 0 } }
R.Forget(12)
assert(R.GetReputationText(12) == "", "secret, zero and non-positive entries are skipped")

-- Forget drops the cached value so the next read is fresh.
factions = { { 600, 10000 } }
R.Forget(11)
reset()
assert(R.GetReputationText(11):find("+100", 1, true) and #selections == 2, "Forget forces a fresh read")

-- A reader that errors is cached as empty and restores the selection.
reset()
GetNumQuestLogRewardFactions = function() reads = reads + 1; error("boom") end
R.Forget(11)
assert(R.GetReputationText(11) == "" and selected == 5, "errors are contained and selection restored")
assert(R.GetReputationText(11) == "" and reads == 1, "a failed read is cached")
GetNumQuestLogRewardFactions = function() reads = reads + 1; return #factions end
print("PASS: quest reputation text, selection restore, caching, combat guard and invalid values")

-- Reward icons: item, then choice, then currency, then gold, otherwise nothing.
local function icon(id) R.Forget(id); return R.GetIcon(id) end
items, choices, currencies, money = { 111 }, { 222 }, nil, 5
assert(icon(11) == "|T111:0|t ", "item icon first")
items = {}
assert(icon(11) == "|T222:0|t ", "choice icon when there is no item")
choices = {}
currencies = { { texture = 333 } }
assert(icon(11) == "|T333:0|t ", "currency icon")
currencies = { { texture = nil } }
assert(icon(11):find("Auctioneer", 1, true), "currency without a texture uses the generic marker")
currencies = nil
assert(icon(11):find("GoldIcon", 1, true), "gold icon")
money = 0
assert(icon(11) == "", "no rewards, no icon")
items, money = { 111 }, 0
reset()
R.Forget(12)
assert(R.GetIcon(12) == "|T111:0|t " and selections[1] == 12 and selected == 5)
reset()
assert(R.GetIcon(12) == "|T111:0|t " and #selections == 0, "icons are cached")
setCombat(true)
assert(R.GetIcon(13) == "" and #selections == 0, "no icon reads in combat")
setCombat(false)
rewardsAddon.db.showQuestRewardIcons = false
assert(R.GetIcon(12) == "")
print("PASS: quest reward icons by reward kind, caching and combat guard")

-- World quest icon: generic marker by kind, no quest selection.
reset()
items, currencies, money = { 1 }, nil, 0
assert(R.GetWorldQuestIcon(11):find("Banker", 1, true))
items, currencies = {}, { { texture = 1 } }
assert(R.GetWorldQuestIcon(11):find("Auctioneer", 1, true))
currencies, money = nil, 9
assert(R.GetWorldQuestIcon(11):find("GoldIcon", 1, true))
money = 0
assert(R.GetWorldQuestIcon(11) == "")
rewardsAddon.db.showWQRewardIcons = false
items = { 1 }
assert(R.GetWorldQuestIcon(11) == "" and #selections == 0)
print("PASS: world quest reward icon kinds and setting")

setCombat(combatBefore)
for _, name in ipairs(names) do _G[name] = saved[name] end
