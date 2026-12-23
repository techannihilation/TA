function widget:GetInfo()
    return {
        name = "Share",
        desc = "Send resources and selected units to teammates with H",
        author = "TechA contributors",
        license = "GNU GPL v2 or later",
        layer = -100010,
        enabled = true,
    }
end

local win = VFS.Include("LuaUI/Widgets/Include/MatchWindow.lua")
local teamInfo = VFS.Include("LuaUI/Widgets/Include/MatchTeam.lua")
local ui, text = win.ui, win.text
local color, rect = gl.Color, gl.Rect
local floor, max, min = math.floor, math.max, math.min
local shareKey, escape = Spring.GetKeyCode("h"), Spring.GetKeyCode("esc")
local noShare = Spring.GetModOptions().mo_noshare
local disabled
local gaia = Spring.GetGaiaTeamID()
local W, H, ROW, ROWS = 680, 396, 46, 5
local LEFT, RIGHT = 254, W-22
local resources = {
    {key="metal",  label="Metal",  y=288, tint={0.85,0.91,0.94,1}},
    {key="energy", label="Energy", y=186, tint={1,0.88,0.32,1}},
}
local sender, recipient, units, slider, nextFrame, nextRosterFrame
local teams, first, count = {}, 1, 0
win.title = "Share resources and units"

local function canShare()
    return not Spring.GetSpectatingState() and not Spring.IsReplay()
        and Spring.GetGameFrame() > 0 and not Spring.IsGameOver()
end

local function available(id)
    if id == sender or id == gaia then return false end
    local _,_,dead = Spring.GetTeamInfo(id,false)
    -- Dynamic alliances can be one-way. Offer only mutual allies.
    return not dead and Spring.AreTeamsAllied(sender,id) and Spring.AreTeamsAllied(id,sender)
        and (Spring.GetTeamRulesParam(id,"numActivePlayers") ~= 0 or Spring.IsCheatingEnabled())
end

local function reset()
    units, slider, win.pressed = nil, nil, nil
    for _,r in ipairs(resources) do r.amount = 0 end
    win.dirty = true
end

local function refreshLimits()
    for _,r in ipairs(resources) do
        local stock = floor(Spring.GetTeamResources(sender,r.key) or 0)
        local limit, hidden = stock, false
        if recipient then
            local current,capacity,_,_,_,threshold = Spring.GetTeamResources(recipient.id,r.key)
            -- Dynamic allies can have hidden storage. In that case the
            -- synced transfer gadget alone can determine the final cap.
            hidden = current == nil
            if not hidden then limit = min(stock, floor(capacity*threshold-current)) end
        end
        limit = max(0,limit)
        if stock ~= r.stock or limit ~= r.limit or hidden ~= r.hidden then
            r.hidden = hidden
            r.stock, r.limit, r.amount = stock, limit, min(r.amount,limit)
            win.dirty = true
        end
    end
end

local function layout()
    if #teams == 0 then win.resize(486,218) else win.resize(W,H) end
end

local function refreshTeams()
    local wasEmpty = #teams == 0
    disabled = noShare or not Spring.AreHelperAIsEnabled()
    local n, found = 0, false
    for _,id in ipairs(Spring.GetTeamList()) do
        if not disabled and available(id) then
            n = n+1
            if not teams[n] or teams[n].id ~= id then
                teams[n], win.dirty = teamInfo(id), true
            end
            if recipient and recipient.id == id then found = true end
        end
    end
    for i = #teams,n+1,-1 do teams[i],win.dirty = nil,true end
    first = min(first,max(1,n-ROWS+1))
    if not found and recipient then
        recipient = nil
        reset()
    end
    if win.visible and wasEmpty ~= (n == 0) then layout() end
end

local function show(on)
    reset()
    if on then
        sender,teams,first,recipient = Spring.GetMyTeamID(),{},1,nil
        count = Spring.GetSelectedUnitsCount()
        refreshTeams()
        recipient = teams[1]
        refreshLimits()
        nextFrame = Spring.GetGameFrame()+6
        nextRosterFrame = Spring.GetGameFrame()+30
        layout()
    end
    win.show(on)
end

local function canSend()
    return recipient and (resources[1].amount > 0 or resources[2].amount > 0 or units ~= nil)
end

