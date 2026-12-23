-- Tracker settings page: Size & Position. Built by config/TrackerPanel.lua, which passes
-- the page body frame and a context ({ tab, UpdateTracker }).
local _, addonTable = ...
if addonTable.disabledByEllesmere then return end

local CreateLabeledSlider = addonTable.ConfigWidgets.CreateLabeledSlider

addonTable.ConfigPages = addonTable.ConfigPages or {}
addonTable.ConfigPages.Layout = function(panel, ctx)
    local UpdateTracker = ctx.UpdateTracker

    local widthSlider = CreateLabeledSlider("UIThingsWidthSlider", panel)
    widthSlider:SetPoint("TOPLEFT", 20, -25)
    widthSlider:SetMinMaxValues(100, 600)
    widthSlider:SetValueStep(10)
    widthSlider:SetObeyStepOnDrag(true)
    widthSlider:SetWidth(180)
    _G[widthSlider:GetName() .. 'Text']:SetText(string.format("Width: %d", addonTable.db.width))
    _G[widthSlider:GetName() .. 'Low']:SetText("100")
    _G[widthSlider:GetName() .. 'High']:SetText("600")
    widthSlider:SetValue(addonTable.db.width)
    local syncing = false
    widthSlider:SetScript("OnValueChanged", function(self, value)
        if syncing then return end
        value = math.floor(value / 10) * 10
        addonTable.db.width = value
        _G[self:GetName() .. 'Text']:SetText(string.format("Width: %d", value))
        UpdateTracker()
    end)

    local heightSlider = CreateLabeledSlider("UIThingsHeightSlider", panel)
    heightSlider:SetPoint("TOPLEFT", 320, -25)
    heightSlider:SetMinMaxValues(100, 1000)
    heightSlider:SetValueStep(10)
    heightSlider:SetObeyStepOnDrag(true)
    heightSlider:SetWidth(180)
    _G[heightSlider:GetName() .. 'Text']:SetText(string.format("Height: %d", addonTable.db.height))
    _G[heightSlider:GetName() .. 'Low']:SetText("100")
    _G[heightSlider:GetName() .. 'High']:SetText("1000")
    heightSlider:SetValue(addonTable.db.height)
    heightSlider:SetScript("OnValueChanged", function(self, value)
        if syncing then return end
        value = math.floor(value / 10) * 10
        addonTable.db.height = value
        _G[self:GetName() .. 'Text']:SetText(string.format("Height: %d", value))
        UpdateTracker()
    end)

    -- Called after the tracker is resized with a grip. The sliders move in steps
    -- of 10, so they must not write their rounded value back.
    addonTable.RefreshSizeSliders = function()
        syncing = true
        widthSlider:SetValue(addonTable.db.width)
        heightSlider:SetValue(addonTable.db.height)
        syncing = false
        _G[widthSlider:GetName() .. 'Text']:SetText(string.format("Width: %d", addonTable.db.width))
        _G[heightSlider:GetName() .. 'Text']:SetText(string.format("Height: %d", addonTable.db.height))
    end

    local paddingSlider = CreateLabeledSlider("UIThingsTrackerPaddingSlider", panel)
    paddingSlider:SetPoint("TOPLEFT", 20, -95)
    paddingSlider:SetMinMaxValues(0, 20)
    paddingSlider:SetValueStep(1)
    paddingSlider:SetObeyStepOnDrag(true)
    paddingSlider:SetWidth(180)
    _G[paddingSlider:GetName() .. 'Text']:SetText(string.format("Objective Line Gap: %d", addonTable.db
        .questPadding))
    _G[paddingSlider:GetName() .. 'Low']:SetText("0")
    _G[paddingSlider:GetName() .. 'High']:SetText("20")
    paddingSlider:SetValue(addonTable.db.questPadding)
    paddingSlider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value)
        addonTable.db.questPadding = value
        _G[self:GetName() .. 'Text']:SetText(string.format("Objective Line Gap: %d", value))
        UpdateTracker()
    end)

    local sectionSpacingSlider = CreateLabeledSlider("UIThingsTrackerSectionSpacingSlider", panel)
    sectionSpacingSlider:SetPoint("TOPLEFT", 320, -95)
    sectionSpacingSlider:SetMinMaxValues(0, 30)
    sectionSpacingSlider:SetValueStep(1)
    sectionSpacingSlider:SetObeyStepOnDrag(true)
    sectionSpacingSlider:SetWidth(180)
    _G[sectionSpacingSlider:GetName() .. 'Text']:SetText(string.format("Group Gap: %d",
        addonTable.db.sectionSpacing or 10))
    _G[sectionSpacingSlider:GetName() .. 'Low']:SetText("0")
    _G[sectionSpacingSlider:GetName() .. 'High']:SetText("30")
    sectionSpacingSlider:SetValue(addonTable.db.sectionSpacing or 10)
    sectionSpacingSlider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value)
        addonTable.db.sectionSpacing = value
        _G[self:GetName() .. 'Text']:SetText(string.format("Group Gap: %d", value))
        UpdateTracker()
    end)

    local itemSpacingSlider = CreateLabeledSlider("UIThingsTrackerItemSpacingSlider", panel)
    itemSpacingSlider:SetPoint("TOPLEFT", 20, -165)
    itemSpacingSlider:SetMinMaxValues(0, 20)
    itemSpacingSlider:SetValueStep(1)
    itemSpacingSlider:SetObeyStepOnDrag(true)
    itemSpacingSlider:SetWidth(180)
    _G[itemSpacingSlider:GetName() .. 'Text']:SetText(string.format("Quest Gap: %d",
        addonTable.db.itemSpacing or 5))
    _G[itemSpacingSlider:GetName() .. 'Low']:SetText("0")
    _G[itemSpacingSlider:GetName() .. 'High']:SetText("20")
    itemSpacingSlider:SetValue(addonTable.db.itemSpacing or 5)
    itemSpacingSlider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value)
        addonTable.db.itemSpacing = value
        _G[self:GetName() .. 'Text']:SetText(string.format("Quest Gap: %d", value))
        UpdateTracker()
    end)

    local trackerStrataLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    trackerStrataLabel:SetPoint("TOPLEFT", 320, -150)
    trackerStrataLabel:SetText("Strata:")

    local strataOptions = {}
    for _, strata in ipairs({ "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "TOOLTIP" }) do
        strataOptions[#strataOptions + 1] = { text = strata, value = strata }
    end
    local trackerStrataDropdown = addonTable.ConfigDropdown.Create(panel, "UIThingsTrackerStrataDropdown",
        strataOptions, addonTable.db.strata or "LOW", function(value)
        addonTable.db.strata = value
        UpdateTracker()
    end)
    trackerStrataDropdown:SetPoint("TOPLEFT", trackerStrataLabel, "BOTTOMLEFT", 0, -6)
end
