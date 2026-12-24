function widget:GetInfo()
    return {
        name = "replay buttons",
        desc = "Control replay playback and speed. Drag with the middle mouse button.",
        author = "knorke, TechA contributors",
        license = "click button magic",
        layer = -100,
        enabled = true,
    }
end

if not Spring.IsReplay() then return false end

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local floor, ceil, min, max = math.floor, math.ceil, math.min, math.max
local speeds = {0.5, 1, 2, 3, 4, 5, 10, 20}
local W, H, pitch = 422, 72, 46
local drag, cache = ui.WindowDrag(), {}
local scale, width, height, moved
local duration, total, second, started, paused, requested, effective, hover, pressed

local function clock(t)
    if t >= 3600 then
        return string.format("%d:%02d:%02d", floor(t/3600), floor(t/60)%60, t%60)
    end
    return string.format("%02d:%02d", floor(t/60), t%60)
end

-- Reserve space for the actual selection grid and possible cargo on selection
-- changes only. A manual position takes precedence until the replay ends.
local function gridTop(w,h,units)
    if #units == 0 then return 0 end
    local hudScale = ui.Scale(w,h)
    if #units == 1 then
        local def = UnitDefs[Spring.GetUnitDefID(units[1])]
        if def and def.transportCapacity > 0 and def.transportMass > 0 then
            local _,_,_,top = ui.UnitGridBounds(w,h,hudScale,def.transportCapacity,true)
            return top
        end
    end
    local _, count = Spring.GetSelectedUnitsCounts()
    if count == 0 then return 0 end
    local _,_,_,top = ui.UnitGridBounds(w,h,hudScale*0.8,count)
    return top
end

local function position(units)
    local w,h = widgetHandler:GetViewSizes()
    local x = floor((w-width)/2)
    local y = moved and 0 or gridTop(w,h,units) + ceil(8*scale)
    drag:SetBounds(w,h,x,y,x+width,y+height)
end

function widget:SelectionChanged(units)
    if not moved then position(units) end
end

function widget:ViewResize()
    local w,h = widgetHandler:GetViewSizes()
    scale = min((w-16)/W, max(0.85, 0.68*ui.Scale(w,h)))
    width, height = ceil(W*scale), ceil(H*scale)
    position(Spring.GetSelectedUnits())
    cache.dirty = true
end

function widget:Initialize()
    duration = Spring.GetReplayLength() or 0
    total = duration > 0 and " / " .. clock(duration) or ""
    self:ViewResize()
end

function widget:Shutdown()
    ui.Release(cache)
end

local function buttonAt(x,y)
    y = (y-drag.bottom-drag.y)/scale
    if y < 6 or y > 34 then return end
    x = (x-drag.left-drag.x)/scale - 6
    local i = floor(x/pitch)
    if i >= 0 and i <= #speeds and x - i*pitch <= 42 then return i end
end

local function commandAt(x,y)
    local i = buttonAt(x,y)
    if i == 0 then return Spring.GetGameSeconds() > 0 and "pause" or "skip f1" end
    if i then return "setspeed " .. speeds[i] end
end

local function playTriangle()
    gl.Vertex(22,12)
    gl.Vertex(35,20)
    gl.Vertex(22,28)
end

local function paint()
    gl.PushMatrix()
    gl.Scale(scale,scale,1)
    ui.Panel(0,0,W,H)
    gl.Color(0.78,0.83,0.85,0.24)
    gl.Rect(6,40,W-6,duration > 0 and 43 or 41)
    for i = 0,#speeds do
        local x = 6 + i*pitch
        ui.Button(x,6,x+42,34,requested == speeds[i],hover == i)
    end
    if started then
        gl.Color(ui.accent)
        if paused then
            gl.BeginEnd(GL.TRIANGLES, playTriangle)
        else
            gl.Rect(21,13,25,27)
            gl.Rect(29,13,33,27)
        end
    end
    local titleY = ui.TextBaseline(57,17)
    local buttonY = ui.TextBaseline(20,16)
    ui.BeginText()
    ui.Text("Replay",8,titleY,17,"xn",ui.accent)
    ui.Text(paused and "Paused" or string.format("%.2fx",effective),67,titleY,17,"xn",ui.muted)
    ui.Text(clock(second)..total,W-8,titleY,17,"rxn",ui.text)
    if not started then ui.Text("Skip",27,buttonY,16,"cxn",ui.accent) end
    for i,v in ipairs(speeds) do
        ui.Text(v.."x",27+i*pitch,buttonY,16,"cxn",requested == v and ui.accent or ui.text)
    end
    ui.EndText()
    gl.Color(1,1,1,1)
    gl.PopMatrix()
end

function widget:DrawScreen()
    if Spring.IsGUIHidden() then return end
    local elapsed = Spring.GetGameSeconds()
    local wanted,actual = Spring.GetGameSpeed()
    -- Demo playback pauses the client independently of the synced game.
    local _,_,clientPaused = Spring.GetGameState()
    local target = buttonAt(Spring.GetMouseState())
    if cache.dirty or target ~= hover or wanted ~= requested or actual ~= effective
            or clientPaused ~= paused or second ~= floor(elapsed) or started ~= (elapsed > 0) then
        second, started = floor(elapsed), elapsed > 0
        requested, effective, paused, hover = wanted, actual, clientPaused, target
        ui.Cache(cache,paint,0,0,width,height)
        cache.dirty = false
    end
    gl.PushMatrix()
    gl.Translate(drag.left+drag.x,drag.bottom+drag.y,0)
    ui.DrawCached(cache)
    if duration > 0 and elapsed > 0 then
        gl.Color(ui.accent)
        gl.Rect(6*scale,40*scale,(6+(W-12)*min(1,elapsed/duration))*scale,43*scale)
        gl.Color(1,1,1,1)
    end
    gl.PopMatrix()
end

function widget:IsAbove(x,y)
    return not Spring.IsGUIHidden() and drag:Contains(x,y)
end

function widget:MouseWheel()
    return self:IsAbove(Spring.GetMouseState())
end

function widget:MousePress(x,y,button)
    if not self:IsAbove(x,y) then return false end
    if button == 2 then
        pressed = nil
        drag:Start(x,y)
    elseif button == 1 and not drag.grabX then
        pressed = commandAt(x,y)
    end
    return true
end

function widget:MouseMove(x,y)
    drag:Move(x,y)
end

function widget:MouseRelease(x,y,button)
    if button == 2 and drag.grabX then
        drag:Stop()
        if not moved and (drag.x ~= 0 or drag.y ~= 0) then
            moved = true
            drag.y = drag.bottom + drag.y
            position()
        end
    elseif button == 1 then
        if pressed and self:IsAbove(x,y) and pressed == commandAt(x,y) then
            Spring.SendCommands(pressed)
        end
        pressed = nil
    end
    return -1
end
