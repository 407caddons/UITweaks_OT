local addonName, addonTable = ...
if addonTable.disabledByEllesmere then return end

-- A small addon-owned frame with an arrow that points at the super-tracked
-- quest's next waypoint (or its turn-in), plus the distance. It styles itself
-- from the tracker's border, background, fonts and colours.
--
-- Taint: the frame is a plain addon frame. Nothing here reads or writes a
-- Blizzard frame. Blizzard data comes only from C-side map and quest calls,
-- each read through pcall and Secret.CanAccessValue, so a restricted value
-- just hides the arrow instead of erroring.
local Secret = addonTable.Secret

local Arrow = {}
addonTable.WaypointArrow = Arrow

-- A flat, white arrowhead (media/arrow.tga) tinted from the tracker colours.
local TEXTURE = "Interface\\AddOns\\" .. tostring(addonName) .. "\\media\\arrow.tga"
local TICK = 0.05          -- while there is something to point at
local IDLE_TICK = 0.5       -- while hidden (no quest, hidden in combat/instance)
local TARGET_TTL = 1.0      -- seconds before the quest's target is looked up again
local RETRY_TTL = 30        -- seconds before a failed axis measurement is retried
local now = GetTime or function() return 0 end
local atan2 = math.atan2 or math.atan
local useMetric = not (GetLocale() == "enUS" or GetLocale() == "enGB")

local frame, arrowTex, distText, ticker, tickerInterval
local layoutActive = false
local lastRotation, lastText, lastWidth

local function Num(value)
    if type(value) == "number" and Secret.CanAccessValue(value) and value == value then return value end
end

local function fieldsXY(vec) return vec.x, vec.y end
local function ReadXY(vec)
    if type(vec) ~= "table" and type(vec) ~= "userdata" then return end
    if not Secret.CanAccessValue(vec) then return end
    local ok, x, y = pcall(fieldsXY, vec)
    if ok then return Num(x), Num(y) end
end

-- (instanceID, x, y) in world yards for a map position, or nil.
local function WorldPos(mapID, x, y)
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return end
    if not (Num(mapID) and Num(x) and Num(y)) then return end
    local ok, instance, vec = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(x, y))
    if not ok or not Num(instance) then return end
    local wx, wy = ReadXY(vec)
    if wx and wy then return instance, wx, wy end
end

-- World coordinates do not line up with the map's east/south axes in an
-- obvious way, so measure them: step east and south on the map and see how the
-- world position moves. Cached per map (false when the map has no world position).
local basisCache, basisFailed = {}, {}
local function Basis(mapID)
    local cached = basisCache[mapID]
    if cached then return cached end
    -- A failed measurement is retried after RETRY_TTL, so one bad moment
    -- (a loading screen) doesn't hide the bearing on this map until /reload.
    local failedAt = basisFailed[mapID]
    if failedAt and now() - failedAt < RETRY_TTL then return nil end
    local i0, x0, y0 = WorldPos(mapID, 0.5, 0.5)
    local i1, x1, y1 = WorldPos(mapID, 0.6, 0.5)
    local i2, x2, y2 = WorldPos(mapID, 0.5, 0.6)
    if not (i0 and i1 and i2) then
        if C_Map and C_Map.GetWorldPosFromMapPos then basisFailed[mapID] = now() end
        return nil
    end
    local ex, ey, sx, sy = x1 - x0, y1 - y0, x2 - x0, y2 - y0
    local el, sl = math.sqrt(ex * ex + ey * ey), math.sqrt(sx * sx + sy * sy)
    if el == 0 or sl == 0 then basisFailed[mapID] = now(); return nil end
    local basis = { ex / el, ey / el, sx / sl, sy / sl }
    basisCache[mapID] = basis
    return basis
end

local lastReason = ""

