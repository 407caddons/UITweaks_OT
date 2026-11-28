local addonName, addonTable = ...
if addonTable.disabledByEllesmere then return end
addonTable.ObjectiveTracker = {}

local SafeAfter = addonTable.Core and addonTable.Core.SafeAfter or function(delay, func)
    C_Timer.After(delay,
        function()
            local ok, err = pcall(func)
            if not ok then print("|cffff0000LunaUITweaks error:|r " .. tostring(err)) end
        end)
end

local Secret = addonTable.Secret
local Filter = addonTable.QuestFilter

-- Read-only local API facades: Blizzard's globals and pooled frames are never
-- patched. Inaccessible snapshots are skipped, not coerced to "completed".
local C_QuestLog = Secret.QueryAPI(C_QuestLog, { GetNumQuestWatches = 0, GetNumQuestLogEntries = 0 })
-- Use the original query as input; this changes only the local facade.
C_QuestLog.GetQuestObjectives = Secret.QueryRows(_G.C_QuestLog.GetQuestObjectives,
    { "text", "finished", "numFulfilled", "numRequired", "type" })
local questModel = addonTable.QuestModel.New(C_QuestLog.GetQuestObjectives)
C_QuestLog.GetQuestObjectives = questModel.GetObjectives
local deferred = addonTable.Deferred.New(function(err)
    local message = Secret.CanAccessValue(err) and tostring(err) or "inaccessible error value"
    print("|cffff0000Luna deferred work:|r " .. message)
end)
local C_TaskQuest = Secret.QueryAPI(C_TaskQuest)
local C_Map = Secret.QueryAPI(C_Map)
local C_SuperTrack = Secret.QueryAPI(C_SuperTrack)
local C_ScenarioInfo = Secret.QueryAPI(C_ScenarioInfo)
local C_Scenario = Secret.QueryAPI(C_Scenario)
local C_UIWidgetManager = Secret.QueryAPI(C_UIWidgetManager)
local C_CampaignInfo = Secret.QueryAPI(C_CampaignInfo)
local C_QuestLine = Secret.QueryAPI(C_QuestLine)
local C_PerksActivities = Secret.QueryAPI(C_PerksActivities)
local C_ContentTracking = Secret.QueryAPI(C_ContentTracking, { GetTrackedIDs = {} })
local C_ChallengeMode = Secret.QueryAPI(C_ChallengeMode)
local QuestUtil = Secret.QueryAPI(QuestUtil)
local IsInInstance = Secret.WrapQuery(IsInInstance, false)
local GetAchievementInfo = Secret.WrapQuery(GetAchievementInfo)
local GetAchievementNumCriteria = Secret.WrapQuery(GetAchievementNumCriteria, 0)
local GetAchievementCriteriaInfo = Secret.WrapQuery(GetAchievementCriteriaInfo)
local GetQuestLogSpecialItemInfo = Secret.WrapQuery(GetQuestLogSpecialItemInfo)
local GetQuestLogIsAutoComplete = Secret.WrapQuery(GetQuestLogIsAutoComplete)
-- Quest reward queries, grouped to stay under Lua's 200-local limit for this file.
local RewardAPI = {
    NumRewards = Secret.WrapQuery(GetNumQuestLogRewards, 0),
    Money = Secret.WrapQuery(GetQuestLogRewardMoney, 0),
    RewardInfo = Secret.WrapQuery(GetQuestLogRewardInfo),
    NumChoices = Secret.WrapQuery(GetNumQuestLogChoices, 0),
    ChoiceInfo = Secret.WrapQuery(GetQuestLogChoiceInfo),
    NumCurrencies = Secret.WrapQuery(GetNumQuestLogRewardCurrencies, 0),
    CurrencyInfo = Secret.WrapQuery(GetQuestLogRewardCurrencyInfo),
}
local GetWorldElapsedTimers = Secret.WrapQuery(GetWorldElapsedTimers)
local GetWorldElapsedTime = Secret.WrapQuery(GetWorldElapsedTime)

local runtimeGeneration = 0
local trackingGeneration = 0
local pendingAutoTrack = {}
local pendingRestoreTrack = false
local pendingCampaignTrack = nil
local ReplayPendingTracking

local function QueueTrackingReplay()
    deferred.Put("tracking", function()
        if ReplayPendingTracking then ReplayPendingTracking() end
    end, function() return addonTable.db and addonTable.db.enabled == true end)
end

local function RuntimeAfter(delay, func)
    local generation = runtimeGeneration
    SafeAfter(delay, function()
        if generation ~= runtimeGeneration or not addonTable.db or not addonTable.db.enabled then return end
        func()
    end)
end

-- Check accessibility before comparisons/arithmetic: a secret number is still
-- truthy, so `measurement or fallback` does not make it safe.
local function SafeTextMeasurement(value, fallback)
    if not Secret.CanAccessValue(value) then return fallback end
    if type(value) ~= "number" or value ~= value or value < 0 or value == math.huge then
        return fallback
    end
    return value
end

local trackerFrame
local trackerBody
local questItemContainer
local scrollFrame
local scrollChild
local headerFrame
local SetupTrackerEvents
local UpdateContent
local SyncTrackerEvents
local autoTrackFrame
local distanceTicker
local timerTicker
local activeTimerBtns = {}       -- questID -> { btn, endTime }
local trackerHiddenByKeybind = false
local trackerContentKnown = false
local trackerContentEmpty = false
local currentTrackerState
local trackerStatePendingCombatApply = false

-- Helper: check if we are in a raid instance
local function IsInRaidInstance()
    local _, instanceType = IsInInstance()
    return instanceType == "raid"
end

-- Blizzard quest sound file IDs to mute when custom sounds are active
local QUEST_SOUND_FILES = {
    567439, -- Sound/Interface/iQuestComplete.ogg
    567400, -- Sound/Interface/iQuestUpdate.ogg
}
local questSoundsMuted = false

-- Global secure button for keybind: use super-tracked quest item
local questItemButton = CreateFrame("Button", "LunaQuestItemButton", UIParent, "SecureActionButtonTemplate")
questItemButton:Hide()
questItemButton:RegisterForClicks("AnyUp", "AnyDown")

local function UpdateQuestItemButton()
    if InCombatLockdown() then
        deferred.Put("quest-item-binding", UpdateQuestItemButton)
        return
    end
    deferred.Cancel("quest-item-binding")
    if not addonTable.db or not addonTable.db.enabled then
        questItemButton:SetAttribute("type", nil)
        questItemButton:SetAttribute("item", nil)
        return
    end
    local questID = C_SuperTrack.GetSuperTrackedQuestID()
    if questID and questID ~= 0 then
        local logIndex = C_QuestLog.GetLogIndexForQuestID(questID)
        if logIndex then
            local questItemLink = GetQuestLogSpecialItemInfo(logIndex)
            if questItemLink then
                questItemButton:SetAttribute("type", "item")
                questItemButton:SetAttribute("item", questItemLink)
                return
            end
        end
    end
    questItemButton:SetAttribute("type", nil)
    questItemButton:SetAttribute("item", nil)
end

-- Toggle Button Factory (Yellow +/-)
local function CreateToggleButton(parent)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(22, 22)
    local text = btn:CreateFontString(nil, "OVERLAY")
    text:SetFont("Fonts\\FRIZQT__.TTF", 16, "")
    text:SetPoint("CENTER", 0, 0)
    text:SetShadowOffset(1, -1)
    text:SetTextColor(.55, .9, .8)
    btn.Text = text
    return btn
end

-- Alt+click toggles a quest as a favorite. Local saved state only, so it is
-- allowed in combat; the group itself is redrawn by the next full update.
local function ToggleFavoriteQuest(questID)
    local db = addonTable.charDB
    if not db then return end
    db.favoriteQuests = db.favoriteQuests or {}
    local title = C_QuestLog.GetTitleForQuestID(questID) or tostring(questID)
    if db.favoriteQuests[questID] then
        db.favoriteQuests[questID] = nil
        print("|cFF00FF96Objective Tracker:|r removed from favorites: " .. title)
    else
        db.favoriteQuests[questID] = true
        print("|cFF00FF96Objective Tracker:|r added to favorites: " .. title)
    end
    SafeAfter(0.1, addonTable.ObjectiveTracker.UpdateContent)
end

-- Quest actions shared by the click shortcuts and the right-click menu. All
-- of them are out-of-combat only (callers check InCombatLockdown).
local ShareQuest, OpenQuestDetails, OpenQuestMenu
do
    local function RefreshSoon() SafeAfter(0.1, addonTable.ObjectiveTracker.UpdateContent) end

    ShareQuest = function(questID)
        if IsInGroup() and C_QuestLog.IsPushableQuest(questID) then
            C_QuestLog.SetSelectedQuest(questID)
            QuestLogPushQuest()
        end
    end

    OpenQuestDetails = function(questID)
        if QuestMapFrame_OpenToQuestDetails then
            -- Opens the world map + quest log and focuses the quest (no
            -- separate ToggleQuestLog needed — OpenToQuestDetails calls
            -- OpenQuestLog itself). Do not replace or wrap map pin methods to
            -- compensate for focused-quest taint: doing so taints area-POI
            -- tooltip widget execution and poisons secret text measurements.
            QuestMapFrame_OpenToQuestDetails(questID)
        elseif QuestLog_OpenToQuest then
            QuestLog_OpenToQuest(questID)
        end
    end

    -- Retail uses C_QuestLog.SetAbandonQuest/AbandonQuest; older clients use globals.
    -- The pending quest is read back before abandoning (as Blizzard's own
    -- confirmation does), so the entry is only offered when that is possible.
    local function GetAbandonAPI()
        local api = _G.C_QuestLog
        local setAbandon = api and api.SetAbandonQuest or _G.SetAbandonQuest
        local abandon = api and api.AbandonQuest or _G.AbandonQuest
        local canVerify = (api and api.GetAbandonQuest) or _G.GetAbandonQuestName
        if api and api.SetSelectedQuest and setAbandon and abandon and canVerify then return setAbandon, abandon end
    end

    -- True only if the client's pending abandon is exactly this quest.
    local function IsPendingAbandon(questID)
        local api = _G.C_QuestLog
        if api and api.GetAbandonQuest then
            local ok, pending = pcall(api.GetAbandonQuest)
            return ok and Secret.CanAccessValue(pending) and pending == questID
        end
        local title = C_QuestLog.GetTitleForQuestID(questID)
        local ok, pendingName = pcall(_G.GetAbandonQuestName)
        return ok and type(title) == "string" and Secret.CanAccessValue(pendingName) and pendingName == title
    end

    local function CanAbandon(questID)
        if not GetAbandonAPI() then return false end
        if C_QuestLog.CanAbandonQuest then
            local allowed = C_QuestLog.CanAbandonQuest(questID)
            return Secret.CanAccessValue(allowed) and allowed == true
        end
        return true
    end

    local function AbandonQuestByID(questID)
        local setAbandon, abandon = GetAbandonAPI()
        if not setAbandon then return end
        local previous = C_QuestLog.GetSelectedQuest and C_QuestLog.GetSelectedQuest()
        C_QuestLog.SetSelectedQuest(questID)
        setAbandon()
        if IsPendingAbandon(questID) then
            abandon()
        else
            print("|cFF00FF96Objective Tracker:|r couldn't confirm which quest would be abandoned; nothing was abandoned.")
        end
        if previous and previous ~= 0 and previous ~= questID then C_QuestLog.SetSelectedQuest(previous) end
        RefreshSoon()
    end

    local function SetWatched(questID, watch)
        local isWorldQuest = C_QuestLog.IsWorldQuest(questID)
        local manual = Enum and Enum.QuestWatchType and Enum.QuestWatchType.Manual
        if watch then
            if isWorldQuest and C_QuestLog.AddWorldQuestWatch then
                C_QuestLog.AddWorldQuestWatch(questID, manual)
            else
                C_QuestLog.AddQuestWatch(questID, manual)
            end
        elseif isWorldQuest and C_QuestLog.RemoveWorldQuestWatch then
            C_QuestLog.RemoveWorldQuestWatch(questID)
        else
            C_QuestLog.RemoveQuestWatch(questID)
        end
        RefreshSoon()
    end

    OpenQuestMenu = function(questID)
        if InCombatLockdown() or not addonTable.QuestMenu then return end
        local title = C_QuestLog.GetTitleForQuestID(questID)
        local isSuperTracked = C_SuperTrack.GetSuperTrackedQuestID() == questID
        local favorites = addonTable.charDB and addonTable.charDB.favoriteQuests
        local isFavorite = favorites and favorites[questID]
        local isWatched = C_QuestLog.GetQuestWatchType(questID) ~= nil
        local entries = {
            { text = isSuperTracked and "Stop super-tracking" or "Super-track", func = function()
                if isSuperTracked then C_SuperTrack.ClearAllSuperTracked() else C_SuperTrack.SetSuperTrackedQuestID(questID) end
                RefreshSoon()
            end },
            { text = isFavorite and "Remove from favorites" or "Add to favorites",
                func = function() ToggleFavoriteQuest(questID) end },
            { text = isWatched and "Untrack" or "Track", func = function() SetWatched(questID, not isWatched) end },
            { text = "Share with party", disabled = not (IsInGroup() and C_QuestLog.IsPushableQuest(questID)),
                func = function() ShareQuest(questID) end },
            { text = "Show on map", func = function() OpenQuestDetails(questID) end },
        }
        if CanAbandon(questID) then
            entries[#entries + 1] = { text = "Abandon quest", confirm = "Click again to abandon",
                color = { 1, .45, .45 }, func = function() AbandonQuestByID(questID) end }
        end
        addonTable.QuestMenu.Open(type(title) == "string" and title or "Quest", entries)
    end
end

local function OnQuestClick(self, button)
    if button == "LeftButton" and IsShiftKeyDown() and self.questID and type(self.questID) == "number" and addonTable.db.shiftClickLink then
        local questLink = GetQuestLink(self.questID)
        if questLink and ChatFrame1EditBox:IsShown() then
            ChatFrame1EditBox:Insert(questLink)
        elseif questLink then
            ChatFrame_OpenChat(questLink)
        end
        return
    end

    if button == "LeftButton" and IsAltKeyDown() and self.questID and type(self.questID) == "number" then
        ToggleFavoriteQuest(self.questID)
        return
    end

    -- Chat links are harmless; opening Blizzard panels, changing watches and
    -- sharing/completing quests are deliberately kept out of combat.
    if InCombatLockdown() then return end

    if button == "LeftButton" and IsControlKeyDown() and self.questID and type(self.questID) == "number" and addonTable.db.shiftClickUntrack then
        C_QuestLog.RemoveQuestWatch(self.questID)
        SafeAfter(0.1, addonTable.ObjectiveTracker.UpdateContent)
        return
    end

    if button == "MiddleButton" and self.questID and type(self.questID) == "number" and addonTable.db.middleClickShare then
        ShareQuest(self.questID)
        return
    end

    if button == "RightButton" and self.questID and type(self.questID) == "number" and addonTable.db.rightClickMenu then
        OpenQuestMenu(self.questID)
        return
    end

    -- With the menu turned off, right-click keeps the old super-track toggle.
    if button == "RightButton" and self.questID and type(self.questID) == "number" then
        if C_SuperTrack.GetSuperTrackedQuestID() == self.questID then
            C_SuperTrack.ClearAllSuperTracked()
        else
            C_SuperTrack.SetSuperTrackedQuestID(self.questID)
        end
        SafeAfter(0.1, addonTable.ObjectiveTracker.UpdateContent)
        return
    end

    if button == "LeftButton" and not InCombatLockdown() and self.questID and type(self.questID) == "number" then
        local questID = self.questID
        if C_QuestLog.IsComplete(questID) then
            local logIndex = C_QuestLog.GetLogIndexForQuestID(questID)
            local isAutoComplete = false
            if logIndex then
                local info = C_QuestLog.GetInfo(logIndex)
                if info then isAutoComplete = info.isAutoComplete or false end
                if not isAutoComplete and GetQuestLogIsAutoComplete then
                    isAutoComplete = GetQuestLogIsAutoComplete(logIndex) == 1
                end
            end
            if isAutoComplete then
                ShowQuestComplete(questID)
                return
            end
        end
    end

    if button == "LeftButton" and not InCombatLockdown() and self.questID and type(self.questID) == "number" and addonTable.db.clickOpenQuest then
        OpenQuestDetails(self.questID)
    end
end

local function OnAchieveClick(self, button)
    if InCombatLockdown() then return end
    if InCombatLockdown() and button == "LeftButton" then return end

    if IsShiftKeyDown() and self.achieID and addonTable.db.shiftClickUntrack then
        if C_ContentTracking and C_ContentTracking.StopTracking and Enum.ContentTrackingType then
            C_ContentTracking.StopTracking(Enum.ContentTrackingType.Achievement, self.achieID,
                Enum.ContentTrackingStopType.Manual)
        else
            RemoveTrackedAchievement(self.achieID)
        end
        SafeAfter(0.1, addonTable.ObjectiveTracker.UpdateContent)
        return
    end

    if self.achieID then
        if not AchievementFrame then AchievementFrame_LoadUI() end
        if AchievementFrame then
            AchievementFrame_ToggleAchievementFrame()
            AchievementFrame_SelectAchievement(self.achieID)
        end
    end
end

local function OnPerksActivityClick(self, button)
    if InCombatLockdown() then return end
    if IsShiftKeyDown() and self.perksActivityID and addonTable.db.shiftClickUntrack then
        if C_PerksActivities and C_PerksActivities.RemoveTrackedPerksActivity then
            C_PerksActivities.RemoveTrackedPerksActivity(self.perksActivityID)
            SafeAfter(0.1, addonTable.ObjectiveTracker.UpdateContent)
        end
        return
    end
end

local itemPool = {}
local questItemButtons = {}

