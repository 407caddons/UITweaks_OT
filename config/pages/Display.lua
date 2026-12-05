-- Tracker settings page: Display. Built by config/TrackerPanel.lua, which passes
-- the page body frame and a context ({ tab, UpdateTracker }).
local _, addonTable = ...
if addonTable.disabledByEllesmere then return end

local SetCheckButtonLabel = addonTable.ConfigWidgets.SetCheckButtonLabel
local CreateLabeledSlider = addonTable.ConfigWidgets.CreateLabeledSlider

addonTable.ConfigPages = addonTable.ConfigPages or {}
addonTable.ConfigPages.Display = function(panel, ctx)
    local UpdateTracker = ctx.UpdateTracker

    local wqTimerCheckbox = CreateFrame("CheckButton", "UIThingsTrackerWQTimerCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    wqTimerCheckbox:SetPoint("TOPLEFT", 20, -10)
    wqTimerCheckbox:SetHitRectInsets(0, -130, 0, 0)
    SetCheckButtonLabel(wqTimerCheckbox, "Show World Quest Timer")
    wqTimerCheckbox:SetChecked(addonTable.db.showWorldQuestTimer)
    wqTimerCheckbox:SetScript("OnClick", function(self)
        addonTable.db.showWorldQuestTimer = self:GetChecked()
        UpdateTracker()
    end)

    local countdownCheckbox = CreateFrame("CheckButton", "UIThingsTrackerCountdownCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    countdownCheckbox:SetPoint("TOPLEFT", 20, -42)
    countdownCheckbox:SetHitRectInsets(0, -180, 0, 0)
    SetCheckButtonLabel(countdownCheckbox, "Show Quest Countdown (MM:SS)")
    countdownCheckbox:SetChecked(addonTable.db.showQuestCountdown)
    countdownCheckbox:SetScript("OnClick", function(self)
        addonTable.db.showQuestCountdown = self:GetChecked()
        UpdateTracker()
    end)

    local wqRewardCheckbox = CreateFrame("CheckButton", "UIThingsTrackerWQRewardCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    wqRewardCheckbox:SetPoint("TOPLEFT", 20, -74)
    wqRewardCheckbox:SetHitRectInsets(0, -160, 0, 0)
    SetCheckButtonLabel(wqRewardCheckbox, "Show WQ Reward Icons")
    wqRewardCheckbox:SetChecked(addonTable.db.showWQRewardIcons)
    wqRewardCheckbox:SetScript("OnClick", function(self)
        addonTable.db.showWQRewardIcons = self:GetChecked()
        UpdateTracker()
    end)

    local questRewardCheckbox = CreateFrame("CheckButton", "UIThingsTrackerQuestRewardCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    questRewardCheckbox:SetPoint("TOPLEFT", 300, -74)
    questRewardCheckbox:SetHitRectInsets(0, -160, 0, 0)
    SetCheckButtonLabel(questRewardCheckbox, "Show Quest Reward Icons")
    questRewardCheckbox:SetChecked(addonTable.db.showQuestRewardIcons)
    questRewardCheckbox:SetScript("OnClick", function(self)
        addonTable.db.showQuestRewardIcons = self:GetChecked()
        UpdateTracker()
    end)

    local hideCompletedCheckbox = CreateFrame("CheckButton", "UIThingsTrackerHideCompletedCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    hideCompletedCheckbox:SetPoint("TOPLEFT", 20, -106)
    hideCompletedCheckbox:SetHitRectInsets(0, -130, 0, 0)
    SetCheckButtonLabel(hideCompletedCheckbox, "Hide Completed Objectives")
    hideCompletedCheckbox:SetChecked(addonTable.db.hideCompletedSubtasks)
    hideCompletedCheckbox:SetScript("OnClick", function(self)
        addonTable.db.hideCompletedSubtasks = self:GetChecked()
        UpdateTracker()
    end)

    local checkmarkCheckbox = CreateFrame("CheckButton", "UIThingsTrackerCheckmarkCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    checkmarkCheckbox:SetPoint("TOPLEFT", 20, -138)
    checkmarkCheckbox:SetHitRectInsets(0, -180, 0, 0)
    SetCheckButtonLabel(checkmarkCheckbox, "Checkmark on Completed Objectives")
    checkmarkCheckbox:SetChecked(addonTable.db.completedObjectiveCheckmark)
    checkmarkCheckbox:SetScript("OnClick", function(self)
        addonTable.db.completedObjectiveCheckmark = self:GetChecked()
        UpdateTracker()
    end)

    local campaignCheckbox = CreateFrame("CheckButton", "UIThingsTrackerCampaignCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    campaignCheckbox:SetPoint("TOPLEFT", 20, -170)
    campaignCheckbox:SetHitRectInsets(0, -160, 0, 0)
    SetCheckButtonLabel(campaignCheckbox, "Highlight Campaign Quests")
    campaignCheckbox:SetChecked(addonTable.db.highlightCampaignQuests)
    campaignCheckbox:SetScript("OnClick", function(self)
        addonTable.db.highlightCampaignQuests = self:GetChecked()
        UpdateTracker()
    end)

    local questTypeCheckbox = CreateFrame("CheckButton", "UIThingsTrackerQuestTypeCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    questTypeCheckbox:SetPoint("TOPLEFT", 20, -202)
    questTypeCheckbox:SetHitRectInsets(0, -180, 0, 0)
    SetCheckButtonLabel(questTypeCheckbox, "Show Daily/Weekly Indicators")
    questTypeCheckbox:SetChecked(addonTable.db.showQuestTypeIndicators)
    questTypeCheckbox:SetScript("OnClick", function(self)
        addonTable.db.showQuestTypeIndicators = self:GetChecked()
        UpdateTracker()
    end)

    local questLineCheckbox = CreateFrame("CheckButton", "UIThingsTrackerQuestLineCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    questLineCheckbox:SetPoint("TOPLEFT", 20, -234)
    questLineCheckbox:SetHitRectInsets(0, -180, 0, 0)
    SetCheckButtonLabel(questLineCheckbox, "Show Questline Progress")
    questLineCheckbox:SetChecked(addonTable.db.showQuestLineProgress)
    questLineCheckbox:SetScript("OnClick", function(self)
        addonTable.db.showQuestLineProgress = self:GetChecked()
        UpdateTracker()
    end)

    local questLevelCheckbox = CreateFrame("CheckButton", "UIThingsTrackerQuestLevelCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    questLevelCheckbox:SetPoint("TOPLEFT", 20, -266)
    questLevelCheckbox:SetHitRectInsets(0, -180, 0, 0)
    SetCheckButtonLabel(questLevelCheckbox, "Show Quest Level After Name")
    questLevelCheckbox:SetChecked(addonTable.db.showQuestLevel)
    questLevelCheckbox:SetScript("OnClick", function(self)
        addonTable.db.showQuestLevel = self:GetChecked()
        UpdateTracker()
    end)

    local questRepCheckbox = CreateFrame("CheckButton", "UIThingsTrackerQuestRepCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    questRepCheckbox:SetPoint("TOPLEFT", 20, -298)
    questRepCheckbox:SetHitRectInsets(0, -180, 0, 0)
    SetCheckButtonLabel(questRepCheckbox, "Show Reputation Rewards")
    questRepCheckbox:SetChecked(addonTable.db.showQuestReputation)
    questRepCheckbox:SetScript("OnClick", function(self)
        addonTable.db.showQuestReputation = self:GetChecked()
        UpdateTracker()
    end)

    local untrackedCheckbox = CreateFrame("CheckButton", "UIThingsTrackerUntrackedCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    untrackedCheckbox:SetPoint("TOPLEFT", 300, -298)
    untrackedCheckbox:SetHitRectInsets(0, -150, 0, 0)
    SetCheckButtonLabel(untrackedCheckbox, "Show Untracked Quests")
    untrackedCheckbox:SetChecked(addonTable.db.showUntrackedQuests)
    untrackedCheckbox:SetScript("OnClick", function(self)
        addonTable.db.showUntrackedQuests = self:GetChecked()
        UpdateTracker()
    end)

    local tooltipCheckbox = CreateFrame("CheckButton", "UIThingsTrackerTooltipCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    tooltipCheckbox:SetPoint("TOPLEFT", 20, -330)
    tooltipCheckbox:SetHitRectInsets(0, -130, 0, 0)
    SetCheckButtonLabel(tooltipCheckbox, "Tooltip Preview on Hover")
    tooltipCheckbox:SetChecked(addonTable.db.showTooltipPreview)
    tooltipCheckbox:SetScript("OnClick", function(self)
        addonTable.db.showTooltipPreview = self:GetChecked()
        UpdateTracker()
    end)

    local allProgressCheckbox = CreateFrame("CheckButton", "UIThingsTrackerAllProgressCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    allProgressCheckbox:SetPoint("TOPLEFT", 20, -362)
    allProgressCheckbox:SetHitRectInsets(0, -200, 0, 0)
    SetCheckButtonLabel(allProgressCheckbox, "Progress Bars on All Objectives")
    allProgressCheckbox:SetChecked(addonTable.db.showAllObjectiveProgress)
    allProgressCheckbox:SetScript("OnClick", function(self)
        addonTable.db.showAllObjectiveProgress = self:GetChecked()
        UpdateTracker()
    end)

    local progressHeightSlider = CreateLabeledSlider("UIThingsTrackerProgressHeightSlider", panel)
    progressHeightSlider:SetPoint("TOPLEFT", 300, -380)
    progressHeightSlider:SetMinMaxValues(2, 12)
    progressHeightSlider:SetValueStep(1)
    progressHeightSlider:SetObeyStepOnDrag(true)
    progressHeightSlider:SetWidth(180)
    local progressHeight = addonTable.db.progressBarHeight or 3
    _G[progressHeightSlider:GetName() .. 'Text']:SetText(string.format("Progress Bar Height: %d", progressHeight))
    _G[progressHeightSlider:GetName() .. 'Low']:SetText("2")
    _G[progressHeightSlider:GetName() .. 'High']:SetText("12")
    progressHeightSlider:SetValue(progressHeight)
    progressHeightSlider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value + 0.5)
        if value == addonTable.db.progressBarHeight then return end
        addonTable.db.progressBarHeight = value
        _G[self:GetName() .. 'Text']:SetText(string.format("Progress Bar Height: %d", value))
        UpdateTracker()
    end)

    local bonusProgressCheckbox = CreateFrame("CheckButton", "UIThingsTrackerBonusProgressCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    bonusProgressCheckbox:SetPoint("TOPLEFT", 20, -398)
    bonusProgressCheckbox:SetHitRectInsets(0, -200, 0, 0)
    SetCheckButtonLabel(bonusProgressCheckbox, "Progress Bars on Bonus Objectives")
    bonusProgressCheckbox:SetChecked(addonTable.db.showBonusProgressBars)
    bonusProgressCheckbox:SetScript("OnClick", function(self)
        addonTable.db.showBonusProgressBars = self:GetChecked()
        UpdateTracker()
    end)
end
