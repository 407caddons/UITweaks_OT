-- Tracker settings page: Sorting & Filtering. Built by config/TrackerPanel.lua, which passes
-- the page body frame and a context ({ tab, UpdateTracker }).
local _, addonTable = ...
if addonTable.disabledByEllesmere then return end

local SetCheckButtonLabel = addonTable.ConfigWidgets.SetCheckButtonLabel
local CreateLabeledSlider = addonTable.ConfigWidgets.CreateLabeledSlider

addonTable.ConfigPages = addonTable.ConfigPages or {}
addonTable.ConfigPages.Sorting = function(panel, ctx)
    local UpdateTracker = ctx.UpdateTracker

    local orderLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    orderLabel:SetPoint("TOPLEFT", 20, -10)
    orderLabel:SetText("Section Order: (top to bottom)")

    if not addonTable.db.sectionOrderList then
        addonTable.db.sectionOrderList = {
            "scenarios",
            "tempObjectives",
            "travelersLog",
            "worldQuests",
            "quests",
            "achievements"
        }
    else
        -- Migration: Add travelersLog if it doesn't exist
        local hasTravelersLog = false
        for _, key in ipairs(addonTable.db.sectionOrderList) do
            if key == "travelersLog" then
                hasTravelersLog = true
                break
            end
        end
        if not hasTravelersLog then
            local insertPos = 3
            for i, key in ipairs(addonTable.db.sectionOrderList) do
                if key == "tempObjectives" then
                    insertPos = i + 1
                    break
                end
            end
            table.insert(addonTable.db.sectionOrderList, insertPos, "travelersLog")
        end
    end

    local sectionNames = {
        scenarios = "Scenarios",
        tempObjectives = "Temporary Objectives",
        travelersLog = "Traveler's Log",
        worldQuests = "World Quests",
        campaignQuests = "Campaign Quests",
        quests = "Quests",
        achievements = "Achievements"
    }

    local orderItems = {}
    local yPos = -45

    local function UpdateOrderDisplay()
        for i, sectionKey in ipairs(addonTable.db.sectionOrderList) do
            if orderItems[i] then
                orderItems[i].text:SetText(string.format("%d. %s", i, sectionNames[sectionKey]))
                orderItems[i].upBtn:SetEnabled(i > 1)
                orderItems[i].downBtn:SetEnabled(i < #addonTable.db.sectionOrderList)
            end
        end
        UpdateTracker()
    end

    for i = 1, 7 do
        local item = CreateFrame("Frame", nil, panel)
        item:SetPoint("TOPLEFT", 20, yPos)
        item:SetSize(250, 24)

        item.text = item:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        item.text:SetPoint("LEFT", 5, 0)
        item.text:SetTextColor(.8, .85, .9)

        item.upBtn = CreateFrame("Button", nil, item)
        item.upBtn:SetSize(24, 24)
        item.upBtn:SetPoint("RIGHT", -30, 0)
        item.upBtn:SetNormalTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Up")
        item.upBtn:SetScript("OnClick", function()
            if i > 1 then
                local temp = addonTable.db.sectionOrderList[i]
                addonTable.db.sectionOrderList[i] = addonTable.db.sectionOrderList[i - 1]
                addonTable.db.sectionOrderList[i - 1] = temp
                UpdateOrderDisplay()
            end
        end)

        item.downBtn = CreateFrame("Button", nil, item)
        item.downBtn:SetSize(24, 24)
        item.downBtn:SetPoint("RIGHT", 0, 0)
        item.downBtn:SetNormalTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up")
        item.downBtn:SetScript("OnClick", function()
            if i < #addonTable.db.sectionOrderList then
                local temp = addonTable.db.sectionOrderList[i]
                addonTable.db.sectionOrderList[i] = addonTable.db.sectionOrderList[i + 1]
                addonTable.db.sectionOrderList[i + 1] = temp
                UpdateOrderDisplay()
            end
        end)

        orderItems[i] = item
        yPos = yPos - 36
    end

    UpdateOrderDisplay()

    local zoneGroupCheckbox = CreateFrame("CheckButton", "UIThingsTrackerZoneGroupCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    zoneGroupCheckbox:SetPoint("TOPLEFT", 20, -300)
    zoneGroupCheckbox:SetHitRectInsets(0, -130, 0, 0)
    SetCheckButtonLabel(zoneGroupCheckbox, "Group Quests by Zone")
    zoneGroupCheckbox:SetChecked(addonTable.db.groupQuestsByZone)
    zoneGroupCheckbox:SetScript("OnClick", function(self)
        addonTable.db.groupQuestsByZone = self:GetChecked()
        UpdateTracker()
    end)

    local campaignGroupCheckbox = CreateFrame("CheckButton", "UIThingsTrackerCampaignGroupCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    campaignGroupCheckbox:SetPoint("TOPLEFT", 20, -332)
    campaignGroupCheckbox:SetHitRectInsets(0, -130, 0, 0)
    SetCheckButtonLabel(campaignGroupCheckbox, "Group Quests by Campaign")
    campaignGroupCheckbox:SetChecked(addonTable.db.groupQuestsByCampaign)
    campaignGroupCheckbox:SetScript("OnClick", function(self)
        addonTable.db.groupQuestsByCampaign = self:GetChecked()
        UpdateTracker()
    end)

    local showDistCheckbox = CreateFrame("CheckButton", "UIThingsTrackerShowDistCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    showDistCheckbox:SetPoint("TOPLEFT", 20, -364)
    showDistCheckbox:SetHitRectInsets(0, -130, 0, 0)
    SetCheckButtonLabel(showDistCheckbox, "Show Distance on Quests")
    showDistCheckbox:SetChecked(addonTable.db.showQuestDistance)
    showDistCheckbox:SetScript("OnClick", function(self)
        addonTable.db.showQuestDistance = self:GetChecked()
        UpdateTracker()
    end)

    local showXPCheckbox = CreateFrame("CheckButton", "UIThingsTrackerShowXPCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    showXPCheckbox:SetPoint("TOPLEFT", 300, -364)
    showXPCheckbox:SetHitRectInsets(0, -130, 0, 0)
    SetCheckButtonLabel(showXPCheckbox, "Show XP on Quests")
    showXPCheckbox:SetChecked(addonTable.db.showQuestXP)
    showXPCheckbox:SetScript("OnClick", function(self)
        addonTable.db.showQuestXP = self:GetChecked()
        UpdateTracker()
    end)

    local questSortLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    questSortLabel:SetPoint("TOPLEFT", 20, -396)
    questSortLabel:SetText("Sort Quests:")

    local questSortOptions = {
        { text = "Watch Order (none)", value = "none" },
        { text = "By Distance",        value = "distance" },
        { text = "By Level",           value = "level" },
        { text = "By Name",            value = "name" },
        { text = "Quest Log Order",    value = "log" },
    }

    local questSortDropdown = addonTable.ConfigDropdown.Create(panel, "UIThingsTrackerQuestSortDropdown",
        questSortOptions, addonTable.db.questSortBy or "none", function(value)
        addonTable.db.questSortBy = value
        UpdateTracker()
    end)
    questSortDropdown:SetPoint("TOPLEFT", questSortLabel, "BOTTOMLEFT", 0, -6)

    local distIntervalSlider = CreateLabeledSlider("UIThingsTrackerDistIntervalSlider", panel)
    distIntervalSlider:SetPoint("TOPLEFT", 20, -490)
    distIntervalSlider:SetMinMaxValues(0, 30)
    distIntervalSlider:SetValueStep(1)
    distIntervalSlider:SetObeyStepOnDrag(true)
    distIntervalSlider:SetWidth(180)
    local distVal = addonTable.db.distanceUpdateInterval or 0
    _G[distIntervalSlider:GetName() .. 'Text']:SetText(
        distVal == 0 and "Distance Refresh: Off" or string.format("Distance Refresh: %ds", distVal))
    _G[distIntervalSlider:GetName() .. 'Low']:SetText("Off")
    _G[distIntervalSlider:GetName() .. 'High']:SetText("30s")
    distIntervalSlider:SetValue(distVal)
    distIntervalSlider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value)
        addonTable.db.distanceUpdateInterval = value
        _G[self:GetName() .. 'Text']:SetText(
            value == 0 and "Distance Refresh: Off" or string.format("Distance Refresh: %ds", value))
        UpdateTracker()
    end)

    local wqActiveCheckbox = CreateFrame("CheckButton", "UIThingsTrackerWQActiveCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    wqActiveCheckbox:SetPoint("TOPLEFT", 20, -530)
    wqActiveCheckbox:SetHitRectInsets(0, -130, 0, 0)
    SetCheckButtonLabel(wqActiveCheckbox, "Only In-Progress World Quests")
    wqActiveCheckbox:SetChecked(addonTable.db.onlyActiveWorldQuests)
    wqActiveCheckbox:SetScript("OnClick", function(self)
        addonTable.db.onlyActiveWorldQuests = self:GetChecked()
        UpdateTracker()
    end)

    local wqSortLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    wqSortLabel:SetPoint("TOPLEFT", 20, -575)
    wqSortLabel:SetText("Sort World Quests:")

    local wqSortOptions = {
        { text = "By Time",     value = "time" },
        { text = "By Distance", value = "distance" },
    }

    local wqSortDropdown = addonTable.ConfigDropdown.Create(panel, "UIThingsTrackerWQSortDropdown",
        wqSortOptions, addonTable.db.worldQuestSortBy or "time", function(value)
        addonTable.db.worldQuestSortBy = value
        UpdateTracker()
    end)
    wqSortDropdown:SetPoint("TOPLEFT", wqSortLabel, "BOTTOMLEFT", 0, -6)

    local hideLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    hideLabel:SetPoint("TOPLEFT", 20, -630)
    hideLabel:SetText("Hide Quest Types:")

    local hideToggles = {
        { name = "UIThingsTrackerHideRepeatableCheckbox", key = "hideRepeatableQuests",
          label = "Daily / Weekly / Repeatable", y = -656 },
        { name = "UIThingsTrackerHideTrivialCheckbox", key = "hideTrivialQuests",
          label = "Trivial (Low Level)", y = -688 },
        { name = "UIThingsTrackerHideAccountCheckbox", key = "hideAccountQuests",
          label = "Account / Warband", y = -720 },
    }
    for _, toggle in ipairs(hideToggles) do
        local checkbox = CreateFrame("CheckButton", toggle.name, panel, "ChatConfigCheckButtonTemplate")
        checkbox:SetPoint("TOPLEFT", 20, toggle.y)
        checkbox:SetHitRectInsets(0, -200, 0, 0)
        SetCheckButtonLabel(checkbox, toggle.label)
        checkbox:SetChecked(addonTable.db[toggle.key])
        checkbox:SetScript("OnClick", function(self)
            addonTable.db[toggle.key] = self:GetChecked()
            UpdateTracker()
        end)
    end
end
