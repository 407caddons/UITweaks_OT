-- Resize grips: the tracker's own (unlocked only) and the Layout Mode preview's.
-- Loaded by run.lua after the real tracker has been set up.
local addon, setCombat, frame, deferred = ...
local db = addon.db
local saved = {}
for _, key in ipairs({ "enabled", "locked", "width", "height", "point", "x", "y" }) do saved[key] = db[key] end
local savedUIParent, savedAPI, savedCreate = UIParent, LunaUITweaksAPI, CreateFrame

local screen = frame()
screen.width, screen.height = 1920, 1080
function screen:GetHeight() return self.height end
UIParent = screen

-- Give a frame real edges plus observable sizing.
local function geometry(f)
    f.sizingCalls, f.stopCalls = 0, 0
    function f:StartSizing(corner) assert(corner == "BOTTOMRIGHT"); self.sizingCalls = self.sizingCalls + 1 end
    function f:StopMovingOrSizing() self.stopCalls = self.stopCalls + 1 end
    function f:GetLeft() return self.l end
    function f:GetRight() return self.r end
    function f:GetTop() return self.t end
    function f:GetBottom() return self.b end
    function f:GetHeight() return self.height end
end
local function edges(f, l, r, t, b) f.l, f.r, f.t, f.b = l, r, t, b; f.width, f.height = r - l, t - b end
local function shown(f) function f:SetShown(value) if value then self:Show() else self:Hide() end end end
local function saves(width, height, point, x, y, message)
    assert(db.width == width and db.height == height and db.point == point and db.x == x and db.y == y,
        string.format("%s: got %s x %s %s %s,%s", message, db.width, db.height, db.point, db.x, db.y))
end

local tracker, body = addon.ObjectiveTracker, _G.UIThingsTrackerBody
local handle = body.resizeHandle
geometry(body); shown(handle)
db.enabled, db.width, db.height, db.point, db.x, db.y = true, 300, 500, "TOPRIGHT", -10, -200

-- Visibility follows the lock.
db.locked = true; tracker.UpdateSettings()
assert(not handle.shown, "the grip is hidden while locked")
db.locked = false; tracker.UpdateSettings()
assert(handle.shown, "the grip is shown while unlocked")

-- Resizing saves size and position for the saved anchor.
local sliders = 0
local savedRefresh = addon.RefreshSizeSliders
addon.RefreshSizeSliders = function() sliders = sliders + 1 end
handle.scripts.OnMouseDown(handle, "RightButton")
handle.scripts.OnMouseUp(handle)
assert(body.sizingCalls == 0 and body.stopCalls == 0, "only the left button resizes")
handle.scripts.OnMouseDown(handle, "LeftButton")
edges(body, 1610, 1870.4, 880, 460.2)
handle.scripts.OnMouseUp(handle)
assert(body.sizingCalls == 1 and body.stopCalls == 1)
saves(260, 420, "TOPRIGHT", -50, -200, "top-right anchor")
assert(body.point[1] == "TOPRIGHT" and body.point[4] == -50 and body.point[5] == -200, "the tracker is re-anchored")
assert(sliders == 1, "open settings are refreshed")

for _, case in ipairs({ { "TOPLEFT", 100, -80 }, { "BOTTOMLEFT", 100, 600 }, { "BOTTOMRIGHT", -1420, 600 },
    { "CENTER", -660, 260 }, { "LEFT", 100, 260 }, { "TOP", -660, -80 } }) do
    db.point = case[1]
    edges(body, 100, 500, 1000, 600)
    tracker.CommitResize(body)
    saves(400, 400, case[1], case[2], case[3], "anchor " .. case[1])
end
db.point = "TOPLEFT"
edges(body, 100, 130, 1000, 990)
tracker.CommitResize(body)
saves(100, 100, "TOPLEFT", 100, -80, "minimum size")

