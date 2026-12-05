-- Tracker settings page: Behavior. Built by config/TrackerPanel.lua, which passes
-- the page body frame and a context ({ tab, UpdateTracker }).
local _, addonTable = ...
if addonTable.disabledByEllesmere then return end

local SetCheckButtonLabel = addonTable.ConfigWidgets.SetCheckButtonLabel
local CreateLabeledSlider = addonTable.ConfigWidgets.CreateLabeledSlider

addonTable.ConfigPages = addonTable.ConfigPages or {}
addonTable.ConfigPages.Behavior = function(panel, ctx)
    local UpdateTracker = ctx.UpdateTracker

    local autoTrackCheckbox = CreateFrame("CheckButton", "UIThingsTrackerAutoTrackCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    autoTrackCheckbox:SetPoint("TOPLEFT", 20, -10)
    autoTrackCheckbox:SetHitRectInsets(0, -110, 0, 0)
    SetCheckButtonLabel(autoTrackCheckbox, "Auto Track Quests")
    autoTrackCheckbox:SetChecked(addonTable.db.autoTrackQuests)
    autoTrackCheckbox:SetScript("OnClick", function(self)
        addonTable.db.autoTrackQuests = self:GetChecked()
    end)

    local combatHideCheckbox = CreateFrame("CheckButton", "UIThingsTrackerCombatHideCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    combatHideCheckbox:SetPoint("TOPLEFT", 20, -74)
    combatHideCheckbox:SetHitRectInsets(0, -90, 0, 0)
    SetCheckButtonLabel(combatHideCheckbox, "Hide in Combat")
    combatHideCheckbox:SetChecked(addonTable.db.hideInCombat)
    combatHideCheckbox:SetScript("OnClick", function(self)
        addonTable.db.hideInCombat = self:GetChecked()
        UpdateTracker()
    end)

    local mplusHideCheckbox = CreateFrame("CheckButton", "UIThingsTrackerMPlusHideCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    mplusHideCheckbox:SetPoint("TOPLEFT", 20, -106)
    mplusHideCheckbox:SetHitRectInsets(0, -70, 0, 0)
    SetCheckButtonLabel(mplusHideCheckbox, "Hide in M+")
    mplusHideCheckbox:SetChecked(addonTable.db.hideInMPlus)
    mplusHideCheckbox:SetScript("OnClick", function(self)
        addonTable.db.hideInMPlus = self:GetChecked()
        UpdateTracker()
    end)

    local raidHideCheckbox = CreateFrame("CheckButton", "UIThingsTrackerRaidHideCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    raidHideCheckbox:SetPoint("TOPLEFT", 20, -138)
    raidHideCheckbox:SetHitRectInsets(0, -70, 0, 0)
    SetCheckButtonLabel(raidHideCheckbox, "Hide in Raid")
    raidHideCheckbox:SetChecked(addonTable.db.hideInRaid)
    raidHideCheckbox:SetScript("OnClick", function(self)
        addonTable.db.hideInRaid = self:GetChecked()
        UpdateTracker()
    end)

    local restoreSuperTrackCheckbox = CreateFrame("CheckButton", "UIThingsTrackerRestoreSuperTrackCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    restoreSuperTrackCheckbox:SetPoint("TOPLEFT", 20, -42)
    restoreSuperTrackCheckbox:SetHitRectInsets(0, -200, 0, 0)
    SetCheckButtonLabel(restoreSuperTrackCheckbox, "Restore Super-Track After World Quest")
    restoreSuperTrackCheckbox:SetChecked(addonTable.db.restoreSuperTrack)
    restoreSuperTrackCheckbox:SetScript("OnClick", function(self)
        addonTable.db.restoreSuperTrack = self:GetChecked()
    end)

    -- Mouse Interactions sub-label
    local mouseLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    mouseLabel:SetPoint("TOPLEFT", 20, -185)
    mouseLabel:SetText("Mouse Interactions:")

    local clickOpenCheckbox = CreateFrame("CheckButton", "UIThingsTrackerClickOpenCheck", panel,
        "ChatConfigCheckButtonTemplate")
    clickOpenCheckbox:SetPoint("TOPLEFT", 20, -215)
    clickOpenCheckbox:SetHitRectInsets(0, -180, 0, 0)
    SetCheckButtonLabel(clickOpenCheckbox, "Click: Open Quest Log")
    clickOpenCheckbox:SetChecked(addonTable.db.clickOpenQuest)
    clickOpenCheckbox:SetScript("OnClick", function(self)
        addonTable.db.clickOpenQuest = self:GetChecked()
    end)

    local shiftLinkCheckbox = CreateFrame("CheckButton", "UIThingsTrackerShiftLinkCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    shiftLinkCheckbox:SetPoint("TOPLEFT", 20, -247)
    shiftLinkCheckbox:SetHitRectInsets(0, -160, 0, 0)
    SetCheckButtonLabel(shiftLinkCheckbox, "Shift-Click: Link in Chat")
    shiftLinkCheckbox:SetChecked(addonTable.db.shiftClickLink)
    shiftLinkCheckbox:SetScript("OnClick", function(self)
        addonTable.db.shiftClickLink = self:GetChecked()
    end)

    local ctrlUntrackCheckbox = CreateFrame("CheckButton", "UIThingsTrackerCtrlUntrackCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    ctrlUntrackCheckbox:SetPoint("TOPLEFT", 20, -279)
    ctrlUntrackCheckbox:SetHitRectInsets(0, -160, 0, 0)
    SetCheckButtonLabel(ctrlUntrackCheckbox, "Ctrl-Click: Untrack Quest")
    ctrlUntrackCheckbox:SetChecked(addonTable.db.shiftClickUntrack)
    ctrlUntrackCheckbox:SetScript("OnClick", function(self)
        addonTable.db.shiftClickUntrack = self:GetChecked()
    end)

    local rightClickCheckbox = CreateFrame("CheckButton", "UIThingsTrackerRightClickCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    rightClickCheckbox:SetPoint("TOPLEFT", 20, -311)
    rightClickCheckbox:SetHitRectInsets(0, -240, 0, 0)
    SetCheckButtonLabel(rightClickCheckbox, "Right-Click: Quest Menu (off: Super Track)")
    rightClickCheckbox:SetChecked(addonTable.db.rightClickMenu)
    rightClickCheckbox:SetScript("OnClick", function(self)
        addonTable.db.rightClickMenu = self:GetChecked()
    end)

    local middleShareCheckbox = CreateFrame("CheckButton", "UIThingsTrackerMiddleShareCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    middleShareCheckbox:SetPoint("TOPLEFT", 20, -343)
    middleShareCheckbox:SetHitRectInsets(0, -160, 0, 0)
    SetCheckButtonLabel(middleShareCheckbox, "Middle-Click: Share Quest")
    middleShareCheckbox:SetChecked(addonTable.db.middleClickShare)
    middleShareCheckbox:SetScript("OnClick", function(self)
        addonTable.db.middleClickShare = self:GetChecked()
    end)

    local fadeCheckbox = CreateFrame("CheckButton", "UIThingsTrackerFadeCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    fadeCheckbox:SetPoint("TOPLEFT", 20, -375)
    fadeCheckbox:SetHitRectInsets(0, -240, 0, 0)
    SetCheckButtonLabel(fadeCheckbox, "Fade When Idle (locked, out of combat)")
    fadeCheckbox:SetChecked(addonTable.db.fadeWhenIdle)
    fadeCheckbox:SetScript("OnClick", function(self)
        addonTable.db.fadeWhenIdle = self:GetChecked()
        UpdateTracker()
    end)

    local fadeSlider = CreateLabeledSlider("UIThingsTrackerFadeOpacitySlider", panel)
    fadeSlider:SetPoint("TOPLEFT", 20, -425)
    fadeSlider:SetMinMaxValues(5, 90)
    fadeSlider:SetValueStep(5)
    fadeSlider:SetObeyStepOnDrag(true)
    fadeSlider:SetWidth(180)
    local fadeValue = addonTable.db.fadeOpacity or 35
    _G[fadeSlider:GetName() .. 'Text']:SetText(string.format("Idle Opacity: %d%%", fadeValue))
    _G[fadeSlider:GetName() .. 'Low']:SetText("5%")
    _G[fadeSlider:GetName() .. 'High']:SetText("90%")
    fadeSlider:SetValue(fadeValue)
    fadeSlider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value + 0.5)
        if value == addonTable.db.fadeOpacity then return end
        addonTable.db.fadeOpacity = value
        _G[self:GetName() .. 'Text']:SetText(string.format("Idle Opacity: %d%%", value))
    end)

    local fadeCombatCheckbox = CreateFrame("CheckButton", "UIThingsTrackerFadeCombatCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    fadeCombatCheckbox:SetPoint("TOPLEFT", 20, -475)
    fadeCombatCheckbox:SetHitRectInsets(0, -240, 0, 0)
    SetCheckButtonLabel(fadeCombatCheckbox, "Full Opacity in Combat (off: stay faded)")
    fadeCombatCheckbox:SetChecked(addonTable.db.fadeFullInCombat)
    fadeCombatCheckbox:SetScript("OnClick", function(self)
        addonTable.db.fadeFullInCombat = self:GetChecked()
    end)

    -- The only quest-menu entry that opens Blizzard's map panel.
    local menuMapCheckbox = CreateFrame("CheckButton", "UIThingsTrackerMenuMapCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    menuMapCheckbox:SetPoint("TOPLEFT", 20, -507)
    menuMapCheckbox:SetHitRectInsets(0, -200, 0, 0)
    SetCheckButtonLabel(menuMapCheckbox, "Quest Menu: Show on Map Entry")
    menuMapCheckbox:SetChecked(addonTable.db.menuShowOnMap)
    menuMapCheckbox:SetScript("OnClick", function(self)
        addonTable.db.menuShowOnMap = self:GetChecked()
    end)
end