local function send(stay)
    if not canShare() or sender ~= Spring.GetMyTeamID() then show(false) return end
    if not recipient or noShare or not Spring.AreHelperAIsEnabled() or not available(recipient.id) then
        refreshTeams()
        return
    end
    refreshLimits()
    if not canSend() then return end
    -- ShareResources sends the live selection. Never substitute newly selected units.
    if units then
        local selected = Spring.GetSelectedUnits()
        if #selected ~= #units then reset() return end
        for i,id in ipairs(units) do
            if selected[i] ~= id or Spring.GetUnitTeam(id) ~= sender then reset() return end
        end
    end
    for _,r in ipairs(resources) do
        if r.amount > 0 then Spring.ShareResources(recipient.id,r.key,r.amount) end
    end
    if units then Spring.ShareResources(recipient.id,"units") end
    if stay then reset() else show(false) end
end

function win.hit(x,y)
    if y >= 12 and y <= 46 then
        if x >= 16 and x <= 124 then return "cancel" end
        if canSend() then
            if x >= 416 and x <= 544 then return "stay" end
            if x >= 552 and x <= W-16 then return "send" end
        end
    end
    if x >= 10 and x <= 222 and y <= 314 and y > 314-ROWS*ROW then
        return teams[first+floor((314-y)/ROW)]
    end
    if not recipient or x < LEFT-6 or x > RIGHT+6 then return end
    if y >= 74 and y <= 118 and count > 0 then return "units" end
    for _,r in ipairs(resources) do
        if r.limit > 0 then
            if math.abs(y-r.y) <= 12 then return r end
            if y >= r.y-43 and y <= r.y-16 then
                local index = min(4,max(0,floor((x-LEFT)*5/(RIGHT-LEFT))))
                return r.key..index
            end
        end
    end
end

local function drawRoster()
    color(0.065,0.081,0.09,1)
    rect(1,58,231,H-43)
    text("Allies",17,334,17,nil,ui.muted)
    local total = #teams
    if total > ROWS then
        text(first.." - "..(first+ROWS-1).." / "..total,215,334,15,"rxn",ui.muted)
        local y = 314-(first-1)*ROWS*ROW/total
        color(0.42,0.46,0.48,1)
        rect(225,y-ROWS*ROWS*ROW/total,228,y)
    end
    for i = first,min(total,first+ROWS-1) do
        local t = teams[i]
        local cy = 314-ROW*(i-first+0.5)
        local active = recipient and t.id == recipient.id
        if active then color(0.27,0.23,0.17,1)
        elseif win.hover == t then color(0.2,0.23,0.24,1)
        else color(0.11,0.13,0.14,1) end
        rect(10,cy-21,222,cy+21)
        color(t.color)
        rect(10,cy-21,14,cy+21)
        color(1,1,1,1)
        ui.IconRect(t.icon,23,cy-13,49,cy+13)
        text(t.name,58,cy,18,nil,active and ui.accent or ui.text,129)
        text(t.id,211,cy,15,"rxn",ui.muted)
    end
end

local function drawResource(r)
    local y = r.y
    local x = LEFT + (RIGHT-LEFT)*r.amount/max(1,r.limit)
    color(1,1,1,1)
    ui.IconRect("LuaUI/Images/"..r.key..".png",LEFT-6,y+11,LEFT+28,y+45)
    text(r.label,LEFT+29,y+28,19)
    text(r.stock.." stored",LEFT+112,y+28,15,nil,ui.muted)
    local amount = r.hidden and "Up to "..r.amount or r.amount.." / "..r.limit
    text(amount,RIGHT,y+28,19,"rxn",r.tint)
    color(0.26,0.31,0.33,1)
    rect(LEFT,y-3,RIGHT,y+3)
    color(r.tint)
    rect(LEFT,y-3,x,y+3)
    if r.limit > 0 then
        color(0.03,0.04,0.05,1)
        rect(x-5,y-10,x+5,y+10)
        color((slider == r or win.hover == r) and ui.text or ui.accent)
        rect(x-4,y-9,x+4,y+9)
    end
    local pitch = (RIGHT-LEFT)/5
    for i=0,4 do
        local left = LEFT+i*pitch
        local hot = win.hover == r.key..i
        color(hot and 0.28 or 0.15,hot and 0.25 or 0.18,hot and 0.20 or 0.20,1)
        rect(left+1,y-43,left+pitch-1,y-16)
        text(i == 4 and "Max" or (25*i).."%",left+pitch/2,y-29,15,"cxn",hot and ui.accent or ui.muted)
    end
end

