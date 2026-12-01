-- utils/RowPreview.lua: the addon-owned hover tooltip. Loads a fresh module
-- instance against temporary globals, restored afterwards.
local addon, secret = ...

local names = { "CreateFrame", "C_QuestLog", "C_Map", "C_CampaignInfo", "C_QuestLine", "C_PerksActivities",
    "GetQuestUiMapID", "GetAchievementInfo", "GetAchievementNumCriteria", "GetAchievementCriteriaInfo",
    "IsInGroup", "IsInRaid", "UnitExists", "UnitIsUnit", "UnitName", "UnitClass", "RAID_CLASS_COLORS" }
local saved = {}
for _, name in ipairs(names) do saved[name] = _G[name] end

-- Tooltip mock: records lines and fails loudly on data setters that taint.
local created, tip = {}, nil
local function newTip()
    local t = { lines = {}, shown = false }
    function t:SetOwner(owner) self.owner = owner; self.lines = {} end
    function t:SetText(text, r, g, b) self.lines[#self.lines + 1] = { text, r, g, b } end
    function t:AddLine(text, r, g, b) self.lines[#self.lines + 1] = { text, r, g, b } end
    function t:Show() self.shown = true end
    function t:Hide() self.shown = false end
    function t:SetHyperlink() error("SetHyperlink must never be used") end
    return t
end
function CreateFrame(kind, name, parent, template)
    created[#created + 1] = { kind = kind, name = name, parent = parent, template = template }
    tip = newTip()
    return tip
end
local function texts() local out = {}; for _, l in ipairs(tip.lines) do out[#out + 1] = l[1] end; return out end
local function has(text) for _, l in ipairs(tip.lines) do if l[1] == text then return l end end end

local objectives = {
    { text = "0/5 Boars", finished = false },
    { text = "Talk to Bob", finished = true },
    { text = secret, finished = false },
    { text = "", finished = false },
}
local calls = 0
local onQuest = {}
C_QuestLog = {
    GetTitleForQuestID = function(id) return id == 1 and "Test Quest" or (id == 2 and secret) or "Step " .. id end,
    IsUnitOnQuest = function(unit, id) return onQuest[unit] == id end,
    IsQuestFlaggedCompleted = function(id) return id == 31 end,
    IsOnQuest = function(id) return id == 32 end,
}
C_Map, C_CampaignInfo, C_QuestLine, C_PerksActivities = nil, nil, nil, nil
GetQuestUiMapID = nil
IsInGroup, IsInRaid = function() return false end, function() return false end
UnitExists, UnitIsUnit = function() return true end, function(unit) return unit == "player" end
local units = { party1 = { "Ann", "MAGE" }, party2 = { "Bob", "ROGUE" } }
UnitName = function(unit) return units[unit] and units[unit][1] end
UnitClass = function(unit) local u = units[unit]; if u then return u[2], u[2], 1 end end
RAID_CLASS_COLORS = { MAGE = { r = .25, g = .78, b = .92 } }

local preview = assert(loadfile("utils/RowPreview.lua"))
local P = { Secret = addon.Secret }
preview("test", P)
local view = P.RowPreview.New(function(id) calls = calls + 1; return objectives end)

-- The tooltip is not created until the first hover, and Hide before then is safe.
view.Hide()
assert(#created == 0, "tooltip must be created lazily")

-- Quest preview: addon-owned tooltip, readable objectives only.
local row = { questID = 1 }
view.Show(row)
assert(#created == 1 and created[1].name == "LunaObjectiveTrackerPreviewTooltip"
    and created[1].template == "GameTooltipTemplate" and created[1].parent == UIParent,
    "must create the addon-owned tooltip, not touch GameTooltip")
assert(tip.owner == row and tip.shown)
assert(tip.lines[1][1] == "Test Quest" and tip.lines[1][2] == 1, "title in gold")
assert(has("0/5 Boars")[2] == 0.8 and has("Talk to Bob")[2] == 0.5, "finished objectives are dimmed")
assert(#tip.lines == 3, "secret and empty objective text are skipped")
assert(calls == 1, "objectives come from the injected per-pass reader")
view.Show(row)
assert(#created == 1, "the tooltip is reused")

-- Hide closes it; a secret title falls back to the generic name.
view.Hide()
assert(not tip.shown)
view.Show({ questID = 2 })
assert(tip.lines[1][1] == (QUEST_LOG or "Quest"), "secret title is not displayed")

-- Party members on the quest, coloured by class.
IsInGroup = function() return true end
onQuest.party1, onQuest.party2 = 1, 3
view.Show({ questID = 1 })
assert(has("Party Members on Quest:") and has("Ann")[2] == .25 and not has("Bob"), table.concat(texts(), "|"))
IsInGroup = function() return false end
onQuest = {}

-- Campaign chapters with complete / current / pending colours.
C_CampaignInfo = {
    GetCampaignID = function() return 9 end,
    GetCampaignInfo = function() return { name = "Saga", chapterIDs = { 1, 2, 3 } } end,
    GetCurrentChapterID = function() return 2 end,
    GetCampaignChapterInfo = function(id) return { name = "Ch" .. id, isComplete = id == 1 } end,
}
P = { Secret = addon.Secret }
preview("test", P)
view = P.RowPreview.New(function() return objectives end)
view.Show({ questID = 1 })
assert(has("Saga Chapters:") and has("  Ch1")[3] == 1 and has("  Ch1")[2] == 0
    and has("  Ch2")[2] == 1 and has("  Ch2")[3] == 1 and has("  Ch3")[2] == 1 and has("  Ch3")[3] == 0.2,
    table.concat(texts(), "|"))

-- Quest line when there is no campaign; unknown titles request a load.
C_CampaignInfo = nil
local requested
C_Map = { GetBestMapForUnit = function() return 50 end }
GetQuestUiMapID = function() return 0 end
C_QuestLine = {
    GetQuestLineInfo = function() return { questLineID = 7, questLineName = "The Line" } end,
    GetQuestLineQuests = function() return { 30, 31, 1, 32, 33 } end,
}
C_QuestLog.RequestLoadQuestByID = function(id) requested = id end
C_QuestLog.GetTitleForQuestID = function(id) if id == 33 then return "" end return "Q" .. id end
P = { Secret = addon.Secret }
preview("test", P)
view = P.RowPreview.New(function() return objectives end)
view.Show({ questID = 1 })
assert(has("The Line:") and has("  Q31")[3] == 1 and has("  Q1")[2] == 1 and has("  Q32")[2] == 1, table.concat(texts(), "|"))
assert(has("  Q30")[2] == 0 and has("  Quest 33") and requested == 33, "earlier steps green, unknown titles load")

-- Achievements and perks activities.
GetAchievementInfo = function() return 5, "Big Deal", 0, false, 0, 0, 0, "Do it" end
GetAchievementNumCriteria = function() return 2 end
GetAchievementCriteriaInfo = function(_, i) return "Crit" .. i, 0, i == 1 end
C_PerksActivities = { GetPerksActivitiesInfo = function()
    return { activities = { { ID = 8, activityName = "Hunt", requirementsList = { { requirementText = "1/2", completed = true } } } } }
end }
P = { Secret = addon.Secret }
preview("test", P)
view = P.RowPreview.New(function() return objectives end)
view.Show({ achieID = 5 })
assert(tip.lines[1][1] == "Big Deal" and has("Do it") and has("Crit1")[3] == 1 and has("Crit2")[3] == 0.8)
view.Show({ perksActivityID = 8 })
assert(has("Hunt") and has("1/2")[2] == 0, "perks requirements")
tip.shown = false
view.Show({})
assert(not tip.shown, "a row with no quest, achievement or activity shows nothing")
print("PASS: row preview is lazy, addon-owned, secret-safe and covers quests, party, chains, achievements and perks")

for _, name in ipairs(names) do _G[name] = saved[name] end
