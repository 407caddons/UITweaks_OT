-- Tracker settings page: General. Built by config/TrackerPanel.lua, which passes
-- the page body frame and a context ({ tab, UpdateTracker }).
local _, addonTable = ...
if addonTable.disabledByEllesmere then return end

local Helpers = addonTable.ConfigHelpers
local SetCheckButtonLabel = addonTable.ConfigWidgets.SetCheckButtonLabel

addonTable.ConfigPages = addonTable.ConfigPages or {}
addonTable.ConfigPages.General = function(panel, ctx)
    local tab, UpdateTracker = ctx.tab, ctx.UpdateTracker

    local enableTrackerBtn = CreateFrame("CheckButton", "UIThingsTrackerEnableCheck", panel,
        "ChatConfigCheckButtonTemplate")
    enableTrackerBtn:SetPoint("TOPLEFT", 20, -10)
    SetCheckButtonLabel(enableTrackerBtn, "Enable Objective Tracker Tweaks")
    enableTrackerBtn:SetChecked(addonTable.db.enabled)
    enableTrackerBtn:SetScript("OnClick", function(self)
        local enabled = not not self:GetChecked()
        addonTable.db.enabled = enabled
        UpdateTracker()
        Helpers.UpdateModuleVisuals(panel, tab, enabled)
    end)
    Helpers.UpdateModuleVisuals(panel, tab, addonTable.db.enabled)

    local lockBtn = CreateFrame("CheckButton", "UIThingsLockCheck", panel, "ChatConfigCheckButtonTemplate")
    lockBtn:SetPoint("TOPLEFT", 20, -42)
    SetCheckButtonLabel(lockBtn, "Lock Position")
    lockBtn:SetChecked(addonTable.db.locked)
    lockBtn:SetScript("OnClick", function(self)
        local locked = not not self:GetChecked()
        if LunaUITweaksAPI and LunaUITweaksAPI.SetLayoutMode then
            LunaUITweaksAPI.SetLayoutMode(not locked)
            self:SetChecked(not LunaUITweaksAPI.IsLayoutModeActive())
        else
            addonTable.db.locked = locked
            UpdateTracker()
        end
    end)

    if LunaUITweaksAPI and LunaUITweaksAPI.RegisterLayoutParticipant then
        LunaUITweaksAPI.RegisterLayoutParticipant("ObjectiveTrackerConfig",function(active)
            lockBtn:SetChecked(not active)
        end)
    end

    local hideHeaderBtn = CreateFrame("CheckButton", "UIThingsHideHeaderCheck", panel, "ChatConfigCheckButtonTemplate")
    hideHeaderBtn:SetPoint("TOPLEFT", 20, -74)
    SetCheckButtonLabel(hideHeaderBtn, "Hide Header")
    hideHeaderBtn:SetChecked(addonTable.db.hideHeader)
    hideHeaderBtn:SetScript("OnClick", function(self)
        addonTable.db.hideHeader = not not self:GetChecked()
        UpdateTracker()
    end)
end