function win.paint()
    ui.BeginText()
    text("H",win.width-60,win.height-21,16,"rxn",ui.muted)
    if #teams == 0 then
        text(disabled and "Sharing disabled" or "No allies available",win.width/2,134,24,"cxn",ui.accent)
        text(disabled and "This match does not allow unit or resource transfers." or "You can only share with active allied teams.",
            win.width/2,101,17,"cxn",ui.muted)
    elseif not recipient then
        drawRoster()
        text("Select an ally",(LEFT+RIGHT)/2,208,20,"cxn",ui.muted)
    else
        drawRoster()
        for _,r in ipairs(resources) do drawResource(r) end
        color(units and 0.29 or 0.14,units and 0.25 or 0.16,units and 0.18 or 0.18,1)
        rect(LEFT,74,RIGHT,118)
        color((units or win.hover == "units") and ui.accent or ui.muted)
        rect(LEFT+13,87,LEFT+31,105)
        color(0.10,0.12,0.13,1)
        if units then
            gl.PushMatrix()
            gl.Translate(LEFT+21,94,0)
            gl.Rotate(45,0,0,1)
            rect(-3,-2,7,0)
            rect(-3,-2,-1,4)
            gl.PopMatrix()
        else
            rect(LEFT+15,89,LEFT+29,103)
        end
        text("Send selected units",LEFT+43,96,17,nil,units and ui.accent or ui.muted)
        text(count,RIGHT-14,96,18,"rxn",units and ui.accent or ui.text)
        win.button("stay","Send & stay",416,544,false,not canSend())
        win.button("send","Send",552,W-16,true,not canSend())
        -- The recipient remains visible even when scrolled off the roster.
        text("To  #"..recipient.id.."   "..recipient.name,141,29,16,nil,ui.accent,260)
    end
    win.button("cancel",#teams == 0 and "Close" or "Cancel",16,124)
    ui.EndText()
end

function widget:Initialize() win.show(false) end
function widget:Shutdown() ui.Release(win.cache) end
function widget:GameOver() show(false) end

function widget:ViewResize()
    if win.visible then layout() end
end

function widget:KeyPress(key,mods,repeated)
    if key ~= shareKey and (key ~= escape or not win.visible) then return false end
    if Spring.IsUserWriting() then return false end
    if not repeated then
        show(key == shareKey and not win.visible and canShare() and not Spring.IsGUIHidden())
    end
    return true
end

function widget:SelectionChanged(selected)
    if not win.visible then return end
    if units then win.pressed = nil end
    units,count,win.dirty = nil,#selected,true
end

function widget:DrawScreen()
    if not canShare() or Spring.GetMyTeamID() ~= sender then show(false) return end
    local frame = Spring.GetGameFrame()
    if frame >= nextRosterFrame then
        refreshTeams()
        nextRosterFrame = frame+30
    end
    if frame >= nextFrame then
        refreshLimits()
        nextFrame = frame+6
    end
    win.draw()
end

function widget:IsAbove(x,y) return win.contains(x,y) end

function widget:MouseWheel(up)
    if not win.contains(Spring.GetMouseState()) then return false end
    first = max(1,min(#teams-ROWS+1,first+(up and -1 or 1)))
    win.dirty = true
    return true
end

local function adjust(x)
    slider.amount = floor(slider.limit*max(0,min(1,(x-LEFT)/(RIGHT-LEFT)))+0.5)
    win.dirty = true
end

function widget:MousePress(x,y,button)
    if not win.press(x,y,button) then return false end
    if button == 1 and type(win.pressed) == "table" and win.pressed.key then
        slider = win.pressed
        adjust(win.coords(x,y))
    end
    return true
end

function widget:MouseMove(x,y)
    if slider then adjust(win.coords(x,y)) else win.position:Move(x,y) end
end

function widget:MouseRelease(x,y,button)
    local action = win.release(x,y,button)
    if button == 1 then slider = nil end
    if action == "close" or action == "cancel" then show(false)
    elseif action == "send" or action == "stay" then send(action == "stay")
    elseif action == "units" then
        if units then units = nil else units = Spring.GetSelectedUnits() end
    elseif type(action) == "table" and action.id and (not recipient or recipient.id ~= action.id) then
        reset()
        recipient = action
        refreshLimits()
    elseif type(action) == "string" then
        for _,r in ipairs(resources) do
            if action:sub(1,-2) == r.key then r.amount = floor(r.limit*tonumber(action:sub(-1))/4) end
        end
    end
    win.dirty = true
    return -1
end