local function ReserveQuestItemButtons(count)
    if InCombatLockdown() or not questItemContainer then return end
    for _ = #questItemButtons + 1, count do
        local button = CreateFrame("Button", nil, questItemContainer, "SecureActionButtonTemplate")
        button:SetSize(20, 20)
        button:Hide()
        button:RegisterForClicks("AnyUp", "AnyDown")
        button.iconTex = button:CreateTexture(nil, "ARTWORK")
        button.iconTex:SetAllPoints()
        button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        questItemButtons[#questItemButtons + 1] = button
    end
end

local function ReleaseQuestItemButtons()
    if InCombatLockdown() then return end
    for _, button in ipairs(questItemButtons) do
        button:Hide()
        button:ClearAllPoints()
        button:SetAttribute("type", nil)
        button:SetAttribute("item", nil)
        if button.row then button.row.ItemBtn = nil end
        button.row = nil
    end
end

local function AssignQuestItemButton(row, link, icon)
    if InCombatLockdown() then return end
    local button
    for _, candidate in ipairs(questItemButtons) do
        if not candidate.row then button = candidate; break end
    end
    if not button then
        local index = #questItemButtons + 1
        ReserveQuestItemButtons(#questItemButtons + 8)
        button = questItemButtons[index]
    end
    if not button then return end
    button.row, row.ItemBtn, row.itemLink = row, button, link
    button:SetFrameLevel(row:GetFrameLevel() + 2)
    button.iconTex:SetTexture(icon)
    button:SetAttribute("type", "item")
    button:SetAttribute("item", link)
    -- SyncQuestItemControls decides whether this row is inside the viewport.
end

local function AcquireItem()
    for _, btn in ipairs(itemPool) do
        if btn.released then
            btn.released = false
            return btn
        end
    end

    local btn = CreateFrame("Button", nil, scrollChild)
    btn:SetHeight(20)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    btn:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    btn:GetHighlightTexture():SetVertexColor(.35, .9, .76, .06)
    local sectionBackground = btn:CreateTexture(nil, "BACKGROUND")
    sectionBackground:SetAllPoints()
    sectionBackground:SetColorTexture(.08, .12, .14, .7)
    sectionBackground:Hide()
    btn.SectionBackground = sectionBackground

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(14, 14)
    icon:SetPoint("TOPLEFT", 0, -2)
    btn.Icon = icon

    local text = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", 20, -2)
    text:SetPoint("TOPRIGHT", -26, -2)
    text:SetJustifyH("LEFT")
    text:SetJustifyV("TOP")
    text:SetWordWrap(true)
    text:SetShadowColor(0, 0, 0, .85)
    text:SetShadowOffset(1, -1)
    btn.Text = text

    local toggleBtn = CreateToggleButton(btn)
    toggleBtn:SetPoint("LEFT", text, "RIGHT", 5, 0)
    toggleBtn:Hide()
    btn.ToggleBtn = toggleBtn

    local progressBar = CreateFrame("StatusBar", nil, btn)
    progressBar:SetSize(0, 3)
    progressBar:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 19, -2)
    progressBar:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -25, -2)
    progressBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    progressBar:SetStatusBarColor(1, 0.82, 0, 1)
    progressBar:SetMinMaxValues(0, 100)
    progressBar:SetValue(0)
    progressBar:Hide()
    local progressBg = progressBar:CreateTexture(nil, "BACKGROUND")
    progressBg:SetAllPoints(progressBar)
    progressBg:SetColorTexture(0, 0, 0, 0.5)
    progressBar.bg = progressBg
    btn.ProgressBar = progressBar

    table.insert(itemPool, btn)
    return btn
end

-- Secure buttons live outside the scroll child. Synchronise their screen
-- positions only out of combat, and hide buttons for clipped rows entirely.
local function SyncQuestItemControls()
    if InCombatLockdown() then
        deferred.Put("quest-item-position", SyncQuestItemControls)
        return
    end
    deferred.Cancel("quest-item-position")
    if not scrollFrame then return end
    local viewportTop = SafeTextMeasurement(scrollFrame:GetTop(), nil)
    local viewportBottom = SafeTextMeasurement(scrollFrame:GetBottom(), nil)
    for _, row in ipairs(itemPool) do
        local button = row.ItemBtn
        if button then
            local top = SafeTextMeasurement(row:GetTop(), nil)
            local right = SafeTextMeasurement(row:GetRight(), nil)
            if not row.released and row.itemLink and row:IsShown() and top and right
                and viewportTop and viewportBottom and top <= viewportTop and top - 20 >= viewportBottom then
                button:ClearAllPoints()
                button:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", right - 2, top)
                button:Show()
            else
                button:Hide()
            end
        end
    end
end

-- Row tooltip preview frame (created on first hover).
-- Uses an addon-owned tooltip, never GameTooltip: GameTooltip's widget pools
-- are shared with Area-POI tooltips, and anything this addon builds there runs
-- tainted. Plain SetText/AddLine only; never SetHyperlink or other data setters.
local GetPreviewTooltip, HideRowPreview
do
    local previewTooltip
    GetPreviewTooltip = function()
        if not previewTooltip then
            previewTooltip = CreateFrame("GameTooltip", "LunaObjectiveTrackerPreviewTooltip", UIParent,
                "GameTooltipTemplate")
        end
        return previewTooltip
    end
    HideRowPreview = function()
        if previewTooltip then previewTooltip:Hide() end
    end
end

local function ReleaseItems()
    local inCombat = InCombatLockdown()
    -- Rows are reused, so a preview must not outlive the row it describes.
    HideRowPreview()
    if not inCombat then ReleaseQuestItemButtons() end
    for _, btn in ipairs(itemPool) do
        btn.released = true
        btn.objectiveIndex = nil
        btn.questTitleColor = nil
        btn.combatRefresh = nil
        btn.lastLiveText = nil
        btn.itemLink = nil
        btn.progressReserved = nil
        btn.rowHeight = nil
        btn:Hide()
        btn:SetScript("OnClick", nil)
        btn:SetScript("OnEnter", nil)
        btn:SetScript("OnLeave", nil)
        btn.Icon:Hide()
        btn.Text:SetText("")
        btn.Text:SetHeight(0)
        btn.SectionBackground:Hide()
        if btn.ToggleBtn then btn.ToggleBtn:Hide() end
        if btn.ProgressBar then
            btn.ProgressBar:Hide()
            btn.ProgressBar:SetAlpha(1)
        end
    end
    wipe(activeTimerBtns)
end

local ucState = {}

local MINUTES_PER_DAY = 1440
local MINUTES_PER_HOUR = 60
local UPDATE_THROTTLE_DELAY = 0.1
local SECTION_SPACING = 10
local ITEM_SPACING = 5

-- Single-step objectives ("0/1") have no meaningful bar, so they report none.
local function GetObjectiveProgress(objectiveText)
    if not Secret.CanAccessValue(objectiveText) or type(objectiveText) ~= "string" then return 0, false end
    local percentMatch = objectiveText:match("(%d+)%%")
    if percentMatch then return tonumber(percentMatch), true end
    local current, total = objectiveText:match("(%d+)/(%d+)")
    if current and total then
        current, total = tonumber(current), tonumber(total)
        if total > 1 then return (current / total) * 100, true end
    end
    return 0, false
end

-- Counters win when QuestModel read them this pass; otherwise parse the text.
local function GetObjectiveRowProgress(objective, text)
    if objective and objective.freshCounters and type(objective.numFulfilled) == "number"
        and type(objective.numRequired) == "number" and objective.numRequired > 1 then
        return objective.numFulfilled / objective.numRequired * 100, true
    end
    return GetObjectiveProgress(text)
end

local DEFAULT_PROGRESS_HEIGHT = 3
local function GetProgressBarHeight()
    local height = tonumber(addonTable.db.progressBarHeight) or DEFAULT_PROGRESS_HEIGHT
    return math.max(2, math.min(12, math.floor(height)))
end

local function FormatCompletedObjective(text)
    if addonTable.db.completedObjectiveCheckmark then
        return "|cFF00FF00|TInterface\\RaidFrame\\ReadyCheck-Ready:0|t " .. text .. "|r"
    else
        return "|cFF00FF00" .. text .. "|r"
    end
end

local function GetCampaignColor(questID)
    if not addonTable.db.highlightCampaignQuests then return nil end
    if C_CampaignInfo and C_CampaignInfo.IsCampaignQuest and C_CampaignInfo.IsCampaignQuest(questID) then
        return addonTable.db.campaignQuestColor
    end
    return nil
end

local function GetQuestTypePrefix(questID)
    if not addonTable.db.showQuestTypeIndicators then return "" end
    local logIndex = C_QuestLog.GetLogIndexForQuestID(questID)
    if logIndex then
        local info = C_QuestLog.GetInfo(logIndex)
        if info and info.frequency and Enum.QuestFrequency then
            if info.frequency == Enum.QuestFrequency.Daily then return "|cFF00CCFF[D]|r " end
            if info.frequency == Enum.QuestFrequency.Weekly then return "|cFFCC00FF[W]|r " end
        end
    end
    if C_QuestLog.IsRepeatableQuest and C_QuestLog.IsRepeatableQuest(questID) then
        return "|cFF00CCFF[R]|r "
    end
    return ""
end

local function GetQuestLevel(questID)
    local logIndex = C_QuestLog.GetLogIndexForQuestID(questID)
    local info = logIndex and C_QuestLog.GetInfo(logIndex)
    local level = info and info.level
    if type(level) ~= "number" or not Secret.CanAccessValue(level) or level <= 0 then return nil end
    return level
end

-- "Low level" matches the grey level colour: the quest is further below the
-- player than the client's green range (the same rule GetQuestDifficultyColor
-- uses). The client's own trivial flag is only used when the level is unknown.
local IsLowLevelQuest
do
    local UnitLevel = Secret.WrapQuery(UnitLevel)
    IsLowLevelQuest = function(questID)
        local level = GetQuestLevel(questID)
        local playerLevel = UnitLevel and UnitLevel("player")
        if level and type(playerLevel) == "number" then
            local rangeAPI = UnitQuestTrivialLevelRange or GetQuestGreenRange
            local range
            if rangeAPI then
                local ok, value = pcall(rangeAPI, "player")
                if ok and type(value) == "number" and Secret.CanAccessValue(value) then range = value end
            end
            return playerLevel - level > (range or 5)
        end
        if C_QuestLog.IsQuestTrivial then return C_QuestLog.IsQuestTrivial(questID) == true end
        return false
    end
end

local function GetQuestLevelSuffix(questID)
    if not addonTable.db.showQuestLevel then return "" end
    local level = GetQuestLevel(questID)
    if not level then return "" end
    local color = GetQuestDifficultyColor and GetQuestDifficultyColor(level)
    local hex = color and string.format("%02x%02x%02x", (color.r or 1) * 255, (color.g or 1) * 255, (color.b or 1) * 255)
        or "aaaaaa"
    return string.format(" |cFF%s[%d]|r", hex, level)
end

local trackerQuests, untrackedQuests = {}, {}
local function GetUntrackedSuffix(questID)
    return untrackedQuests[questID] and " |cFF777777(not tracked)|r" or ""
end

local function GetWQRewardIcon(questID)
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

local function GetTimeLeftString(questID)
    local timeLeftMinutes = C_TaskQuest.GetQuestTimeLeftMinutes(questID)
    if timeLeftMinutes and timeLeftMinutes > 0 then
        local days = math.floor(timeLeftMinutes / MINUTES_PER_DAY)
        local hours = math.floor((timeLeftMinutes % MINUTES_PER_DAY) / MINUTES_PER_HOUR)
        local minutes = timeLeftMinutes % 60
        local timeStr
        if days > 0 then
            timeStr = string.format("(%dd %dh)", days, hours)
        elseif hours > 0 then
            timeStr = string.format("(%dh %dm)", hours, minutes)
        else
            timeStr = string.format("(%dm)", minutes)
        end
        local color
        if timeLeftMinutes > 240 then
            color = "00FF00"
        elseif timeLeftMinutes > 60 then
            color = "FFFF00"
        elseif timeLeftMinutes > 15 then
            color = "FF8800"
        else
            color = "FF0000"
        end
        return string.format(" |cFF%s%s|r", color, timeStr)
    end
    return ""
end

local FAILED_TEXT = "|cFFFF2222Failed|r"
local function BuildTimerBtn(displaySecs, color, failed)
    local btn = AcquireItem()
    btn:Show()
    btn.questID = nil
    btn.achieID = nil
    btn.perksActivityID = nil
    btn.isSuperTrackedObjective = false
    btn:SetScript("OnClick", nil)
    btn:SetScript("OnEnter", nil)
    btn:SetScript("OnLeave", nil)

    local indent = ucState.indent or 0
    btn:SetWidth(ucState.width - indent)
    btn:SetPoint("TOPLEFT", indent, ucState.yOffset)

    local timerFont = ucState.questNameFont or "Fonts\\FRIZQT__.TTF"
    local timerSize = ucState.questNameSize or 14
    btn.Text:SetFont(timerFont, timerSize, "")
    btn.Icon:Hide()
    btn.Text:ClearAllPoints()
    btn.Text:SetPoint("TOPLEFT", 20, -2)
    btn.Text:SetPoint("TOPRIGHT", -26, -2)
    btn:EnableMouse(false)
    btn.ToggleBtn:Hide()

    local m = math.floor(displaySecs / 60)
    local s = math.floor(displaySecs % 60)
    btn.Text:SetText(failed and FAILED_TEXT or string.format("|cFF%s%02d:%02d|r", color, m, s))

    local textHeight = SafeTextMeasurement(btn.Text:GetStringHeight(), timerSize)
    local lineHeight = math.max(textHeight, timerSize)
    btn:SetHeight(lineHeight + 2)
    ucState.yOffset = ucState.yOffset - (lineHeight + (ucState.questPadding or 2))
    return btn
end

-- Countdown (counts down to 0)
-- failsAtZero: timed quests show a red "Failed" instead of 00:00.
local function PlaceTimerLine(key, secs, failsAtZero)
    local color = secs > 300 and "00FF00" or secs > 60 and "FFFF00" or "FF4444"
    local btn = BuildTimerBtn(secs, color, failsAtZero and secs <= 0)
    activeTimerBtns[key] = { btn = btn, endTime = GetTime() + secs, isElapsed = false, failsAtZero = failsAtZero }
end

-- Elapsed (counts up from initial value)
local function PlaceElapsedLine(key, initialElapsed)
    local btn = BuildTimerBtn(initialElapsed, "FFFFFF")
    activeTimerBtns[key] = { btn = btn, startTime = GetTime() - initialElapsed, isElapsed = true }
end

-- Quests with a built-in time limit (e.g. "Alpha Strike"): seconds remaining,
-- or nil. Only plain numbers the addon may read are used.
local function GetTimedQuestSeconds(questID)
    local api = _G.C_QuestLog and _G.C_QuestLog.GetTimeAllowed
    if not api then return nil end
    local ok, total, elapsed = pcall(api, questID)
    if not ok or type(total) ~= "number" or type(elapsed) ~= "number"
        or not Secret.CanAccessValue(total) or not Secret.CanAccessValue(elapsed) then
        return nil
    end
    if total <= 0 then return nil end
    return math.max(0, total - elapsed)
end

local function AddTimerLine(questID)
    if not addonTable.db.showQuestCountdown then return end
    if C_TaskQuest and C_TaskQuest.GetQuestTimeLeftSeconds then
        local secs = C_TaskQuest.GetQuestTimeLeftSeconds(questID)
        if secs and secs > 0 and secs <= 3600 then
            PlaceTimerLine(questID, secs)
            return
        end
    end
    local timed = GetTimedQuestSeconds(questID)
    if timed then PlaceTimerLine(questID, timed, true) end
end

local useMetric = not (GetLocale() == "enUS" or GetLocale() == "enGB")
-- Last readable XP reward per quest. The API can return a secret value in
-- combat; the cached number is shown instead and never compared when secret.
local questXPCache = {}
local function GetQuestXPText(questID)
    if not addonTable.db.showQuestXP or not GetQuestLogRewardXP then return nil end
    local ok, xp = pcall(GetQuestLogRewardXP, questID)
    if ok and type(xp) == "number" and Secret.CanAccessValue(xp) then
        questXPCache[questID] = xp
    else
        xp = questXPCache[questID]
    end
    if type(xp) ~= "number" or xp <= 0 then return nil end
    return string.format("%dxp", xp)
end

local function GetDistanceString(questID)
    local distanceText
    if addonTable.db.showQuestDistance then
        local distSq = C_QuestLog.GetDistanceSqToQuest(questID)
        if distSq and distSq >= 0 then
            local dist = math.sqrt(distSq)
            local unit = "yds"
            if useMetric then
                dist = dist * 0.9144; unit = "m"
            end
            if dist >= 1000 then
                distanceText = string.format("(%.1fk %s)", dist / 1000, unit)
            else
                distanceText = string.format("(%d %s)", dist, unit)
            end
        end
    end
    local xpText = GetQuestXPText(questID)
    if distanceText and xpText then return " |cFFAAAAAA" .. distanceText .. " - " .. xpText .. "|r" end
    if distanceText or xpText then return " |cFFAAAAAA" .. (distanceText or xpText) .. "|r" end
    return ""
end

local questLineCache = {}
local function GetQuestLineString(questID)
    if not addonTable.db.showQuestLineProgress then return "" end
    if not C_QuestLine or not C_QuestLine.GetQuestLineInfo then return "" end
    local cached = questLineCache[questID]
    if cached and cached.expiry > GetTime() then return cached.str end
    local mapID = C_Map.GetBestMapForUnit("player")
    local lineInfo = C_QuestLine.GetQuestLineInfo(questID, mapID)
    if not lineInfo or not lineInfo.questLineID then
        questLineCache[questID] = { str = "", expiry = GetTime() + 30 }
        return ""
    end
    local quests = C_QuestLine.GetQuestLineQuests(lineInfo.questLineID)
    if not quests or #quests == 0 then
        questLineCache[questID] = { str = "", expiry = GetTime() + 30 }
        return ""
    end
    local currentStep = 0
    local totalSteps = #quests
    for i, qID in ipairs(quests) do
        if qID == questID then
            currentStep = i; break
        end
    end
    if currentStep == 0 then
        local completed = 0
        for _, qID in ipairs(quests) do
            if C_QuestLog.IsQuestFlaggedCompleted(qID) then completed = completed + 1 end
        end
        currentStep = completed + 1
    end
    local str = string.format(" |cFF888888(%d/%d)|r", currentStep, totalSteps)
    questLineCache[questID] = { str = str, expiry = GetTime() + 30 }
    return str
