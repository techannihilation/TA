-- The share and results windows use local coordinates, even while being dragged.
local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local close = VFS.Include("LuaUI/Widgets/Include/CloseButton.lua")
local floor, min, max = math.floor, math.min, math.max
local position, cache = ui.WindowDrag(), {}
local win = {ui = ui, position = position, cache = cache}
local callIns = {"DrawScreen", "IsAbove", "MousePress", "MouseWheel"}

function win.resize(width, height)
    local w, h = widgetHandler:GetViewSizes()
    local toolbar = WG.topbar and math.ceil(31*ui.Scale(w,h)) or 0
    local s = min((w-24)/width, (h-toolbar-16)/height, max(1, ui.Scale(w,h)*0.68))
    local x = floor((w-width*s)/2)
    local y = floor(min((h-height*s)/2, h-toolbar-8-height*s))
    win.width, win.height, win.scale = width, height, s
    position:SetBounds(w,h,x,y,x+width*s,y+height*s)
    win.dirty = true
end

function win.show(on)
    if win.visible == on then return end
    win.visible, win.dirty = on, true
    win.hover, win.pressed = nil, nil
    position:Stop()
    if not on then ui.Release(cache) end
    for _, name in ipairs(callIns) do
        if on then widgetHandler:UpdateCallIn(name) else widgetHandler:RemoveCallIn(name) end
    end
end

function win.contains(x,y)
    return win.visible and not Spring.IsGUIHidden() and position:Contains(x,y)
end

function win.coords(x,y)
    return (x-position.left-position.x)/win.scale, (y-position.bottom-position.y)/win.scale
end

function win.target(x,y)
    if not win.contains(x,y) then return end
    local u,v = win.coords(x,y)
    if close.IsOver(win.width, win.height, 42, u,v) then return "close" end
    return win.hit(u,v)
end

function win.press(x,y,button)
    if not win.contains(x,y) then return false end
    if button == 2 then position:Start(x,y) end
    if button == 1 then win.pressed = win.target(x,y) end
    return true
end

function win.release(x,y,button)
    if button == 2 then position:Stop() end
    if button ~= 1 then return end
    local pressed = win.pressed
    win.pressed = nil
    if pressed and pressed == win.target(x,y) then return pressed end
end

function win.text(label,x,y,size,align,tint,width)
    if width and ui.Width(label,size) > width then
        local n = #label
        repeat
            n = n-1
            while n > 0 and label:find("^[\128-\191]", n+1) do n = n-1 end
        until n == 0 or ui.Width(label:sub(1,n).."...",size) <= width
        label = label:sub(1,n).."..."
    end
    ui.Text(label, x, ui.TextBaseline(y,size), size, align or "xn", tint or ui.text)
end

function win.button(id, label, left, right, primary, disabled)
    ui.Button(left,12,right,46,primary and not disabled,win.hover == id and not disabled)
    win.text(label,(left+right)*0.5,29,17,"cxn", disabled and {0.5,0.53,0.55,1} or primary and ui.accent or ui.text)
end

local function paint()
    gl.PushMatrix()
    gl.Scale(win.scale,win.scale,1)
    ui.Dialog(0,0,win.width,win.height,win.title)
    gl.Color(0.23,0.26,0.27,1)
    gl.Rect(1,57,win.width-1,58)
    gl.Color(1,1,1,1)
    win.paint()
    if win.hover == "close" then close.Draw(win.width,win.height,42) end
    gl.Color(1,1,1,1)
    gl.PopMatrix()
end

function win.draw()
    if not win.visible or Spring.IsGUIHidden() then return end
    local target = win.target(Spring.GetMouseState())
    if win.dirty or target ~= win.hover then
        win.hover, win.dirty = target, false
        ui.Cache(cache,paint,0,0,math.ceil(win.width*win.scale),math.ceil(win.height*win.scale))
    end
    gl.PushMatrix()
    gl.Translate(position.left + position.x, position.bottom + position.y, 0)
    ui.DrawCached(cache)
    gl.PopMatrix()
end

return win
