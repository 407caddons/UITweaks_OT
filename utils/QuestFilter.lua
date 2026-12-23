-- Search text and zone filter state for the tracker. Pure logic: no frames.
-- The search box is AND-based: every whitespace separated term must appear
-- somewhere in the quest's zone, title or objective text (case-insensitive).
-- The filter mode is one of the chips: "all", "here" (the player's current
-- zone), "done" (complete, ready to turn in), "low" (grey/trivial level) or
-- "instance" (dungeon and raid quests).
-- It is saved per character; the search text is session-only. The tracker
-- applies the last three checks itself; this module only matches zones.
local _, addonTable = ...
if addonTable.disabledByEllesmere then return end

local Secret = addonTable.Secret
local Filter = {}
addonTable.QuestFilter = Filter

local terms = {}
local rawQuery = ""

local function CanUse(value)
    return type(value) == "string" and (not Secret or Secret.CanAccessValue(value))
end

-- Returns true when the search text changed.
function Filter.SetQuery(text)
    text = CanUse(text) and text or ""
    local trimmed = text:gsub("^%s+", ""):gsub("%s+$", "")
    if trimmed == rawQuery then return false end
    rawQuery = trimmed
    terms = {}
    for term in trimmed:lower():gmatch("%S+") do terms[#terms + 1] = term end
    return true
end

function Filter.GetQuery() return rawQuery end
function Filter.IsSearching() return #terms > 0 end

-- parts: list of strings (zone, title, objectives...). Unreadable entries are skipped.
function Filter.Matches(parts)
    if #terms == 0 then return true end
    local lowered = {}
    for _, part in ipairs(parts) do
        if CanUse(part) then lowered[#lowered + 1] = part:lower() end
    end
    local haystack = table.concat(lowered, "\n")
    for _, term in ipairs(terms) do
        if not haystack:find(term, 1, true) then return false end
    end
    return true
end

local MODES = { all = true, here = true, done = true, low = true, instance = true }

-- Anything else (e.g. a zone name saved by an older version, when zone chips
-- existed) falls back to "all" so no filter can be left without a chip.
function Filter.GetZoneMode()
    local charDB = addonTable.charDB
    local mode = charDB and charDB.zoneFilter
    if not MODES[mode] then return "all" end
    return mode
end

function Filter.SetZoneMode(mode)
    if addonTable.charDB then addonTable.charDB.zoneFilter = MODES[mode] and mode or "all" end
end

function Filter.IsActive()
    return #terms > 0 or Filter.GetZoneMode() ~= "all"
end

-- Lower-cased names that count as "here", plus the display name of the zone.
function Filter.GetHereNames()
    local names, display = {}, nil
    local function Add(name)
        if CanUse(name) and name ~= "" then
            names[name:lower()] = true
            display = display or name
        end
    end
    if GetRealZoneText then Add(GetRealZoneText()) end
    if GetZoneText then Add(GetZoneText()) end
    if C_Map and C_Map.GetBestMapForUnit and C_Map.GetMapInfo then
        local mapID = C_Map.GetBestMapForUnit("player")
        local info = mapID and C_Map.GetMapInfo(mapID)
        if type(info) == "table" then Add(info.name) end
    end
    return names, display or ""
end

function Filter.ZoneMatches(zoneName, hereNames)
    if Filter.GetZoneMode() ~= "here" then return true end
    if not CanUse(zoneName) then return false end
    return hereNames ~= nil and hereNames[zoneName:lower()] == true
end