end

-- Quest/objective completion sound tracking
local prevObjectiveState = {}
local prevQuestComplete = {}
local tooltipMembers = {}

-- Super-track restore
local savedSuperTrackedQuestID = nil
local lastKnownSuperTrackedQuestID = nil
local proximityTrackedWQ = nil -- WQ questID we manually set due to area entry

-- Set by UpdateContent so RenderQuests knows to exclude campaign quests
local campaignQuestsSectionActive = false

-- Reusable scratch tables (wiped each UpdateContent call)
local displayedIDs = {}
local activeWQs = {}
local otherWQs = {}
local validWQs = {}
local hiddenTaskQuests = {}
local filteredIndices = {}
local validAchievements = {}
local zoneOrder = {}
local questsByZone = {}
local campaignOrder = {}
local questsByCampaign = {}
local nonCampaignQuests = {}

local function sortByDistanceSq(a, b)
    local distA = C_QuestLog.GetDistanceSqToQuest(a) or 99999999
    local distB = C_QuestLog.GetDistanceSqToQuest(b) or 99999999
    return distA < distB
end

local function sortByTimeLeft(a, b)
    local timeA = C_TaskQuest.GetQuestTimeLeftMinutes(a) or 99999
    local timeB = C_TaskQuest.GetQuestTimeLeftMinutes(b) or 99999
    return timeA < timeB
end

-- Quests the tracker lists this pass: watched quests first, then (optionally)
-- every other quest in the log. Indices into this list replace watch indices.
local function BuildTrackerQuestList()
    wipe(trackerQuests); wipe(untrackedQuests)
    local seen = {}
    for i = 1, C_QuestLog.GetNumQuestWatches() do
        local questID = C_QuestLog.GetQuestIDForQuestWatchIndex(i)
        if questID and not seen[questID] then
            seen[questID] = true
            trackerQuests[#trackerQuests + 1] = questID
        end
    end
    if addonTable.db.showUntrackedQuests then
        for i = 1, C_QuestLog.GetNumQuestLogEntries() do
            local info = C_QuestLog.GetInfo(i)
            local questID = info and info.questID
            if type(questID) == "number" and Secret.CanAccessValue(questID) and not seen[questID]
                and not info.isHeader and not info.isHidden and not info.isTask
                and not C_QuestLog.IsWorldQuest(questID) then
                seen[questID] = true
                trackerQuests[#trackerQuests + 1] = questID
                untrackedQuests[questID] = true
            end
        end
    end
end

local function sortWatchIndexByDistance(a, b)
    local qA = trackerQuests[a]
    local qB = trackerQuests[b]
    local distA = qA and C_QuestLog.GetDistanceSqToQuest(qA) or 99999999
    local distB = qB and C_QuestLog.GetDistanceSqToQuest(qB) or 99999999
    return distA < distB
end

-- Returns the nearest tracked, unfinished campaign quest ID, or nil.
local function FindNearestTrackedCampaignQuest()
    local best, bestDistSq = nil, math.huge
    local numWatches = C_QuestLog.GetNumQuestWatches()
    for i = 1, numWatches do
        local qID = C_QuestLog.GetQuestIDForQuestWatchIndex(i)
        if qID then
            local isCampaign = C_CampaignInfo and C_CampaignInfo.IsCampaignQuest and C_CampaignInfo.IsCampaignQuest(qID)
            local isComplete = C_QuestLog.IsComplete(qID)
            if isCampaign and not isComplete then
                local d = C_QuestLog.GetDistanceSqToQuest(qID) or math.huge
                if d < bestDistSq then
                    bestDistSq = d
                    best = qID
                end
            end
        end
    end
    return best
end

local function CheckQuestSounds(questID, playQuestSound, playObjSound)
    local isComplete = C_QuestLog.IsComplete(questID)
    if type(isComplete) ~= "boolean" then return end
    local wasComplete = prevQuestComplete[questID]
    local channel = addonTable.db.soundChannel or "Master"

    if playQuestSound and isComplete and wasComplete == false then
        PlaySound(addonTable.db.questCompletionSoundID or 6199, channel)
    end

    if isComplete and wasComplete == false
        and addonTable.db.autoTrackQuests
        and C_CampaignInfo and C_CampaignInfo.IsCampaignQuest and C_CampaignInfo.IsCampaignQuest(questID) then
        local generation = trackingGeneration
        RuntimeAfter(1.5, function()
            if generation ~= trackingGeneration or not addonTable.db.autoTrackQuests then return end
            if InCombatLockdown() then
                pendingCampaignTrack = { questID = questID, generation = generation }
                QueueTrackingReplay()
                return
            end
            local stNow = C_SuperTrack.GetSuperTrackedQuestID()
            if stNow and stNow ~= 0
                and stNow ~= questID
                and C_CampaignInfo.IsCampaignQuest(stNow)
                and C_QuestLog.IsOnQuest(stNow) then
                return
            end
            local nearest = FindNearestTrackedCampaignQuest()
            if nearest then
                C_SuperTrack.SetSuperTrackedQuestID(nearest)
            end
        end)
    end

    prevQuestComplete[questID] = isComplete

    if playObjSound and not isComplete then
        local objectives = C_QuestLog.GetQuestObjectives(questID)
        if objectives then
            if not prevObjectiveState[questID] then
                prevObjectiveState[questID] = {}
            end
            for j, obj in ipairs(objectives) do
                local prev = prevObjectiveState[questID][j]
                if type(obj.finished) == "boolean" and prev and prev.finished == false and obj.finished then
                    PlaySound(addonTable.db.objectiveCompletionSoundID or 6197, channel)
                end
                if type(obj.finished) == "boolean" then
                    prevObjectiveState[questID][j] = { finished = obj.finished }
                end
            end
        end
    end
end

local function CheckCompletionSounds()
    if not addonTable.db.enabled then return end
    questModel.BeginPass()
    local playQuestSound = addonTable.db.questCompletionSound
    local playObjSound = addonTable.db.objectiveCompletionSound
    local doAutoTrack = addonTable.db.autoTrackQuests
    if not playQuestSound and not playObjSound and not doAutoTrack then return end

    local checked = {}

    local numWatches = C_QuestLog.GetNumQuestWatches()
    for i = 1, numWatches do
        local questID = C_QuestLog.GetQuestIDForQuestWatchIndex(i)
        if questID and not checked[questID] then
            checked[questID] = true
            CheckQuestSounds(questID, playQuestSound, playObjSound)
        end
    end

    local mapID = C_Map.GetBestMapForUnit("player")
    if mapID then
        local tasks = C_TaskQuest.GetQuestsOnMap(mapID)
        if tasks then
            for _, info in ipairs(tasks) do
                local questID = info.questID
                if questID and not checked[questID] and C_QuestLog.IsOnQuest(questID) then
                    checked[questID] = true
                    CheckQuestSounds(questID, playQuestSound, playObjSound)
                end
            end
        end
    end

    local numEntries = C_QuestLog.GetNumQuestLogEntries()
    for i = 1, numEntries do
        local info = C_QuestLog.GetInfo(i)
        if info and not info.isHeader and info.isHidden and info.isTask and info.questID and not checked[info.questID] then
            checked[info.questID] = true
            CheckQuestSounds(info.questID, playQuestSound, playObjSound)
        end
    end
end

local function HandleSuperTrackChanged()
    trackingGeneration = trackingGeneration + 1
    if not addonTable.db.restoreSuperTrack then
        savedSuperTrackedQuestID = nil
        lastKnownSuperTrackedQuestID = C_SuperTrack.GetSuperTrackedQuestID()
        return
    end

    local currentST = C_SuperTrack.GetSuperTrackedQuestID()
    if currentST == nil then return end
    local isCurrentWQ = currentST and currentST ~= 0 and
        (C_QuestLog.IsWorldQuest(currentST) or (C_QuestLog.IsQuestTask(currentST) and not C_QuestLog.GetQuestWatchType(currentST)))

    if isCurrentWQ and lastKnownSuperTrackedQuestID and lastKnownSuperTrackedQuestID ~= 0 then
        local wasWQ = C_QuestLog.IsWorldQuest(lastKnownSuperTrackedQuestID) or
            (C_QuestLog.IsQuestTask(lastKnownSuperTrackedQuestID) and not C_QuestLog.GetQuestWatchType(lastKnownSuperTrackedQuestID))
        if not wasWQ then
            savedSuperTrackedQuestID = lastKnownSuperTrackedQuestID
        end
    end

    if (not currentST or currentST == 0) and savedSuperTrackedQuestID then
        if InCombatLockdown() then pendingRestoreTrack = true; QueueTrackingReplay(); return end
        if C_QuestLog.IsOnQuest(savedSuperTrackedQuestID) and C_QuestLog.GetQuestWatchType(savedSuperTrackedQuestID) then
            C_SuperTrack.SetSuperTrackedQuestID(savedSuperTrackedQuestID)
            savedSuperTrackedQuestID = nil
        else
            savedSuperTrackedQuestID = nil
        end
    end

    lastKnownSuperTrackedQuestID = C_SuperTrack.GetSuperTrackedQuestID()
end

local function CheckRestoreSuperTrack()
    if not addonTable.db.restoreSuperTrack then
        proximityTrackedWQ = nil
        return
    end
    -- Defer 0.3s so C_TaskQuest.IsActive reflects the new zone position.
    trackingGeneration = trackingGeneration + 1
    local generation = trackingGeneration
    RuntimeAfter(0.3, function()
        if generation ~= trackingGeneration then return end
        if not addonTable.db.restoreSuperTrack then
            proximityTrackedWQ = nil
            return
        end
        if InCombatLockdown() then pendingRestoreTrack = true; QueueTrackingReplay(); return end
        local currentST = C_SuperTrack.GetSuperTrackedQuestID()
        if currentST == nil then return end

        -- If we manually set a WQ for proximity, the ticker handles restoration.
        if proximityTrackedWQ then return end

        -- Nothing tracked — restore saved quest if we have one.
        if not currentST or currentST == 0 then
            if savedSuperTrackedQuestID
                and C_QuestLog.IsOnQuest(savedSuperTrackedQuestID)
                and C_QuestLog.GetQuestWatchType(savedSuperTrackedQuestID) then
                C_SuperTrack.SetSuperTrackedQuestID(savedSuperTrackedQuestID)
            end
            savedSuperTrackedQuestID = nil
            return
        end

        -- A WQ is already super-tracked (engine fired SUPER_TRACKING_CHANGED).
        local isCurrentWQ = C_QuestLog.IsWorldQuest(currentST) or
            (C_QuestLog.IsQuestTask(currentST) and not C_QuestLog.GetQuestWatchType(currentST))
        if isCurrentWQ then return end

        -- Current is a non-WQ quest. Check if there is an active WQ in the area
        -- that the engine did not auto-track (because something was already tracked).
        local mapID = C_Map.GetBestMapForUnit("player")
        if not mapID then return end
        local tasks = C_TaskQuest.GetQuestsOnMap(mapID)
        if not tasks then return end

        -- Pick the nearest active WQ (smallest GetDistanceSqToQuest).
        -- Ignores quests that return nil distance — those are in an adjacent
        -- zone returned by the broad region GetQuestsOnMap call.
        local wqToTrack, nearestDist = nil, math.huge
        for _, info in ipairs(tasks) do
            local questID = info.questID
            if questID and C_TaskQuest.IsActive(questID) then
                if C_QuestLog.IsWorldQuest(questID) or
                    (C_QuestLog.IsQuestTask(questID) and not C_QuestLog.GetQuestWatchType(questID)) then
                    local distSq = C_QuestLog.GetDistanceSqToQuest(questID)
                    if distSq and distSq < nearestDist then
                        nearestDist = distSq
                        wqToTrack = questID
                    end
                end
            end
        end
        if not wqToTrack then return end

        -- Save the campaign quest and manually set the WQ.
        -- Preset lastKnownSuperTrackedQuestID to wqToTrack so that the
        -- SUPER_TRACKING_CHANGED fired by SetSuperTrackedQuestID below
        -- sees wasWQ=true and does not overwrite savedSuperTrackedQuestID.
        if C_QuestLog.IsOnQuest(currentST) and C_QuestLog.GetQuestWatchType(currentST) then
            savedSuperTrackedQuestID = currentST
        end
        lastKnownSuperTrackedQuestID = wqToTrack
        C_SuperTrack.SetSuperTrackedQuestID(wqToTrack)
        proximityTrackedWQ = wqToTrack
    end)
end

-- Throttle wrapper to coalesce rapid-fire events into a single update
local updatePending = false
local function ScheduleUpdateContent()
    if updatePending then return end
    trackerContentKnown = false
    updatePending = true
    SafeAfter(UPDATE_THROTTLE_DELAY, function()
        updatePending = false
        if trackerFrame then
            UpdateContent()
        end
    end)
end

-- ============================================================
-- Row tooltip preview
-- ============================================================
-- See GetPreviewTooltip (above ReleaseItems) for why this is addon-owned.
local function ShowRowPreview(self)
    local tip = GetPreviewTooltip()
    if self.questID then
        tip:SetOwner(self, "ANCHOR_TOPRIGHT", 5, 0)
        -- Never use tip:SetHyperlink here. Quest and
        -- achievement hyperlinks may build shared UI-widget frames
        -- while execution is tainted by this addon. Blizzard later
        -- reuses those frames for Area-POI tooltips, where secret
        -- FontString measurements then fail. Plain text does not
        -- acquire anything from the shared widget pool.
        local title = C_QuestLog.GetTitleForQuestID(self.questID)
        if not Secret.CanAccessValue(title) then title = nil end
        tip:SetText(title or QUEST_LOG or "Quest", 1, 0.82, 0)
        local objectives = C_QuestLog.GetQuestObjectives(self.questID)
        if objectives then
            for _, obj in ipairs(objectives) do
                if obj.text and Secret.CanAccessValue(obj.text) and obj.text ~= "" then
                    if obj.finished then
                        tip:AddLine(obj.text, 0.5, 0.5, 0.5)
                    else
                        tip:AddLine(obj.text, 0.8, 0.8, 0.8)
                    end
                end
            end
        end
        if IsInGroup() then
            wipe(tooltipMembers)
            local maxUnit = IsInRaid() and 40 or 4
            local prefix = IsInRaid() and "raid" or "party"
            for i = 1, maxUnit do
                local unit = prefix .. i
                if UnitExists(unit) and not UnitIsUnit(unit, "player") then
                    if C_QuestLog.IsUnitOnQuest(unit, self.questID) then
                        local name = Secret.SafeUnitName(unit)
                        if name then
                            local _, classEn = Secret.SafeUnitClass(unit)
                            local color = classEn and RAID_CLASS_COLORS[classEn]
                            local r, g, b = 1, 1, 1
                            if color then r, g, b = color.r, color.g, color.b end
                            table.insert(tooltipMembers, { name = name, r = r, g = g, b = b })
                        end
                    end
                end
            end
            if #tooltipMembers > 0 then
                tip:AddLine(" ")
                tip:AddLine("Party Members on Quest:")
                for _, m in ipairs(tooltipMembers) do
                    tip:AddLine(m.name, m.r, m.g, m.b)
                end
            end
        end
        local showedChain = false
        if C_CampaignInfo and C_CampaignInfo.GetCampaignID then
            local campaignID = C_CampaignInfo.GetCampaignID(self.questID)
            if campaignID and campaignID > 0 then
                local info = C_CampaignInfo.GetCampaignInfo and
                    C_CampaignInfo.GetCampaignInfo(campaignID)
                local chapterIDs = info and info.chapterIDs
                if chapterIDs and #chapterIDs > 0 then
                    local currentChapterID = C_CampaignInfo.GetCurrentChapterID and
                        C_CampaignInfo.GetCurrentChapterID(campaignID)
                    tip:AddLine(" ")
                    tip:AddLine(((info and info.name) or "Campaign") .. " Chapters:")
                    for _, cid in ipairs(chapterIDs) do
                        local chapter = C_CampaignInfo.GetCampaignChapterInfo and
                            C_CampaignInfo.GetCampaignChapterInfo(cid)
                        if chapter and chapter.name then
                            local r, g, b
                            if chapter.isComplete then
                                r, g, b = 0, 1, 0
                            elseif cid == currentChapterID then
                                r, g, b = 1, 1, 0
                            else
                                r, g, b = 1, 0.2, 0.2
                            end
                            tip:AddLine("  " .. chapter.name, r, g, b)
                        end
                    end
                    showedChain = true
                end
            end
        end
        if not showedChain and C_QuestLine and C_QuestLine.GetQuestLineInfo and C_QuestLine.GetQuestLineQuests then
            local quMap = GetQuestUiMapID and GetQuestUiMapID(self.questID) or 0
            local plMap = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") or 0
            local mapID = (quMap and quMap > 0) and quMap or plMap
            local lineInfo = mapID > 0 and C_QuestLine.GetQuestLineInfo(self.questID, mapID) or nil
            if not lineInfo and plMap > 0 and plMap ~= mapID then
                lineInfo = C_QuestLine.GetQuestLineInfo(self.questID, plMap)
            end
            local lineQuests = lineInfo and lineInfo.questLineID and
                C_QuestLine.GetQuestLineQuests(lineInfo.questLineID)
            if lineQuests and #lineQuests > 0 then
                local currentIdx
                for i, qID in ipairs(lineQuests) do
                    if qID == self.questID then
                        currentIdx = i; break
                    end
                end
                tip:AddLine(" ")
                tip:AddLine((lineInfo.questLineName or "Quest Line") .. ":")
                for i, qID in ipairs(lineQuests) do
                    local title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(qID)
                    if (not title or title == "") and C_QuestLog.RequestLoadQuestByID then
                        C_QuestLog.RequestLoadQuestByID(qID)
                        title = "Quest " .. qID
                    end
                    local isFlaggedDone = C_QuestLog.IsQuestFlaggedCompleted and
                        C_QuestLog.IsQuestFlaggedCompleted(qID)
                    local isOn = C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(qID)
                    local r, g, b
                    if qID == self.questID or isOn then
                        r, g, b = 1, 1, 0
                    elseif isFlaggedDone or (currentIdx and i < currentIdx) then
                        r, g, b = 0, 1, 0
                    else
                        r, g, b = 1, 0.2, 0.2
                    end
                    tip:AddLine("  " .. title, r, g, b)
                end
            end
        end
        tip:Show()
    elseif self.achieID then
        tip:SetOwner(self, "ANCHOR_TOPRIGHT", 5, 0)
        local _, name, _, _, _, _, _, description = GetAchievementInfo(self.achieID)
        if not Secret.CanAccessValue(name) then name = nil end
        if not Secret.CanAccessValue(description) then description = nil end
        tip:SetText(name or ACHIEVEMENTS or "Achievement", 1, 0.82, 0)
        if description and description ~= "" then
            tip:AddLine(description, 0.8, 0.8, 0.8, true)
        end
        local numCriteria = GetAchievementNumCriteria(self.achieID) or 0
        for i = 1, numCriteria do
            local criteria, _, criterionDone = GetAchievementCriteriaInfo(self.achieID, i)
            if criteria and Secret.CanAccessValue(criteria) and criteria ~= "" then
                if criterionDone then
                    tip:AddLine(criteria, 0.5, 1, 0.5)
                else
                    tip:AddLine(criteria, 0.8, 0.8, 0.8)
                end
            end
        end
        tip:Show()
    elseif self.perksActivityID then
        tip:SetOwner(self, "ANCHOR_TOPRIGHT", 5, 0)
        local allActivities = C_PerksActivities.GetPerksActivitiesInfo()
        if allActivities and allActivities.activities then
            for _, activity in ipairs(allActivities.activities) do
                if activity.ID == self.perksActivityID then
                    tip:AddLine(activity.activityName, 1, 1, 1)
                    if activity.description and activity.description ~= "" then
                        tip:AddLine(activity.description, nil, nil, nil, true)
                    end
                    if activity.requirementsList and #activity.requirementsList > 0 then
                        tip:AddLine(" ")
                        for _, req in ipairs(activity.requirementsList) do
                            if req.requirementText then
                                local r, g, b = 1, 1, 1
                                if req.completed then r, g, b = 0, 1, 0 end
                                tip:AddLine(req.requirementText, r, g, b)
                            end
                        end
                    end
                    break
                end
            end
        end
        tip:Show()
    end
end

local function AddLine(text, isHeader, questID, achieID, isObjective, overrideColor, perksActivityID, isMetadata)
    local btn = AcquireItem()
    btn:Show()
    btn.lastLiveText = text

    btn.questID = questID
    btn.objectiveIndex = nil
    btn.questTitleColor = nil
    btn.combatRefresh = nil
    btn.itemLink = nil
    btn.achieID = achieID
    btn.perksActivityID = perksActivityID
    btn.isSuperTrackedObjective = isObjective and questID and C_SuperTrack.GetSuperTrackedQuestID() == questID

    btn:SetScript("OnClick",
        questID and OnQuestClick or achieID and OnAchieveClick or perksActivityID and OnPerksActivityClick or nil)

    local indent = ucState.indent or 0
    btn:SetWidth(ucState.width - indent)
    btn:SetPoint("TOPLEFT", indent, ucState.yOffset)
    btn.Text:ClearAllPoints()
    btn.Text:SetHeight(0)
    btn.Text:SetPoint("TOPLEFT", 20, -2)
    btn.Text:SetPoint("TOPRIGHT", -26, -2)

    if isHeader then
        btn.Text:SetFont(ucState.sectionHeaderFont, ucState.sectionHeaderSize, "")
        btn.SectionBackground:Show()
        btn.Text:SetText(text)
        local shc = ucState.sectionHeaderColor
        btn.Text:SetTextColor(shc.r, shc.g, shc.b, shc.a or 1)
        btn.Icon:Hide()
        btn.Text:SetPoint("TOPLEFT", 8, -4)
        btn.Text:SetPoint("TOPRIGHT", -26, -4)

        if questID then
            local section = questID
            local isCollapsed = addonTable.charDB.collapsed[section]

            btn.ToggleBtn:Show()
            btn.ToggleBtn:SetScript("OnClick", function(self, button)
                if InCombatLockdown() and button == "LeftButton" then return end
                addonTable.charDB.collapsed[section] = not isCollapsed
                UpdateContent()
            end)

            if isCollapsed then
                btn.ToggleBtn.Text:SetText("+")
            else
                btn.ToggleBtn.Text:SetText("-")
            end

            btn.ToggleBtn:ClearAllPoints()
            btn.ToggleBtn:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, 0)
        else
            btn.ToggleBtn:Hide()
        end

        btn:EnableMouse(false)
        local sh = SafeTextMeasurement(btn.Text:GetStringHeight(), ucState.sectionHeaderSize)
        local sLineH = (sh and sh > 0) and sh or ucState.sectionHeaderSize
        btn:SetHeight(sLineH + 10)
        ucState.yOffset = ucState.yOffset - (sLineH + 16)
    else
        if isObjective then
            local currentSize = isMetadata and math.max(10, ucState.detailSize - 1) or ucState.detailSize
            btn.Text:SetFont(ucState.detailFont, currentSize, "")
            btn.Text:SetText(text)
            local oc = ucState.objectiveColor
            btn.Text:SetTextColor(oc.r, oc.g, oc.b, oc.a or 1)
            if isMetadata then btn.Text:SetTextColor(.65, .72, .75) end
            btn.Icon:Hide()
            btn.Text:SetPoint("TOPLEFT", 20, -2)
            btn:EnableMouse(false)

            local textHeight = SafeTextMeasurement(btn.Text:GetStringHeight(), currentSize)
            local lineHeight = math.max(textHeight, currentSize)
            -- Reserve the measured space out of combat. Combat text changes
            -- clip within this rectangle instead of overlapping adjacent rows.
            btn.Text:SetHeight(lineHeight)
            btn.rowHeight = lineHeight + 2
            btn:SetHeight(btn.rowHeight)
            ucState.yOffset = ucState.yOffset - (lineHeight + ucState.questPadding)
        else
            local currentSize = ucState.questNameSize
            btn.Text:SetFont(ucState.questNameFont, currentSize, "")
            btn.Text:SetText(text)

            -- Cache the non-selected colour outside combat, not the selected
            -- override, so an old highlight can be restored correctly.
            if questID then
                btn.questTitleColor = (not C_QuestLog.IsWorldQuest(questID)
                    and GetCampaignColor(questID)) or ucState.questNameColor
            end

            if overrideColor then
                btn.Text:SetTextColor(overrideColor.r, overrideColor.g, overrideColor.b, overrideColor.a or 1)
            else
                local qnc = ucState.questNameColor
                btn.Text:SetTextColor(qnc.r, qnc.g, qnc.b, qnc.a or 1)
            end

            if questID then
                local iconAsset, isAtlas
                if QuestUtil and QuestUtil.GetQuestIconActiveForQuestID then
                    iconAsset, isAtlas = QuestUtil.GetQuestIconActiveForQuestID(questID)
                end

                btn.Icon:SetTexture(nil)
                if iconAsset and isAtlas then
                    btn.Icon:SetAtlas(iconAsset, true)
                elseif iconAsset then
                    btn.Icon:SetTexture(iconAsset)
                else
                    local isComplete = C_QuestLog.IsComplete(questID)
                    if isComplete then
                        btn.Icon:SetTexture("Interface\\GossipFrame\\ActiveQuestIcon")
                    else
                        btn.Icon:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
                    end
                end
                btn.Icon:SetSize(14, 14)
                btn.Icon:Show()
                btn.Text:SetPoint("TOPLEFT", 20, -2)
                btn:EnableMouse(true)

                local questLogIndex = C_QuestLog.GetLogIndexForQuestID(questID)
                if questLogIndex then
                    local questItemLink, questItemIcon = GetQuestLogSpecialItemInfo(questLogIndex)
                    if questItemLink and questItemIcon then
                        AssignQuestItemButton(btn, questItemLink, questItemIcon)
                    end
                end
            else
                btn.Icon:Hide()
                btn.Text:SetPoint("TOPLEFT", 20, -2)
                if achieID then btn:EnableMouse(true) else btn:EnableMouse(false) end
                if btn.ItemBtn and not InCombatLockdown() then btn.ItemBtn:Hide() end
            end

            if addonTable.db.showTooltipPreview and (questID or achieID or perksActivityID) then
                btn:SetScript("OnEnter", ShowRowPreview)
                btn:SetScript("OnLeave", HideRowPreview)
            else
                btn:SetScript("OnEnter", nil)
                btn:SetScript("OnLeave", nil)
            end

            local textHeight = SafeTextMeasurement(btn.Text:GetStringHeight(), currentSize)
            local lineHeight = math.max(textHeight, currentSize)
            btn:SetHeight(lineHeight + 2)
            ucState.yOffset = ucState.yOffset - (lineHeight + 4)
        end
    end
    return btn
end

-- ============================================================
-- Quest objectives and progress bars
-- ============================================================
local AddQuestObjectives
do
    local function AnchorProgressBar(bar, row, y)
        bar:ClearAllPoints()
        bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 19, y)
        bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -25, y)
    end

    -- Render-time only (never in combat). A shown bar gets its own space under the
    -- text so taller bars never overlap the next row. Rows without reserved space
    -- keep the old thin overlay position for bars that appear later in combat.
    local function ShowObjectiveProgress(row, objective)
        local bar, height = row.ProgressBar, GetProgressBarHeight()
        bar:SetHeight(height)
        local eligible = addonTable.db.showAllObjectiveProgress or row.isSuperTrackedObjective
        local progress, hasProgress = GetObjectiveRowProgress(objective, objective.text)
        if eligible and hasProgress and not objective.finished and progress < 100 then
            AnchorProgressBar(bar, row, 1)
            bar:SetValue(math.max(0, progress))
            bar:Show()
            row.progressReserved = true
            row:SetHeight((row.rowHeight or 0) + height + 1)
            ucState.yOffset = ucState.yOffset - (height + 1)
        else
            AnchorProgressBar(bar, row, -2)
        end
    end

    AddQuestObjectives = function(questID)
        local objectives = C_QuestLog.GetQuestObjectives(questID)
        if not objectives then return end
        local hideCompleted = addonTable.db.hideCompletedSubtasks
        for objectiveIndex, objective in ipairs(objectives) do
            local text = objective.text
            if not (objective.finished and hideCompleted) and text and text ~= "" then
                if objective.finished then text = FormatCompletedObjective(text) end
                local row = AddLine(text, false, questID, nil, true)
                row.objectiveIndex = objectiveIndex
                ShowObjectiveProgress(row, objective)
            end
        end
    end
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
local REP_RECHECK_EMPTY = 300
local repCache = {}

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

