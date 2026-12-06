-- Tracker settings page: Quest Arrow. Built by config/TrackerPanel.lua, which passes
-- the page body frame and a context ({ tab, UpdateTracker }).
local _, addonTable = ...
if addonTable.disabledByEllesmere then return end

local SetCheckButtonLabel = addonTable.ConfigWidgets.SetCheckButtonLabel
local CreateLabeledSlider = addonTable.ConfigWidgets.CreateLabeledSlider

addonTable.ConfigPages = addonTable.ConfigPages or {}
addonTable.ConfigPages.Arrow = function(panel, ctx)
    local UpdateTracker = ctx.UpdateTracker

    local enableCheckbox = CreateFrame("CheckButton", "UIThingsTrackerArrowCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    enableCheckbox:SetPoint("TOPLEFT", 20, -15)
    enableCheckbox:SetHitRectInsets(0, -170, 0, 0)
    SetCheckButtonLabel(enableCheckbox, "Show Quest Arrow")
    enableCheckbox:SetChecked(addonTable.db.arrowEnabled)
    enableCheckbox:SetScript("OnClick", function(self)
        addonTable.db.arrowEnabled = not not self:GetChecked()
        UpdateTracker()
    end)

    local distanceCheckbox = CreateFrame("CheckButton", "UIThingsTrackerArrowDistanceCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    distanceCheckbox:SetPoint("TOPLEFT", 320, -15)
    distanceCheckbox:SetHitRectInsets(0, -170, 0, 0)
    SetCheckButtonLabel(distanceCheckbox, "Show Distance")
    distanceCheckbox:SetChecked(addonTable.db.arrowShowDistance)
    distanceCheckbox:SetScript("OnClick", function(self)
        addonTable.db.arrowShowDistance = not not self:GetChecked()
        UpdateTracker()
    end)

    local sizeSlider = CreateLabeledSlider("UIThingsTrackerArrowSizeSlider", panel)
    sizeSlider:SetPoint("TOPLEFT", 20, -75)
    sizeSlider:SetMinMaxValues(24, 128)
    sizeSlider:SetValueStep(4)
    sizeSlider:SetObeyStepOnDrag(true)
    sizeSlider:SetWidth(180)
    _G[sizeSlider:GetName() .. 'Text']:SetText(string.format("Arrow Size: %d", addonTable.db.arrowSize))
    _G[sizeSlider:GetName() .. 'Low']:SetText("24")
    _G[sizeSlider:GetName() .. 'High']:SetText("128")
    sizeSlider:SetValue(addonTable.db.arrowSize)
    sizeSlider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value / 4) * 4
        addonTable.db.arrowSize = value
        _G[self:GetName() .. 'Text']:SetText(string.format("Arrow Size: %d", value))
        UpdateTracker()
    end)

    local note = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    note:SetPoint("TOPLEFT", 320, -80)
    note:SetWidth(260)
    note:SetJustifyH("LEFT")
    note:SetText("Points at your super-tracked quest (or its turn-in). Move it in Layout Mode, or untick Lock Position and drag it. It matches the tracker's border, background, colors and fonts. /lotarrow prints what it is working from.")
end