-- Where is this quest? Tries the travel waypoint first, then the quest's own
-- map marker on the player's map, its quest map, and their parent maps.
-- Returns mapID, x, y (map coordinates) and a short source tag.
local function FindTarget(questID, playerMap)
    if C_QuestLog.GetNextWaypoint then
        local ok, m, x, y = pcall(C_QuestLog.GetNextWaypoint, questID)
        if ok and Num(m) and Num(x) and Num(y) then return m, x, y, "waypoint" end
    end
    if C_QuestLog.GetNextWaypointForMap then
        local ok, a, b = pcall(C_QuestLog.GetNextWaypointForMap, questID, playerMap)
        if ok then
            local x, y = Num(a), Num(b)
            if not (x and y) then x, y = ReadXY(a) end
            if x and y then return playerMap, x, y, "waypoint-for-map" end
        end
    end
    if C_QuestLog.GetQuestsOnMap then
        local tried, maps = {}, {}
        local function add(m) m = Num(m); if m and not tried[m] then tried[m] = true; maps[#maps + 1] = m end end
        add(playerMap)
        if GetQuestUiMapID then
            local ok, qm = pcall(GetQuestUiMapID, questID)
            if ok then add(qm) end
        end
        local m = playerMap
        for _ = 1, 4 do
            if not (C_Map and C_Map.GetMapInfo) then break end
            local ok, info = pcall(C_Map.GetMapInfo, m)
            if not ok or type(info) ~= "table" or not Secret.CanAccessValue(info) then break end
            m = Num(info.parentMapID)
            if not m or m == 0 then break end
            add(m)
        end
        for _, mapID in ipairs(maps) do
            local ok, list = pcall(C_QuestLog.GetQuestsOnMap, mapID)
            if ok and type(list) == "table" and Secret.CanAccessValue(list) then
                for _, entry in ipairs(list) do
                    if type(entry) == "table" and Secret.CanAccessValue(entry) and Num(entry.questID) == questID then
                        local x, y = Num(entry.x), Num(entry.y)
                        if x and y then return mapID, x, y, "quest marker" end
                    end
                end
            end
        end
    end
end

-- The quest's target moves rarely, so look it up about once a second (or when
-- the quest or the player's map changes) instead of on every tick. The lookup
-- can build a map-wide quest list, which is the expensive part.
local target = {}
local function GetTarget(questID, playerMap)
    local t = now()
    if target.questID ~= questID or target.playerMap ~= playerMap or t - (target.at or 0) >= TARGET_TTL then
        target.questID, target.playerMap, target.at = questID, playerMap, t
        target.mapID, target.x, target.y, target.source = FindTarget(questID, playerMap)
    end
    return target.mapID, target.x, target.y, target.source
end

-- Returns rotation (radians, counter-clockwise from "ahead", ready for
-- SetRotation) and the distance in yards. Either may be nil.
local function ComputeDirection(questID)
    local rotation, yards
    lastReason = ""
    if C_QuestLog and C_QuestLog.GetDistanceSqToQuest then
        local ok, distSq = pcall(C_QuestLog.GetDistanceSqToQuest, questID)
        distSq = ok and Num(distSq)
        if distSq and distSq >= 0 then yards = math.sqrt(distSq) end
    end
    if not C_QuestLog then return nil, yards end
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition and C_Map.GetWorldPosFromMapPos) then
        lastReason = "C_Map position APIs missing"; return nil, yards
    end
    if not (GetPlayerFacing and CreateVector2D) then lastReason = "GetPlayerFacing/CreateVector2D missing"; return nil, yards end
    local okMap, playerMap = pcall(C_Map.GetBestMapForUnit, "player")
    playerMap = okMap and Num(playerMap)
    if not playerMap then lastReason = "no map for the player"; return nil, yards end
    local wMap, wx, wy, source = GetTarget(questID, playerMap)
    if not wMap then lastReason = "no waypoint or map marker found for this quest"; return nil, yards end
    local okPos, pvec = pcall(C_Map.GetPlayerMapPosition, playerMap, "player")
    local px, py
    if okPos then px, py = ReadXY(pvec) end
    if not (px and py) then lastReason = "player position unavailable on map " .. playerMap; return nil, yards end

    local pInstance, pwx, pwy = WorldPos(playerMap, px, py)
    local tInstance, twx, twy = WorldPos(wMap, wx, wy)
    if not pInstance then lastReason = "no world position for the player"; return nil, yards end
    if not tInstance then lastReason = "no world position for waypoint on map " .. wMap; return nil, yards end
    if pInstance ~= tInstance then
        lastReason = "waypoint is in another instance/continent (" .. tInstance .. " vs " .. pInstance .. ")"
        return nil, yards
    end
    local basis = Basis(playerMap)
    if not basis then lastReason = "cannot measure map axes on map " .. playerMap; return nil, yards end

    local dx, dy = twx - pwx, twy - pwy
    local east = dx * basis[1] + dy * basis[2]
    local north = -(dx * basis[3] + dy * basis[4])
    if not yards then yards = math.sqrt(dx * dx + dy * dy) end
    if east == 0 and north == 0 then lastReason = "already at the waypoint"; return nil, yards end

    local okFacing, facing = pcall(GetPlayerFacing)
    facing = okFacing and Num(facing)
    if not facing then lastReason = "player facing unavailable"; return nil, yards end
    -- Bearing counter-clockwise from north (west is positive), like GetPlayerFacing.
    rotation = atan2(-east, north) - facing
    lastReason = string.format("ok (%s on map %d, east %.0f north %.0f, facing %.2f)", source, wMap, east, north, facing)
    return rotation, yards