local function GetQuestRepString(questID)
    if not addonTable.db.showQuestReputation then return "" end
    if not (GetNumQuestLogRewardFactions and GetQuestLogRewardFactionInfo and C_QuestLog.SetSelectedQuest) then
        return ""
    end
    local entry = repCache[questID]
    if entry and (entry.text ~= "" or GetTime() - entry.time < REP_RECHECK_EMPTY) then return entry.text end
    if InCombatLockdown() then return entry and entry.text or "" end
    -- A failed read is cached as empty too, so it isn't re-selected every render.
    local text = WithSelectedQuest(questID, ReadQuestReputations) or ""
    repCache[questID] = { text = text, time = GetTime() }
    return text
end

-- ============================================================
-- Reward icons for regular quests
-- ============================================================
-- Shows the first reward item's own icon (then a choice item, then currency,
-- then gold). The questID is passed for Retail; Forever reads the selection.
local rewardIconCache = {}
local GetQuestRewardIcon
do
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

    GetQuestRewardIcon = function(questID)
        if not addonTable.db.showQuestRewardIcons then return "" end
        local entry = rewardIconCache[questID]
        -- Empty results are rechecked later: reward data can arrive after the quest.
        if entry and (entry.text ~= "" or GetTime() - entry.time < REP_RECHECK_EMPTY) then return entry.text end
        if InCombatLockdown() then return entry and entry.text or "" end
        -- A failed read is cached as empty too, so it isn't re-selected every render.
        local text = WithSelectedQuest(questID, ReadQuestRewardIcon) or ""
        rewardIconCache[questID] = { text = text, time = GetTime() }
        return text
    end
end

-- Metadata stays separate from the title so long quest names wrap cleanly.
local function AddQuestMetadata(questID, isWorldQuest)
    local metadata = isWorldQuest and "" or GetQuestLineString(questID)
    if isWorldQuest and addonTable.db.showWorldQuestTimer then
        metadata = metadata .. GetTimeLeftString(questID)
    end
    metadata = metadata .. GetDistanceString(questID)
    if metadata ~= "" then
        local row = AddLine(metadata:gsub("^%s+", ""), false, nil, nil, true, nil, nil, true)
        row.combatRefresh = function()
            if addonTable.db.showQuestDistance and C_QuestLog.GetDistanceSqToQuest(questID) == nil then return end
            if isWorldQuest and addonTable.db.showWorldQuestTimer
                and C_TaskQuest.GetQuestTimeLeftMinutes(questID) == nil then return end
            local current = isWorldQuest and "" or GetQuestLineString(questID)
            if isWorldQuest and addonTable.db.showWorldQuestTimer then current = current .. GetTimeLeftString(questID) end
            return (current .. GetDistanceString(questID)):gsub("^%s+", "")
        end
    end
    if not isWorldQuest then
        local rep = GetQuestRepString(questID)
        if rep ~= "" then
            local repRow = AddLine("Rep: " .. rep, false, nil, nil, true, nil, nil, true)
            repRow.combatRefresh = function()
                local current = GetQuestRepString(questID)
                if current ~= "" then return "Rep: " .. current end
            end
        end
    end
end

-- ============================================================
-- Search and zone filtering
-- ============================================================
-- A quest is listed when its zone passes the zone chip and its zone, title or
-- objective text contains every search term. Results are cached per pass.
local zoneNameCache, filterResultCache = {}, {}
local filterBarData = { all = 0, here = 0, done = 0, low = 0, hereName = "" }

local function GetQuestZoneName(questID)
    local cached = zoneNameCache[questID]
    if cached then return cached end
    local zoneName = "Other"
    local headerIndex = C_QuestLog.GetHeaderIndexForQuest(questID)
    if headerIndex then
        local headerInfo = C_QuestLog.GetInfo(headerIndex)
        if headerInfo and type(headerInfo.title) == "string" and Secret.CanAccessValue(headerInfo.title) then
            zoneName = headerInfo.title
        end
    end
    zoneNameCache[questID] = zoneName
    return zoneName
end

