-- Right-click menu for tracker rows. Entirely addon-owned: no Blizzard menu,
-- dropdown or StaticPopup APIs, so nothing shared is touched from addon code.
-- Opens only out of combat and closes on combat, outside clicks and Escape.
-- Destructive entries confirm with a second click inside the menu.
local _, addonTable = ...
if addonTable.disabledByEllesmere then return end

local QuestMenu = {}
addonTable.QuestMenu = QuestMenu

local WIDTH, ROW_HEIGHT, PADDING = 200, 20, 6
local TEXT_COLOR = { .85, .95, .9 }
local DISABLED_COLOR = { .5, .5, .5 }
local CONFIRM_COLOR = { 1, .25, .25 }
local menu, title
local rows = {}

function QuestMenu.Close()
    if menu then menu:Hide() end
end

local function SetRowColor(row, color)
    row.label:SetTextColor(color[1], color[2], color[3])
end

local function OnRowClick(row)
    local entry = row.entry
    if not entry or entry.disabled or InCombatLockdown() then return end
    if entry.confirm and not row.armed then
        row.armed = true
        row.label:SetText(entry.confirm)
        SetRowColor(row, CONFIRM_COLOR)
        return
    end
    QuestMenu.Close()
    entry.func()
end

local function AcquireRow(index)
    local row = rows[index]
    if row then return row end
    row = CreateFrame("Button", nil, menu)
    row:SetHeight(ROW_HEIGHT)
    -- Row 0 is the title.
    row:SetPoint("TOPLEFT", menu, "TOPLEFT", PADDING, -(PADDING + ROW_HEIGHT * index))
    row:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -PADDING, -(PADDING + ROW_HEIGHT * index))
    row:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    row:GetHighlightTexture():SetVertexColor(.35, .9, .76, .2)
    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", 6, 0)
    label:SetPoint("RIGHT", -4, 0)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    row.label = label
    row:SetScript("OnClick", OnRowClick)
    rows[index] = row
    return row
end

local function Build()
    menu = CreateFrame("Frame", "LunaObjectiveTrackerQuestMenu", UIParent, "BackdropTemplate")
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    menu:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    menu:SetBackdropColor(.055, .075, .095, .97)
    menu:SetBackdropBorderColor(.19, .35, .31, 1)
    menu:Hide()

    title = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", menu, "TOPLEFT", PADDING + 6, -PADDING)
    title:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -PADDING - 4, -PADDING)
    title:SetHeight(ROW_HEIGHT)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    title:SetTextColor(.35, .9, .76)

    menu:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" or not self:IsMouseOver() then self:Hide() end
    end)
    menu:SetScript("OnHide", function(self) self:UnregisterAllEvents() end)
    -- Escape closes the menu; every other key passes through to the game.
    -- Keyboard propagation can't change in combat, and the menu is closed then.
    menu:EnableKeyboard(true)
    menu:SetScript("OnKeyDown", function(self, key)
        if InCombatLockdown() then return end
        if key == "ESCAPE" then
            self:SetPropagateKeyboardInput(false)
            self:Hide()
        else
            self:SetPropagateKeyboardInput(true)
        end
    end)
end

-- entries: list of { text =, func =, disabled =, confirm = "second-click text", color = { r, g, b } }
-- Opens at the cursor. Returns the menu frame, or nil in combat.
function QuestMenu.Open(titleText, entries)
    if InCombatLockdown() or type(entries) ~= "table" then return end
    if not menu then Build() end
    title:SetText(titleText or "")
    for index, entry in ipairs(entries) do
        local row = AcquireRow(index)
        row.entry, row.armed = entry, false
        row.label:SetText(entry.text)
        SetRowColor(row, entry.disabled and DISABLED_COLOR or entry.color or TEXT_COLOR)
        row:Show()
    end
    for index = #entries + 1, #rows do
        rows[index].entry = nil
        rows[index]:Hide()
    end
    menu:SetSize(WIDTH, PADDING * 2 + ROW_HEIGHT * (#entries + 1))
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale, y / scale)
    menu:SetPropagateKeyboardInput(true)
    menu:RegisterEvent("GLOBAL_MOUSE_DOWN")
    menu:RegisterEvent("PLAYER_REGEN_DISABLED")
    menu:Show()
    return menu
end
