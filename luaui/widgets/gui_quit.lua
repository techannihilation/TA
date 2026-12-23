function widget:GetInfo()
    return {
        name = "Quit Menu",
        desc = "Resign and spectate or leave the match with Shift+Esc",
        author = "TechA contributors",
        license = "GNU GPL v2 or later",
        layer = -100012,
        enabled = true,
    }
end

local win = VFS.Include("LuaUI/Widgets/Include/MatchWindow.lua")
local ui, text = win.ui, win.text
local color, rect = gl.Color, gl.Rect
local escape = Spring.GetKeyCode("esc")
local W, H = 496, 260
local playing, confirm
local resign = {
    title = "Resign", tint = ui.accent, y = 167,
    hint = "Give up control and stay as a spectator.",
    question = "Resign from this match?",
    detail = "You will lose control of your units and switch to spectator mode.",
}
local quit = {
    title = "Quit to desktop", tint = ui.red, y = 103,
    hint = "Leave the match and close the game.",
    question = "Quit to desktop?",
    detail = "This will close Tech Annihilation.",
}
win.title = "Leave match"

local function canResign()
    return Spring.GetGameFrame() > 0 and not Spring.IsGameOver()
        and not Spring.GetSpectatingState() and not Spring.IsReplay()
end

local function layout()
    playing = canResign()
    confirm = nil
    if not playing then confirm = quit end
    win.pressed = nil
    win.resize(W,playing and H or H-32)
end

local function toggle(on)
    if on == nil then on = not win.visible end
    if on == win.visible then return end
    if on then
        if WG.autoquit then WG.autoquit.cancel() end
        layout()
    end
    win.show(on)
end

local function arrow(x,y)
    gl.PushMatrix()
    gl.Translate(x,y,0)
    gl.Rotate(45,0,0,1)
    rect(-9,-1,1,1)
    rect(-1,-1,1,9)
    gl.PopMatrix()
end

local function icon(action,x,y)
    color(action.tint)
    if action == resign then
        rect(x-12,y-14,x-9,y+14)
        rect(x-9,y+1,x+2,y+13)
        rect(x+2,y-2,x+13,y+10)
    else
        rect(x-13,y-13,x-10,y+13)
        rect(x-10,y+10,x+1,y+13)
        rect(x-10,y-13,x+1,y-10)
        rect(x-6,y-1,x+13,y+1)
        arrow(x+13,y)
    end
    color(1,1,1,1)
end

local function choice(action)
    local y = action.y
    ui.Button(16,y-29,W-16,y+29,false,win.hover == action)
    icon(action,46,y)
    text(action.title,78,y+10,19,nil,action.tint)
    text(action.hint,78,y-11,16,nil,ui.muted)
    color(win.hover == action and ui.accent or ui.muted)
    arrow(W-36,y)
    color(1,1,1,1)
end

function win.paint()
    ui.BeginText()
    text(Game.mapName,W-58,win.height-21,16,"rxn",ui.muted,W-220)
    if confirm then
        local y = (win.height+15)/2
        icon(confirm,W/2,y+36)
        text(confirm.question,W/2,y-5,24,"cxn",confirm.tint)
        text(confirm.detail,W/2,y-36,16,"cxn",ui.muted,W-32)
        win.button("cancel","Cancel",W-278,W-166)
        ui.Button(W-158,12,W-16,46,false,win.hover == "confirm")
        text(confirm.title,W-87,29,17,"cxn",confirm.tint)
    else
        choice(resign)
        choice(quit)
        win.button("cancel","Cancel",W-128,W-16)
    end
    if not playing or not confirm then win.button("engine","Engine menu",16,152) end
    ui.EndText()
end

function win.hit(x,y)
    if y >= 12 and y <= 46 then
        if (not playing or not confirm) and x >= 16 and x <= 152 then return "engine" end
        if confirm then
            if x >= W-278 and x <= W-166 then return "cancel" end
            if x >= W-158 and x <= W-16 then return "confirm" end
        elseif x >= W-128 and x <= W-16 then
            return "cancel"
        end
    elseif not confirm and x >= 16 and x <= W-16 then
        if math.abs(y-resign.y) <= 29 then return resign end
        if math.abs(y-quit.y) <= 29 then return quit end
    end
end

function widget:Initialize()
    win.show(false)
    WG.quit = {toggle = toggle}
end

function widget:Shutdown()
    WG.quit = nil
    ui.Release(win.cache)
end

function widget:ViewResize()
    if win.visible then win.resize(W,win.height) end
end

function widget:GameOver()
    toggle(false)
end

function widget:KeyPress(key,mods,repeated)
    if key ~= escape or mods.ctrl or mods.alt or mods.meta then return false end
    if not win.visible and not mods.shift then return false end
    if Spring.IsUserWriting() or Spring.IsGUIHidden() then return false end
    if not repeated then toggle() end
    return true
end

function widget:DrawScreen()
    if playing ~= canResign() then layout() end
    win.draw()
end

-- Keep clicks outside the modal away from the map without closing it.
function widget:IsAbove()
    return win.visible and not Spring.IsGUIHidden()
end

function widget:MouseWheel()
    return self:IsAbove()
end

function widget:MousePress(x,y,button)
    if not self:IsAbove() then return false end
    win.press(x,y,button)
    return true
end

function widget:MouseMove(x,y)
    win.position:Move(x,y)
end

function widget:MouseRelease(x,y,button)
    local action = win.release(x,y,button)
    if action == resign or action == quit then
        confirm, win.dirty = action, true
    elseif action == "confirm" then
        -- A local resignation must not kill the whole team in co-op.
        toggle(false)
        if confirm == resign then
            if canResign() then Spring.SendCommands("spectator") end
        elseif confirm == quit then
            Spring.SendCommands("quitforce")
        end
    elseif action == "engine" then
        toggle(false)
        Spring.SendCommands("quitmenu")
    elseif action == "close" or action == "cancel" then
        toggle(false)
    end
    return -1
end
