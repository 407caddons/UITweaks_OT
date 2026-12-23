-- utils/WaypointArrow.lua: bearing maths, secret/missing data handling, styling
-- and the ticker lifecycle. Uses temporary globals, restored afterwards.
local addon, secret = ...

local names = { "CreateFrame", "CreateVector2D", "C_Map", "C_QuestLog", "C_SuperTrack", "C_Timer", "GetPlayerFacing",
    "UIParent", "SlashCmdList", "GetTime", "InCombatLockdown" }
local saved = {}
for _, name in ipairs(names) do saved[name] = _G[name] end
local savedSlash = SLASH_LUNAARROW1

local function stub(kind)
    local t = { kind = kind, shown = false, calls = {} }
    return setmetatable(t, { __index = function(self, key)
        return function(obj, ...) obj.calls[key] = { ... }; return nil end
    end })
end
local frames = {}
local function newFrame(kind, name)
    local f = stub(kind or "Frame")
    f.name = name
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    function f:IsShown() return self.shown end
    function f:SetShown(v) self.shown = not not v end
    function f:CreateTexture() local x = newFrame("Texture"); function x:SetRotation(r) self.rotation = r end; return x end
    function f:CreateFontString() local x = newFrame("FontString"); function x:SetText(t) self.text = t end
        function x:GetStringWidth() return 40 end; return x end
    function f:SetRotation(r) self.rotation = r end
    function f:SetText(t) self.text = t end
    function f:GetPoint() return "CENTER", nil, "CENTER", 10.4, -20.6 end
    function f:SetFrameStrata(s) self.strata = s end
    function f:SetScript(event, fn) local t = rawget(self, "scripts") or {}; self.scripts = t; t[event] = fn end
    function f:SetWidth(w) self.width = w end
    function f:SetHeight(h) self.height = h end
    function f:EnableMouse(v) self.mouse = v end
    frames[#frames + 1] = f
    return f
end
CreateFrame = function(kind, name) return newFrame(kind, name) end
UIParent = {}
SlashCmdList = {}
CreateVector2D = function(x, y) return { x = x, y = y } end

-- A 1000x1000 yard map. World x points north, world y points west.
local function world(mapX, mapY) return { x = (1 - mapY) * 1000, y = (1 - mapX) * 1000 } end
local player = { x = 0.5, y = 0.5 }
local waypoint = { map = 1, x = 0.4, y = 0.5 }
local instance, facing, superTracked, distSq = 1, 0, 77, 100 * 100
C_Map = {
    GetBestMapForUnit = function() return 1 end,
    GetPlayerMapPosition = function() return player and { x = player.x, y = player.y } or nil end,
    GetWorldPosFromMapPos = function(mapID, v) return instance, world(v.x, v.y) end,
}
C_QuestLog = {
    GetNextWaypoint = function() if waypoint then return waypoint.map, waypoint.x, waypoint.y end end,
    GetDistanceSqToQuest = function() return distSq end,
}
C_SuperTrack = { GetSuperTrackedQuestID = function() return superTracked end }
GetPlayerFacing = function() return facing end
local tickers = {}
local clock = 0
GetTime = function() return clock end
C_Timer = { NewTicker = function(_, fn) local t = { fn = fn }; function t:Cancel() self.cancelled = true end
    tickers[#tickers + 1] = t; return t end }

local db = { enabled = true, arrowEnabled = true, arrowSize = 48, arrowShowDistance = true, locked = true,
    showBorder = true, showBackground = true, backgroundColor = { r = 0.1, g = 0.2, b = 0.3, a = 0.6 },
    borderColor = { r = 1, g = 0, b = 0, a = 1 }, sectionHeaderColor = { r = 0.9, g = 0.8, b = 0.1, a = 1 },
    objectiveColor = { r = 0.5, g = 0.6, b = 0.7, a = 1 }, strata = "MEDIUM" }
local P = { Secret = addon.Secret, db = db }
assert(loadfile("utils/WaypointArrow.lua"))("test", P)
local Arrow = P.WaypointArrow
assert(Arrow and Arrow.Refresh and Arrow.SavePosition and Arrow.GetFrame and Arrow.SetLayoutActive)

local function arrowFrame() for _, f in ipairs(frames) do if f.name == "LunaObjectiveTrackerArrow" then return f end end end
local function near(a, b) return math.abs(a - b) < 1e-6 end
local function live() for i = #tickers, 1, -1 do if not tickers[i].cancelled then return tickers[i] end end end
-- Each tick is 2s apart, so the arrow's one-second target cache always expires.
local function tick() clock = clock + 2; live().fn() end
local function rotationOf(f) for _, child in ipairs(frames) do if child.kind == "Texture" and rawget(child, "rotation") then return child.rotation end end end
local function textOf() for i = #frames, 1, -1 do if frames[i].kind == "FontString" and rawget(frames[i], "text") then return frames[i].text end end end

-- Disabled: no frame, no ticker.
db.arrowEnabled = false
Arrow.Refresh()
assert(not arrowFrame() and #tickers == 0, "nothing is created while the arrow is off")

-- Enabled: target due west, facing north, so the arrow turns a quarter turn left.
db.arrowEnabled = true
Arrow.Refresh()
local f = arrowFrame()
assert(f and f.shown and #tickers == 1, "enabling creates the frame and one ticker")
assert(near(rotationOf(f), math.pi / 2), "west of the player, facing north: " .. tostring(rotationOf(f)))
assert(textOf() == "100 yds", textOf())
assert(f.calls.SetBackdropBorderColor[1] == 1 and f.calls.SetBackdropColor[1] == 0.1, "border and background follow the tracker")
assert(f.strata == "MEDIUM", "strata follows the tracker")

-- Straight ahead, then behind (facing away turns it half a turn).
waypoint.x, waypoint.y = 0.5, 0.4
tick(); assert(near(rotationOf(f), 0), "north of the player, facing north")
facing = math.pi
tick(); assert(near(math.abs(rotationOf(f)), math.pi), "north of the player, facing south")
facing = 0

-- East is a quarter turn the other way.
waypoint.x, waypoint.y = 0.6, 0.5
tick(); assert(near(rotationOf(f), -math.pi / 2), "east of the player")

-- Missing or restricted data hides the arrow rather than erroring.
waypoint.x, waypoint.y = 0.4, 0.5
player = nil
tick(); assert(f.shown, "distance alone still shows")
local before = rotationOf(f)
player = { x = 0.5, y = 0.5 }
instance = 1
local realWorld = C_Map.GetWorldPosFromMapPos
local calls = 0
C_Map.GetWorldPosFromMapPos = function(m, v) calls = calls + 1; return (calls > 3) and 2 or 1, world(v.x, v.y) end
tick()
C_Map.GetWorldPosFromMapPos = realWorld
GetPlayerFacing = function() return secret end
tick(); assert(f.shown, "a secret facing doesn't error")
GetPlayerFacing = function() return facing end
distSq, waypoint = nil, nil
tick(); assert(not f.shown, "no distance and no waypoint hides the arrow")
waypoint, distSq = { map = 1, x = 0.4, y = 0.5 }, 100 * 100
superTracked = nil
tick(); assert(not f.shown, "no super-tracked quest hides the arrow")
superTracked = 77
db.hideInCombat = true
InCombatLockdown = function() return true end
tick(); assert(not f.shown, "hide in combat is respected")
db.hideInCombat = false
InCombatLockdown = function() return false end
tick(); assert(f.shown)

-- No travel waypoint: fall back to the quest's marker on the map (and parent maps).
local realNext = C_QuestLog.GetNextWaypoint
C_QuestLog.GetNextWaypoint = function() end
C_QuestLog.GetQuestsOnMap = function(m)
    if m == 1 then return { { questID = 5, x = 0.1, y = 0.1 }, { questID = 77, x = 0.4, y = 0.5 } } end
    return {}
end
tick()
assert(near(rotationOf(f), math.pi / 2), "quest marker fallback points west: " .. tostring(rotationOf(f)))
assert(Arrow.Describe():find("quest marker", 1, true), Arrow.Describe())
C_QuestLog.GetQuestsOnMap = function() return {} end
tick()
assert(Arrow.Describe():find("no waypoint or map marker", 1, true), "reason is reported: " .. Arrow.Describe())
C_QuestLog.GetNextWaypoint, C_QuestLog.GetQuestsOnMap = realNext, nil
tick()

-- Positioning: unlocked/layout mode always shows a sample and allows dragging.
superTracked = nil
db.locked = false
Arrow.Refresh()
assert(f.shown and f.mouse == true, "unlocked: visible and draggable")
Arrow.SetLayoutActive(true)
assert(f.shown and f.mouse == false, "layout mode: visible, the layout system moves it")
Arrow.SetLayoutActive(false)
db.locked = true
Arrow.Refresh()
assert(not f.shown, "locked again with nothing tracked: hidden")
Arrow.SavePosition(f)
assert(db.arrowPoint == "CENTER" and db.arrowX == 10 and db.arrowY == -21, "position saved as whole numbers")

-- Distance formatting, and the text/size options.
superTracked, distSq = 77, 2500 * 2500
tick(); assert(textOf() == "2.5k yds", textOf())
db.arrowShowDistance = false
Arrow.Refresh()
assert(textOf() == "" or textOf() == nil, "distance can be turned off")
db.arrowShowDistance = true

-- The target is looked up about once a second, not on every tick.
local lookups = 0
local countedNext = C_QuestLog.GetNextWaypoint
C_QuestLog.GetNextWaypoint = function(...) lookups = lookups + 1; return countedNext(...) end
Arrow.Refresh()
local base = lookups
for _ = 1, 5 do clock = clock + 0.05; live().fn() end
assert(lookups == base, "ticks inside the cache window reuse the target (" .. (lookups - base) .. " lookups)")
clock = clock + 1.1; live().fn()
assert(lookups == base + 1, "the target is refreshed after a second")
C_QuestLog.GetNextWaypoint = countedNext

-- Hidden (no quest) slows the ticker; a quest speeds it up again.
superTracked = nil
tick(); assert(not f.shown and live() ~= nil)
local idleTicker = live()
superTracked = 77
tick(); assert(f.shown and live() ~= idleTicker, "a visible arrow runs on the fast ticker")

-- Hidden in raids and M+ like the tracker.
db.hideInRaid = true
IsInInstance = function() return true, "raid" end
tick(); assert(not f.shown, "hide in raid is respected")
db.hideInRaid = false
IsInInstance = nil
tick(); assert(f.shown)

-- Turning the setting off stops the ticker and hides the frame.
local running = live()
db.arrowEnabled = false
Arrow.Refresh()
assert(running.cancelled and not f.shown, "disabling cancels the ticker")

-- The diagnostics slash command works and reports what it is using.
assert(SlashCmdList["LUNAARROW"], "/lotarrow is registered")
assert(Arrow.Describe():find("quest 77", 1, true))

print("PASS: waypoint arrow bearing, styling, layout/drag modes, secret and missing data, ticker lifecycle")

IsInInstance = nil
for _, name in ipairs(names) do _G[name] = saved[name] end
SLASH_LUNAARROW1 = savedSlash
