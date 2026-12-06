-- Tracker settings page: Fonts. Built by config/TrackerPanel.lua, which passes
-- the page body frame and a context ({ tab, UpdateTracker }).
local _, addonTable = ...
if addonTable.disabledByEllesmere then return end

local Helpers = addonTable.ConfigHelpers
local CreateLabeledSlider = addonTable.ConfigWidgets.CreateLabeledSlider

addonTable.ConfigPages = addonTable.ConfigPages or {}
addonTable.ConfigPages.Fonts = function(panel, ctx)
    local UpdateTracker = ctx.UpdateTracker

    Helpers.CreateFontDropdown(
        panel,
        "UIThingsTrackerHeaderFontDropdown",
        "Quest Name Font:",
        addonTable.db.headerFont,
        function(fontPath, fontName)
            addonTable.db.headerFont = fontPath
            UpdateTracker()
        end,
        20,
        -15
    )

    local headerSizeSlider = CreateLabeledSlider("UIThingsTrackerHeaderSizeSlider", panel)
    headerSizeSlider:SetPoint("TOPLEFT", 320, -35)
    headerSizeSlider:SetMinMaxValues(8, 32)
    headerSizeSlider:SetValueStep(1)
    headerSizeSlider:SetObeyStepOnDrag(true)
    headerSizeSlider:SetWidth(150)
    _G[headerSizeSlider:GetName() .. 'Text']:SetText(string.format("Size: %d", addonTable.db.headerFontSize))
    _G[headerSizeSlider:GetName() .. 'Low']:SetText("8")
    _G[headerSizeSlider:GetName() .. 'High']:SetText("32")
    headerSizeSlider:SetValue(addonTable.db.headerFontSize)
    headerSizeSlider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value)
        addonTable.db.headerFontSize = value
        _G[self:GetName() .. 'Text']:SetText(string.format("Size: %d", value))
        UpdateTracker()
    end)

    Helpers.CreateFontDropdown(
        panel,
        "UIThingsTrackerDetailFontDropdown",
        "Quest Detail Font:",
        addonTable.db.detailFont,
        function(fontPath, fontName)
            addonTable.db.detailFont = fontPath
            UpdateTracker()
        end,
        20,
        -90
    )

    local detailSizeSlider = CreateLabeledSlider("UIThingsTrackerDetailSizeSlider", panel)
    detailSizeSlider:SetPoint("TOPLEFT", 320, -110)
    detailSizeSlider:SetMinMaxValues(8, 32)
    detailSizeSlider:SetValueStep(1)
    detailSizeSlider:SetObeyStepOnDrag(true)
    detailSizeSlider:SetWidth(150)
    _G[detailSizeSlider:GetName() .. 'Text']:SetText(string.format("Size: %d", addonTable.db.detailFontSize))
    _G[detailSizeSlider:GetName() .. 'Low']:SetText("8")
    _G[detailSizeSlider:GetName() .. 'High']:SetText("32")
    detailSizeSlider:SetValue(addonTable.db.detailFontSize)
    detailSizeSlider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value)
        addonTable.db.detailFontSize = value
        _G[self:GetName() .. 'Text']:SetText(string.format("Size: %d", value))
        UpdateTracker()
    end)

    Helpers.CreateFontDropdown(
        panel,
        "UIThingsTrackerSectionFontDropdown",
        "Section Header Font:",
        addonTable.db.sectionHeaderFont,
        function(fontPath, fontName)
            addonTable.db.sectionHeaderFont = fontPath
            UpdateTracker()
        end,
        20,
        -165
    )

    local sectionSizeSlider = CreateLabeledSlider("UIThingsTrackerSectionSizeSlider", panel)
    sectionSizeSlider:SetPoint("TOPLEFT", 320, -185)
    sectionSizeSlider:SetMinMaxValues(8, 32)
    sectionSizeSlider:SetValueStep(1)
    sectionSizeSlider:SetObeyStepOnDrag(true)
    sectionSizeSlider:SetWidth(150)
    _G[sectionSizeSlider:GetName() .. 'Text']:SetText(string.format("Size: %d", addonTable.db.sectionHeaderFontSize))
    _G[sectionSizeSlider:GetName() .. 'Low']:SetText("8")
    _G[sectionSizeSlider:GetName() .. 'High']:SetText("32")
    sectionSizeSlider:SetValue(addonTable.db.sectionHeaderFontSize)
    sectionSizeSlider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value)
        addonTable.db.sectionHeaderFontSize = value
        _G[self:GetName() .. 'Text']:SetText(string.format("Size: %d", value))
        UpdateTracker()
    end)
end
