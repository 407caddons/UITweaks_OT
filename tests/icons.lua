-- Quest title icons: Blizzard's priority order, from C APIs only.
local addon = ...
local saved = { log = C_QuestLog, info = C_QuestInfoSystem, campaign = C_CampaignInfo, enum = Enum }
local quests = {}
C_QuestLog = {
    GetLogIndexForQuestID = function(id) return quests[id] and id end,
    GetInfo = function(id) return { frequency = quests[id].frequency } end,
    IsComplete = function(id) return quests[id] and quests[id].complete or false end,
}
C_QuestInfoSystem = { GetQuestClassification = function(id) return quests[id] and quests[id].class end }
C_CampaignInfo = { IsCampaignQuest = function(id) return id == 1 end }
Enum = {
    QuestClassification = { Important = 0, Legendary = 1, Campaign = 2, Calling = 3, Meta = 4, Recurring = 5, Normal = 7 },
    QuestFrequency = { Default = 0, Daily = 1, Weekly = 2, ResetByScheduler = 3 },
}
local function load() assert(loadfile("utils/QuestIcons.lua"))("test", addon); return addon.QuestIcons.Get end
local get = load()
local function check(class, frequency, complete, asset, atlas)
    quests[1] = { class = class, frequency = frequency, complete = complete }
    local a, b = get(1)
    assert(a == asset and b == atlas, tostring(a) .. " expected " .. asset)
end
check(7, 0, false, "SideInProgressquesticon", true)
check(7, 0, true, "Interface\\GossipFrame\\ActiveQuestIcon", false)
check(7, 1, false, "RepeatableInProgressquesticon", true)
check(0, 2, true, "Recurringactivequesticon", true)
check(0, 0, true, "importantactivequesticon", true)
check(2, 1, true, "CampaignActiveQuestIcon", true)
check(3, 1, false, "CampaignInProgressQuestIcon", true)
check(4, 2, false, "WrapperInProgressquesticon", true)
check(1, 0, false, "legendaryInProgressquesticon", true)
assert(get(99) == "SideInProgressquesticon", "a quest outside the log still gets an icon")
C_QuestInfoSystem, Enum = nil, {}
get = load()
check(nil, nil, false, "CampaignInProgressQuestIcon", true)
C_QuestLog, C_QuestInfoSystem, C_CampaignInfo, Enum = saved.log, saved.info, saved.campaign, saved.enum
load()

-- Blizzard's Lua quest helpers write addon taint into caches the map reads.
for _, toc in ipairs({ "LunaUITweaks_ObjectiveTracker.toc", "LunaUITweaks_ObjectiveTracker_Camelot.toc" }) do
    for line in io.lines(toc) do
        local path = line:match("^([^#%s].-%.lua)%s*$")
        if path then
            local number = 0
            for code in io.lines((path:gsub("\\", "/"))) do
                number = number + 1
                code = code:gsub("%-%-.*$", "")
                for _, name in ipairs({ "QuestUtil", "QuestCache", "QuestEventListener" }) do
                    assert(not code:find("%f[%w_]" .. name), path .. ":" .. number .. " uses " .. name .. ", which taints the map")
                end
            end
        end
    end
end
print("PASS: quest icons use C APIs only and follow Blizzard's order")