local function MatchesSearch(questID, zoneName)
    if not Filter.IsSearching() then return true end
    local parts = { zoneName, C_QuestLog.GetTitleForQuestID(questID) }
    local objectives = C_QuestLog.GetQuestObjectives(questID)
    if objectives then
        for _, obj in ipairs(objectives) do
            if obj.text and obj.text ~= "" then parts[#parts + 1] = obj.text end
        end
    end
    return Filter.Matches(parts)
end

-- The "Completed" and "Low level" chips filter on quest status, not zone.
local function PassesStatusFilter(questID)
    local mode = Filter.GetZoneMode()
    if mode == "done" then return C_QuestLog.IsComplete(questID) == true end
    if mode == "low" then return IsLowLevelQuest(questID) end
    return true
end

local function QuestPassesFilter(questID)
    if not Filter.IsActive() then return true end
    local cached = filterResultCache[questID]
    if cached ~= nil then return cached end
    local zoneName = GetQuestZoneName(questID)
    local pass = Filter.ZoneMatches(zoneName, ucState.hereNames) and PassesStatusFilter(questID)
        and MatchesSearch(questID, zoneName) or false
    filterResultCache[questID] = pass
    return pass
end

-- World/task quests belong to the zone the player is standing in.
local function WorldQuestPassesFilter(questID)
    if not Filter.IsActive() then return true end
    local zoneName = ucState.hereZone or ""
    return Filter.ZoneMatches(zoneName, ucState.hereNames) and PassesStatusFilter(questID)
        and MatchesSearch(questID, zoneName) or false
end

-- Feeds the chip strip: counts honour the search text but not the selected chip.
local function CollectFilterBarData()
    local data = filterBarData
    data.all, data.here, data.done, data.low, data.hereName = 0, 0, 0, 0, ucState.hereZone or ""
    local seen = {}
    for i = 1, #trackerQuests do
        local questID = trackerQuests[i]
        if questID and not seen[questID] then
            seen[questID] = true
            local zoneName = GetQuestZoneName(questID)
            if MatchesSearch(questID, zoneName) then
                data.all = data.all + 1
                if C_QuestLog.IsComplete(questID) then data.done = data.done + 1 end
                if IsLowLevelQuest(questID) then data.low = data.low + 1 end
                if ucState.hereNames[zoneName:lower()] then data.here = data.here + 1 end
            end
        end
    end
    return data
end

-- Zone groups: the player's current zone first, others keep their order.
local function OrderZonesHereFirst(order)
    local first, rest = {}, {}
    for _, zoneName in ipairs(order) do
        if ucState.hereNames[zoneName:lower()] then first[#first + 1] = zoneName else rest[#rest + 1] = zoneName end
    end
    wipe(order)
    for _, zoneName in ipairs(first) do order[#order + 1] = zoneName end
    for _, zoneName in ipairs(rest) do order[#order + 1] = zoneName end
end

-- Shown after the zone name while its group is collapsed.
local function ZoneSummary(quests)
    local done = 0
    for _, questID in ipairs(quests) do
        if C_QuestLog.IsComplete(questID) then done = done + 1 end
    end
    local active = #quests - done
    local parts = {}
    if done > 0 then parts[#parts + 1] = done .. " done" end
    if active > 0 then parts[#parts + 1] = active .. " in progress" end
    return "  |cFF999999" .. table.concat(parts, " \194\183 ") .. "|r"
end

-- ============================================================
-- Blizzard tracker suppression
-- ============================================================

-- Hide the container through the secure visibility manager. Hidden ancestors
-- suppress both rendering and descendant mouse input without changing pin,
-- widget or tracker-child methods. Driver changes are deferred during combat.
local nativeTrackerDriverFrames = setmetatable({}, { __mode = "k" })
local nativeTrackerOriginalAlphas = setmetatable({}, { __mode = "k" })
local nativeTrackerShouldBeHidden = false
local ApplyNativeTrackerSuppression
ApplyNativeTrackerSuppression = function(shouldHide)
    local changed = nativeTrackerShouldBeHidden ~= (shouldHide and true or false)
    nativeTrackerShouldBeHidden = shouldHide and true or false
    if addonTable.db and addonTable.db.debugNativeTracker then
        deferred.Cancel("native-visibility")
        return
    end
    local frame = ObjectiveTrackerFrame
    if not frame then return end
    if InCombatLockdown() then
        if nativeTrackerShouldBeHidden ~= (nativeTrackerDriverFrames[frame] == true) then
            deferred.Put("native-visibility", function()
                ApplyNativeTrackerSuppression(nativeTrackerShouldBeHidden)
            end)
        else
            deferred.Cancel("native-visibility")
        end
        return
    end
    deferred.Cancel("native-visibility")
    -- Blizzard may Show() the container between visibility-driver ticks.
    -- Keep it transparent through those intervals to prevent visible flashes.
    if nativeTrackerShouldBeHidden and (changed or nativeTrackerOriginalAlphas[frame] == nil) then
        -- Do not repeatedly write Blizzard-owned state from combat progress
        -- events. Initial suppression and driver changes wait for regen.
        if nativeTrackerOriginalAlphas[frame] == nil then
            local alpha = frame:GetAlpha()
            if not Secret.CanAccessValue(alpha) or type(alpha) ~= "number" then return end
            nativeTrackerOriginalAlphas[frame] = alpha
        end
        frame:SetAlpha(0)
    end
    local registered = nativeTrackerDriverFrames[frame]
    -- A hide requested during combat may be cancelled before registration.
    if not nativeTrackerShouldBeHidden and not registered then
        local originalAlpha = nativeTrackerOriginalAlphas[frame]
        if originalAlpha ~= nil then
            frame:SetAlpha(originalAlpha)
            nativeTrackerOriginalAlphas[frame] = nil
        end
    end
    if nativeTrackerShouldBeHidden == (registered == true) then
        return
    end
    if nativeTrackerShouldBeHidden then
        RegisterStateDriver(frame, "visibility", "hide")
        nativeTrackerDriverFrames[frame] = true
    elseif registered then
        local originalAlpha = nativeTrackerOriginalAlphas[frame]
        if originalAlpha ~= nil then frame:SetAlpha(originalAlpha) end
        nativeTrackerOriginalAlphas[frame] = nil
        -- Resolve a secure show once to clear statehidden, then hand visibility
        -- back to Blizzard. Avoid directly invoking its Show/layout from Lua.
        RegisterStateDriver(frame, "visibility", "show")
        UnregisterStateDriver(frame, "visibility")
        nativeTrackerDriverFrames[frame] = nil
    end
end
-- ============================================================
local function SetupCustomTracker()
    if trackerFrame then return end
    local settings = addonTable.db

    -- Secure visibility is separate from layout. Layout and secure button
    -- creation are deferred during combat; a plain child is not a blanket
    -- exemption from protected-frame restrictions.
    trackerFrame = CreateFrame("Frame", "UIThingsTrackerFrame", UIParent, "SecureHandlerStateTemplate")
    trackerFrame:SetAllPoints(UIParent)

    -- Item buttons follow tracker visibility but never remain clickable over
    -- stale rows during combat. Keep them outside the scrolling row hierarchy.
    questItemContainer = CreateFrame("Frame", nil, trackerFrame, "SecureHandlerStateTemplate")
    questItemContainer:SetAllPoints(UIParent)
    RegisterStateDriver(questItemContainer, "visibility", "[combat] hide; show")
    ReserveQuestItemButtons(16)

    trackerBody = CreateFrame("Frame", "UIThingsTrackerBody", trackerFrame, "BackdropTemplate")
    trackerBody:SetMovable(true)
    trackerBody:SetResizable(true)
    trackerBody:SetClampedToScreen(true)
    trackerBody:SetFrameStrata(settings.strata or "LOW")
    trackerBody:SetSize(settings.width, settings.height)

    local pos = settings
    if pos.point then
        trackerBody:SetPoint(pos.point, UIParent, pos.point, pos.x or 0, pos.y or 0)
    else
        trackerBody:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -10, -200)
    end

    local headerFrame_ = CreateFrame("Frame", nil, trackerBody)
    headerFrame_:SetPoint("TOPLEFT")
    headerFrame_:SetPoint("TOPRIGHT")
    headerFrame_:SetHeight(30)
    headerFrame = headerFrame_

    local headerText = headerFrame_:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    headerText:SetPoint("CENTER")
    headerText:SetText("OBJECTIVES")

    if settings.hideHeader then
        headerFrame_:SetHeight(1)
        headerFrame_:Hide()
    end

    -- Drag
    trackerBody:EnableMouse(true)
    trackerBody:RegisterForDrag("LeftButton")
    trackerBody:SetScript("OnDragStart", function(self)
        if not InCombatLockdown() and not addonTable.db.locked then self:StartMoving() end
    end)
    trackerBody:SetScript("OnDragStop", function(self)
        if InCombatLockdown() then
            deferred.Put("stop-moving", function() trackerBody:StopMovingOrSizing() end)
            return
        end
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint()
        x = math.floor(x + 0.5)
        y = math.floor(y + 0.5)
        self:ClearAllPoints()
        self:SetPoint(point, UIParent, relativePoint, x, y)
        addonTable.db.point = point
        addonTable.db.x = x
        addonTable.db.y = y
    end)

    -- Scroll frame
    scrollFrame = CreateFrame("ScrollFrame", "UIThingsTrackerScroll", trackerBody, "UIPanelScrollFrameTemplate")
    local filterBar = addonTable.FilterBar and addonTable.FilterBar.Create(trackerBody, headerFrame_, function()
        if InCombatLockdown() then
            deferred.Put("filter-update", function() UpdateContent() end)
        else
            UpdateContent()
        end
    end)
    if filterBar then
        scrollFrame:SetPoint("TOPLEFT", filterBar, "BOTTOMLEFT", 0, -4)
    else
        scrollFrame:SetPoint("TOPLEFT", headerFrame_, "BOTTOMLEFT", 10, -5)
    end
    scrollFrame:SetPoint("BOTTOMRIGHT", -25, 10)

    scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(settings.width - 40, 500)
    scrollFrame:SetScrollChild(scrollChild)
    scrollFrame:HookScript("OnVerticalScroll", SyncQuestItemControls)

    -- Resize handle
    local resizeHandle = CreateFrame("Frame", nil, trackerBody)
    resizeHandle:SetSize(16, 16)
    resizeHandle:SetPoint("BOTTOMRIGHT", -5, 5)
    local rTex = resizeHandle:CreateTexture(nil, "OVERLAY")
    rTex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    rTex:SetAllPoints()
    resizeHandle:EnableMouse(true)
    resizeHandle:SetScript("OnMouseDown", function()
        if not InCombatLockdown() and not addonTable.db.locked then trackerBody:StartSizing("BOTTOMRIGHT") end
    end)
    resizeHandle:SetScript("OnMouseUp", function()
        if InCombatLockdown() then
            deferred.Put("stop-moving", function() trackerBody:StopMovingOrSizing() end)
            return
        end
        trackerBody:StopMovingOrSizing()
        local w, h = trackerBody:GetSize()
        addonTable.db.width = w
        addonTable.db.height = h
    end)
end

local function StopRuntime()
    deferred.Clear()
    questModel.Clear()
    if trackerBody and not InCombatLockdown() then trackerBody:StopMovingOrSizing() end
    ReleaseQuestItemButtons()
    runtimeGeneration = runtimeGeneration + 1
    trackingGeneration = trackingGeneration + 1
    wipe(pendingAutoTrack)
    pendingRestoreTrack = false
    pendingCampaignTrack = nil
    if distanceTicker then
        distanceTicker:Cancel()
        distanceTicker = nil
    end
    if timerTicker then
        timerTicker:Cancel()
        timerTicker = nil
    end
    wipe(activeTimerBtns)
    if questSoundsMuted then
        for _, fileID in ipairs(QUEST_SOUND_FILES) do
            UnmuteSoundFile(fileID)
        end
        questSoundsMuted = false
    end
    if autoTrackFrame then
        autoTrackFrame:UnregisterAllEvents()
    end
end

local function EvaluateTrackerState()
    if not addonTable.db or not addonTable.db.enabled then return "disabled" end
    if trackerHiddenByKeybind then return "keybind-hidden" end
    if (addonTable.db.hideInMPlus and C_ChallengeMode.IsChallengeModeActive())
        or (addonTable.db.hideInRaid and IsInRaidInstance()) then
        return "instance-hidden"
    end
    if addonTable.db.hideInCombat and InCombatLockdown() then return "combat-hidden" end
    if trackerContentKnown and trackerContentEmpty and addonTable.db.locked then return "empty-hidden" end
    return "visible"
end

local function StopContentTickers()
    if distanceTicker then
        distanceTicker:Cancel()
        distanceTicker = nil
    end
    if timerTicker then
        timerTicker:Cancel()
        timerTicker = nil
    end
end

local function SyncContentTickers(state)
    StopContentTickers()
    if state ~= "visible" then return end

    local interval = addonTable.db.distanceUpdateInterval or 0
    if interval > 0 then
        distanceTicker = C_Timer.NewTicker(interval, function()
            if EvaluateTrackerState() == "visible" then
                UpdateContent()
            end
        end)
    end

    if addonTable.db.showQuestCountdown then
        timerTicker = C_Timer.NewTicker(1.0, function()
            for _, entry in pairs(activeTimerBtns) do
                local btn = entry.btn
                if btn and not btn.released and btn:IsShown() then
                    local display, color
                    if entry.isElapsed then
                        display = GetTime() - entry.startTime
                        color = "FFFFFF"
                    else
                        display = entry.endTime - GetTime()
                        if display < 0 then display = 0 end
                        color = display > 300 and "00FF00" or display > 60 and "FFFF00" or "FF4444"
                    end
                    local m = math.floor(display / 60)
                    local s = math.floor(display % 60)
                    if entry.failsAtZero and display <= 0 then
                        btn.Text:SetText(FAILED_TEXT)
                    else
                        btn.Text:SetText(string.format("|cFF%s%02d:%02d|r", color, m, s))
                    end
                end
            end
        end)
    end
end

local function ApplyTrackerState(force)
    local state = EvaluateTrackerState()
    local inCombat = InCombatLockdown()
    local changed = force or state ~= currentTrackerState
        or (trackerStatePendingCombatApply and not inCombat)
    ApplyNativeTrackerSuppression(state ~= "disabled")

    if changed then
        if trackerFrame then
            if inCombat then
                trackerFrame:SetAlpha(state == "visible" and 1 or 0)
                trackerStatePendingCombatApply = true
                deferred.Put("tracker-state", function()
                    ApplyTrackerState(true)
                    if UpdateContent then UpdateContent() end
                end)
            else
                trackerStatePendingCombatApply = false
                trackerFrame:SetAlpha(1)
                if state == "visible" then
                    if addonTable.db.hideInCombat then
                        RegisterStateDriver(trackerFrame, "visibility", "[combat] hide; show")
                    else
                        UnregisterStateDriver(trackerFrame, "visibility")
                    end
                    trackerFrame:Show()
                else
                    UnregisterStateDriver(trackerFrame, "visibility")
                    trackerFrame:Hide()
                end
            end
        end
        currentTrackerState = state
        SyncContentTickers(state)
        if SyncTrackerEvents then SyncTrackerEvents(state) end
    end
    return state
end

-- ============================================================
-- UpdateSettings
-- ============================================================
function addonTable.ObjectiveTracker.RequestSettingsUpdate()
    deferred.Put("settings", function()
        addonTable.ObjectiveTracker.UpdateSettings()
        if UpdateContent then UpdateContent() end
    end)
end

function addonTable.ObjectiveTracker.UpdateSettings()
    if InCombatLockdown() then
        addonTable.ObjectiveTracker.RequestSettingsUpdate()
        return
    end
    deferred.Cancel("settings")
    runtimeGeneration = runtimeGeneration + 1
    trackingGeneration = trackingGeneration + 1
    local enabled = addonTable.db.enabled

    if not enabled then
        StopRuntime()
        ApplyTrackerState(true)
        UpdateQuestItemButton()
        return
    end

    trackerContentKnown = false

    if enabled and addonTable.db.autoTrackQuests then
        autoTrackFrame:RegisterEvent("QUEST_ACCEPTED")
    else
        autoTrackFrame:UnregisterAllEvents()
    end

    SetupCustomTracker()
    SetupTrackerEvents()

    trackerBody:SetSize(addonTable.db.width, addonTable.db.height)
    trackerBody:SetFrameStrata(addonTable.db.strata or "LOW")
    scrollChild:SetWidth(addonTable.db.width - 40)

    if headerFrame then
        if addonTable.db.hideHeader then
            headerFrame:SetHeight(1)
            headerFrame:Hide()
        else
            headerFrame:SetHeight(30)
            headerFrame:Show()
        end
    end

    if addonTable.db.locked then
        trackerBody:EnableMouse(false)
        local showBorder = addonTable.db.showBorder
        local showBackground = addonTable.db.showBackground
        if showBorder or showBackground then
            trackerBody:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8X8",
                edgeFile = "Interface\\Buttons\\WHITE8X8",
                tile = false,
                tileSize = 0,
                edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 }
            })
            if showBackground then
                local c = addonTable.db.backgroundColor or { r = 0, g = 0, b = 0, a = 0.5 }
                trackerBody:SetBackdropColor(c.r, c.g, c.b, c.a)
            else
                trackerBody:SetBackdropColor(0, 0, 0, 0)
            end
            if showBorder then
                local bc = addonTable.db.borderColor or { r = 0, g = 0, b = 0, a = 1 }
                trackerBody:SetBackdropBorderColor(bc.r, bc.g, bc.b, bc.a)
            else
                trackerBody:SetBackdropBorderColor(0, 0, 0, 0)
            end
        else
            trackerBody:SetBackdrop(nil)
        end
    else
        trackerBody:EnableMouse(true)
        trackerBody:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true,
            tileSize = 16,
            edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 }
        })
        trackerBody:SetBackdropColor(0, 0, 0, 0.5)
        trackerBody:SetBackdropBorderColor(1, 1, 1, 1)
    end

    -- Mute/unmute default Blizzard quest sounds
    local shouldMute = addonTable.db.enabled and addonTable.db.muteDefaultQuestSounds
    if shouldMute and not questSoundsMuted then
        for _, fileID in ipairs(QUEST_SOUND_FILES) do
            MuteSoundFile(fileID)
        end
        questSoundsMuted = true
    elseif not shouldMute and questSoundsMuted then
        for _, fileID in ipairs(QUEST_SOUND_FILES) do
            UnmuteSoundFile(fileID)
        end
        questSoundsMuted = false
    end

    ApplyTrackerState(true)
end

local function RenderSingleWQ(questID, superTrackedQuestID)
    if not displayedIDs[questID] then
        local title = C_QuestLog.GetTitleForQuestID(questID)
        if title then
            ucState.filterMatches = ucState.filterMatches + 1
            title = GetWQRewardIcon(questID) .. GetQuestTypePrefix(questID) .. title
            local color = nil
            if questID == superTrackedQuestID then
                color = addonTable.db.activeQuestColor
            end
            AddLine(title, false, questID, nil, false, color)
            AddQuestMetadata(questID, true)
            displayedIDs[questID] = true
            AddTimerLine(questID)
            AddQuestObjectives(questID)
            ucState.yOffset = ucState.yOffset - ITEM_SPACING
        end
    end
end