-- Combat starting mid-resize drops it: the frame follows the cursor until it is stopped.
handle.scripts.OnMouseDown(handle, "LeftButton")
edges(body, 100, 400, 1000, 800)
local stops = body.stopCalls
setCombat(true)
handle.scripts.OnMouseUp(handle)
assert(body.stopCalls == stops and db.width == 100, "nothing is touched in combat")
edges(body, 100, 1500, 1000, 20)
setCombat(false)
deferred.Flush()
assert(body.stopCalls == stops + 1)
saves(100, 100, "TOPLEFT", 100, -80, "a resize interrupted by combat is not saved")
assert(body.width == 100 and body.height == 100 and body.point[1] == "TOPLEFT" and body.point[4] == 100
    and body.point[5] == -80, "the tracker returns to its saved size and position")
db.width, db.height = 300, 200

-- Layout Mode: the preview gets its own grip above the main addon's overlay.
local participant, getPreview
LunaUITweaksAPI = {
    RegisterLayoutParticipant = function(_, callback) participant = callback end,
    RegisterLayoutTarget = function(name, getFrame) if name == "Objective Tracker" then getPreview = getFrame end end,
}
local grip, watcher
CreateFrame = function(kind, name, parent, template)
    local f = savedCreate(kind, name, parent, template)
    if parent == screen and template == "BackdropTemplate" then geometry(f) end
    if getPreview == nil and parent and parent.sizingCalls and parent ~= body then
        grip = f
        function f:SetFrameStrata(value) self.strata = value end
        function f:SetFrameLevel(value) self.level = value end
    end
    if not parent then watcher = f end
    return f
end
assert(loadfile("LayoutIntegration.lua"))("test", addon)
local arrow = addon.WaypointArrow
addon.WaypointArrow = nil
participant(false)
assert(db.locked and not handle.shown and not grip, "nothing is created outside Layout Mode")
participant(true)
local preview = getPreview()
assert(preview.shown and preview.width == 300 and preview.height == 200)
assert(not db.locked and not handle.shown, "the tracker's own grip stays hidden under the overlay")
assert(grip.strata == "TOOLTIP" and grip.level > 100 and grip.level < 150, "above the overlay, below the nudge bar")

grip.scripts.OnMouseDown(grip, "LeftButton")
assert(preview.sizingCalls == 1 and grip.scripts.OnUpdate, "the live size is shown while dragging")
edges(preview, 100, 550, 1000, 350)
grip.scripts.OnUpdate(grip)
grip.scripts.OnMouseUp(grip)
saves(450, 650, "TOPLEFT", 100, -80, "Layout Mode resize")
assert(preview.stopCalls == 1 and not grip.scripts.OnUpdate)
assert(body.width == 450 and body.height == 650 and preview.point[1] == "TOPLEFT")

-- The preview being hidden mid-resize (combat) stops sizing without saving.
grip.scripts.OnMouseDown(grip, "LeftButton")
edges(preview, 100, 900, 1000, 100)
watcher.scripts.OnEvent(watcher)
assert(not preview.shown)
grip.scripts.OnHide(grip) -- the client fires this for children of a hidden frame
grip.scripts.OnMouseUp(grip)
assert(preview.stopCalls == 2 and not grip.scripts.OnUpdate, "sizing is stopped once")
saves(450, 650, "TOPLEFT", 100, -80, "an interrupted resize is dropped")
participant(false)
assert(db.locked and not handle.shown and not preview.shown)

addon.WaypointArrow = arrow
addon.RefreshSizeSliders = savedRefresh
tracker.layoutActive = nil
UIParent, LunaUITweaksAPI, CreateFrame = savedUIParent, savedAPI, savedCreate
db.enabled = false
tracker.UpdateSettings()
for _, key in ipairs({ "enabled", "locked", "width", "height", "point", "x", "y" }) do db[key] = saved[key] end
print("PASS: resize grips (lock visibility, anchors, minimum size, combat, Layout Mode preview)")
