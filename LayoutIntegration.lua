local _,addon=...
local API=LunaUITweaksAPI
if addon.disabledByEllesmere or not API or not API.RegisterLayoutParticipant then return end
local preview, arrowRegistered
local function Enabled() return addon.db and addon.db.enabled end
local function Save(frame)
    if InCombatLockdown() or not addon.db then return end
    local point,_,relativePoint,x,y=frame:GetPoint()
    local db=addon.db
    db.point=point; db.x=math.floor(x+.5); db.y=math.floor(y+.5)
    frame:ClearAllPoints(); frame:SetPoint(point,UIParent,relativePoint,db.x,db.y)
    local body=_G.UIThingsTrackerBody
    if body then
        body:ClearAllPoints(); body:SetPoint(point,UIParent,relativePoint,db.x,db.y)
    end
end
local function PlacePreview()
    local db=addon.db
    preview:SetSize(db.width,db.height)
    preview:ClearAllPoints(); preview:SetPoint(db.point,UIParent,db.point,db.x,db.y)
end
-- Layout Mode covers the preview with its own drag overlay (TOOLTIP strata,
-- level 100), so the grip sits above that and below the nudge bar (150).
local function CreateGrip()
    local grip=CreateFrame("Frame",nil,preview)
    grip:SetSize(24,24); grip:SetPoint("BOTTOMRIGHT",-2,2)
    grip:SetFrameStrata("TOOLTIP"); grip:SetFrameLevel(110)
    local texture=grip:CreateTexture(nil,"OVERLAY")
    texture:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up"); texture:SetAllPoints()
    local size=grip:CreateFontString(nil,"OVERLAY","GameFontHighlight")
    size:SetPoint("RIGHT",grip,"LEFT",-4,0); size:Hide()
    local function ShowSize()
        size:SetText(string.format("%d x %d",math.floor(preview:GetWidth()+.5),math.floor(preview:GetHeight()+.5)))
    end
    -- Returns true if a resize was in progress.
    local function Stop()
        if not grip.sizing then return false end
        grip.sizing=false
        grip:SetScript("OnUpdate",nil); size:Hide()
        preview:StopMovingOrSizing()
        return true
    end
    grip:EnableMouse(true)
    grip:SetScript("OnMouseDown",function(_,button)
        if button~="LeftButton" or InCombatLockdown() then return end
        grip.sizing=true
        ShowSize(); size:Show()
        grip:SetScript("OnUpdate",ShowSize)
        preview:StartSizing("BOTTOMRIGHT")
    end)
    grip:SetScript("OnMouseUp",function()
        if not Stop() or InCombatLockdown() then return end
        addon.ObjectiveTracker.CommitResize(preview)
        PlacePreview()
    end)
    -- Combat or leaving Layout Mode hides the preview: drop an unfinished resize.
    grip:SetScript("OnHide",Stop)
end
local function SetLayoutMode(active)
    if not addon.db or InCombatLockdown() then return end
    addon.db.locked=not active
    addon.ObjectiveTracker.layoutActive=active
    local arrow=addon.WaypointArrow
    if arrow then
        if active and not arrowRegistered and API.RegisterLayoutTarget then
            arrowRegistered=true
            API.RegisterLayoutTarget("Quest Arrow",arrow.GetFrame,arrow.IsEnabled,arrow.SavePosition)
        end
        arrow.SetLayoutActive(active)
    end
    addon.ObjectiveTracker.UpdateSettings()
    if not active or not Enabled() then
        if preview then preview:Hide() end
        return
    end
    if not preview then
        preview=CreateFrame("Frame",nil,UIParent,"BackdropTemplate")
        preview:SetMovable(true); preview:SetResizable(true); preview:SetClampedToScreen(true); preview:SetFrameStrata("DIALOG")
        preview:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
        preview:SetBackdropColor(.04,.18,.16,.35); preview:SetBackdropBorderColor(.3,.9,.75,1)
        local text=preview:CreateFontString(nil,"OVERLAY","GameFontNormal")
        text:SetPoint("CENTER"); text:SetText("Objective Tracker preview")
        addon.ObjectiveTracker.SetMinSize(preview)
        CreateGrip()
        API.RegisterLayoutTarget("Objective Tracker",function() return preview end,Enabled,Save)
    end
    PlacePreview()
    preview:Show()
end
API.RegisterLayoutParticipant("LunaUITweaks_ObjectiveTracker",SetLayoutMode)

local watcher=CreateFrame("Frame")
watcher:RegisterEvent("PLAYER_REGEN_DISABLED")
watcher:SetScript("OnEvent",function() if preview then preview:Hide() end end)