end

local function FormatDistance(yards)
    if not yards then return "" end
    local value, unit = yards, "yds"
    if useMetric then value, unit = yards * 0.9144, "m" end
    if value >= 1000 then return string.format("%.1fk %s", value / 1000, unit) end
    return string.format("%d %s", value, unit)
end

local function Color(c, r, g, b, a)
    if type(c) ~= "table" then return r, g, b, a end
    return c.r or r, c.g or g, c.b or b, c.a or a
end

-- Match the tracker's own backdrop (border and background toggles and colours).
local function ApplyStyle()
    if not frame then return end
    local db = addonTable.db
    local showBorder, showBackground = db.showBorder, db.showBackground
    if showBorder or showBackground then
        frame:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            tile = false, tileSize = 0, edgeSize = 1,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        if showBackground then
            frame:SetBackdropColor(Color(db.backgroundColor, 0, 0, 0, 0.5))
        else
            frame:SetBackdropColor(0, 0, 0, 0)
        end
        if showBorder then
            frame:SetBackdropBorderColor(Color(db.borderColor, 0, 0, 0, 1))
        else
            frame:SetBackdropBorderColor(0, 0, 0, 0)
        end
    else
        frame:SetBackdrop(nil)
    end
    local r, g, b = Color(db.sectionHeaderColor, 1, 0.82, 0, 1)
    arrowTex:SetVertexColor(r, g, b, 1)
    pcall(distText.SetFont, distText, db.detailFont or "Fonts\\FRIZQT__.TTF", db.detailFontSize or 12, "")
    distText:SetTextColor(Color(db.objectiveColor, 0.8, 0.8, 0.8, 1))
    frame:SetFrameStrata(db.strata or "LOW")
end

local function SavePosition(f)
    local db = addonTable.db
    if not db or not f then return end
    local point, _, relativePoint, x, y = f:GetPoint()
    if not point then return end
    db.arrowPoint, db.arrowX, db.arrowY = point, math.floor(x + 0.5), math.floor(y + 0.5)
    f:ClearAllPoints()
    f:SetPoint(point, UIParent, relativePoint or point, db.arrowX, db.arrowY)
end
Arrow.SavePosition = SavePosition

local function ApplyPosition()
    local db = addonTable.db
    frame:ClearAllPoints()
    frame:SetPoint(db.arrowPoint or "CENTER", UIParent, db.arrowPoint or "CENTER", db.arrowX or 0, db.arrowY or -120)
end

local function Create()
    if frame then return frame end
    frame = CreateFrame("Frame", "LunaObjectiveTrackerArrow", UIParent, "BackdropTemplate")
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) if not layoutActive then self:StartMoving() end end)
    frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePosition(self) end)
    arrowTex = frame:CreateTexture(nil, "ARTWORK")
    arrowTex:SetTexture(TEXTURE)
    arrowTex:SetPoint("TOP", frame, "TOP", 0, -6)
    distText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    distText:SetPoint("BOTTOM", frame, "BOTTOM", 0, 6)
    frame:Hide()
    ApplyPosition()
    ApplyStyle()
    return frame
end
Arrow.GetFrame = Create

-- Size the frame around the arrow and (optionally) the distance label.
local function Layout(showDistance)
    local db = addonTable.db
    local size = math.max(24, math.min(128, tonumber(db.arrowSize) or 48))
    arrowTex:SetSize(size, size)
    local textWidth = 0
    if showDistance then
        local w = distText:GetStringWidth()
        textWidth = (type(w) == "number" and Secret.CanAccessValue(w)) and w or 0
    end
    local width = math.max(size, textWidth) + 16
    local height = size + 12 + (showDistance and 18 or 0)
    if width ~= lastWidth then frame:SetWidth(width); lastWidth = width end
    frame:SetHeight(height)
