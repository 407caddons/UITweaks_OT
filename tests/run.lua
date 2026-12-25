-- Standalone regression tests. Run from the addon root with Lua 5.1+.
-- Mocks exercise value/lockdown boundaries, not WoW's actual taint engine.
unpack = unpack or table.unpack
local addon = {}
local secret = setmetatable({}, {
    __tostring = function() error("secret stringification") end,
    __concat = function() error("secret concatenation") end,
    __lt = function() error("secret comparison") end,
})
function canaccessvalue(value) return not rawequal(value, secret) end
assert(loadfile("utils/Secret.lua"))("test", addon)
local S = addon.Secret
local original = { text = "2/5", nested = { done = false } }
local copy, accessible = S.Snapshot(original)
assert(accessible and copy ~= original and copy.nested ~= original.nested)
assert(copy.nested.done == false)
assert(select(2, S.Snapshot({ finished = secret })) == false)
assert(select(2, S.Snapshot({ [secret] = "unsafe key" })) == false)
local cycle = {}; cycle.self = cycle
assert(select(2, S.Snapshot(cycle)) == false)
assert(select(2, S.Snapshot(0 / 0)) == false)
local a, b, c = S.WrapQuery(function() return nil, 7, false end)()
assert(a == nil and b == 7 and c == false, "nil tuple slots must be preserved")
assert(S.WrapQuery(function() return secret end, 0)() == 0)
assert(S.WrapQuery(function() error("restricted API") end, 0)() == 0)
assert(S.WrapQuery(nil) == nil)
local api = { GetData = function() return original end, SetData = function() end }
local facade = S.QueryAPI(api)
assert(facade ~= api and facade.SetData == api.SetData and facade.GetData ~= api.GetData)
assert(facade.GetData().text == "2/5")
local partial = S.QueryRows(function()
    return { { text = secret, finished = false }, { text = "2/5", finished = false, numFulfilled = secret } }
end, { "text", "finished", "numFulfilled" })()
assert(partial[1].text == nil and partial[1].finished == false)
assert(partial[2].text == "2/5" and partial[2].numFulfilled == nil)
print("PASS: secret snapshots, query fallbacks, tuple preservation, no global replacement")

