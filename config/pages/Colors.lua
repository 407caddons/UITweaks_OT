-- Tracker settings page: Colors. Built by config/TrackerPanel.lua, which passes
-- the page body frame and a context ({ tab, UpdateTracker }).
local _, addonTable = ...
if addonTable.disabledByEllesmere then return end

local SetCheckButtonLabel = addonTable.ConfigWidgets.SetCheckButtonLabel

addonTable.ConfigPages = addonTable.ConfigPages or {}
addonTable.ConfigPages.Colors = function(panel, ctx)
    local UpdateTracker = ctx.UpdateTracker

    -- Row 1: Section Header, Active Quest, Campaign
    local sectionColorLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    sectionColorLabel:SetPoint("TOPLEFT", 20, -15)
    sectionColorLabel:SetText("Section Header:")

    local sectionColorSwatch = CreateFrame("Button", nil, panel)
    sectionColorSwatch:SetSize(20, 20)
    sectionColorSwatch:SetPoint("LEFT", sectionColorLabel, "RIGHT", 5, 0)

    sectionColorSwatch.tex = sectionColorSwatch:CreateTexture(nil, "OVERLAY")
    sectionColorSwatch.tex:SetAllPoints()
    local shc = addonTable.db.sectionHeaderColor or { r = 1, g = 0.82, b = 0, a = 1 }
    sectionColorSwatch.tex:SetColorTexture(shc.r, shc.g, shc.b, shc.a)

    Mixin(sectionColorSwatch, BackdropTemplateMixin)
    sectionColorSwatch:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    sectionColorSwatch:SetBackdropBorderColor(1, 1, 1)

    sectionColorSwatch:SetScript("OnClick", function(self)
        local info = {}
        local prevR, prevG, prevB, prevA = shc.r, shc.g, shc.b, shc.a
        info.r, info.g, info.b, info.opacity = prevR, prevG, prevB, prevA
        info.hasOpacity = true
        info.opacityFunc = function()
            local r, g, b = ColorPickerFrame:GetColorRGB()
            local a = ColorPickerFrame:GetColorAlpha()
            shc.r, shc.g, shc.b, shc.a = r, g, b, a
            sectionColorSwatch.tex:SetColorTexture(r, g, b, a)
            addonTable.db.sectionHeaderColor = shc
            UpdateTracker()
        end
        info.swatchFunc = function()
            local r, g, b = ColorPickerFrame:GetColorRGB()
            local a = ColorPickerFrame:GetColorAlpha()
            shc.r, shc.g, shc.b, shc.a = r, g, b, a
            sectionColorSwatch.tex:SetColorTexture(r, g, b, a)
            addonTable.db.sectionHeaderColor = shc
            UpdateTracker()
        end
        info.cancelFunc = function(previousValues)
            shc.r, shc.g, shc.b, shc.a = prevR, prevG, prevB, prevA
            sectionColorSwatch.tex:SetColorTexture(shc.r, shc.g, shc.b, shc.a)
            addonTable.db.sectionHeaderColor = shc
            UpdateTracker()
        end
        ColorPickerFrame:SetupColorPickerAndShow(info)
    end)

    local activeColorLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    activeColorLabel:SetPoint("TOPLEFT", 20, -55)
    activeColorLabel:SetText("Active Quest:")

    local activeColorSwatch = CreateFrame("Button", nil, panel)
    activeColorSwatch:SetSize(20, 20)
    activeColorSwatch:SetPoint("LEFT", activeColorLabel, "RIGHT", 10, 0)

    activeColorSwatch.tex = activeColorSwatch:CreateTexture(nil, "OVERLAY")
    activeColorSwatch.tex:SetAllPoints()
    local ac = addonTable.db.activeQuestColor or { r = 0, g = 1, b = 0, a = 1 }
    activeColorSwatch.tex:SetColorTexture(ac.r, ac.g, ac.b, ac.a)

    Mixin(activeColorSwatch, BackdropTemplateMixin)
    activeColorSwatch:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    activeColorSwatch:SetBackdropBorderColor(1, 1, 1)

    activeColorSwatch:SetScript("OnClick", function(self)
        local info = {}
        local prevR, prevG, prevB, prevA = ac.r, ac.g, ac.b, ac.a
        info.r, info.g, info.b, info.opacity = prevR, prevG, prevB, prevA
        info.hasOpacity = true
        info.opacityFunc = function()
            local r, g, b = ColorPickerFrame:GetColorRGB()
            local a = ColorPickerFrame:GetColorAlpha()
            ac.r, ac.g, ac.b, ac.a = r, g, b, a
            activeColorSwatch.tex:SetColorTexture(r, g, b, a)
            addonTable.db.activeQuestColor = ac
            UpdateTracker()
        end
        info.swatchFunc = function()
            local r, g, b = ColorPickerFrame:GetColorRGB()
            local a = ColorPickerFrame:GetColorAlpha()
            ac.r, ac.g, ac.b, ac.a = r, g, b, a
            activeColorSwatch.tex:SetColorTexture(r, g, b, a)
            addonTable.db.activeQuestColor = ac
            UpdateTracker()
        end
        info.cancelFunc = function(previousValues)
            ac.r, ac.g, ac.b, ac.a = prevR, prevG, prevB, prevA
            activeColorSwatch.tex:SetColorTexture(ac.r, ac.g, ac.b, ac.a)
            addonTable.db.activeQuestColor = ac
            UpdateTracker()
        end
        ColorPickerFrame:SetupColorPickerAndShow(info)
    end)

    local campaignColorLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    campaignColorLabel:SetPoint("TOPLEFT", 20, -95)
    campaignColorLabel:SetText("Campaign:")

    local cqc = addonTable.db.campaignQuestColor or { r = 0.9, g = 0.7, b = 0.2, a = 1 }
    local campaignColorSwatch = CreateFrame("Button", nil, panel)
    campaignColorSwatch:SetSize(20, 20)
    campaignColorSwatch:SetPoint("LEFT", campaignColorLabel, "RIGHT", 10, 0)
    campaignColorSwatch.tex = campaignColorSwatch:CreateTexture(nil, "OVERLAY")
    campaignColorSwatch.tex:SetAllPoints()
    campaignColorSwatch.tex:SetColorTexture(cqc.r, cqc.g, cqc.b, cqc.a)
    Mixin(campaignColorSwatch, BackdropTemplateMixin)
    campaignColorSwatch:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    campaignColorSwatch:SetBackdropBorderColor(1, 1, 1)
    campaignColorSwatch:SetScript("OnClick", function(self)
        local info = {}
        local prevR, prevG, prevB, prevA = cqc.r, cqc.g, cqc.b, cqc.a
        info.r, info.g, info.b, info.opacity = prevR, prevG, prevB, prevA
        info.hasOpacity = true
        local function applyColor()
            local r, g, b = ColorPickerFrame:GetColorRGB()
            local a = ColorPickerFrame:GetColorAlpha()
            cqc.r, cqc.g, cqc.b, cqc.a = r, g, b, a
            campaignColorSwatch.tex:SetColorTexture(r, g, b, a)
            addonTable.db.campaignQuestColor = cqc
            UpdateTracker()
        end
        info.opacityFunc = applyColor
        info.swatchFunc = applyColor
        info.cancelFunc = function()
            cqc.r, cqc.g, cqc.b, cqc.a = prevR, prevG, prevB, prevA
            campaignColorSwatch.tex:SetColorTexture(cqc.r, cqc.g, cqc.b, cqc.a)
            addonTable.db.campaignQuestColor = cqc
            UpdateTracker()
        end
        ColorPickerFrame:SetupColorPickerAndShow(info)
    end)

    -- Row 2: Quest Name, Objective
    local questNameColorLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    questNameColorLabel:SetPoint("TOPLEFT", 320, -15)
    questNameColorLabel:SetText("Quest Name:")

    local qnc = addonTable.db.questNameColor or { r = 1, g = 1, b = 1, a = 1 }
    local questNameColorSwatch = CreateFrame("Button", nil, panel)
    questNameColorSwatch:SetSize(20, 20)
    questNameColorSwatch:SetPoint("LEFT", questNameColorLabel, "RIGHT", 10, 0)
    questNameColorSwatch.tex = questNameColorSwatch:CreateTexture(nil, "OVERLAY")
    questNameColorSwatch.tex:SetAllPoints()
    questNameColorSwatch.tex:SetColorTexture(qnc.r, qnc.g, qnc.b, qnc.a)
    Mixin(questNameColorSwatch, BackdropTemplateMixin)
    questNameColorSwatch:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    questNameColorSwatch:SetBackdropBorderColor(1, 1, 1)
    questNameColorSwatch:SetScript("OnClick", function(self)
        local info = {}
        local prevR, prevG, prevB, prevA = qnc.r, qnc.g, qnc.b, qnc.a
        info.r, info.g, info.b, info.opacity = prevR, prevG, prevB, prevA
        info.hasOpacity = true
        local function applyColor()
            local r, g, b = ColorPickerFrame:GetColorRGB()
            local a = ColorPickerFrame:GetColorAlpha()
            qnc.r, qnc.g, qnc.b, qnc.a = r, g, b, a
            questNameColorSwatch.tex:SetColorTexture(r, g, b, a)
            addonTable.db.questNameColor = qnc
            UpdateTracker()
        end
        info.opacityFunc = applyColor
        info.swatchFunc = applyColor
        info.cancelFunc = function()
            qnc.r, qnc.g, qnc.b, qnc.a = prevR, prevG, prevB, prevA
            questNameColorSwatch.tex:SetColorTexture(qnc.r, qnc.g, qnc.b, qnc.a)
            addonTable.db.questNameColor = qnc
            UpdateTracker()
        end
        ColorPickerFrame:SetupColorPickerAndShow(info)
    end)

    local objColorLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    objColorLabel:SetPoint("TOPLEFT", 320, -55)
    objColorLabel:SetText("Objective:")

    local occ = addonTable.db.objectiveColor or { r = 0.8, g = 0.8, b = 0.8, a = 1 }
    local objColorSwatch = CreateFrame("Button", nil, panel)
    objColorSwatch:SetSize(20, 20)
    objColorSwatch:SetPoint("LEFT", objColorLabel, "RIGHT", 10, 0)
    objColorSwatch.tex = objColorSwatch:CreateTexture(nil, "OVERLAY")
    objColorSwatch.tex:SetAllPoints()
    objColorSwatch.tex:SetColorTexture(occ.r, occ.g, occ.b, occ.a)
    Mixin(objColorSwatch, BackdropTemplateMixin)
    objColorSwatch:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    objColorSwatch:SetBackdropBorderColor(1, 1, 1)
    objColorSwatch:SetScript("OnClick", function(self)
        local info = {}
        local prevR, prevG, prevB, prevA = occ.r, occ.g, occ.b, occ.a
        info.r, info.g, info.b, info.opacity = prevR, prevG, prevB, prevA
        info.hasOpacity = true
        local function applyColor()
            local r, g, b = ColorPickerFrame:GetColorRGB()
            local a = ColorPickerFrame:GetColorAlpha()
            occ.r, occ.g, occ.b, occ.a = r, g, b, a
            objColorSwatch.tex:SetColorTexture(r, g, b, a)
            addonTable.db.objectiveColor = occ
            UpdateTracker()
        end
        info.opacityFunc = applyColor
        info.swatchFunc = applyColor
        info.cancelFunc = function()
            occ.r, occ.g, occ.b, occ.a = prevR, prevG, prevB, prevA
            objColorSwatch.tex:SetColorTexture(occ.r, occ.g, occ.b, occ.a)
            addonTable.db.objectiveColor = occ
            UpdateTracker()
        end
        ColorPickerFrame:SetupColorPickerAndShow(info)
    end)

    -- Row 3: Border + color, Background + color
    local borderCheckbox = CreateFrame("CheckButton", "UIThingsTrackerBorderCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    borderCheckbox:SetPoint("TOPLEFT", 20, -145)
    borderCheckbox:SetHitRectInsets(0, -80, 0, 0)
    SetCheckButtonLabel(borderCheckbox, "Show Border")
    borderCheckbox:SetChecked(addonTable.db.showBorder)
    borderCheckbox:SetScript("OnClick", function(self)
        addonTable.db.showBorder = self:GetChecked()
        UpdateTracker()
    end)

    local borderColorLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    borderColorLabel:SetPoint("TOPLEFT", 175, -151)
    borderColorLabel:SetText("Color:")

    local borderColorSwatch = CreateFrame("Button", nil, panel)
    borderColorSwatch:SetSize(20, 20)
    borderColorSwatch:SetPoint("LEFT", borderColorLabel, "RIGHT", 5, 0)

    borderColorSwatch.tex = borderColorSwatch:CreateTexture(nil, "OVERLAY")
    borderColorSwatch.tex:SetAllPoints()
    local bc = addonTable.db.borderColor or { r = 0, g = 0, b = 0, a = 1 }
    borderColorSwatch.tex:SetColorTexture(bc.r, bc.g, bc.b, bc.a)

    Mixin(borderColorSwatch, BackdropTemplateMixin)
    borderColorSwatch:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    borderColorSwatch:SetBackdropBorderColor(1, 1, 1)

    borderColorSwatch:SetScript("OnClick", function(self)
        local info = {}
        local prevR, prevG, prevB, prevA = bc.r, bc.g, bc.b, bc.a
        info.r, info.g, info.b, info.opacity = prevR, prevG, prevB, prevA
        info.hasOpacity = true
        info.opacityFunc = function()
            local r, g, b = ColorPickerFrame:GetColorRGB()
            local a = ColorPickerFrame:GetColorAlpha()
            bc.r, bc.g, bc.b, bc.a = r, g, b, a
            borderColorSwatch.tex:SetColorTexture(r, g, b, a)
            addonTable.db.borderColor = bc
            UpdateTracker()
        end
        info.swatchFunc = function()
            local r, g, b = ColorPickerFrame:GetColorRGB()
            local a = ColorPickerFrame:GetColorAlpha()
            bc.r, bc.g, bc.b, bc.a = r, g, b, a
            borderColorSwatch.tex:SetColorTexture(r, g, b, a)
            addonTable.db.borderColor = bc
            UpdateTracker()
        end
        info.cancelFunc = function(previousValues)
            bc.r, bc.g, bc.b, bc.a = prevR, prevG, prevB, prevA
            borderColorSwatch.tex:SetColorTexture(bc.r, bc.g, bc.b, bc.a)
            addonTable.db.borderColor = bc
            UpdateTracker()
        end
        ColorPickerFrame:SetupColorPickerAndShow(info)
    end)

    local bgCheckbox = CreateFrame("CheckButton", "UIThingsTrackerBgCheckbox", panel,
        "ChatConfigCheckButtonTemplate")
    bgCheckbox:SetPoint("TOPLEFT", 320, -145)
    bgCheckbox:SetHitRectInsets(0, -110, 0, 0)
    SetCheckButtonLabel(bgCheckbox, "Show Background")
    bgCheckbox:SetChecked(addonTable.db.showBackground)
    bgCheckbox:SetScript("OnClick", function(self)
        addonTable.db.showBackground = self:GetChecked()
        UpdateTracker()
    end)

    local bgColorLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    bgColorLabel:SetPoint("TOPLEFT", 475, -151)
    bgColorLabel:SetText("Color:")

    local bgColorSwatch = CreateFrame("Button", nil, panel)
    bgColorSwatch:SetSize(20, 20)
    bgColorSwatch:SetPoint("LEFT", bgColorLabel, "RIGHT", 5, 0)

    bgColorSwatch.tex = bgColorSwatch:CreateTexture(nil, "OVERLAY")
    bgColorSwatch.tex:SetAllPoints()
    local c = addonTable.db.backgroundColor or { r = 0, g = 0, b = 0, a = 0.5 }
    bgColorSwatch.tex:SetColorTexture(c.r, c.g, c.b, c.a)

    Mixin(bgColorSwatch, BackdropTemplateMixin)
    bgColorSwatch:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    bgColorSwatch:SetBackdropBorderColor(1, 1, 1)

    bgColorSwatch:SetScript("OnClick", function(self)
        local info = {}
        local prevR, prevG, prevB, prevA = c.r, c.g, c.b, c.a
        info.r, info.g, info.b, info.opacity = prevR, prevG, prevB, prevA
        info.hasOpacity = true
        info.opacityFunc = function()
            local r, g, b = ColorPickerFrame:GetColorRGB()
            local a = ColorPickerFrame:GetColorAlpha()
            c.r, c.g, c.b, c.a = r, g, b, a
            bgColorSwatch.tex:SetColorTexture(r, g, b, a)
            addonTable.db.backgroundColor = c
            UpdateTracker()
        end
        info.swatchFunc = function()
            local r, g, b = ColorPickerFrame:GetColorRGB()
            local a = ColorPickerFrame:GetColorAlpha()
            c.r, c.g, c.b, c.a = r, g, b, a
            bgColorSwatch.tex:SetColorTexture(r, g, b, a)
            addonTable.db.backgroundColor = c
            UpdateTracker()
        end
        info.cancelFunc = function(previousValues)
            c.r, c.g, c.b, c.a = prevR, prevG, prevB, prevA
            bgColorSwatch.tex:SetColorTexture(c.r, c.g, c.b, c.a)
            addonTable.db.backgroundColor = c
            UpdateTracker()
        end
        ColorPickerFrame:SetupColorPickerAndShow(info)
    end)
end