end

local function WantedQuest()
    if not (C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID) then return nil end
    local ok, questID = pcall(C_SuperTrack.GetSuperTrackedQuestID)
    questID = ok and Num(questID)
    if questID and questID > 0 then return questID end
end

-- The same hide rules as the tracker (M+, raid), besides "hide in combat".
local function HiddenByInstance(db)
    if db.hideInMPlus and C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive then
        local ok, active = pcall(C_ChallengeMode.IsChallengeModeActive)
        if ok and Secret.CanAccessValue(active) and active then return true end
    end
    if db.hideInRaid and IsInInstance then
        local ok, _, instanceType = pcall(IsInInstance)
        if ok and Secret.CanAccessValue(instanceType) and instanceType == "raid" then return true end
    end
    return false
end

local function SetTickRate(interval)
    if not ticker or tickerInterval == interval then return end
    ticker:Cancel()
    tickerInterval = interval
    ticker = C_Timer.NewTicker(interval, function() Arrow.Tick() end)
end

local function Update()
    local db = addonTable.db
    if not db or not frame then return end
    local unlockedPreview = layoutActive or not db.locked
    local showDistance = db.arrowShowDistance ~= false

    local rotation, yards
    if unlockedPreview then
        -- Positioning mode: always visible, pointing up with a sample distance.
        rotation, yards = 0, 250
    else
        if (db.hideInCombat and InCombatLockdown()) or HiddenByInstance(db) then
            frame:Hide(); SetTickRate(IDLE_TICK); return
        end
        local questID = WantedQuest()
        if not questID then frame:Hide(); SetTickRate(IDLE_TICK); return end
        rotation, yards = ComputeDirection(questID)
        if not rotation and not yards then frame:Hide(); SetTickRate(IDLE_TICK); return end
    end
    SetTickRate(TICK)

    if rotation then
        arrowTex:Show()
        if not lastRotation or math.abs(rotation - lastRotation) > 0.005 then
            arrowTex:SetRotation(rotation)
            lastRotation = rotation
        end
    else
        -- No bearing (indoors, another continent, no waypoint): distance only.
        arrowTex:Hide()
        lastRotation = nil
    end

    local text = showDistance and FormatDistance(yards) or ""
    if text ~= lastText then distText:SetText(text); lastText = text end
    distText:SetShown(showDistance and text ~= "")
    Layout(showDistance and text ~= "")
    if not frame:IsShown() then frame:Show() end
end

function Arrow.Tick() Update() end

local function Stop()
    if ticker then ticker:Cancel(); ticker = nil; tickerInterval = nil end
end

-- Applies settings: creates the frame on first use, starts or stops the
-- ticker, and restyles. Called from the tracker's UpdateSettings.
function Arrow.Refresh()
    local db = addonTable.db
    if not db then return end
    if not (db.enabled and db.arrowEnabled) then
        Stop()
        if frame then frame:Hide() end
        return
    end
    Create()
    ApplyStyle()
    lastText, lastRotation, lastWidth = nil, nil, nil
    local movable = not db.locked and not layoutActive
    frame:EnableMouse(movable)
    if not ticker then
        tickerInterval = TICK
        ticker = C_Timer.NewTicker(TICK, function() Arrow.Tick() end)
    end
    -- Re-measure everything after a settings change.
    target.at = nil
    Update()
end

function Arrow.SetLayoutActive(active)
    layoutActive = not not active
    Arrow.Refresh()
end

function Arrow.IsEnabled()
    local db = addonTable.db
    return db and db.enabled and db.arrowEnabled and true or false
end

-- One line of diagnostics for /lotarrow: what the arrow is working from.
function Arrow.Describe()
    local questID = WantedQuest()
    if not questID then return "no super-tracked quest" end
    local rotation, yards = ComputeDirection(questID)
    return string.format("quest %d, distance %s, rotation %s; %s",
        questID, yards and string.format("%.0f", yards) or "none",
        rotation and string.format("%.2f rad", rotation) or "none", lastReason)
end

SLASH_LUNAARROW1 = "/lotarrow"
SlashCmdList["LUNAARROW"] = function() print("|cFF00FF96Objective Tracker arrow:|r " .. Arrow.Describe()) end