local function RenderWorldQuests()
    if not ucState.cachedMapID then return end
    local tasks = ucState.cachedTasks
    wipe(activeWQs); wipe(otherWQs); wipe(validWQs)
    local onlyActive = addonTable.db.onlyActiveWorldQuests
    local superTrackedQuestID = C_SuperTrack.GetSuperTrackedQuestID()
    if tasks then
        for _, info in ipairs(tasks) do
            local questID = info.questID
            if questID and C_TaskQuest.IsActive(questID) then
                local isWorldQuest = C_QuestLog.IsWorldQuest(questID)
                local isTaskQuest = C_QuestLog.IsQuestTask(questID)
                if (isWorldQuest or isTaskQuest) and not validWQs[questID] then
                    -- Skip world quests that have no distance data — they are in an
                    -- adjacent zone returned by GetQuestsOnMap for the broad region map.
                    if isWorldQuest and not C_QuestLog.GetDistanceSqToQuest(questID) then
                        -- skip
                    else
                        validWQs[questID] = true
                        local isActive = C_QuestLog.IsOnQuest(questID)
                        if isTaskQuest and not isWorldQuest then
                            if isActive then table.insert(activeWQs, questID) end
                        elseif isWorldQuest then
                            if onlyActive then
                                local hasProgress = false
                                local objectives = C_QuestLog.GetQuestObjectives(questID)
                                if objectives then
                                    for _, obj in ipairs(objectives) do
                                        if obj.numFulfilled and obj.numFulfilled > 0 then
                                            hasProgress = true; break
                                        end
                                    end
                                end
                                if hasProgress or isActive then table.insert(activeWQs, questID) end
                            else
                                if isActive then
                                    table.insert(activeWQs, questID)
                                else
                                    table.insert(otherWQs, questID)
                                end
                            end
                        end
                    end -- distance filter
                end
            end
        end
    end
    local wqSortBy = addonTable.db.worldQuestSortBy or "time"
    if wqSortBy == "distance" then
        table.sort(activeWQs, sortByDistanceSq); table.sort(otherWQs, sortByDistanceSq)
    else
        table.sort(activeWQs, sortByTimeLeft); table.sort(otherWQs, sortByTimeLeft)
    end
    if Filter.IsActive() then
        for _, list in ipairs({ activeWQs, otherWQs }) do
            local kept = 0
            for i = 1, #list do
                if WorldQuestPassesFilter(list[i]) then kept = kept + 1; list[kept] = list[i] end
            end
            for i = #list, kept + 1, -1 do list[i] = nil end
        end
    end
    local hasWQs = (#activeWQs > 0) or (#otherWQs > 0)
    if hasWQs then
        local wqCount = #activeWQs + #otherWQs
        AddLine("World Quests (" .. wqCount .. ")", true, "worldQuests")
        if addonTable.charDB.collapsed["worldQuests"] then
            ucState.yOffset = ucState.yOffset - ITEM_SPACING
            return
        end
        if superTrackedQuestID and validWQs[superTrackedQuestID] and WorldQuestPassesFilter(superTrackedQuestID) then
            RenderSingleWQ(superTrackedQuestID, superTrackedQuestID)
        end
        for _, questID in ipairs(activeWQs) do RenderSingleWQ(questID, superTrackedQuestID) end
        for _, questID in ipairs(otherWQs) do RenderSingleWQ(questID, superTrackedQuestID) end
        ucState.yOffset = ucState.yOffset - SECTION_SPACING
    end
end

-- Row and group-header renderers shared by the Quests section and the Favorites
-- group. Rendering a quest marks it in displayedIDs, so whichever renders first
-- owns it and every later section skips it.
local function BuildQuestRenderers(superTrackedQuestID)
            local function RenderSingleQuest(questID, extraIndent)
                if extraIndent then ucState.indent = extraIndent end
                local title = C_QuestLog.GetTitleForQuestID(questID)
                if title then
                    ucState.filterMatches = ucState.filterMatches + 1
                    title = GetQuestRewardIcon(questID) .. GetQuestTypePrefix(questID) .. title
                        .. GetQuestLevelSuffix(questID) .. GetUntrackedSuffix(questID)
                    local color = nil
                    if questID == superTrackedQuestID then
                        color = addonTable.db.activeQuestColor
                    else
                        color = GetCampaignColor(questID)
                    end
                    AddLine(title, false, questID, nil, false, color)
                    AddQuestMetadata(questID, false)
                    displayedIDs[questID] = true
                    AddTimerLine(questID)
                    AddQuestObjectives(questID)
                    if C_QuestLog.IsComplete(questID) then
                        local logIndex = C_QuestLog.GetLogIndexForQuestID(questID)
                        local isAutoComplete = false
                        if logIndex then
                            local info = C_QuestLog.GetInfo(logIndex)
                            if info then isAutoComplete = info.isAutoComplete or false end
                            if not isAutoComplete and GetQuestLogIsAutoComplete then
                                isAutoComplete = GetQuestLogIsAutoComplete(logIndex) == 1
                            end
                        end
                        if isAutoComplete then
                            local completeBtn = AddLine("|cFFFFD100Click to complete quest|r", false, questID, nil, true)
                            if completeBtn then
                                completeBtn:EnableMouse(true)
                                local qid = questID
                                completeBtn:SetScript("OnClick", function(self, button)
                                    if button == "LeftButton" and not InCombatLockdown() then
                                        ShowQuestComplete(qid)
                                    end
                                end)
                            end
                        end
                    end
                    ucState.yOffset = ucState.yOffset - ITEM_SPACING
                end
                if extraIndent then ucState.indent = 0 end
            end

            local function RenderGroupHeader(groupKey, label, quests, colorR, colorG, colorB, opts)
                local isCollapsed = addonTable.charDB.collapsed[groupKey]
                if opts and opts.zone and isCollapsed == nil then
                    -- Untouched zone groups: only the current zone starts open (a
                    -- zone picked with a chip is always open, or it would look empty).
                    isCollapsed = not (opts.isHere or Filter.GetZoneMode() ~= "all")
                end
                -- Searching expands everything so matches are never hidden.
                local forceOpen = Filter.IsSearching()
                if forceOpen then isCollapsed = false end
                local btn = AcquireItem()
                btn:Show()
                btn.questID = nil; btn.achieID = nil
                btn:SetScript("OnClick", nil)
                btn:SetWidth(ucState.width)
                btn:SetPoint("TOPLEFT", 0, ucState.yOffset)
                btn.Text:SetFont(ucState.questNameFont, ucState.questNameSize, "")
                local headerText = label .. " (" .. #quests .. ")"
                if isCollapsed and opts and opts.zone then headerText = headerText .. ZoneSummary(quests) end
                btn.Text:SetText(headerText)
                btn.Text:SetTextColor(colorR, colorG, colorB)
                btn.Icon:Hide()
                btn.Text:ClearAllPoints()
                btn.Text:SetPoint("TOPLEFT", 8, -2)
                btn.Text:SetPoint("TOPRIGHT", -26, -2)
                btn:EnableMouse(false)
                btn:SetScript("OnEnter", nil); btn:SetScript("OnLeave", nil)
                if btn.ItemBtn and not InCombatLockdown() then btn.ItemBtn:Hide() end
                if forceOpen then btn.ToggleBtn:Hide() else btn.ToggleBtn:Show() end
                btn.ToggleBtn:SetScript("OnClick", function(self, button)
                    if InCombatLockdown() and button == "LeftButton" then return end
                    addonTable.charDB.collapsed[groupKey] = not isCollapsed
                    UpdateContent()
                end)
                btn.ToggleBtn.Text:SetText(isCollapsed and "+" or "-")
                btn.ToggleBtn:ClearAllPoints()
                btn.ToggleBtn:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, 0)
                local gh = SafeTextMeasurement(btn.Text:GetStringHeight(), ucState.questNameSize)
                local gLineH = (gh and gh > 0) and gh or ucState.questNameSize
                btn:SetHeight(gLineH + 4)
                ucState.yOffset = ucState.yOffset - (gLineH + 4)
                if not isCollapsed then
                    for _, questID in ipairs(quests) do RenderSingleQuest(questID, 10) end
                end
                ucState.yOffset = ucState.yOffset - ITEM_SPACING
            end
    return RenderSingleQuest, RenderGroupHeader
end

