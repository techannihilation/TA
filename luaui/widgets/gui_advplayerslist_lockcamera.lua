-- Copyright (C) 2007 cake, Floris, TechA contributors
-- Licensed under the GNU GPL, v2 or later.
function widget:GetInfo()
    return {
        name = "AdvPlayersList lockcamera",
        desc = "Show the player whose camera you are following",
        author = "Floris, TechA contributors",
        license = "GNU GPL, v2 or later",
        layer = -6,
        enabled = true,
    }
end

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local cache = {}
local left, bottom, width, height, scale, button
local target, name, team, dirty, hover, pressed
local elapsed = 0

local function setVisible(on)
    if not on then
        target, pressed, hover = nil, nil, nil
        ui.Release(cache)
    end
    for _,event in ipairs({"DrawScreen", "IsAbove", "MousePress"}) do
        if on then widgetHandler:UpdateCallIn(event) else widgetHandler:RemoveCallIn(event) end
    end
end

local function refresh()
    local roster = WG.advplayerlist_api
    local id = roster and roster.GetLockPlayerID()
    if not id then
        if target then setVisible(false) end
        return
    end
    local player, _, _, teamID = Spring.GetPlayerInfo(id, false)
    if not player then
        roster.SetLockPlayerID()
        setVisible(false)
        return
    end
    if not target then setVisible(true) end
    -- The clock row is optional. Its position follows the roster.
    local p = (WG.displayinfo or roster).GetPosition()
    local w,h = widgetHandler:GetViewSizes()
    local s = p[5]
    local rowW = math.min(w, math.ceil(math.max(p[4]-p[2], 188*s)))
    local rowH = math.ceil(30*s)
    if id ~= target or player ~= name or teamID ~= team or s ~= scale or rowW ~= width then
        target, name, team = id, player, teamID
        width, height, scale = rowW, rowH, s
        button = width - math.floor(48*s)
        dirty, pressed = true, nil
    end
    left = math.max(0, math.min(w-width, math.floor(p[4]+0.5)-width))
    bottom = math.floor(p[1]+0.5)
    if bottom+height > h then bottom = math.max(0, math.floor(roster.GetPosition()[3])-height) end
end

local function paint()
    local s, y = scale, height/2
    ui.Panel(0,0,width,height)
    local r,g,b = Spring.GetTeamColor(team)
    gl.Color(r,g,b,1)
    gl.Rect(7*s,y-4*s,10*s,y+4*s)
    gl.Color(1,1,1,1)
    ui.Button(button,3*s,width-3*s,height-3*s,false,hover)
    local size = ui.rosterTextSize*s
    local x = 14*s + ui.Width("Following  ",size)
    local label = name
    if ui.Width(label,size) > button-x-4*s then
        local n = #label
        repeat
            n = n-1
            while n > 0 and label:find("^[\128-\191]", n+1) do n = n-1 end
            label = name:sub(1,n).."..."
        until n == 0 or ui.Width(label,size) <= button-x-4*s
    end
    local base = ui.TextBaseline(y,size)
    ui.BeginText()
    ui.Text("Following",14*s,base,size,"xn",ui.muted)
    ui.Text(label,x,base,size,"xn",ui.text)
    ui.Text("Stop",(button+width-3*s)/2,base,size,"cxn",ui.accent)
    ui.EndText()
end

function widget:Initialize()
    setVisible(false)
    refresh()
end

function widget:Shutdown()
    ui.Release(cache)
end

function widget:ViewResize()
    dirty = true
    refresh()
end

-- Check the target and position together. Idle cameras only read the ID.
function widget:Update(dt)
    elapsed = elapsed + dt
    if elapsed < 0.1 then return end
    elapsed = 0
    refresh()
end

function widget:IsAbove(x,y)
    return target ~= nil and not Spring.IsGUIHidden()
        and x >= left and x < left+width and y >= bottom and y < bottom+height
end

local function overStop(x,y)
    local pad = 3*scale
    return x >= left+button and x < left+width-pad and y >= bottom+pad and y < bottom+height-pad
end

function widget:MousePress(x,y,mouse)
    if not self:IsAbove(x,y) then return false end
    pressed = mouse == 1 and overStop(x,y) and target
    return true
end

function widget:MouseRelease(x,y,mouse)
    local api = WG.advplayerlist_api
    if mouse == 1 and pressed and api and pressed == api.GetLockPlayerID() and overStop(x,y) then
        api.SetLockPlayerID()
        setVisible(false)
    end
    pressed = nil
    return -1
end

function widget:DrawScreen()
    if not target or Spring.IsGUIHidden() then return end
    local hot = overStop(Spring.GetMouseState())
    if dirty or hover ~= hot then
        hover, dirty = hot, false
        ui.Cache(cache,paint,0,0,width,height)
    end
    gl.PushMatrix()
    gl.Translate(left,bottom,0)
    ui.DrawCached(cache)
    gl.PopMatrix()
end
