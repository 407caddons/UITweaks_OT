local addonName, addonTable = ...
if addonTable.disabledByEllesmere then return end

-- Create setup table if it doesn't exist
addonTable.ConfigSetup = addonTable.ConfigSetup or {}

-- Get helpers
local Helpers = addonTable.ConfigHelpers

-- Page order. Each page is built by config/pages/<key>.lua.
local PAGES = {
    { key = "General", title = "General", description = "Enable the tracker and control its header and position lock." },
    { key = "Sorting", title = "Sorting & Filtering", description = "Choose section order, quest grouping and distance updates." },
    { key = "Display", title = "Display", description = "Choose which details appear beside your quests." },
    { key = "Behavior", title = "Behavior", description = "Control visibility, automatic tracking and mouse shortcuts." },
    { key = "Sounds", title = "Sounds", description = "Choose completion sounds and the playback channel." },
    { key = "Layout", title = "Size & Position", description = "Adjust tracker dimensions, spacing and frame layer." },
    { key = "Arrow", title = "Quest Arrow", description = "Show an arrow pointing to your super-tracked quest, with its distance." },
    { key = "Fonts", title = "Fonts", description = "Choose separate fonts and sizes for each text level." },
    { key = "Colors", title = "Colors", description = "Customize tracker text, border and background colours." },
}

-- Define the setup function for Tracker panel
function addonTable.ConfigSetup.Tracker(panel, tab, configWindow)
    Helpers.CreateResetButton(panel, "tracker")

    local function UpdateTracker()
        if addonTable.ObjectiveTracker then
            if addonTable.ObjectiveTracker.UpdateSettings then
                addonTable.ObjectiveTracker.UpdateSettings()
            end
            if addonTable.ObjectiveTracker.UpdateContent then
                addonTable.Core.SafeAfter(0.05, addonTable.ObjectiveTracker.UpdateContent)
            end
        end
    end

    local root = panel
    local Theme = addonTable.ConfigTheme
    local scroll = CreateFrame("ScrollFrame", nil, root, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -38)
    scroll:SetPoint("BOTTOMRIGHT", -28, 8)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(600, 1)
    scroll:SetScrollChild(content)
    scroll:SetScript("OnSizeChanged", function(self, width)
        content:SetWidth(math.max(1, width))
    end)
    local sections = {}
    local sectionOffset = 0
    local function CreatePage(title, description)
        local heights = {
            General = 180, ["Sorting & Filtering"] = 790, Display = 500,
            Behavior = 590, Sounds = 370, ["Size & Position"] = 280,
            ["Quest Arrow"] = 200, Fonts = 270, Colors = 230,
        }
        local page = CreateFrame("Frame", nil, content)
        page:SetPoint("TOPLEFT", 0, -sectionOffset)
        page:SetPoint("RIGHT", content, "RIGHT")
        page:SetHeight(heights[title])
        table.insert(sections, page)
        sectionOffset = sectionOffset + heights[title]
        local heading = page:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        heading:SetPoint("TOPLEFT", 16, -10)
        heading:SetText(title)
        heading:SetTextColor(.35, .9, .76)
        local line = page:CreateTexture(nil, "ARTWORK")
        line:SetPoint("TOPLEFT", 16, -32)
        line:SetPoint("TOPRIGHT", -16, -32)
        line:SetHeight(1)
        line:SetColorTexture(.3, .35, .37, .65)
        local body = CreateFrame("Frame", nil, page)
        body:SetPoint("TOPLEFT", 0, -40)
        body:SetPoint("BOTTOMRIGHT")
        return body
    end

    local ctx = { tab = tab, UpdateTracker = UpdateTracker }
    for _, page in ipairs(PAGES) do
        local build = addonTable.ConfigPages and addonTable.ConfigPages[page.key]
        assert(build, "missing tracker settings page: " .. page.key)
        build(CreatePage(page.title, page.description), ctx)
    end
    content:SetHeight(sectionOffset)
    content:SetWidth(math.max(1, scroll:GetWidth()))

    -- Reopening the settings returns to where you were. The offset is a plain
    -- number in the account DB; both hooks are on addon-owned frames.
    local function RestoreScroll()
        local saved = tonumber(addonTable.db.configScroll) or 0
        scroll:SetVerticalScroll(math.max(0, math.min(saved, scroll:GetVerticalScrollRange() or 0)))
    end
    scroll:HookScript("OnVerticalScroll", function(_, offset)
        if type(offset) == "number" then addonTable.db.configScroll = offset end
    end)
    root:HookScript("OnShow", function() addonTable.Core.SafeAfter(0.05, RestoreScroll) end)
    addonTable.Core.SafeAfter(0.05, RestoreScroll)
    Theme.SkinTree(root)
end
