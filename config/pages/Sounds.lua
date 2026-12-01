-- Tracker settings page: Sounds. Built by config/TrackerPanel.lua, which passes
-- the page body frame and a context ({ tab, UpdateTracker }).
local _, addonTable = ...
if addonTable.disabledByEllesmere then return end

local SetCheckButtonLabel = addonTable.ConfigWidgets.SetCheckButtonLabel

addonTable.ConfigPages = addonTable.ConfigPages or {}
addonTable.ConfigPages.Sounds = function(panel, ctx)
    local UpdateTracker = ctx.UpdateTracker

    local questSoundCheckbox = CreateFrame("CheckButton", "UIThingsTrackerQuestSoundCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    questSoundCheckbox:SetPoint("TOPLEFT", 20, -10)
    questSoundCheckbox:SetHitRectInsets(0, -160, 0, 0)
    SetCheckButtonLabel(questSoundCheckbox, "Sound on Quest Complete")
    questSoundCheckbox:SetChecked(addonTable.db.questCompletionSound)
    questSoundCheckbox:SetScript("OnClick", function(self)
        addonTable.db.questCompletionSound = self:GetChecked()
    end)

    local questSoundIDLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    questSoundIDLabel:SetPoint("TOPLEFT", 20, -48)
    questSoundIDLabel:SetText("Sound ID:")

    local questSoundIDBox = CreateFrame("EditBox", "UIThingsTrackerQuestSoundIDBox", panel, "InputBoxTemplate")
    questSoundIDBox:SetSize(60, 20)
    questSoundIDBox:SetPoint("LEFT", questSoundIDLabel, "RIGHT", 8, 0)
    questSoundIDBox:SetAutoFocus(false)
    questSoundIDBox:SetNumeric(true)
    questSoundIDBox:SetMaxLetters(6)
    questSoundIDBox:SetText(tostring(addonTable.db.questCompletionSoundID or 6199))
    questSoundIDBox:SetScript("OnEnterPressed", function(self)
        local val = tonumber(self:GetText())
        if val and val > 0 then
            addonTable.db.questCompletionSoundID = val
        end
        self:ClearFocus()
    end)
    questSoundIDBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    local questSoundTestBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    questSoundTestBtn:SetSize(40, 20)
    questSoundTestBtn:SetPoint("LEFT", questSoundIDBox, "RIGHT", 5, 0)
    questSoundTestBtn:SetText("Test")
    questSoundTestBtn:SetScript("OnClick", function()
        local val = tonumber(questSoundIDBox:GetText())
        if val and val > 0 then PlaySound(val, addonTable.db.soundChannel or "Master") end
    end)

    local objSoundCheckbox = CreateFrame("CheckButton", "UIThingsTrackerObjSoundCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    objSoundCheckbox:SetPoint("TOPLEFT", 20, -105)
    objSoundCheckbox:SetHitRectInsets(0, -180, 0, 0)
    SetCheckButtonLabel(objSoundCheckbox, "Sound on Objective Complete")
    objSoundCheckbox:SetChecked(addonTable.db.objectiveCompletionSound)
    objSoundCheckbox:SetScript("OnClick", function(self)
        addonTable.db.objectiveCompletionSound = self:GetChecked()
    end)

    local objSoundIDLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    objSoundIDLabel:SetPoint("TOPLEFT", 20, -143)
    objSoundIDLabel:SetText("Sound ID:")

    local objSoundIDBox = CreateFrame("EditBox", "UIThingsTrackerObjSoundIDBox", panel, "InputBoxTemplate")
    objSoundIDBox:SetSize(60, 20)
    objSoundIDBox:SetPoint("LEFT", objSoundIDLabel, "RIGHT", 8, 0)
    objSoundIDBox:SetAutoFocus(false)
    objSoundIDBox:SetNumeric(true)
    objSoundIDBox:SetMaxLetters(6)
    objSoundIDBox:SetText(tostring(addonTable.db.objectiveCompletionSoundID or 6197))
    objSoundIDBox:SetScript("OnEnterPressed", function(self)
        local val = tonumber(self:GetText())
        if val and val > 0 then
            addonTable.db.objectiveCompletionSoundID = val
        end
        self:ClearFocus()
    end)
    objSoundIDBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    local objSoundTestBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    objSoundTestBtn:SetSize(40, 20)
    objSoundTestBtn:SetPoint("LEFT", objSoundIDBox, "RIGHT", 5, 0)
    objSoundTestBtn:SetText("Test")
    objSoundTestBtn:SetScript("OnClick", function()
        local val = tonumber(objSoundIDBox:GetText())
        if val and val > 0 then PlaySound(val, addonTable.db.soundChannel or "Master") end
    end)

    local channelLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    channelLabel:SetPoint("TOPLEFT", 20, -205)
    channelLabel:SetText("Sound Channel:")

    local channelOptions = {}
    for _, channel in ipairs({ "Master", "SFX", "Music", "Ambience", "Dialog" }) do
        channelOptions[#channelOptions + 1] = { text = channel, value = channel }
    end
    local channelDropdown = addonTable.ConfigDropdown.Create(panel, "UIThingsTrackerSoundChannelDropdown",
        channelOptions, addonTable.db.soundChannel or "Master", function(value)
        addonTable.db.soundChannel = value
    end, 130)
    channelDropdown:SetPoint("LEFT", channelLabel, "RIGHT", 10, 0)

    local muteDefaultCheckbox = CreateFrame("CheckButton", "UIThingsTrackerMuteDefaultCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    muteDefaultCheckbox:SetPoint("TOPLEFT", 20, -265)
    muteDefaultCheckbox:SetHitRectInsets(0, -180, 0, 0)
    SetCheckButtonLabel(muteDefaultCheckbox, "Mute Default Quest Sounds")
    muteDefaultCheckbox:SetChecked(addonTable.db.muteDefaultQuestSounds)
    muteDefaultCheckbox:SetScript("OnClick", function(self)
        addonTable.db.muteDefaultQuestSounds = self:GetChecked()
        UpdateTracker()
    end)
end