local function RenderQuests()
    local numQuestLogEntries = C_QuestLog.GetNumQuestLogEntries()
    wipe(hiddenTaskQuests)
    for i = 1, numQuestLogEntries do
        local info = C_QuestLog.GetInfo(i)
        -- Some accepted patrol tasks have no local map POI (isOnMap=false).
        -- Keep the existing on-map path, and include accepted active tasks
        -- without requiring a map marker or a manual quest watch.
        if info and not info.isHeader and not info.isInternalOnly
            and info.isHidden and info.isTask and info.questID
            and (info.isOnMap or
                (C_QuestLog.IsOnQuest(info.questID) and C_TaskQuest.IsActive(info.questID))) then
            if not displayedIDs[info.questID] and not C_QuestLog.IsWorldQuest(info.questID) then
                table.insert(hiddenTaskQuests, info.questID)
            end
        end
    end
    if #hiddenTaskQuests > 0 and not Filter.IsActive() then
        AddLine("Temporary Objectives", true, "tempObjectives")
        if not addonTable.charDB.collapsed["tempObjectives"] then
            for _, questID in ipairs(hiddenTaskQuests) do
                local title = C_QuestLog.GetTitleForQuestID(questID)
                if title then
                    AddLine(title, false, questID, nil, false)
                    displayedIDs[questID] = true
                    AddQuestObjectives(questID)
                    ucState.yOffset = ucState.yOffset - ITEM_SPACING
                end
            end
            ucState.yOffset = ucState.yOffset - SECTION_SPACING
        else
            ucState.yOffset = ucState.yOffset - ITEM_SPACING
        end
    end

    local numQuests = #trackerQuests
    if numQuests > 0 then
        local superTrackedQuestID = C_SuperTrack.GetSuperTrackedQuestID()
        local superTrackedIndex = nil
        wipe(filteredIndices)
        for i = 1, numQuests do
            local qID = trackerQuests[i]
            if qID then
                if campaignQuestsSectionActive and
                    C_CampaignInfo and C_CampaignInfo.IsCampaignQuest and C_CampaignInfo.IsCampaignQuest(qID) then
                    -- skip — rendered in campaignQuests section
                elseif not displayedIDs[qID] and QuestPassesFilter(qID) then
                    if qID == superTrackedQuestID then
                        superTrackedIndex = i
                    else
                        table.insert(filteredIndices, i)
                    end
                end
            end
        end
        if addonTable.db.sortQuestsByDistance then
            table.sort(filteredIndices, sortWatchIndexByDistance)
        end
        if superTrackedIndex then table.insert(filteredIndices, 1, superTrackedIndex) end

        if #filteredIndices > 0 then
            AddLine("Quests (" .. #filteredIndices .. ")", true, "quests")
            if addonTable.charDB.collapsed["quests"] then
                ucState.yOffset = ucState.yOffset - ITEM_SPACING
                return
            end

            local RenderSingleQuest, RenderGroupHeader = BuildQuestRenderers(superTrackedQuestID)

            local function RenderFlatQuests(indices)
                for _, i in ipairs(indices) do
                    local questID = trackerQuests[i]
                    if questID then RenderSingleQuest(questID) end
                end
            end

            local function RenderByZone(questIDs)
                wipe(zoneOrder); wipe(questsByZone)
                for _, questID in ipairs(questIDs) do
                    if not displayedIDs[questID] then
                        local zoneName = GetQuestZoneName(questID)
                        if not questsByZone[zoneName] then
                            questsByZone[zoneName] = {}; table.insert(zoneOrder, zoneName)
                        end
                        table.insert(questsByZone[zoneName], questID)
                    end
                end
                if addonTable.db.sortQuestsByDistance then
                    for _, zoneName in ipairs(zoneOrder) do
                        table.sort(questsByZone[zoneName], sortByDistanceSq)
                    end
                end
                OrderZonesHereFirst(zoneOrder)
                for _, zoneName in ipairs(zoneOrder) do
                    RenderGroupHeader("zone_" .. zoneName, zoneName, questsByZone[zoneName], 0.7, 0.85, 1.0,
                        { zone = true, isHere = ucState.hereNames[zoneName:lower()] == true })
                end
            end

            local useCampaignGroup = addonTable.db.groupQuestsByCampaign
            local useZoneGroup = addonTable.db.groupQuestsByZone

            if useCampaignGroup or useZoneGroup then
                if superTrackedIndex then
                    local stQuestID = trackerQuests[superTrackedIndex]
                    if stQuestID then RenderSingleQuest(stQuestID) end
                end
            end

            if useCampaignGroup then
                wipe(campaignOrder); wipe(questsByCampaign); wipe(nonCampaignQuests)
                for _, i in ipairs(filteredIndices) do
                    local questID = trackerQuests[i]
                    if questID and not displayedIDs[questID] then
                        local campaignID = C_CampaignInfo.GetCampaignID(questID)
                        if campaignID and campaignID > 0 then
                            local campaignInfo = C_CampaignInfo.GetCampaignInfo(campaignID)
                            local campaignName = campaignInfo and campaignInfo.name or ("Campaign " .. campaignID)
                            if not questsByCampaign[campaignName] then
                                questsByCampaign[campaignName] = {}; table.insert(campaignOrder, campaignName)
                            end
                            table.insert(questsByCampaign[campaignName], questID)
                        else
                            table.insert(nonCampaignQuests, questID)
                        end
                    end
                end
                if addonTable.db.sortQuestsByDistance then
                    for _, name in ipairs(campaignOrder) do
                        table.sort(questsByCampaign[name], sortByDistanceSq)
                    end
                end
                for _, campaignName in ipairs(campaignOrder) do
                    RenderGroupHeader("campaign_" .. campaignName, campaignName, questsByCampaign[campaignName], 0.9, 0.7,
                        0.2)
                end
                if #nonCampaignQuests > 0 then
                    if useZoneGroup then
                        RenderByZone(nonCampaignQuests)
                    else
                        for _, questID in ipairs(nonCampaignQuests) do RenderSingleQuest(questID) end
                    end
                end
            elseif useZoneGroup then
                local questIDs = {}
                for _, i in ipairs(filteredIndices) do
                    local questID = trackerQuests[i]
                    if questID and not displayedIDs[questID] then table.insert(questIDs, questID) end
                end
                RenderByZone(questIDs)
            else
                RenderFlatQuests(filteredIndices)
            end
            ucState.yOffset = ucState.yOffset - SECTION_SPACING
        end
    end
end

local function RenderScenarios()
    if not C_ScenarioInfo then return end
    local scenarioInfo = C_ScenarioInfo.GetScenarioInfo()
    if not scenarioInfo or not scenarioInfo.name or scenarioInfo.name == "" then return end
    local headerText = "Scenario: " .. scenarioInfo.name
    if scenarioInfo.numStages and scenarioInfo.numStages > 1 then
        headerText = headerText ..
            string.format(" |cFFAAAAAA(%d/%d)|r", scenarioInfo.currentStage or 1, scenarioInfo.numStages)
    end
    AddLine(headerText, true, "scenario")
    if addonTable.charDB.collapsed["scenario"] then
        ucState.yOffset = ucState.yOffset - ITEM_SPACING
        return
    end
    local stepInfo = C_ScenarioInfo.GetScenarioStepInfo and C_ScenarioInfo.GetScenarioStepInfo() or nil
    if stepInfo and stepInfo.title and stepInfo.title ~= "" and stepInfo.title ~= scenarioInfo.name then
        AddLine("|cFFFFD100" .. stepInfo.title .. "|r", false, nil, nil, true)
    end
    if stepInfo and stepInfo.description and stepInfo.description ~= "" then
        AddLine("|cFFBBBBBB" .. stepInfo.description .. "|r", false, nil, nil, true)
    end
    if stepInfo and stepInfo.weightedProgress and Secret.CanAccessValue(stepInfo.weightedProgress)
        and stepInfo.weightedProgress > 0 then
        local pct = math.floor(stepInfo.weightedProgress)
        local color = pct >= 100 and "00FF00" or "FFFF00"
        local row = AddLine(string.format("|cFF%s%d%% Complete|r", color, pct), false, nil, nil, true)
        local stage = scenarioInfo.currentStage
        row.combatRefresh = function(cache)
            cache.scenario = cache.scenario or C_ScenarioInfo.GetScenarioInfo() or false
            cache.step = cache.step or C_ScenarioInfo.GetScenarioStepInfo() or false
            local scenario, step = cache.scenario, cache.step
            if not scenario or scenario.name ~= scenarioInfo.name or scenario.currentStage ~= stage
                or not step or type(step.weightedProgress) ~= "number" then return end
            local progress = math.floor(step.weightedProgress)
            return string.format("|cFF%s%d%% Complete|r", progress >= 100 and "00FF00" or "FFFF00", progress)
        end
    end
    local numCriteria = stepInfo and stepInfo.numCriteria or 0
    local seenCriteriaIDs = {}
    local function CriteriaText(criteriaInfo)
        local text = criteriaInfo.description or ""
        if text == "" then return nil end
        if criteriaInfo.isWeightedProgress then
            if type(criteriaInfo.quantity) == "number" then text = text .. " " .. criteriaInfo.quantity .. "%" end
        elseif type(criteriaInfo.quantity) == "number" and type(criteriaInfo.totalQuantity) == "number"
            and criteriaInfo.totalQuantity > 1 then
            text = text .. " (" .. criteriaInfo.quantity .. "/" .. criteriaInfo.totalQuantity .. ")"
        end
        if criteriaInfo.failed then
            text = "|cFFFF0000" .. text .. " (Failed)|r"
        elseif criteriaInfo.completed then
            text = FormatCompletedObjective(text)
        end
        if criteriaInfo.isWeightedProgress then text = "|cFF00FFFF[Bonus]|r " .. text end
        return text
    end
    local function RenderCriteriaInfo(criteriaInfo, index)
        local cid = criteriaInfo.criteriaID or criteriaInfo.description
        if cid and seenCriteriaIDs[cid] then return false end
        if cid then seenCriteriaIDs[cid] = true end
        local text = CriteriaText(criteriaInfo)
        if not text then return true end
        local row = AddLine(text, false, nil, nil, true)
        local stage = scenarioInfo.currentStage
        row.combatRefresh = function(cache)
            cache.scenario = cache.scenario or C_ScenarioInfo.GetScenarioInfo() or false
            local scenario = cache.scenario
            if not scenario or scenario.name ~= scenarioInfo.name or scenario.currentStage ~= stage then return end
            local current = C_ScenarioInfo.GetCriteriaInfo(index)
            if current and (current.criteriaID or current.description) == cid then return CriteriaText(current) end
        end
        return true
    end
    if numCriteria > 0 then
        for i = 1, numCriteria do
            local criteriaInfo = C_ScenarioInfo.GetCriteriaInfo(i)
            if not criteriaInfo then break end
            RenderCriteriaInfo(criteriaInfo, i)
        end
    elseif C_ScenarioInfo.GetCriteriaInfo then
        local criteriaIndex = 1
        while criteriaIndex <= 50 do
            local criteriaInfo = C_ScenarioInfo.GetCriteriaInfo(criteriaIndex)
            if not criteriaInfo then break end
            RenderCriteriaInfo(criteriaInfo, criteriaIndex)
            criteriaIndex = criteriaIndex + 1
        end
    end
    -- Scenario timer
    if addonTable.db.showQuestCountdown then
        local placed = false
        -- Method 1: step countdown via C_Scenario.GetStepInfo (pre-TWW API, may still exist)
        if not placed and C_Scenario and C_Scenario.GetStepInfo then
            local ok, _, _, _, _, _, elap, dur = pcall(C_Scenario.GetStepInfo)
            if ok and type(dur) == "number" and type(elap) == "number"
                and Secret.CanAccessValue(dur) and Secret.CanAccessValue(elap)
                and dur > 0 then
                local remaining = dur - elap
                if remaining > 0 and remaining <= 3600 then
                    PlaceTimerLine("scenario", remaining)
                    placed = true
                end
            end
        end
        -- Method 2: C_ScenarioInfo.GetScenarioStepInfo may carry elapsedTime/duration in TWW
        if not placed and stepInfo then
            local dur = stepInfo.duration or stepInfo.timeLimit
            local elap = stepInfo.elapsedTime or stepInfo.elapsed
            if type(dur) == "number" and type(elap) == "number"
                and Secret.CanAccessValue(dur) and Secret.CanAccessValue(elap)
                and dur > 0 then
                local remaining = dur - elap
                if remaining > 0 and remaining <= 3600 then
                    PlaceTimerLine("scenario", remaining)
                    placed = true
                end
            end
        end
        -- Method 3: ScenarioHeaderTimer widget (TWW widget system — timerValue is remaining seconds)
        if not placed and stepInfo and stepInfo.widgetSetID and C_UIWidgetManager then
            local widgets = C_UIWidgetManager.GetAllWidgetsBySetID(stepInfo.widgetSetID)
            if widgets then
                for _, w in ipairs(widgets) do
                    local ti = C_UIWidgetManager.GetScenarioHeaderTimerWidgetVisualizationInfo(w.widgetID)
                    if ti and ti.shownState == 1 and type(ti.timerValue) == "number"
                        and Secret.CanAccessValue(ti.timerValue)
                        and Secret.CanAccessValue(ti.timerMin or 0)
                        and ti.timerValue > (ti.timerMin or 0) then
                        PlaceTimerLine("scenario", ti.timerValue)
                        placed = true
                        break
                    end
                end
            end
        end
        -- WORLD_STATE_TIMER_START supplies a timer ID, not a duration.
        -- GetWorldElapsedTimers returns IDs as varargs, not a count.
        if not placed and GetWorldElapsedTimers and GetWorldElapsedTime then
            local timerID = GetWorldElapsedTimers()
            if type(timerID) == "number" then
                local _, elapsed, timerType = GetWorldElapsedTime(timerID)
                if type(elapsed) == "number" and elapsed >= 0 then
                    local duration
                    local types = Enum.WorldElapsedTimerTypes
                    if types and timerType == types.ChallengeMode then
                        local mapID = C_ChallengeMode.GetActiveChallengeMapID()
                        if mapID then _, _, duration = C_ChallengeMode.GetMapUIInfo(mapID) end
                    elseif types and timerType == types.ProvingGround and C_Scenario and C_Scenario.GetProvingGroundsInfo then
                        _, _, _, duration = C_Scenario.GetProvingGroundsInfo()
                    end
                    if type(duration) == "number" and duration > 0 then
                        PlaceTimerLine("scenario", math.max(0, duration - elapsed))
                    else
                        PlaceElapsedLine("scenario", elapsed)
                    end
                end
            end
        end
    end
    ucState.yOffset = ucState.yOffset - SECTION_SPACING
end

local function RenderAchievements()
    local trackedAchievements = C_ContentTracking and Enum and Enum.ContentTrackingType
        and C_ContentTracking.GetTrackedIDs(Enum.ContentTrackingType.Achievement) or {}
    wipe(validAchievements)
    for _, achID in ipairs(trackedAchievements) do
        local _, name = GetAchievementInfo(achID)
        if name then table.insert(validAchievements, achID) end
    end
    if #validAchievements > 0 then
        AddLine("Achievements", true, "achievements")
        if addonTable.charDB.collapsed["achievements"] then
            ucState.yOffset = ucState.yOffset - ITEM_SPACING
            return
        end
        for _, achID in ipairs(validAchievements) do
            local _, name = GetAchievementInfo(achID)
            local allCompleted = true
            local numCriteria = GetAchievementNumCriteria(achID)
            if numCriteria > 0 then
                for j = 1, numCriteria do
                    local _, _, completed = GetAchievementCriteriaInfo(achID, j)
                    if not completed then
                        allCompleted = false; break
                    end
                end
            end
            if numCriteria > 0 and allCompleted and addonTable.db.hideCompletedSubtasks then
                -- skip
            else
                AddLine(name, false, nil, achID)
                for j = 1, numCriteria do
                    local criteriaString, _, completed, quantity, reqQuantity = GetAchievementCriteriaInfo(achID, j)
                    if criteriaString then
                        if not (completed and addonTable.db.hideCompletedSubtasks) then
                            local text = criteriaString
                            if (type(quantity) == "number" and type(reqQuantity) == "number") and reqQuantity > 1 then
                                text = text .. " (" .. quantity .. "/" .. reqQuantity .. ")"
                            end
                            if completed then text = "|cFF00FF00" .. text .. "|r" end
                            local row = AddLine(text, false, nil, nil, true)
                            local index = j
                            row.combatRefresh = function()
                                local description, _, done, amount, total = GetAchievementCriteriaInfo(achID, index)
                                if type(description) ~= "string" or type(done) ~= "boolean" then return end
                                if type(amount) == "number" and type(total) == "number" and total > 1 then
                                    description = description .. " (" .. amount .. "/" .. total .. ")"
                                end
                                return done and "|cFF00FF00" .. description .. "|r" or description
                            end
                        end
                    end
                end
                ucState.yOffset = ucState.yOffset - ITEM_SPACING
            end
        end
        ucState.yOffset = ucState.yOffset - SECTION_SPACING
    end
end

local function RenderTravelersLog()
    if not C_PerksActivities then return end
    local allActivities = nil
    if C_PerksActivities.GetPerksActivitiesInfo then
        allActivities = C_PerksActivities.GetPerksActivitiesInfo()
    end
    local activityLookup = {}
    if allActivities and allActivities.activities then
        for _, activity in ipairs(allActivities.activities) do
            if activity and activity.ID then activityLookup[activity.ID] = activity end
        end
    end
    local trackedActivities = {}
    if C_PerksActivities.GetTrackedPerksActivities then
        local tracked = C_PerksActivities.GetTrackedPerksActivities()
        if tracked and #tracked > 0 then trackedActivities = tracked end
    end
    if #trackedActivities == 0 and allActivities and allActivities.activities then
        for _, activity in ipairs(allActivities.activities) do
            if activity and activity.tracked and activity.ID then
                table.insert(trackedActivities, activity.ID)
            end
        end
    end
    if #trackedActivities == 0 then return end
    local renderCount = 0
    for _, activityID in ipairs(trackedActivities) do
        local activity = activityLookup[activityID]
        if activity then
            local hasRequirements, allCompleted = false, true
            if activity.requirementsList then
                for _, req in ipairs(activity.requirementsList) do
                    if req and req.requirementText and req.requirementText ~= "" then
                        hasRequirements = true
                        if not req.completed then
                            allCompleted = false; break
                        end
                    end
                end
            end
            if not (hasRequirements and allCompleted and addonTable.db.hideCompletedSubtasks) then
                renderCount = renderCount + 1
            end
        end
    end
    if renderCount == 0 then return end
    AddLine("Traveler's Log (" .. renderCount .. ")", true, "travelersLog")
    if addonTable.charDB.collapsed["travelersLog"] then
        ucState.yOffset = ucState.yOffset - ITEM_SPACING
        return
    end
    for _, activityID in ipairs(trackedActivities) do
        local activity = activityLookup[activityID]
        if activity then
            local allCompleted, hasRequirements = true, false
            if activity.requirementsList then
                for _, req in ipairs(activity.requirementsList) do
                    if req and req.requirementText and req.requirementText ~= "" then
                        hasRequirements = true
                        if not req.completed then
                            allCompleted = false; break
                        end
                    end
                end
            end
            if hasRequirements and allCompleted and addonTable.db.hideCompletedSubtasks then
                -- skip
            else
                AddLine(activity.activityName or "Unknown Activity", false, nil, nil, false, nil, activityID)
                if activity.requirementsList and #activity.requirementsList > 0 then
                    for requirementIndex, req in ipairs(activity.requirementsList) do
                        if req and req.requirementText and req.requirementText ~= "" then
                            if not (req.completed and addonTable.db.hideCompletedSubtasks) then
                                local objText = req.requirementText
                                if req.completed then objText = FormatCompletedObjective(objText) end
                                local row = AddLine(objText, false, nil, nil, true, nil, activityID)
                                local index = requirementIndex
                                row.combatRefresh = function(cache)
                                    cache.perks = cache.perks or C_PerksActivities.GetPerksActivitiesInfo() or false
                                    local info = cache.perks
                                    if not info or not info.activities then return end
                                    for _, current in ipairs(info.activities) do
                                        if current.ID == activityID then
                                            local requirement = current.requirementsList and current.requirementsList[index]
                                            if requirement and type(requirement.requirementText) == "string"
                                                and type(requirement.completed) == "boolean" then
                                                return requirement.completed and FormatCompletedObjective(requirement.requirementText)
                                                    or requirement.requirementText
                                            end
                                            return
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
                ucState.yOffset = ucState.yOffset - ITEM_SPACING
            end
        end
    end
    ucState.yOffset = ucState.yOffset - SECTION_SPACING
end

local function RenderCampaignQuests()
    local numQuests = #trackerQuests
    if numQuests == 0 then return end
    local superTrackedQuestID = C_SuperTrack.GetSuperTrackedQuestID()
    wipe(campaignOrder); wipe(questsByCampaign)
    local flatCampaignQuests = {}
    for i = 1, numQuests do
        local questID = trackerQuests[i]
        if questID and not displayedIDs[questID] then
            if C_CampaignInfo and C_CampaignInfo.IsCampaignQuest and C_CampaignInfo.IsCampaignQuest(questID)
                and QuestPassesFilter(questID) then
                local campaignID = C_CampaignInfo.GetCampaignID(questID)
                local campaignName = "Campaign"
                if campaignID and campaignID > 0 then
                    local info = C_CampaignInfo.GetCampaignInfo(campaignID)
                    campaignName = (info and info.name) or ("Campaign " .. campaignID)
                end
                table.insert(flatCampaignQuests, questID)
                if not questsByCampaign[campaignName] then
                    questsByCampaign[campaignName] = {}; table.insert(campaignOrder, campaignName)
                end
                table.insert(questsByCampaign[campaignName], questID)
            end
        end
    end
    if #flatCampaignQuests == 0 then return end
    if addonTable.db.sortQuestsByDistance then
        table.sort(flatCampaignQuests, sortByDistanceSq)
        for _, name in ipairs(campaignOrder) do table.sort(questsByCampaign[name], sortByDistanceSq) end
    end
    AddLine("Campaign Quests (" .. #flatCampaignQuests .. ")", true, "campaignQuests")
    if addonTable.charDB.collapsed["campaignQuests"] then
        ucState.yOffset = ucState.yOffset - ITEM_SPACING
        return
    end

    local function RenderOneCampaignQuest(questID, extraIndent)
        if displayedIDs[questID] then return end
        if extraIndent then ucState.indent = extraIndent end
        local title = C_QuestLog.GetTitleForQuestID(questID)
        if title then
            ucState.filterMatches = ucState.filterMatches + 1
            title = GetQuestRewardIcon(questID) .. GetQuestTypePrefix(questID) .. title
                .. GetQuestLevelSuffix(questID) .. GetUntrackedSuffix(questID)
            local color
            if questID == superTrackedQuestID then
                color = addonTable.db.activeQuestColor
            else
                color = addonTable.db.campaignQuestColor
            end
            AddLine(title, false, questID, nil, false, color)
            AddQuestMetadata(questID, false)
            displayedIDs[questID] = true
            AddTimerLine(questID)
            AddQuestObjectives(questID)
            if C_QuestLog.IsComplete(questID) then
                local logIndex = C_QuestLog.GetLogIndexForQuestID(questID)
                local isAutoComplete = false
                if logIndex then
                    local info = C_QuestLog.GetInfo(logIndex)
                    if info then isAutoComplete = info.isAutoComplete or false end
                    if not isAutoComplete and GetQuestLogIsAutoComplete then
                        isAutoComplete = GetQuestLogIsAutoComplete(logIndex) == 1
                    end
                end
                if isAutoComplete then
                    AddLine("|cFFFFD100Click to complete quest|r", false, questID, nil, true)
                end
            end
            ucState.yOffset = ucState.yOffset - ITEM_SPACING
        end
        if extraIndent then ucState.indent = 0 end
    end

    if superTrackedQuestID and not displayedIDs[superTrackedQuestID] then
        if C_CampaignInfo and C_CampaignInfo.IsCampaignQuest and C_CampaignInfo.IsCampaignQuest(superTrackedQuestID)
            and QuestPassesFilter(superTrackedQuestID) then
            RenderOneCampaignQuest(superTrackedQuestID)
        end
    end

    if addonTable.db.groupQuestsByCampaign then
        for _, campaignName in ipairs(campaignOrder) do
            local quests = questsByCampaign[campaignName]
            local remaining = {}
            for _, qID in ipairs(quests) do
                if not displayedIDs[qID] then table.insert(remaining, qID) end
            end
            if #remaining > 0 then
                local isCollapsed = addonTable.charDB.collapsed["campaignGroup_" .. campaignName]
                local btn = AcquireItem()
                btn:Show(); btn.questID = nil; btn.achieID = nil
                btn:SetScript("OnClick", nil)
                btn:SetWidth(ucState.width)
                btn:SetPoint("TOPLEFT", 0, ucState.yOffset)
                btn.Text:SetFont(ucState.questNameFont, ucState.questNameSize, "")
                btn.Text:SetText(campaignName .. " (" .. #remaining .. ")")
                local cqc = addonTable.db.campaignQuestColor or { r = 0.9, g = 0.7, b = 0.2 }
                btn.Text:SetTextColor(cqc.r, cqc.g, cqc.b)
                btn.Icon:Hide()
                btn.Text:ClearAllPoints()
                btn.Text:SetPoint("TOPLEFT", 8, -2)
                btn.Text:SetPoint("TOPRIGHT", -26, -2)
                btn:EnableMouse(false)
                btn:SetScript("OnEnter", nil); btn:SetScript("OnLeave", nil)
                if btn.ItemBtn and not InCombatLockdown() then btn.ItemBtn:Hide() end
                btn.ToggleBtn:Show()
                btn.ToggleBtn:SetScript("OnClick", function(self, button)
                    if InCombatLockdown() and button == "LeftButton" then return end
                    addonTable.charDB.collapsed["campaignGroup_" .. campaignName] = not isCollapsed
                    UpdateContent()
                end)
                btn.ToggleBtn.Text:SetText(isCollapsed and "+" or "-")
                btn.ToggleBtn:ClearAllPoints()
                btn.ToggleBtn:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, 0)
                local groupHeight = math.max(ucState.questNameSize,
                    SafeTextMeasurement(btn.Text:GetStringHeight(), ucState.questNameSize))
                btn:SetHeight(groupHeight + 6)
                ucState.yOffset = ucState.yOffset - (groupHeight + 8)
                if not isCollapsed then
                    for _, qID in ipairs(remaining) do RenderOneCampaignQuest(qID, 10) end
                end
                ucState.yOffset = ucState.yOffset - ITEM_SPACING
            end
        end
    else
        for _, questID in ipairs(flatCampaignQuests) do RenderOneCampaignQuest(questID) end
    end
    ucState.yOffset = ucState.yOffset - SECTION_SPACING
end

-- Favorites: quests the player marked with Alt+click, shown as one group above
-- every other section whatever their classification (campaign, zone, normal).
local favoriteList = {}
local function RenderFavorites()
    local fav = addonTable.charDB.favoriteQuests
    if not fav or next(fav) == nil then return end
    wipe(favoriteList)
    for _, questID in ipairs(trackerQuests) do
        if fav[questID] and not displayedIDs[questID] and QuestPassesFilter(questID) then
            favoriteList[#favoriteList + 1] = questID
        end
    end
    if #favoriteList == 0 then return end
    if addonTable.db.sortQuestsByDistance then table.sort(favoriteList, sortByDistanceSq) end
    -- Drawn as a section (same header bar as "Quests"), not a zone-style group.
    AddLine("Favorites (" .. #favoriteList .. ")", true, "favorites")
    if addonTable.charDB.collapsed["favorites"] then
        ucState.yOffset = ucState.yOffset - ITEM_SPACING
        return
    end
    local RenderSingleQuest = BuildQuestRenderers(C_SuperTrack.GetSuperTrackedQuestID())
    for _, questID in ipairs(favoriteList) do RenderSingleQuest(questID) end
    ucState.yOffset = ucState.yOffset - SECTION_SPACING
end

local sectionRenderers = {
    scenarios = RenderScenarios,
    tempObjectives = function() end,
    travelersLog = RenderTravelersLog,
    worldQuests = RenderWorldQuests,
    campaignQuests = RenderCampaignQuests,
    quests = RenderQuests,
    achievements = RenderAchievements,
}

-- Only updates addon-owned text and unprotected progress bars. No row
-- acquisition, layout or secure item attributes are changed in combat.
local function RefreshCombatObjectives()
    questModel.BeginPass()
    local cache = {}
    local superTrackedQuestID = C_SuperTrack.GetSuperTrackedQuestID()
    local canRefreshHighlight = type(superTrackedQuestID) == "number"
    local showAllProgress = addonTable.db.showAllObjectiveProgress
    -- Bars appearing in combat can't get new space; only thin ones may overlay.
    local canOverlayBar = GetProgressBarHeight() <= DEFAULT_PROGRESS_HEIGHT
    for _, row in ipairs(itemPool) do
        if not row.released and canRefreshHighlight and row.questID then
            local selected = row.questID == superTrackedQuestID
            if row.questTitleColor then
                local color = selected and addonTable.db.activeQuestColor or row.questTitleColor
                row.Text:SetTextColor(color.r, color.g, color.b, color.a or 1)
            end
            if row.objectiveIndex then
                row.isSuperTrackedObjective = selected
                row.ProgressBar:SetAlpha((selected or showAllProgress) and 1 or 0)
            end
        end
        if not row.released and row.objectiveIndex and row.questID then
            local questID = row.questID
            if cache[questID] == nil then
                local ok, objectives = pcall(C_QuestLog.GetQuestObjectives, questID)
                cache[questID] = ok and Secret.CanAccessValue(objectives)
                    and type(objectives) == "table" and objectives or false
            end
            local objectives = cache[questID]
            local objective = objectives and objectives[row.objectiveIndex]
            if Secret.CanAccessValue(objective) and type(objective) == "table" then
                local text, finished = objective.text, objective.finished
                if Secret.CanAccessValue(text) and type(text) == "string" and text ~= ""
                    and Secret.CanAccessValue(finished) and type(finished) == "boolean" then
                    local displayText = finished and FormatCompletedObjective(text) or text
                    if row.lastLiveText ~= displayText then
                        row.Text:SetText(displayText)
                        row.lastLiveText = displayText
                    end
                    local progress, hasProgress = GetObjectiveRowProgress(objective, text)
                    if (row.isSuperTrackedObjective or showAllProgress) and hasProgress and not finished
                        and progress < 100 and (row.progressReserved or canOverlayBar) then
                        row.ProgressBar:SetValue(math.min(100, math.max(0, progress)))
                        if not row.ProgressBar:IsProtected() then row.ProgressBar:Show() end
                    elseif not row.ProgressBar:IsProtected() then
                        row.ProgressBar:Hide()
                    end
                end
            elseif objectives then
                -- An accessible shorter list is different from a failed read.
                row.Text:SetText("")
                row.lastLiveText = ""
                if not row.ProgressBar:IsProtected() then row.ProgressBar:Hide() end
            end
        end
        if not row.released and row.combatRefresh then
            local ok, text = pcall(row.combatRefresh, cache)
            if ok and Secret.CanAccessValue(text) and type(text) == "string" and row.lastLiveText ~= text then
                row.Text:SetText(text)
                row.lastLiveText = text
            end
        end
    end
end

UpdateContent = function()
    if not trackerFrame then return end
    if ApplyTrackerState() ~= "visible" then return end
    if InCombatLockdown() then
        RefreshCombatObjectives()
        return
    end

    questModel.BeginPass()

    ReleaseItems()

    local cachedMapID = C_Map.GetBestMapForUnit("player")
    local cachedTasks = cachedMapID and C_TaskQuest.GetQuestsOnMap(cachedMapID) or nil

    ucState.baseFont = addonTable.db.font or "Fonts\\FRIZQT__.TTF"
    ucState.baseSize = addonTable.db.fontSize or 12
    ucState.questNameFont = addonTable.db.headerFont or "Fonts\\FRIZQT__.TTF"
    ucState.questNameSize = addonTable.db.headerFontSize or 14
    ucState.detailFont = addonTable.db.detailFont or "Fonts\\FRIZQT__.TTF"
    ucState.detailSize = addonTable.db.detailFontSize or 12
    ucState.questPadding = addonTable.db.questPadding or 2
    SECTION_SPACING = addonTable.db.sectionSpacing or 10
    ITEM_SPACING = addonTable.db.itemSpacing or 5
    ucState.sectionHeaderFont = addonTable.db.sectionHeaderFont or "Fonts\\FRIZQT__.TTF"
    ucState.sectionHeaderSize = addonTable.db.sectionHeaderFontSize or 14
    ucState.sectionHeaderColor = addonTable.db.sectionHeaderColor or { r = 1, g = 0.82, b = 0, a = 1 }
    ucState.questNameColor = addonTable.db.questNameColor or { r = 1, g = 1, b = 1, a = 1 }
    ucState.objectiveColor = addonTable.db.objectiveColor or { r = 0.8, g = 0.8, b = 0.8, a = 1 }
    ucState.yOffset = -5
    ucState.indent = 0
    ucState.width = scrollChild:GetWidth()
    ucState.cachedMapID = cachedMapID
    ucState.cachedTasks = cachedTasks

    addonTable.charDB.collapsed = addonTable.charDB.collapsed or {}
    wipe(displayedIDs)
    wipe(zoneNameCache); wipe(filterResultCache)
    BuildTrackerQuestList()
    ucState.hereNames, ucState.hereZone = Filter.GetHereNames()
    ucState.filterMatches = 0
    local filterActive = Filter.IsActive()

    local orderList = addonTable.db.sectionOrderList
    if not orderList then
        local oldOrder = addonTable.db.sectionOrder or 1
        local oldOrderMap = {
            [1] = { "scenarios", "worldQuests", "quests", "achievements" },
            [2] = { "scenarios", "worldQuests", "achievements", "quests" },
            [3] = { "scenarios", "quests", "worldQuests", "achievements" },
            [4] = { "scenarios", "quests", "achievements", "worldQuests" },
            [5] = { "scenarios", "achievements", "worldQuests", "quests" },
            [6] = { "scenarios", "achievements", "quests", "worldQuests" },
        }
        orderList = oldOrderMap[oldOrder] or oldOrderMap[1]
        table.insert(orderList, 2, "tempObjectives")
        table.insert(orderList, 3, "travelersLog")
        addonTable.db.sectionOrderList = orderList
    else
        local hasTravelersLog = false
        for _, key in ipairs(orderList) do
            if key == "travelersLog" then
                hasTravelersLog = true; break
            end
        end
        if not hasTravelersLog then
            local insertPos = 3
            for i, key in ipairs(orderList) do
                if key == "tempObjectives" then
                    insertPos = i + 1; break
                end
            end
            table.insert(orderList, insertPos, "travelersLog")
        end
        local hasCampaignQuests = false
        for _, key in ipairs(orderList) do
            if key == "campaignQuests" then
                hasCampaignQuests = true; break
            end
        end
        if not hasCampaignQuests then
            local insertPos = #orderList + 1
            for i, key in ipairs(orderList) do
                if key == "quests" then
                    insertPos = i; break
                end
            end
            table.insert(orderList, insertPos, "campaignQuests")
        end
    end

    local seen = {}; local deduped = {}
    for _, key in ipairs(orderList) do
        if not seen[key] then
            seen[key] = true; table.insert(deduped, key)
        end
    end
    for i = #orderList, 1, -1 do orderList[i] = nil end
    for i, key in ipairs(deduped) do orderList[i] = key end

    campaignQuestsSectionActive = false
    for _, key in ipairs(orderList) do
        if key == "campaignQuests" then
            campaignQuestsSectionActive = true; break
        end
    end

    RenderFavorites()
    for _, sectionKey in ipairs(orderList) do
        local renderer = sectionRenderers[sectionKey]
        -- Achievements and the traveler's log are not searchable: hide them while filtering.
        if renderer and not (filterActive and (sectionKey == "achievements" or sectionKey == "travelersLog")) then
            renderer()
        end
    end
    if filterActive and ucState.filterMatches == 0 then
        AddLine("|cFF999999No tracked quests match your filter.|r", false, nil, nil, true, nil, nil, true)
    end
    if addonTable.FilterBar then addonTable.FilterBar.Update(CollectFilterBarData()) end

    -- If we proximity-tracked a WQ and it's no longer in the display, restore the
    -- saved campaign quest. validWQs is repopulated by RenderWorldQuests each frame.
    if proximityTrackedWQ and cachedMapID and not validWQs[proximityTrackedWQ]
        and C_TaskQuest.IsActive(proximityTrackedWQ) == false then
        local currentST = C_SuperTrack.GetSuperTrackedQuestID()
        if currentST == proximityTrackedWQ then
            if savedSuperTrackedQuestID
                and C_QuestLog.IsOnQuest(savedSuperTrackedQuestID)
                and C_QuestLog.GetQuestWatchType(savedSuperTrackedQuestID) then
                C_SuperTrack.SetSuperTrackedQuestID(savedSuperTrackedQuestID)
            end
            savedSuperTrackedQuestID = nil
        end
        proximityTrackedWQ = nil
    end

    trackerContentKnown = true
    trackerContentEmpty = ucState.yOffset == -5
    if ApplyTrackerState() ~= "visible" then return end

    local totalHeight = math.abs(ucState.yOffset)
    scrollChild:SetHeight(math.max(totalHeight, 50))
    SyncQuestItemControls()
    UpdateQuestItemButton()
end

addonTable.ObjectiveTracker.UpdateContent = UpdateContent

-- Keybind toggle
function LunaUITweaks_ToggleTracker()
    if not trackerFrame or not addonTable.db.enabled then return end
    if InCombatLockdown() then return end
    trackerHiddenByKeybind = not trackerHiddenByKeybind
    trackerContentKnown = false
    if ApplyTrackerState(true) == "visible" then UpdateContent() end
end

-- Auto-track new quests
local function AutoTrackQuest(questID)
    if not addonTable.db or not addonTable.db.enabled or not addonTable.db.autoTrackQuests then return end
    if not Secret.CanAccessValue(questID) or type(questID) ~= "number" or questID <= 0 then return end
    if InCombatLockdown() then pendingAutoTrack[questID] = true; QueueTrackingReplay(); return end
    if C_QuestLog.IsOnQuest(questID) ~= true then return end
    if not C_QuestLog.GetQuestWatchType(questID) then
        C_QuestLog.AddQuestWatch(questID, Enum.QuestWatchType.Automatic)
        if C_SuperTrack.GetSuperTrackedQuestID() == 0 then C_SuperTrack.SetSuperTrackedQuestID(questID) end
        RuntimeAfter(0.2, UpdateContent)
    end
end

ReplayPendingTracking = function()
    if InCombatLockdown() then return end
    local queued = pendingAutoTrack
    pendingAutoTrack = {}
    if not addonTable.db or not addonTable.db.enabled then
        pendingRestoreTrack = false
        pendingCampaignTrack = nil
        return
    end
    local campaign = pendingCampaignTrack
    pendingCampaignTrack = nil
    if campaign and campaign.generation == trackingGeneration and addonTable.db.autoTrackQuests
        and C_QuestLog.IsComplete(campaign.questID) == true then
        local current = C_SuperTrack.GetSuperTrackedQuestID()
        -- Never override a selection made while this request was deferred.
        if current == campaign.questID or current == 0 then
            local nearest = FindNearestTrackedCampaignQuest()
            if nearest then C_SuperTrack.SetSuperTrackedQuestID(nearest) end
        end
    end
    for questID in pairs(queued) do AutoTrackQuest(questID) end
    if pendingRestoreTrack then
        pendingRestoreTrack = false
        CheckRestoreSuperTrack()
    end
end

autoTrackFrame = CreateFrame("Frame")
autoTrackFrame:SetScript("OnEvent", function(self, event, questID)
    if event == "QUEST_ACCEPTED" then
        if Secret.CanAccessValue(questID) and type(questID) == "number" then questModel.Forget(questID) end
        AutoTrackQuest(questID)
    end
end)

-- ============================================================
-- Events
-- ============================================================
local VISIBILITY_EVENTS = {
    "PLAYER_ENTERING_WORLD",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
    "CHALLENGE_MODE_START",
    "CHALLENGE_MODE_COMPLETED",
    "CHALLENGE_MODE_RESET",
    "ZONE_CHANGED_NEW_AREA",
    "ZONE_CHANGED",
}

local CONTENT_EVENTS = {
    "QUEST_WATCH_LIST_CHANGED",
    "TRACKED_ACHIEVEMENT_LIST_CHANGED",
    "TRACKED_ACHIEVEMENT_UPDATE",
    "ACHIEVEMENT_EARNED",
    "CONTENT_TRACKING_UPDATE",
    "CONTENT_TRACKING_LIST_UPDATE",
    "QUEST_LOG_UPDATE",
    "QUEST_POI_UPDATE",
    "QUEST_AUTOCOMPLETE",
    "QUEST_TURNED_IN",
    "SUPER_TRACKING_CHANGED",
    "TASK_PROGRESS_UPDATE",
    "QUEST_ACCEPTED",
    "QUEST_REMOVED",
    "PERKS_ACTIVITIES_TRACKED_LIST_CHANGED",
    "PERKS_ACTIVITIES_TRACKED_UPDATED",
    "SCENARIO_UPDATE",
    "SCENARIO_CRITERIA_UPDATE",
    "SCENARIO_COMPLETED",
    "WORLD_STATE_TIMER_START",
    "WORLD_STATE_TIMER_STOP",
}

SyncTrackerEvents = function(state)
    if not trackerFrame then return end
    trackerFrame:UnregisterAllEvents()
    if state == "disabled" then
        if InCombatLockdown() then trackerFrame:RegisterEvent("PLAYER_REGEN_ENABLED") end
        return
    end
    for _, event in ipairs(VISIBILITY_EVENTS) do trackerFrame:RegisterEvent(event) end
    if state == "visible" or state == "combat-hidden" or state == "empty-hidden" then
        for _, event in ipairs(CONTENT_EVENTS) do trackerFrame:RegisterEvent(event) end
    end
end

SetupTrackerEvents = function()
    if not trackerFrame then return end
    trackerFrame:SetScript("OnEvent", function(self, event, ...)
        if event == "PLAYER_ENTERING_WORLD" then
            trackerContentKnown = false
            SafeAfter(2, UpdateContent)
        elseif event == "PLAYER_REGEN_DISABLED" then
            ApplyTrackerState()
        elseif event == "PLAYER_REGEN_ENABLED" then
            deferred.Put("quest-item-binding", UpdateQuestItemButton)
            deferred.Put("quest-item-position", SyncQuestItemControls)
            UpdateContent()
        elseif event == "CHALLENGE_MODE_START"
            or event == "CHALLENGE_MODE_COMPLETED"
            or event == "CHALLENGE_MODE_RESET" then
            -- Direct Hide/Show on a SecureHandlerStateTemplate frame is blocked
            -- in combat. UpdateContent reads C_ChallengeMode.IsChallengeModeActive()
            -- and applies the correct visibility (skipping when in combat); the
            -- following PLAYER_REGEN_ENABLED then re-runs UpdateContent.
            ScheduleUpdateContent()
        elseif event == "SUPER_TRACKING_CHANGED" then
            HandleSuperTrackChanged()
            UpdateQuestItemButton()
            ScheduleUpdateContent()
        elseif event == "ZONE_CHANGED" or event == "ZONE_CHANGED_NEW_AREA" then
            CheckRestoreSuperTrack()
            local trackedQuestIDs = {}
            for i = 1, C_QuestLog.GetNumQuestWatches() do
                local qid = C_QuestLog.GetQuestIDForQuestWatchIndex(i)
                if qid then trackedQuestIDs[qid] = true end
            end
            for qid in pairs(prevObjectiveState) do
                if not trackedQuestIDs[qid] then
                    prevObjectiveState[qid] = nil
                    prevQuestComplete[qid] = nil
                end
            end
            ScheduleUpdateContent()
        elseif event == "WORLD_STATE_TIMER_START" then
            ScheduleUpdateContent()
        elseif event == "WORLD_STATE_TIMER_STOP" then
            ScheduleUpdateContent()
        elseif event == "QUEST_ACCEPTED" then
            local questID = ...
            if Secret.CanAccessValue(questID) and type(questID) == "number" then questModel.Forget(questID) end
            ScheduleUpdateContent()
        elseif event == "QUEST_REMOVED" then
            local questID = ...
            if Secret.CanAccessValue(questID) and type(questID) == "number" then
                questModel.Forget(questID)
                pendingAutoTrack[questID] = nil
                prevObjectiveState[questID] = nil
                prevQuestComplete[questID] = nil
                repCache[questID] = nil
                rewardIconCache[questID] = nil
                if savedSuperTrackedQuestID == questID then
                    savedSuperTrackedQuestID = nil
                end
                if proximityTrackedWQ == questID then
                    proximityTrackedWQ = nil
                    -- WQ auto-removed on area exit — restore the saved campaign quest.
                    local currentST = C_SuperTrack.GetSuperTrackedQuestID()
                    if currentST == questID then
                        if InCombatLockdown() then
                            pendingRestoreTrack = true
                            QueueTrackingReplay()
                        elseif savedSuperTrackedQuestID
                            and C_QuestLog.IsOnQuest(savedSuperTrackedQuestID)
                            and C_QuestLog.GetQuestWatchType(savedSuperTrackedQuestID) then
                            C_SuperTrack.SetSuperTrackedQuestID(savedSuperTrackedQuestID)
                        end
                        if not InCombatLockdown() then savedSuperTrackedQuestID = nil end
                    end
                end
            end
            ScheduleUpdateContent()
        elseif event == "QUEST_TURNED_IN" then
            -- A turned-in quest can't be tracked again, so drop it from favorites.
            -- Abandoned quests (QUEST_REMOVED only) keep theirs in case they're re-accepted.
            local questID = ...
            local favorites = addonTable.charDB and addonTable.charDB.favoriteQuests
            if favorites and Secret.CanAccessValue(questID) and type(questID) == "number" then
                favorites[questID] = nil
            end
            ScheduleUpdateContent()
        else
            if event == "QUEST_LOG_UPDATE" or event == "TASK_PROGRESS_UPDATE" then
                CheckCompletionSounds()
            end
            ScheduleUpdateContent()
        end
    end)
    SyncTrackerEvents(EvaluateTrackerState())
end

-- ============================================================
-- Startup
-- ============================================================
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        lastKnownSuperTrackedQuestID = C_SuperTrack.GetSuperTrackedQuestID()
        -- Seed prevQuestComplete so quests already complete at login don't trigger sounds
        local numWatches = C_QuestLog.GetNumQuestWatches()
        for i = 1, numWatches do
            local qID = C_QuestLog.GetQuestIDForQuestWatchIndex(i)
            if qID then
                prevQuestComplete[qID] = C_QuestLog.IsComplete(qID)
            end
        end
        addonTable.ObjectiveTracker.UpdateSettings()
    else
        SafeAfter(1, function() addonTable.ObjectiveTracker.UpdateSettings() end)
    end
end)

local hookFrame = CreateFrame("Frame")
hookFrame:RegisterEvent("PLAYER_LOGIN")
hookFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
hookFrame:SetScript("OnEvent", function(self, event)
    if not ObjectiveTrackerFrame then return end
    if addonTable.db and addonTable.db.enabled then
        ApplyNativeTrackerSuppression(true)
    end
    self:UnregisterAllEvents()
end)
