-- Settings panel smoke test, run in its own Lua state (see tests/run.py).
-- Builds the whole tracker settings panel against a recording mock (every widget call
-- is logged), then fires every stored script handler. Checks that all pages build in
-- order, nothing errors, handlers write settings, and both TOCs list the same files.
local function tocFiles(path)
    local list = {}
    for line in io.lines(path) do
        line = line:gsub("\r", "")
        if line ~= "" and not line:match("^#") and not line:match("^##") then list[#list + 1] = line:gsub("\\", "/") end
    end
    return list
end
local retail = tocFiles("LunaUITweaks_ObjectiveTracker.toc")
local forever = tocFiles("LunaUITweaks_ObjectiveTracker_Camelot.toc")
assert(table.concat(retail, "|") == table.concat(forever, "|"), "both TOCs must list identical files")
local root = "."
local files = {}
for _, f in ipairs(retail) do
    if f:match("^config/") and f ~= "config/ConfigWindow.lua" or f == "utils/Secret.lua" then files[#files + 1] = f end
end
-- Every file in config/ must be in the TOC, or it would be missing in game.
local listing = io.popen('ls config config/pages 2>/dev/null')
local inToc = {}
for _, f in ipairs(retail) do inToc[f] = true end
for _, dir in ipairs({ "config", "config/pages" }) do
    local p = io.popen('ls ' .. dir .. ' 2>/dev/null')
    for name in p:lines() do
        if name:match("%.lua$") then assert(inToc[dir .. "/" .. name], dir .. "/" .. name .. " is missing from the TOC") end
    end
    p:close()
end
listing:close()
local log, nextId = {}, 0
local function L(s) log[#log + 1] = s end
local proxies = setmetatable({}, { __mode = "k" })
local function fmt(v, depth)
    depth = depth or 0
    local t = type(v)
    if t == "table" then
        if proxies[v] then return "P" .. proxies[v] end
        if depth > 2 then return "{...}" end
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = tostring(k) end
        table.sort(keys)
        local parts = {}
        for _, k in ipairs(keys) do
            local val = v[k]; if val == nil then val = v[tonumber(k)] end
            parts[#parts + 1] = k .. "=" .. fmt(val, depth + 1)
        end
        return "{" .. table.concat(parts, ",") .. "}"
    elseif t == "function" then return "fn"
    elseif t == "number" then return string.format("%.4g", v)
    else return tostring(v) end
end
local returns = { GetWidth = 300, GetHeight = 100, GetChecked = false, GetText = "", GetValue = 0,
    GetObjectType = "Frame", GetNumber = 0, GetStringWidth = 50, GetVerticalScroll = 0, IsShown = false,
    GetAlpha = 1, GetFont = "Fonts\\FRIZQT__.TTF", GetTextColor = 1, GetEffectiveScale = 1, GetScale = 1,
    HasFocus = false, GetNumRegions = 0, IsEnabled = true, GetFrameLevel = 1, GetFrameStrata = "MEDIUM" }
local newProxy
local handlers = {}
local names = setmetatable({}, { __mode = "k" })
local meta = {}
meta.__index = function(self, key)
    if type(key) ~= "string" then return nil end
    local ok = false
    for _, pre in ipairs({ "Set", "Get", "Is", "Has", "Create", "Register", "Unregister", "Show", "Hide", "Enable",
        "Disable", "Clear", "Hook", "Raise", "Lower", "Click", "Toggle", "Add", "Remove", "Update", "Fade", "Stop",
        "Play", "Cancel", "Lock", "Unlock", "Start", "Move", "Highlight", "Select", "Insert", "Focus", "Mouse", "Apply", "Equals", "Run" }) do
        if key:sub(1, #pre) == pre then ok = true; break end
    end
    if not ok then return nil end
    local id = proxies[self]
    return function(_, ...)
        local args = { ... }
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = fmt(args[i]) end
        L("P" .. id .. ":" .. tostring(key) .. "(" .. table.concat(parts, ",") .. ")")
        if key == "SetScript" or key == "HookScript" then handlers[#handlers + 1] = { id = id, event = args[1], fn = args[2], obj = self } end
        if key == "GetName" then return names[self] end
        if key == "GetRegions" or key == "GetChildren" then return end
        if key == "GetParent" then return _G.UIParent end
        if key == "GetNormalTexture" or key == "GetFontString" then return newProxy() end
        if returns[key] ~= nil then return returns[key] end
        if key:match("^Create") then return newProxy() end
        if key:match("^Get") and key ~= "GetNormalTexture" and key ~= "GetFontString"
            and key ~= "GetHighlightTexture" and key ~= "GetThumbTexture" and key ~= "GetCheckedTexture" then
            return 0
        end
        return newProxy()
    end
end
meta.__newindex = function(self, key, value) L("P" .. proxies[self] .. "." .. tostring(key) .. "=" .. fmt(value)); rawset(self, key, value) end
function newProxy()
    nextId = nextId + 1
    local p = setmetatable({}, meta)
    proxies[p] = nextId
    return p
end
-- Real-ish globals
local env = setmetatable({}, { __index = function(t, k)
    local v = _G[k]
    L("G:" .. tostring(k) .. (v == nil and " (nil)" or ""))
    return v
end, __newindex = function(t, k, v) L("SETG:" .. tostring(k)); rawset(t, k, v) end })
_G.__env = env
-- config environment
local g = _G
g.unpack = g.unpack or table.unpack
function g.CreateFrame(kind, name, parent, template)
    local p = newProxy()
    L("CreateFrame(" .. tostring(kind) .. "," .. tostring(name) .. "," .. fmt(parent) .. "," .. tostring(template) .. ") -> P" .. proxies[p])
    if name then g[name] = p; names[p] = name end
    return p
end
g.UIParent = newProxy()
g.Mixin = function(obj) return obj end
g.BackdropTemplateMixin = {}
g.ColorPickerFrame = newProxy()
g.GameFontNormal = {}
g.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
g.hooksecurefunc = function() end
g.GetLocale = function() return "enUS" end
g.C_Timer = { After = function() end }
g.InCombatLockdown = function() return false end
g.PlaySound = function() end
g.PlaySoundFile = function() end
g.SOUNDKIT = setmetatable({}, { __index = function() return 1 end })
g.GetTime = function() return 100 end
g.GetCursorPosition = function() return 0, 0 end
g.LunaUITweaksAPI = nil
g.Settings = nil
g.MenuUtil = nil
g.FONT_NAMES = nil
g.StaticPopupDialogs = {}
g.StaticPopup_Show = function() end
g.ReloadUI = function() end
g.LunaObjectiveTrackerDB = nil

local addon = { db = {}, charDB = {} }
-- Settings: every key reads as a plausible value so checkboxes/sliders initialise.
local defaults = setmetatable({}, {})
local dbRaw = {
    enabled = true, locked = true, hideHeader = false, sectionOrderList = nil,
    activeQuestColor = { r = 0, g = 1, b = 0 }, borderColor = { r = 1, g = 1, b = 1, a = 1 },
    backgroundColor = { r = 0, g = 0, b = 0, a = .5 }, questNameColor = { r = 1, g = 1, b = 1 },
    objectiveColor = { r = .8, g = .8, b = .8 }, completedColor = { r = 0, g = 1, b = 0 },
    headerColor = { r = 1, g = 1, b = 0 }, fontSize = 12, font = "Fonts\\FRIZQT__.TTF",
    width = 260, height = 400, position = { point = "CENTER", x = 0, y = 0 },
}
local store = dbRaw
local function dbDefault(k)
    local name = tostring(k)
    if name:match("Color$") then return { r = 1, g = 1, b = 1, a = 1 } end
    if name:match("Font$") then return "Fonts\\FRIZQT__.TTF" end
    if name:match("Size$") or name:match("Width$") or name:match("Height$") or name:match("Alpha$")
        or name:match("Spacing$") or name:match("Offset$") or name:match("Strata$") or name:match("Level$") or name:match("Padding$") or name:match("Interval$") or name:match("Scale$") or name:match("Gap$") or name:match("Indent$") or name:match("Delay$") or name:match("Limit$") or name:match("Range$") then return 12 end
    if name:match("Sound$") or name:match("Channel$") or name:match("Mode$") or name:match("Anchor$") or name:match("Outline$") or name:match("Style$") then return "x" end
    return false
end
addon.db = setmetatable({}, {
    __index = function(t, k)
        local v = store[k]
        if v == nil then v = dbDefault(k); store[k] = v end
        L("DBGET:" .. tostring(k))
        return v
    end,
    __newindex = function(t, k, v) L("DBSET:" .. tostring(k) .. "=" .. fmt(v)); store[k] = v end,
})
addon.Core = { SafeAfter = function() end }
addon.disabledByEllesmere = nil
addon.ObjectiveTracker = { UpdateSettings = function() L("UpdateSettings") end, UpdateContent = function() L("UpdateContent") end }

local function load(file)
    local path = root .. "/" .. file
    local chunk = assert(loadfile(path, "t", env))
    local ok, err = pcall(chunk, "test", addon)
    if not ok then L("LOADERR " .. file .. ": " .. tostring(err)) end
    return ok, err
end
for _, f in ipairs(files) do
    local ok, err = load(f)
    if not ok then io.stderr:write("load error " .. f .. ": " .. tostring(err) .. "\n") os.exit(1) end
end
local panel, tab, win = newProxy(), newProxy(), newProxy()
L("-- RUN Tracker")
debug.sethook(function() error(debug.traceback("instruction limit", 2)) end, "", 50000000)
local ok, err = pcall(addon.ConfigSetup.Tracker, panel, tab, win)
if not ok then io.stderr:write("setup error: " .. tostring(err) .. "\n"); L("SETUPERR " .. tostring(err)) end
local argsFor = { OnValueChanged = { 7 }, OnTextChanged = { true }, OnClick = { "LeftButton" },
    OnMouseWheel = { -1 }, OnEvent = { "GLOBAL_MOUSE_DOWN" }, OnKeyDown = { "A" }, OnSizeChanged = { 400, 300 } }
local count = #handlers
for i = 1, count do
    local h = handlers[i]
    if type(h.fn) == "function" then
        L("-- CALL P" .. h.id .. " " .. tostring(h.event))
        local okc, errc = pcall(h.fn, h.obj, unpack(argsFor[h.event] or {}))
        if not okc then L("HANDLERR " .. tostring(errc)) end
    end
end
assert(ok, "panel setup failed: " .. tostring(err))
local text = table.concat(log, "\n")
assert(not text:find("SETUPERR", 1, true) and not text:find("HANDLERR", 1, true),
    "panel setup or a handler raised an error:\n" .. (text:match("[^\n]*ERR[^\n]*") or ""))
local titles = { "General", "Sorting & Filtering", "Display", "Behavior", "Sounds", "Size & Position", "Quest Arrow", "Fonts", "Colors" }
local last = 0
for _, title in ipairs(titles) do
    local at = text:find("SetText(" .. title .. ")", last + 1, true)
    assert(at, "page heading missing or out of order: " .. title)
    last = at
end
assert(text:find("DBSET:", 1, true), "handlers must write settings")
assert(text:find("UpdateSettings", 1, true), "settings changes must update the tracker")
assert(#handlers > 100, "expected the panel's controls to register their handlers")
for _, page in ipairs({ "General", "Sorting", "Display", "Behavior", "Sounds", "Layout", "Arrow", "Fonts", "Colors" }) do
    assert(addon.ConfigPages[page], "missing page " .. page)
end
-- The panel remembers its scroll position (plain number in the account DB).
do
    local scrollHandler, showHandler
    for _, h in ipairs(handlers) do
        if h.event == "OnVerticalScroll" then scrollHandler = h.fn end
        if h.event == "OnShow" then showHandler = h.fn end
    end
    assert(scrollHandler, "settings scroll position is tracked")
    scrollHandler(nil, 123)
    assert(store.configScroll == 123, "scroll offset is saved")
    scrollHandler(nil, "bad")
    assert(store.configScroll == 123, "non-numeric offsets are ignored")
    assert(showHandler, "scroll position is restored when the panel is shown")
end
-- After a grip resize the size sliders follow without writing rounded values back.
do
    local fired = 0
    for _, name in ipairs({ "UIThingsWidthSlider", "UIThingsHeightSlider" }) do
        local slider, changed = g[name], nil
        for _, h in ipairs(handlers) do
            if h.obj == slider and h.event == "OnValueChanged" then changed = h.fn end
        end
        assert(changed, name .. " has a change handler")
        rawset(slider, "SetValue", function(self, value) fired = fired + 1; changed(self, value) end)
    end
    store.width, store.height = 455, 1255
    addon.RefreshSizeSliders()
    assert(fired == 2 and store.width == 455 and store.height == 1255, "slider sync must not change the size")
    g.UIThingsWidthSlider:SetValue(300)
    assert(store.width == 300, "the sliders still work afterwards")
end
print("PASS: settings panel builds all pages in order and every control handler runs (" .. #handlers .. " scripts)")
