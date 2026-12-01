-- Shared widget builders for the tracker settings pages.
local _, addonTable = ...
if addonTable.disabledByEllesmere then return end

local Helpers = addonTable.ConfigHelpers

-- Keep labels inside their column in both standalone and shared-helper mode.
-- Do not mutate the base addon's helper table.
local function SetCheckButtonLabel(button, text)
    local label = Helpers.SetCheckButtonLabel(button, text)
    if label then
        label:ClearAllPoints()
        label:SetPoint("TOPLEFT", button, "TOPRIGHT", 2, -2)
        local function FitLabel()
            label:SetWidth(math.max(80, button:GetParent():GetWidth() - 64))
        end
        FitLabel()
        button:GetParent():HookScript("OnSizeChanged", FitLabel)
        label:SetWordWrap(true)
        label:SetJustifyH("LEFT")
        label:SetJustifyV("TOP")
    end
    return label
end

-- Blizzard's slider template draws its title and min/max captions with regions
-- that can end up hidden or covered. Replace them with addon-owned font strings,
-- published under the same globals so the existing `_G[name .. "Text"]` code keeps working.
local function CreateLabeledSlider(name, parent)
    local slider = CreateFrame("Slider", name, parent, "OptionsSliderTemplate")
    -- The template's captions may be reachable only through parentKeys (slider.Low)
    -- rather than the globals, so blank every font string it created.
    for _, region in ipairs({ slider:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "FontString" then
            region:SetText("")
            region:Hide()
        end
    end
    for _, key in ipairs({ "Text", "Low", "High" }) do
        local region = slider[key]
        if type(region) == "table" and region.SetText then region:SetText(""); region:Hide() end
    end
    local function Replace(suffix, point, relPoint, x, y, template)
        local original = _G[name .. suffix]
        if original then original:SetText(""); original:Hide() end
        local label = parent:CreateFontString(nil, "OVERLAY", template)
        label:SetPoint(point, slider, relPoint, x, y)
        _G[name .. suffix] = label
        return label
    end
    Replace("Text", "BOTTOMLEFT", "TOPLEFT", 0, 4, "GameFontHighlight")
    Replace("Low", "TOPLEFT", "BOTTOMLEFT", 0, -2, "GameFontNormalSmall")
    Replace("High", "TOPRIGHT", "BOTTOMRIGHT", 0, -2, "GameFontNormalSmall")
    return slider
end

addonTable.ConfigWidgets = {
    SetCheckButtonLabel = SetCheckButtonLabel,
    CreateLabeledSlider = CreateLabeledSlider,
}