local combat, selected = false, 101
local objectives = { { text = "0/5 Enemies", finished = false, numFulfilled = 0, numRequired = 5 } }
local scenario = { name = "Test Delve", currentStage = 1, numStages = 2 }
local step = { weightedProgress = 10, numCriteria = 1, title = "Test Stage", description = "" }
local criterion = { criteriaID = 77, description = "Enemies", quantity = 1, totalQuantity = 10, completed = false }
local achievementAmount = 1
local activityRequirement = { requirementText = "1/5 Activities", completed = false }
local accepted, watched, mutations, timers, frames = {}, {}, {}, {}, {}
local function mutation(name, id)
    assert(not combat, "protected-style action attempted in combat: " .. name)
    mutations[#mutations + 1] = { name, id }
end
function InCombatLockdown() return combat end
function GetLocale() return "enUS" end
function GetTime() return 100 end
function IsInInstance() return false, "none" end
function wipe(t) for k in pairs(t) do t[k] = nil end end
UIParent = {}
Enum = { QuestWatchType = { Automatic = 1 }, ContentTrackingType = { Achievement = 1 },
    WorldElapsedTimerTypes = { ChallengeMode = 1, ProvingGround = 2 } }
C_QuestLog = {
    GetQuestObjectives = function() return objectives end,
    GetNumQuestWatches = function() return 0 end,
    GetNumQuestLogEntries = function() return 0 end,
    IsOnQuest = function(id) return accepted[id] == true end,
    GetQuestWatchType = function(id) return watched[id] end,
    AddQuestWatch = function(id) mutation("watch", id); watched[id] = 1 end,
    IsComplete = function() return false end,
    IsWorldQuest = function() return false end,
    IsQuestTask = function() return false end,
}
C_SuperTrack = {
    GetSuperTrackedQuestID = function() return selected end,
    SetSuperTrackedQuestID = function(id) mutation("track", id); selected = id end,
}
C_Map = { GetBestMapForUnit = function() return nil end }
C_TaskQuest = { GetQuestTimeLeftMinutes = function() return nil end }
C_ScenarioInfo = {
    GetScenarioInfo = function() return scenario end,
    GetScenarioStepInfo = function() return step end,
    GetCriteriaInfo = function(i) if i == 1 then return criterion end end,
}
C_ContentTracking = { GetTrackedIDs = function() return { 700 } end }
function GetAchievementInfo(id) return id, "Test Achievement" end
function GetAchievementNumCriteria() return 1 end
function GetAchievementCriteriaInfo() return "Enemies", 0, false, achievementAmount, 10 end
C_PerksActivities = {
    GetTrackedPerksActivities = function() return { 800 } end,
    GetPerksActivitiesInfo = function()
        return { activities = { { ID = 800, activityName = "Test Activity", requirementsList = { activityRequirement } } } }
    end,
}
C_Timer = { After = function(_, func) timers[#timers + 1] = func end }
local methods = {}
local frame
function methods:RegisterEvent(event) self.events[event] = true end
function methods:UnregisterEvent(event) self.events[event] = nil end
function methods:UnregisterAllEvents() self.events = {} end
function methods:SetScript(event, script) self.scripts[event] = script end
function methods:Hide()
    local wasShown = self.shown
    self.shown = false
    if wasShown and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function methods:Show()
    local wasShown = self.shown
    self.shown = true
    if not wasShown and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function methods:HookScript(event, hook)
    local original = self.scripts[event]
    self.scripts[event] = function(...)
        if original then original(...) end
        hook(...)
    end
end
function methods:IsShown() return self.shown end
function methods:ClearFocus() end
function methods:HasFocus() return false end
function methods:GetText() return self.text or "" end
function methods:IsProtected() return self.protected or false end
function methods:SetAttribute(key, value) mutation("attribute", key); self[key] = value end
function methods:SetAlpha(value) self.alpha = value end
function methods:SetValue(value)
    self.value = value
    if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end
end
function methods:SetText(value) self.text = value end
function methods:SetTextColor(...) self.color = { ... } end
function methods:GetTop() return self.top end
function methods:GetBottom() return self.bottom end
function methods:GetRight() return self.right end
function methods:ClearAllPoints() mutation("anchors") end
function methods:SetPoint(...) mutation("anchors"); self.point = { ... } end
function methods:GetFrameLevel() return 1 end
function methods:GetStringHeight() return 14 end
function methods:CreateTexture() return frame() end
function methods:CreateFontString() return frame() end
function methods:GetHighlightTexture() return frame() end
function methods:GetThumbTexture() self.thumb = self.thumb or frame(); return self.thumb end
function methods:GetParent() return self.parent end
function methods:IsObjectType(kind) return self.kind == kind end
function methods:IsMouseOver() return self.mouseOver or false end
function methods:SetScrollChild(child) self.child = child end
function methods:GetVerticalScroll() return self.scroll or 0 end
function methods:SetVerticalScroll(value)
    self.scroll = value
    if self.scripts.OnVerticalScroll then self.scripts.OnVerticalScroll(self, value) end
end
function methods:SetHeight(value) self.height = value end
function methods:SetWidth(value) self.width = value end
function methods:SetSize(width, height) self.width, self.height = width, height end
function methods:GetWidth() return self.width or 300 end
function methods:GetSize() return self.width or 300, self.height or 500 end
frame = function()
    return setmetatable({ scripts = {}, events = {}, protected = false, shown = false }, { __index = function(_, key)
        if methods[key] then return methods[key] end
        if key:match("^Set") or key:match("^Get") or key:match("^Register") or key:match("^Enable")
            or key:match("^Hook") or key:match("^Start") or key:match("^Stop") then return function() end end
    end })
end
function CreateFrame(kind, name, parent, template)
    local object = frame()
    object.kind, object.template, object.parent = kind, template, parent
    frames[#frames + 1] = object
    if parent then
        parent.children = parent.children or {}
        parent.children[#parent.children + 1] = object
    end
    if name then _G[name] = object end
    return object
end
addon.db = { enabled = true, autoTrackQuests = true, restoreSuperTrack = true,
    activeQuestColor = { r = 0, g = 1, b = 0 }, completedObjectiveCheckmark = false }
addon.charDB = { collapsed = {}, favoriteQuests = {}, zoneFilter = "all" }
addon.Core = { SafeAfter = C_Timer.After }
assert(loadfile("utils/Deferred.lua"))("test", addon)
assert(loadfile("utils/QuestModel.lua"))("test", addon)
assert(loadfile("utils/QuestFilter.lua"))("test", addon)
assert(loadfile("utils/FilterBar.lua"))("test", addon)

-- Search/zone filter logic: AND terms, case-insensitive, secret-safe, filter modes.
do
    local F = addon.QuestFilter
    local savedCharDB = addon.charDB
    addon.charDB = {}
    function GetRealZoneText() return "Durotar" end
    function GetZoneText() return "Razor Hill" end
    assert(not F.IsActive() and F.Matches({ "anything" }), "empty filter must match everything")
    assert(F.SetQuery("  Boar  durotar ") == true and F.IsSearching() and F.GetQuery() == "Boar  durotar")
    assert(F.SetQuery("Boar  durotar") == false, "unchanged query must not report a change")
    assert(F.Matches({ "Durotar", "Hunt the Boars", "0/8 Boar slain" }), "terms may match different parts")
    assert(not F.Matches({ "Durotar", "Hunt the Wolves", "0/8 Wolf slain" }), "every term must be present")
    assert(F.Matches({ "DUROTAR", "BOAR" }), "matching is case-insensitive")
    assert(F.Matches({ secret, "Boar", "Durotar" }), "unreadable parts are skipped, not fatal")
    assert(not F.Matches({ secret }), "unreadable text never matches")
    assert(F.Matches({ "a.b(c" }) == false and (F.SetQuery("a.b(c") and F.Matches({ "xa.b(cx" })),
        "terms are plain text, not patterns")
    F.SetQuery("")
    assert(not F.IsSearching() and not F.IsActive())
    local here, display = F.GetHereNames()
    assert(here.durotar and here["razor hill"] and display == "Durotar")
    assert(F.GetZoneMode() == "all" and F.ZoneMatches("Elwynn Forest", here))
    F.SetZoneMode("here")
    assert(F.IsActive() and F.ZoneMatches("Durotar", here) and not F.ZoneMatches("Elwynn Forest", here))
    assert(not F.ZoneMatches(secret, here))
    assert(addon.charDB.zoneFilter == "here", "filter choice persists in the per-character DB")
    for _, mode in ipairs({ "done", "low", "instance" }) do
        F.SetZoneMode(mode)
        assert(F.GetZoneMode() == mode and F.IsActive(), "status chips are real filter modes")
        assert(F.ZoneMatches("Elwynn Forest", here), "status chips do not filter by zone")
    end
    F.SetZoneMode("Elwynn Forest")
    assert(F.GetZoneMode() == "all" and addon.charDB.zoneFilter == "all", "zone names are no longer modes")
    addon.charDB.zoneFilter = "Elwynn Forest" -- saved by an older version
    assert(F.GetZoneMode() == "all" and not F.IsActive(), "a stale saved zone must not leave a chip-less filter")
    addon.charDB = savedCharDB
    print("PASS: search terms, secret-safe matching, filter modes and per-character persistence")
end

-- Search box + the five filter chips build and update on the frame mock without errors.
do
    local F = addon.QuestFilter
    local changes = 0
    local savedCharDB = addon.charDB
    addon.charDB = {}
    local barFrame = addon.FilterBar.Create({}, frame(), function() changes = changes + 1 end)
    assert(barFrame and addon.FilterBar.Create({}, frame(), function() end) == barFrame, "bar is created once")
    addon.FilterBar.Update({ all = 5, here = 2, done = 1, low = 3, instance = 4, hereName = "Durotar" })
    local chipScroll = barFrame.children[2]
    local chipRow = chipScroll.child.children
    assert(#chipRow == 5, "only All, Here, Completed, Low level and Dungeon/Raid chips exist")
    local labels = {}
    for i, chip in ipairs(chipRow) do labels[i] = chip.label.text end
    assert(labels[1] == "All 5" and labels[2] == "Here 2" and labels[3] == "Completed 1" and labels[4] == "Low level 3"
        and labels[5] == "Dungeon/Raid 4")
    chipRow[4].scripts.OnClick(chipRow[4])
    assert(F.GetZoneMode() == "low" and changes == 1)
    chipRow[4].scripts.OnClick(chipRow[4])
    assert(F.GetZoneMode() == "all", "clicking the selected chip returns to All")
    chipRow[5].scripts.OnClick(chipRow[5])
    assert(F.GetZoneMode() == "instance")
    addon.FilterBar.Update({ all = 0, here = 0, hereName = "" })
    addon.charDB = savedCharDB
    for i = #mutations, 1, -1 do mutations[i] = nil end -- bar layout is addon-owned, not under test below
    print("PASS: filter bar creation and chip updates")
end

-- Addon-owned quest menu: combat guard, two-click confirm, outside-click and combat close.
assert(loadfile("utils/QuestMenu.lua"))("test", addon)
do
    function GetCursorPosition() return 100, 200 end
    UIParent.GetEffectiveScale = function() return 1 end
    local ran = {}
    local entries = {
        { text = "Super-track", func = function() ran[#ran + 1] = "track" end },
        { text = "Share with party", disabled = true, func = function() ran[#ran + 1] = "share" end },
        { text = "Abandon quest", confirm = "Click again to abandon", func = function() ran[#ran + 1] = "abandon" end },
    }
    combat = true
    assert(addon.QuestMenu.Open("Quest", entries) == nil, "menu must not open in combat")
    combat = false
    local menu = addon.QuestMenu.Open("Quest", entries)
    assert(menu and menu.shown and menu.events.GLOBAL_MOUSE_DOWN and menu.events.PLAYER_REGEN_DISABLED)
    local menuRows = {}
    for _, child in ipairs(menu.children) do
        if child.kind == "Button" then menuRows[#menuRows + 1] = child end
    end
    assert(#menuRows == 3 and menuRows[1].label.text == "Super-track")
    menuRows[2].scripts.OnClick(menuRows[2])
    assert(#ran == 0 and menu.shown, "disabled entries do nothing")
    menuRows[3].scripts.OnClick(menuRows[3])
    assert(#ran == 0 and menu.shown and menuRows[3].label.text == "Click again to abandon",
        "the first click on a destructive entry only arms it")
    menuRows[3].scripts.OnClick(menuRows[3])
    assert(ran[1] == "abandon" and not menu.shown, "the second click confirms and closes")
    addon.QuestMenu.Open("Quest", entries)
    assert(menuRows[3].label.text == "Abandon quest", "reopening disarms the confirmation")
    menu.mouseOver = true
    menu.scripts.OnEvent(menu, "GLOBAL_MOUSE_DOWN")
    assert(menu.shown, "clicks inside keep the menu open")
    menu.mouseOver = false
    menu.scripts.OnEvent(menu, "GLOBAL_MOUSE_DOWN")
    assert(not menu.shown and not next(menu.events), "an outside click closes and unregisters")
    addon.QuestMenu.Open("Quest", { entries[1] })
    assert(not menuRows[2].shown and not menuRows[3].shown, "unused rows are hidden")
    menuRows[1].scripts.OnClick(menuRows[1])
    assert(ran[2] == "track" and not menu.shown)
    addon.QuestMenu.Open("Quest", entries)
    menu.scripts.OnEvent(menu, "PLAYER_REGEN_DISABLED")
    assert(not menu.shown, "entering combat closes the menu")
    for i = #mutations, 1, -1 do mutations[i] = nil end -- menu layout is addon-owned, not under test below
    print("PASS: quest menu combat guard, two-click confirm, disabled entries and closing")
end

assert(loadfile("utils/QuestRewards.lua"))("test", addon)
assert(loadfile("utils/RowPreview.lua"))("test", addon)
assert(loadfile("ObjectiveTracker.lua"))("test", addon)

local function upvalue(func, name)
    for i = 1, 100 do
        local label, value = debug.getupvalue(func, i)
        if not label then break end
        if label == name then return value, i end
    end
    error("Missing upvalue " .. name)
end
local function setUpvalue(func, name, value)
    local _, index = upvalue(func, name)
    debug.setupvalue(func, index, value)
end
local update = addon.ObjectiveTracker.UpdateContent
local refresh = upvalue(update, "RefreshCombatObjectives")
local pool = upvalue(refresh, "itemPool")
local row = frame()
row.questID, row.objectiveIndex, row.released = 101, 1, false
row.Text, row.ProgressBar = frame(), frame()
row.questTitleColor = { r = 1, g = 1, b = 1 }
pool[1] = row
combat = true
refresh()
assert(row.Text.text == "0/5 Enemies" and row.ProgressBar.shown and row.ProgressBar.value == 0)
objectives[1].text, objectives[1].numFulfilled = "3/5 Enemies", 3
refresh()
assert(row.Text.text == "3/5 Enemies" and row.ProgressBar.value == 60)
selected = 202
refresh()
assert(not row.ProgressBar.shown and row.Text.color[1] == 1, "old quest must lose highlight")
selected = 101
refresh()
assert(row.ProgressBar.shown, "previously hidden progress must appear in combat")
objectives[1].finished = true
refresh()
assert(row.Text.text:find("00FF00") and not row.ProgressBar.shown)
local lastText = row.Text.text
objectives[1].finished = secret
refresh()
assert(row.Text.text == lastText, "inaccessible snapshot must retain last readable text")
objectives[1].finished, objectives[1].text, objectives[1].numFulfilled = false, "4/5 Enemies", secret
refresh()
assert(row.Text.text == "4/5 Enemies" and row.ProgressBar.value == 80,
    "readable text progress must still update when a numeric counter is secret")
selected = secret
local lastColor = row.Text.color
refresh()
assert(row.Text.color == lastColor, "inaccessible selection must not erase highlight")
row.objectiveIndex = nil
row.combatRefresh = function() return "Scenario: 7/10" end
refresh()
assert(row.Text.text == "Scenario: 7/10")
row.combatRefresh = function() return secret end
refresh()
assert(row.Text.text == "Scenario: 7/10")
assert(#mutations == 0, "combat refresh must not change secure attributes or anchors")
print("PASS: combat progress, newly visible bars, completion, highlight changes, last-safe text")

-- Optional bars on every objective, and tall bars only where layout reserved room.
do
    objectives[1].text, objectives[1].finished, objectives[1].numFulfilled = "2/5 Enemies", false, 2
    local bars = frame()
    bars.questID, bars.objectiveIndex, bars.released = 101, 1, false
    bars.Text, bars.ProgressBar = frame(), frame()
    wipe(pool); pool[1] = bars
    selected = 202
    combat = true
    refresh()
    assert(not bars.ProgressBar.shown, "by default only the super-tracked quest has bars")
    addon.db.showAllObjectiveProgress = true
    refresh()
    assert(bars.ProgressBar.shown and bars.ProgressBar.value == 40 and bars.ProgressBar.alpha == 1,
        "all-objectives mode shows bars on other quests too")
    bars.ProgressBar:Hide()
    addon.db.progressBarHeight = 8
    refresh()
    assert(not bars.ProgressBar.shown, "a tall bar must not overlay a row without reserved space")
    bars.progressReserved = true
    refresh()
    assert(bars.ProgressBar.shown, "a row with reserved space can show a tall bar in combat")
    addon.db.showAllObjectiveProgress, addon.db.progressBarHeight = nil, nil
    wipe(pool); pool[1] = row -- the following tests continue in combat with the original row
    print("PASS: optional all-objective bars and height-aware combat overlay")
end

local autoFrame
for _, object in ipairs(frames) do
    local callback = object.scripts.OnEvent
    if callback then
        for i = 1, 30 do
            local name = debug.getupvalue(callback, i)
            if not name then break end
            if name == "AutoTrackQuest" then autoFrame = object end
        end
    end
end
assert(autoFrame)
local queueTracking = upvalue(upvalue(autoFrame.scripts.OnEvent, "AutoTrackQuest"), "QueueTrackingReplay")
local deferred = upvalue(queueTracking, "deferred")
selected = 0
accepted[303] = true
autoFrame.scripts.OnEvent(autoFrame, "QUEST_ACCEPTED", 303)
assert(#mutations == 0, "auto watch must defer during combat")
combat = false
deferred.Flush()
assert(watched[303] and selected == 303)
local count = #mutations
combat = true
accepted[404] = true
autoFrame.scripts.OnEvent(autoFrame, "QUEST_ACCEPTED", 404)
accepted[404] = false
combat = false
deferred.Flush()
assert(#mutations == count, "removed quest must not replay")
combat = true
accepted[505] = true
autoFrame.scripts.OnEvent(autoFrame, "QUEST_ACCEPTED", 505)
addon.db.enabled = false
combat = false
deferred.Flush()
assert(#mutations == count, "disabled addon must discard queued watches")
print("PASS: combat-deferred auto tracking, removed quests, disable cancellation")

local sync = upvalue(update, "SyncQuestItemControls")
local viewport = frame(); viewport.top, viewport.bottom = 300, 100
setUpvalue(sync, "scrollFrame", viewport)
row.itemLink, row.shown, row.top, row.right, row.ItemBtn = "item:123", true, 250, 400, frame()
sync()
assert(row.ItemBtn.shown and row.ItemBtn.point[5] == 250)
row.top = 310
sync()
assert(not row.ItemBtn.shown, "clipped button must be hidden")
row.top = 110
sync()
assert(not row.ItemBtn.shown, "partially clipped button must be hidden")
local changes = #mutations
combat = true
sync()
assert(#mutations == changes, "scroll synchronisation must not move secure buttons in combat")
print("PASS: scroll item-button positioning, viewport clipping, combat guard")

addon.db.enabled = true
combat = false
local replay = upvalue(queueTracking, "ReplayPendingTracking")
local checkRestore = upvalue(replay, "CheckRestoreSuperTrack")
local queuedBefore = #timers
checkRestore()
assert(#timers == queuedBefore + 1)
addon.db.enabled = false
timers[#timers]()
assert(#mutations == changes)
print("PASS: delayed restoration is cancelled when disabled")

addon.db.enabled = true
addon.charDB.collapsed = {}
combat = false
selected = 0
wipe(pool)
local renderers = upvalue(update, "sectionRenderers")
local addLine = upvalue(renderers.scenarios, "AddLine")
local state = upvalue(addLine, "ucState")
for key, value in pairs({ width = 300, yOffset = -5, indent = 0, sectionHeaderSize = 14,
    detailSize = 12, questNameSize = 14, questPadding = 2,
    sectionHeaderFont = "test", detailFont = "test", questNameFont = "test",
    sectionHeaderColor = { r = 1, g = 1, b = 1 }, questNameColor = { r = 1, g = 1, b = 1 },
    objectiveColor = { r = 1, g = 1, b = 1 } }) do state[key] = value end
renderers.scenarios()
renderers.achievements()
renderers.travelersLog()
local scenarioRow, weightedRow, achievementRow, activityRow
for _, item in ipairs(pool) do
    if item.Text.text == "Enemies (1/10)" then
        if not scenarioRow then scenarioRow = item else achievementRow = item end
    elseif item.Text.text:find("10%% Complete") then weightedRow = item
    elseif item.Text.text == "1/5 Activities" then activityRow = item end
end
assert(scenarioRow and weightedRow and achievementRow and activityRow)
combat = true
criterion.quantity, step.weightedProgress, achievementAmount = 7, 70, 8
activityRequirement.requirementText = "3/5 Activities"
local beforeRefresh = #mutations
refresh()
assert(scenarioRow.Text.text == "Enemies (7/10)")
assert(weightedRow.Text.text:find("70%% Complete"))
assert(achievementRow.Text.text == "Enemies (8/10)")
assert(activityRow.Text.text == "3/5 Activities")
criterion.quantity, step.weightedProgress = secret, secret
refresh()
assert(scenarioRow.Text.text == "Enemies (7/10)" and weightedRow.Text.text:find("70%% Complete"))
scenario.currentStage = 2
criterion.quantity = 9
refresh()
assert(scenarioRow.Text.text == "Enemies (7/10)", "new stage must not overwrite previous-stage row")
assert(#mutations == beforeRefresh, "non-quest combat updates must not change secure layout")
print("PASS: actual scenario, achievement and Traveler's Log combat bindings")

-- Render time: a shown bar takes its own space below the objective text.
do
    combat = false
    assert(upvalue(upvalue(renderers.worldQuests, "RenderSingleWQ"), "QuestRewards") == addon.QuestRewards,
        "tracker must use the shared QuestRewards module")
    local addObjectives = upvalue(upvalue(renderers.worldQuests, "RenderSingleWQ"), "AddQuestObjectives")
    upvalue(refresh, "questModel").BeginPass()
    addon.db.showAllObjectiveProgress, addon.db.progressBarHeight = true, 6
    state.yOffset = -5
    addObjectives(101)
    local objectiveRow = pool[#pool]
    assert(objectiveRow.objectiveIndex == 1 and objectiveRow.progressReserved)
    assert(objectiveRow.ProgressBar.shown and objectiveRow.ProgressBar.height == 6)
    assert(objectiveRow.height == 16 + 7 and state.yOffset == -5 - 16 - 7,
        "row and layout grow by the bar height plus a 1px gap")
    addon.db.showAllObjectiveProgress, addon.db.progressBarHeight = nil, nil
    print("PASS: progress bars reserve layout space at render time")
end

-- Bonus-objective bars, quest sort modes, quest-type filters and idle fade.
do
    combat = false
    local addObjectives = upvalue(upvalue(renderers.worldQuests, "RenderSingleWQ"), "AddQuestObjectives")
    local showProgress = upvalue(addObjectives, "ShowObjectiveProgress")
    local getBonus = upvalue(showProgress, "GetBonusObjectiveProgress")
    local taskFacade = upvalue(getBonus, "C_TaskQuest")
    local savedObjective, savedSelected = objectives[1], selected
    local savedInfo = taskFacade.GetQuestProgressBarInfo
    selected = 202
    objectives[1] = { text = "Bonus Objective", type = "progressbar", finished = false, numFulfilled = 0,
        numRequired = 100 }
    taskFacade.GetQuestProgressBarInfo = function() return 45 end
    addon.db.showBonusProgressBars = true
    addon.db.showAllObjectiveProgress = nil
    upvalue(refresh, "questModel").BeginPass()
    state.yOffset = -5
    addObjectives(101)
    local bonusRow = pool[#pool]
    assert(bonusRow.isBonusBar and bonusRow.ProgressBar.shown and bonusRow.ProgressBar.value == 45,
        "a progress-bar objective shows its own percentage without any other setting")
    taskFacade.GetQuestProgressBarInfo = function() return secret end
    objectives[1].text = "Bonus 30%"
    assert(getBonus(101, objectives[1]) == 30, "unreadable percentage falls back to the objective text")
    taskFacade.GetQuestProgressBarInfo = function() return 70 end
    combat = true
    refresh()
    assert(bonusRow.ProgressBar.value == 70 and bonusRow.ProgressBar.shown,
        "bonus bar keeps updating in combat")
    combat = false
    addon.db.showBonusProgressBars = false
    assert(getBonus(101, objectives[1]) == nil, "setting off disables bonus bars")
    addon.db.showBonusProgressBars = true
    assert(getBonus(101, { type = "monster", text = "3/5" }) == nil, "only progress-bar objectives qualify")
    taskFacade.GetQuestProgressBarInfo = savedInfo
    objectives[1], selected = savedObjective, savedSelected
    print("PASS: bonus objective progress bars (setting, secret fallback, combat updates)")
end
do
    combat = false
    local SortQuestList = upvalue(renderers.quests, "SortQuestList")
    local facade = upvalue(upvalue(SortQuestList, "SortKey"), "C_QuestLog")
    local trackerQuests = upvalue(SortQuestList, "trackerQuests")
    local data = {
        [1] = { dist = 30, level = 12, name = "Charlie", log = 3 },
        [2] = { dist = 10, level = 40, name = "alpha", log = 1 },
        [3] = { dist = 20, level = 5, name = "Bravo", log = 2 },
        [4] = { dist = nil, level = nil, name = nil, log = nil },
    }
    local saved = {}
    for _, key in ipairs({ "GetDistanceSqToQuest", "GetLogIndexForQuestID", "GetTitleForQuestID", "GetInfo" }) do
        saved[key] = facade[key]
    end
    facade.GetDistanceSqToQuest = function(id) return data[id].dist end
    facade.GetLogIndexForQuestID = function(id) return data[id].log or nil end
    facade.GetTitleForQuestID = function(id) return data[id].name end
    facade.GetInfo = function(index)
        for id, entry in pairs(data) do if entry.log == index then return { level = entry.level } end end
    end
    local function order(mode, list, indices)
        addon.db.questSortBy = mode
        list = list or { 1, 2, 3, 4 }
        SortQuestList(list, indices)
        return table.concat(list, ",")
    end
    assert(order("none") == "1,2,3,4", "no sort keeps the watch order")
    assert(order("distance") == "2,3,1,4", "nearest first, unknown distance last")
    assert(order("level") == "4,3,1,2", "by quest level, unknown first")
    assert(order("name") == "4,2,3,1", "empty name sorts first, then alpha, Bravo, Charlie")
    assert(order("log") == "2,3,1,4", "quest log order, unknown last")
    assert(order("bogus") == "1,2,3,4", "an unknown mode falls back to none")
    -- Index lists sort by the quest they point at.
    for i = 1, 4 do trackerQuests[i] = i * 10 end
    data[10], data[20], data[30], data[40] = data[2], data[3], data[1], data[4]
    assert(order("distance", { 1, 2, 3, 4 }, true) == "1,2,3,4", "indices map through trackerQuests")
    assert(order("name", { 3, 2, 1, 4 }, true) == "4,1,2,3", "index lists sort by the quest they hold")
    wipe(trackerQuests)
    for key, func in pairs(saved) do facade[key] = func end
    addon.db.questSortBy = "none"
    print("PASS: quest sort modes (distance, level, name, log) with per-sort keys")
end
do
    combat = false
    local QuestPassesFilter = upvalue(renderers.quests, "QuestPassesFilter")
    local hidden = upvalue(QuestPassesFilter, "IsHiddenByTypeFilter")
    local facade = upvalue(hidden, "C_QuestLog")
    local cache = upvalue(QuestPassesFilter, "filterResultCache")
    local saved = {}
    for _, key in ipairs({ "GetLogIndexForQuestID", "GetInfo", "IsRepeatableQuest", "IsAccountQuest",
        "IsQuestTrivial", "GetHeaderIndexForQuest" }) do saved[key] = facade[key] end
    Enum.QuestFrequency = { Default = 0, Daily = 1, Weekly = 2 }
    local quests = {
        [1] = { frequency = 0 }, [2] = { frequency = 1 }, [3] = { frequency = 2 },
        [4] = { frequency = 0, trivial = true }, [5] = { frequency = 0, account = true },
        [6] = { frequency = 0, repeatable = true },
    }
    facade.GetLogIndexForQuestID = function(id) return id end
    facade.GetInfo = function(id) return quests[id] and { frequency = quests[id].frequency } end
    facade.IsRepeatableQuest = function(id) return quests[id].repeatable == true end
    facade.IsAccountQuest = function(id) return quests[id].account == true end
    facade.IsQuestTrivial = function(id) return quests[id].trivial == true end
    facade.GetHeaderIndexForQuest = function() return nil end
    local function passes(id) wipe(cache); return QuestPassesFilter(id) end
    for id = 1, 6 do assert(passes(id), "no filters: every quest passes") end
    addon.db.hideRepeatableQuests = true
    assert(passes(1) and not passes(2) and not passes(3) and passes(4) and not passes(6),
        "repeatable toggle hides dailies, weeklies and repeatables")
    addon.db.hideRepeatableQuests, addon.db.hideTrivialQuests = false, true
    assert(passes(1) and passes(2) and not passes(4), "trivial toggle hides grey quests")
    addon.db.hideTrivialQuests, addon.db.hideAccountQuests = false, true
    assert(passes(1) and not passes(5), "account toggle hides account quests")
    facade.IsAccountQuest = nil
    assert(passes(5), "a client without the API never hides anything")
    addon.db.hideAccountQuests = false
    for key, func in pairs(saved) do facade[key] = func end
    Enum.QuestFrequency = nil
    wipe(cache)
    print("PASS: quest type filters (repeatable, trivial, account) with API feature detection")
end

-- The Dungeon/Raid chip goes by quest tag, or by type for world quests.
do
    local F = addon.QuestFilter
    local QuestPassesFilter = upvalue(renderers.quests, "QuestPassesFilter")
    local status = upvalue(QuestPassesFilter, "PassesStatusFilter")
    local isInstance = upvalue(status, "IsInstanceQuest")
    local facade = upvalue(isInstance, "C_QuestLog")
    local cache = upvalue(QuestPassesFilter, "filterResultCache")
    local savedTag, savedHeader, savedCharDB = facade.GetQuestTagInfo, facade.GetHeaderIndexForQuest, addon.charDB
    addon.charDB = {}
    facade.GetHeaderIndexForQuest = function() return nil end
    facade.GetQuestTagInfo = nil
    assert(isInstance(9001) == false, "a client without the API has no dungeon quests")
    local tags, reads = {
        [9001] = { tagID = 81 }, [9002] = { tagID = 62 }, [9003] = { tagID = 85 }, [9004] = { tagID = 88 },
        [9005] = { tagID = 89 }, [9006] = { tagID = 137, worldQuestType = 6 }, [9007] = { tagID = 141, worldQuestType = 8 },
        [9011] = { tagID = 1 }, [9012] = { tagID = 109, worldQuestType = 2 }, [9013] = {},
    }, 0
    facade.GetQuestTagInfo = function(id) reads = reads + 1; return tags[id] end
    F.SetZoneMode("instance")
    local function passes(id) wipe(cache); return QuestPassesFilter(id) end
    for id = 9001, 9007 do assert(passes(id), "dungeon/raid quest " .. id) end
    for id = 9011, 9013 do assert(not passes(id), "other quest " .. id) end
    local before = reads
    assert(passes(9001) and not passes(9011) and reads == before, "answers are cached")
    assert(not passes(9020), "a quest without a tag is not listed")
    tags[9020] = { tagID = 81 }
    assert(passes(9020), "a missing tag is asked for again")
    F.SetZoneMode("all")
    assert(passes(9011), "All shows everything")
    facade.GetQuestTagInfo, facade.GetHeaderIndexForQuest, addon.charDB = savedTag, savedHeader, savedCharDB
    wipe(cache)
    print("PASS: dungeon/raid filter by quest tag and world quest type")
end
do
    combat = false
    local applyFade = upvalue(addon.ObjectiveTracker.UpdateSettings, "ApplyIdleFade")
    local tick = upvalue(applyFade, "FadeTick")
    local realTime, realTimer = GetTime, C_Timer.NewTicker
    local now, over, tickers, cancelled = 100, false, 0, 0
    GetTime = function() return now end
    C_Timer.NewTicker = function() tickers = tickers + 1; return { Cancel = function() cancelled = cancelled + 1 end } end
    local body = { alpha = 1 }
    function body:SetAlpha(a) self.alpha = a end
    function body:GetAlpha() return self.alpha end
    function body:IsMouseOver() return over end
    setUpvalue(tick, "trackerBody", body)
    setUpvalue(applyFade, "trackerBody", body)
    addon.db.enabled, addon.db.locked, addon.db.fadeOpacity = true, true, 30
    addon.db.fadeWhenIdle = false
    applyFade()
    assert(tickers == 0 and body.alpha == 1, "no ticker while the setting is off")
    addon.db.fadeWhenIdle = true
    applyFade(); applyFade()
    assert(tickers == 1, "one ticker only, however often settings are applied")
    now = now + 1
    tick()
    assert(body.alpha < 1 and body.alpha > 0.3, "fades gradually when idle")
    for _ = 1, 20 do tick() end
    assert(math.abs(body.alpha - 0.30) < 0.001, "settles at the configured opacity")
    over = true; tick()
    assert(body.alpha > 0.3, "mouse-over brings it back")
    for _ = 1, 20 do tick() end
    assert(body.alpha == 1, "fully visible while hovered")
    over = false; now = now + 0.2; tick()
    assert(body.alpha == 1, "short hold before fading again")
    now = now + 1; combat = true
    addon.db.fadeFullInCombat = true
    tick()
    assert(body.alpha == 1, "full opacity in combat by default")
    addon.db.fadeFullInCombat = false
    now = now + 1
    for _ = 1, 20 do tick() end
    assert(body.alpha < 1, "with the option off, it fades (and stays faded) in combat")
    over = true; tick()
    assert(body.alpha > 0.3, "hovering still reveals it in combat")
    over = false; addon.db.fadeFullInCombat = true
    for _ = 1, 20 do tick() end
    assert(body.alpha == 1, "turning the option back on restores full opacity in combat")
    combat = false; now = now + 1
    addon.db.locked = false
    tick()
    assert(body.alpha == 1, "never fades while the tracker is unlocked")
    addon.db.locked = true
    now = now + 1; for _ = 1, 20 do tick() end
    assert(body.alpha < 1)
    addon.db.fadeWhenIdle = false
    applyFade()
    assert(cancelled == 1 and body.alpha == 1, "turning the setting off stops the ticker and restores opacity")
    GetTime, C_Timer.NewTicker = realTime, realTimer
    setUpvalue(tick, "trackerBody", nil)
    setUpvalue(applyFade, "trackerBody", nil)
    addon.db.fadeOpacity = 35
    print("PASS: idle fade (ticker lifecycle, hover, combat, unlocked, opacity)")
end

-- Group menu, quest menu entries, auto-complete row, chat link and super-track keybinds.
do
    combat = false
    local renderCampaign = renderers.campaignQuests
    local addAutoComplete = upvalue(renderCampaign, "AddAutoCompleteLine")
    local facade = upvalue(addAutoComplete, "C_QuestLog")
    local isAutoComplete = upvalue(addAutoComplete, "IsAutoCompleteQuest")
    local saved = {}
    local function stub(name, func) if saved[name] == nil then saved[name] = facade[name] or false end facade[name] = func end
    local function restore() for k, v in pairs(saved) do facade[k] = v or nil end wipe(saved) end

    -- The campaign copy of "Click to complete quest" must be clickable.
    stub("IsComplete", function() return true end)
    stub("GetLogIndexForQuestID", function() return 1 end)
    stub("GetInfo", function() return { isAutoComplete = true } end)
    local completed
    local realShow = ShowQuestComplete
    ShowQuestComplete = function(id) completed = id end
    assert(isAutoComplete(555), "auto-complete quests are detected")
    local before = #pool
    state.yOffset = -5
    addAutoComplete(555)
    local row = pool[#pool]
    assert(#pool >= before and row.scripts.OnClick, "the complete row has its own click handler")
    row.scripts.OnClick(row, "LeftButton")
    assert(completed == 555, "clicking the row completes the quest")
    completed = nil
    combat = true
    row.scripts.OnClick(row, "LeftButton")
    assert(completed == nil, "no completing in combat")
    combat = false
    stub("GetInfo", function() return { isAutoComplete = false } end)
    local rowsBefore = #pool
    addAutoComplete(556)
    assert(#pool == rowsBefore, "ordinary completed quests get no complete row")
    ShowQuestComplete = realShow
    restore()
    print("PASS: shared auto-complete row is clickable (campaign copy fixed), never in combat")
end
do
    combat = false
    local addLine = upvalue(renderers.scenarios, "AddLine")
    local onClick = upvalue(addLine, "OnQuestClick")
    local openMenu = upvalue(onClick, "OpenQuestMenu")
    local openGroup = upvalue(upvalue(upvalue(renderers.quests, "BuildQuestRenderers"), "OnGroupHeaderClick"),
        "OpenGroupMenu")
    local link = upvalue(onClick, "LinkQuestInChat")
    local facade = upvalue(openMenu, "C_QuestLog")
    local savedFacade, savedMenu, savedGroup = {}, addon.QuestMenu, rawget(_G, "IsInGroup")
    local function stub(name, func) if savedFacade[name] == nil then savedFacade[name] = facade[name] or false end facade[name] = func end
    local opened
    addon.QuestMenu = { Open = function(title, entries) opened = { title = title, entries = entries } end }
    IsInGroup = function() return false end
    stub("GetTitleForQuestID", function() return "Test Quest" end)
    stub("GetQuestWatchType", function() return nil end)
    local function texts()
        local list = {}
        for _, e in ipairs(opened.entries) do list[#list + 1] = e.text end
        return table.concat(list, "|")
    end
    addon.db.menuShowOnMap = true
    openMenu(101)
    assert(texts():find("Link in chat", 1, true) and texts():find("Show on map", 1, true),
        "quest menu offers Link in chat and Show on map")
    addon.db.menuShowOnMap = false
    openMenu(101)
    assert(texts():find("Link in chat", 1, true) and not texts():find("Show on map", 1, true),
        "Show on map entry can be turned off")
    addon.db.menuShowOnMap = true
    combat = true
    opened = nil; openMenu(101)
    assert(opened == nil, "menus never open in combat")
    combat = false

    -- Opening a quest: Blizzard's details on Retail, only the C map call on Forever.
    do
        local open = upvalue(onClick, "OpenQuestDetails")
        local maps = upvalue(open, "C_Map")
        local savedOpen, savedBest = maps.OpenWorldMap, maps.GetBestMapForUnit
        local savedDetails, savedUiMap = QuestMapFrame_OpenToQuestDetails, GetQuestUiMapID
        local log = {}
        QuestMapFrame_OpenToQuestDetails = function(id) log[#log + 1] = "details" .. id end
        maps.OpenWorldMap = function(id) log[#log + 1] = "map" .. tostring(id) end
        maps.GetBestMapForUnit = function() return 7 end
        local questMap = 42
        GetQuestUiMapID = function() return questMap end
        local index
        for i = 1, 20 do if debug.getupvalue(open, i) == "isForever" then index = i end end
        assert(select(2, debug.getupvalue(open, index)) == false, "unknown clients keep the Retail path")
        open(101)
        debug.setupvalue(open, index, true)
        open(101)
        questMap = 0; open(101)
        questMap = secret; open(101)
        addon.db.clickOpenQuest = true
        local savedShift, savedAlt, savedCtrl = IsShiftKeyDown, IsAltKeyDown, IsControlKeyDown
        local function up() return false end
        IsShiftKeyDown, IsAltKeyDown, IsControlKeyDown = up, up, up
        combat = true
        onClick({ questID = 101 }, "LeftButton")
        combat = false
        IsShiftKeyDown, IsAltKeyDown, IsControlKeyDown = savedShift, savedAlt, savedCtrl
        assert(table.concat(log, ",") == "details101,map42,map7,map7", table.concat(log, ","))
        debug.setupvalue(open, index, false)
        maps.OpenWorldMap, maps.GetBestMapForUnit = savedOpen, savedBest
        QuestMapFrame_OpenToQuestDetails, GetQuestUiMapID = savedDetails, savedUiMap
    end

    -- Chat link: same insert / open-chat path as Shift+click.
    local inserted, opened_chat
    GetQuestLink = function(id) return "[quest:" .. id .. "]" end
    ChatFrame1EditBox = { IsShown = function() return true end, Insert = function(_, text) inserted = text end }
    ChatFrame_OpenChat = function(text) opened_chat = text end
    link(101)
    assert(inserted == "[quest:101]" and not opened_chat, "open edit box receives the link")
    ChatFrame1EditBox.IsShown = function() return false end
    link(102)
    assert(opened_chat == "[quest:102]", "closed edit box opens chat with the link")
    GetQuestLink, ChatFrame1EditBox, ChatFrame_OpenChat = nil, nil, nil

    -- Group menu: bulk track / untrack through C-side watch calls only.
    local wasWatched = { [1] = 1, [2] = 1, [3] = nil, [4] = nil }
    local done = { [1] = true, [2] = false }
    local calls = {}
    stub("GetQuestWatchType", function(id) return wasWatched[id] end)
    stub("IsComplete", function(id) return done[id] == true end)
    stub("IsWorldQuest", function() return false end)
    stub("AddQuestWatch", function(id) calls[#calls + 1] = "add" .. id end)
    stub("RemoveQuestWatch", function(id) calls[#calls + 1] = "remove" .. id end)
    openGroup("Elwynn", { 1, 2, 3, 4 })
    local e = opened.entries
    assert(opened.title == "Elwynn" and #e == 3)
    assert(e[1].text == "Track all (2)" and e[2].text == "Untrack completed (1)" and e[3].text == "Untrack all (2)")
    assert(e[3].confirm, "untrack all needs a second click")
    e[1].func(); e[2].func(); e[3].func()
    assert(table.concat(calls, ",") == "add3,add4,remove1,remove1,remove2", "bulk actions only call watch APIs")
    combat = true
    wipe(calls); e[1].func()
    assert(#calls == 0, "bulk actions do nothing in combat")
    combat = false
    wipe(wasWatched)
    openGroup("Empty", { 1 })
    assert(opened.entries[2].disabled and opened.entries[3].disabled and not opened.entries[1].disabled)
    for k, v in pairs(savedFacade) do facade[k] = v or nil end
    addon.QuestMenu, IsInGroup = savedMenu, savedGroup
    print("PASS: quest menu entries, chat link, and group header bulk track/untrack menu")
end
do
    combat = false
    local nearest, nextQuest = addon.ObjectiveTracker.SuperTrackNearest, addon.ObjectiveTracker.SuperTrackNext
    assert(nearest and nextQuest and LunaUITweaks_SuperTrackNearest and LunaUITweaks_SuperTrackNext,
        "keybind targets exist")
    local facade = upvalue(upvalue(nearest, "WatchedQuests"), "C_QuestLog")
    local savedFacade = {}
    local function stub(name, func) if savedFacade[name] == nil then savedFacade[name] = facade[name] or false end facade[name] = func end
    local watches = { 11, 22, 33 }
    local distances = { [11] = 300, [22] = 100, [33] = 200 }
    stub("GetNumQuestWatches", function() return #watches end)
    stub("GetQuestIDForQuestWatchIndex", function(i) return watches[i] end)
    stub("GetDistanceSqToQuest", function(id) return distances[id] end)
    stub("GetTitleForQuestID", function() return nil end)
    local savedSelected = selected
    nearest()
    assert(selected == 22, "nearest watched quest is super-tracked")
    distances[22] = nil
    nearest()
    assert(selected == 33, "quests without a distance are skipped")
    selected = 11; nextQuest()
    assert(selected == 22, "next follows the watch order")
    selected = 33; nextQuest()
    assert(selected == 11, "next wraps around")
    selected = 999; nextQuest()
    assert(selected == 11, "next starts from the first when nothing in the list is super-tracked")
    local before = #mutations
    combat = true; selected = 33; nextQuest(); nearest()
    assert(selected == 33 and #mutations == before, "keybinds do nothing in combat")
    combat = false
    watches = {}
    selected = 5; nextQuest(); nearest()
    assert(selected == 5, "no watched quests: nothing changes")
    for k, v in pairs(savedFacade) do facade[k] = v or nil end
    selected = savedSelected
    print("PASS: super-track nearest/next keybinds")
end

local suppression = upvalue(upvalue(update, "ApplyTrackerState"), "ApplyNativeTrackerSuppression")
ObjectiveTrackerFrame = frame()
function ObjectiveTrackerFrame:GetAlpha() return self.alpha or 1 end
local nativeAlphaWrites = 0
function ObjectiveTrackerFrame:SetAlpha(value)
    assert(not combat, "native alpha must not be rewritten by combat updates")
    nativeAlphaWrites = nativeAlphaWrites + 1
    self.alpha = value
end
function RegisterStateDriver(_, _, state) mutation("driver", state) end
function UnregisterStateDriver() mutation("unregister driver") end
combat = true
suppression(true)
assert(nativeAlphaWrites == 0)
combat = false
deferred.Flush()
assert(nativeAlphaWrites == 1 and ObjectiveTrackerFrame.alpha == 0)
combat = true
suppression(true)
suppression(true)
assert(nativeAlphaWrites == 1, "combat progress must not repeatedly touch native alpha")
suppression(false)
assert(nativeAlphaWrites == 1, "native restoration must wait for combat to end")
combat = false
deferred.Flush()
assert(ObjectiveTrackerFrame.alpha == 1)
print("PASS: native suppression deferral and no repeated alpha writes during combat")

-- The initial secure pool is independent of text/header/objective row count.
local assign = upvalue(addLine, "AssignQuestItemButton")
local reserve = upvalue(assign, "ReserveQuestItemButtons")
local buttons = upvalue(reserve, "questItemButtons")
setUpvalue(reserve, "questItemContainer", frame())
reserve(16)
assert(#buttons == 16)
local rowCount, holders = #pool, {}
for i = 1, 17 do
    holders[i] = frame()
    assign(holders[i], "item:" .. i, i)
end
assert(#buttons == 24 and #pool == rowCount, "secure pool grows separately in batches")
combat = true
reserve(40)
assert(#buttons == 24)
local blocked = frame()
assign(blocked, "item:999", 999)
assert(blocked.ItemBtn == nil, "secure assignments must not change in combat")
combat = false
local rowPreview = upvalue(upvalue(update, "ReleaseItems"), "RowPreview")
assert(type(rowPreview.Show) == "function" and type(rowPreview.Hide) == "function",
    "ReleaseItems must hide the row preview")
local release = upvalue(upvalue(update, "ReleaseItems"), "ReleaseQuestItemButtons")
release()
for _, holder in ipairs(holders) do assert(holder.ItemBtn == nil) end
for _, button in ipairs(buttons) do
    assert(button.row == nil and button.item == nil and button.type == nil and not button.shown)
end
assign(holders[1], "item:123", 123)
assert(#buttons == 24 and holders[1].ItemBtn == buttons[1])
release()
print("PASS: separate secure pool preallocation, batch growth, release/reuse and combat guards")

-- Exercise real setup and shutdown through the shared settings queue.
addon.db.width, addon.db.height, addon.db.locked = 300, 500, true
combat = true
addon.ObjectiveTracker.UpdateSettings()
assert(_G.UIThingsTrackerFrame == nil, "setup must wait for combat to end")
combat = false
deferred.Flush()
assert(_G.UIThingsTrackerFrame and _G.UIThingsTrackerBody, "queued setup must create the tracker")
addon.db.enabled = false
combat = true
addon.ObjectiveTracker.UpdateSettings()
combat = false
deferred.Flush()
assert(not _G.UIThingsTrackerFrame.shown)
for _, button in ipairs(buttons) do assert(not button.shown and button.item == nil) end
print("PASS: combat-deferred tracker setup and shutdown with secure pool cleanup")

-- Syntax-check every shipped Lua file without executing configuration code.
assert(loadfile("tests/modules.lua"))(addon, function(value) combat = value end)
assert(loadfile("tests/config.lua"))(addon, frame)
assert(loadfile("tests/preview.lua"))(addon, secret)
assert(loadfile("tests/rewards.lua"))(addon, function(value) combat = value end, secret)
assert(loadfile("tests/arrow.lua"))(addon, secret)
assert(loadfile("tests/icons.lua"))(addon)
assert(loadfile("tests/layout.lua"))(addon, function(value) combat = value end, frame, deferred)
for _, path in ipairs({ "Core.lua", "ObjectiveTracker.lua", "utils/Secret.lua", "utils/MapTaintGuard.lua",
    "utils/Deferred.lua", "utils/QuestModel.lua", "utils/RepDebug.lua", "utils/QuestFilter.lua",
    "utils/FilterBar.lua", "utils/QuestMenu.lua", "utils/QuestRewards.lua", "utils/QuestIcons.lua", "utils/RowPreview.lua", "utils/WaypointArrow.lua", "config/pages/Arrow.lua", "LayoutIntegration.lua",
    "config/Dropdown.lua",
    "config/Theme.lua", "config/Helpers.lua", "config/TrackerPanel.lua", "config/ConfigWindow.lua" }) do
    assert(loadfile(path))
end
print("PASS: all addon Lua files compile")
