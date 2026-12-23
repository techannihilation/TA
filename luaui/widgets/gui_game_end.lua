function widget:GetInfo()
    return {
        name = "Match Results",
        desc = "Show the outcome, team statistics and awards at the end of a game",
        author = "TechA contributors",
        license = "GNU GPL v2 or later",
        layer = -100011,
        enabled = true,
    }
end

local win = VFS.Include("LuaUI/Widgets/Include/MatchWindow.lua")
local teamInfo = VFS.Include("LuaUI/Widgets/Include/MatchTeam.lua")
local ui, text = win.ui, win.text
local color, rect, vertex = gl.Color, gl.Rect, gl.Vertex
local min, max, floor = math.min, math.max, math.floor
local escape = Spring.GetKeyCode("esc")
local W, BANNER, ROW, ROWS = 816, 128, 34, 8
local artwork = "bitmaps/loadpictures/arm_commander.jpg"
local columns = {
    {"Built", "unitsProduced", 298}, {"Lost", "unitsDied", 368}, {"Kills", "unitsKilled", 436},
    {"Damage dealt", "damageDealt", 571}, {"Metal made", "metalProduced", 678}, {"Energy made", "energyProduced", 795},
}
local teams, order, prizes, mentions = {}, {}, {}, {}
local first, ranks, localAlly = 1, 0
local titleFont, outcome, accent, winners, duration, remaining
win.title = "Match results"

local function clock(seconds)
    local m, s = floor(seconds/60), floor(seconds%60)
    if m < 60 then return string.format("%02d:%02d",m,s) end
    return string.format("%d:%02d:%02d",floor(m/60),m%60,s)
end

local function number(n)
    if n >= 1e9 then return string.format("%.2fB",n/1e9) end
    if n >= 1e6 then return string.format("%.2fM",n/1e6) end
    if n >= 1e5 then return string.format("%.1fk",n/1e3) end
    return tostring(floor(n))
end

local function rememberTeams()
    local gaia = Spring.GetGaiaTeamID()
    for _,id in ipairs(Spring.GetTeamList()) do
        if id ~= gaia then teams[id] = teamInfo(id) end
    end
    if not Spring.GetSpectatingState() and not Spring.IsReplay() then
        localAlly = Spring.GetMyAllyTeamID()
    end
end

local function layout()
    local awardHeight = ranks > 0 and 74+(ranks-1)*21 or 0
    local extraHeight = #mentions > 0 and 44 or 0
    win.resize(W,43+BANNER+34+min(ROWS,#order)*ROW+12+awardHeight+extraHeight+58)
end

-- LuaRules may deliver the awards before or after LuaUI receives GameOver.
local function receiveAwards(data)
    prizes, mentions, ranks = {}, {}, 0
    local function prize(list,icon,label,ratio)
        if not teams[list[1][1]] then return end
        local p = {icon = "LuaRules/Images/"..icon..".png", label = label}
        for _,entry in ipairs(list) do
            local t = teams[entry[1]]
            if t then
                local score = ratio and string.format("%.2f",entry[2]) or number(entry[2])
                p[#p+1] = {name=t.name,score=score}
            end
        end
        prizes[#prizes+1] = p
        ranks = max(ranks,#p)
    end
    local function mention(entry,label,value)
        if not teams[entry[1]] then return end
        mentions[#mentions+1] = {name=teams[entry[1]].name,label=label,value=value}
    end
    prize(data.economy,"fuscup","Economy destroyed")
    prize(data.combat,"bullcup","Forces destroyed")
    prize(data.efficiency,"comwreath","Resource efficiency",true)
    if teams[data.cow] then
        mention({data.cow},"Won all three awards","")
    else
        mention(data.production,"Most resources",number(data.production[2]))
        mention(data.damage,"Most damage taken",number(data.damage[2]))
        mention(data.sleep,"Longest kill gap",clock(data.sleep[2]))
    end
    if win.visible then layout() end
end

local function cancelExit()
    if WG.autoquit then WG.autoquit.cancel() end
end

local function toggle(on)
    if on == nil then on = not win.visible end
    if on == win.visible then return end
    if on then
        Spring.SendCommands("endgraph 0")
        layout()
    else
        cancelExit()
    end
    win.show(on)
end

function widget:Initialize()
    win.show(false)
    rememberTeams()
    widgetHandler:RegisterGlobal("MatchAwards",receiveAwards)
end

function widget:GameStart()
    rememberTeams()
end

function widget:PlayerChanged(playerID)
    if playerID == Spring.GetMyPlayerID() and not Spring.GetSpectatingState() and not Spring.IsReplay() then
        localAlly = Spring.GetMyAllyTeamID()
    end
end

local function winnerLabel(names)
    if #names == 0 then return "No winner" end
    if #names == 1 then return "Winner   "..names[1] end
    for n = #names,1,-1 do
        local more = n < #names and "  +"..(#names-n) or ""
        local label = "Winners   "..table.concat(names,", ",1,n)..more
        if ui.Width(label,19) <= 418 then return label end
    end
    return #names.." winners"
end

function widget:GameOver(winningAllyTeams)
    local won, names = {}, {}
    for _,ally in ipairs(winningAllyTeams) do won[ally] = true end
    if #winningAllyTeams == 0 then
        outcome, accent = "UNDECIDED", ui.accent
    elseif not localAlly then
        outcome, accent = "GAME OVER", ui.accent
    elseif won[localAlly] then
        outcome, accent = "VICTORY", ui.accent
    else
        outcome, accent = "DEFEAT", ui.red
    end
    duration = clock(Spring.GetGameSeconds())
    order = {}
    for id,t in pairs(teams) do
        local n = Spring.GetTeamStatsHistory(id)
        local stats = n and n > 0 and Spring.GetTeamStatsHistory(id,n,n)[1]
        t.winner = won[t.ally]
        t.stats = {}
        for i,col in ipairs(columns) do
            t.stats[i] = stats and number(stats[col[2]]) or "-"
        end
        order[#order+1] = t
    end
    table.sort(order,function(a,b)
        if a.winner ~= b.winner then return a.winner == true end
        if a.ally ~= b.ally then return a.ally < b.ally end
        return a.id < b.id
    end)
    for _,t in ipairs(order) do
        if t.winner then names[#names+1] = t.name end
    end
    winners = winnerLabel(names)
    titleFont = gl.LoadFont("LuaUI/Fonts/microgrammadbold.ttf",52,3,8)
    WG.matchResults = {toggle = toggle}
    toggle(true)
end

function widget:Shutdown()
    if outcome then Spring.SendCommands("endgraph 1") end
    if titleFont then gl.DeleteFont(titleFont) end
    ui.Release(win.cache)
    widgetHandler:DeregisterGlobal("MatchAwards")
    WG.matchResults = nil
end

local function shade(y,top)
    color(0.03,0.05,0.07,0.97)
    vertex(1,y)
    color(0.03,0.05,0.07,0)
    vertex(W*0.68,y)
    vertex(W*0.68,top)
    color(0.03,0.05,0.07,0.97)
    vertex(1,top)
end

local function drawBanner(y,top)
    color(1,1,1,1)
    if gl.Texture(artwork) then
        -- Crop the upper strip of the same 16:9 art as the loading screen.
        gl.TexRect(1,y,W-1,top,0,BANNER*16/(9*(W-2)),1,0)
        gl.Texture(false)
    end
    gl.BeginEnd(GL.QUADS,shade,y,top)
    color(accent)
    rect(1,y,W-1,y+2)
    if titleFont then
        titleFont:Begin(true)
        titleFont:SetTextColor(accent)
        titleFont:SetOutlineColor(0,0,0,1)
        titleFont:Print(outcome,22,y+78,34,"vo")
        titleFont:End()
    else
        text(outcome,22,y+78,40,nil,accent)
    end
end

local function drawTeams(y)
    text("Team",20,y-17,16,nil,ui.muted)
    for _,col in ipairs(columns) do text(col[1],col[3],y-17,16,"rxn",ui.muted) end
    y = y-34
    for i=first,min(#order,first+ROWS-1) do
        local t = order[i]
        local cy = y-ROW/2
        if t.winner then color(0.205,0.187,0.148,1)
        elseif i%2 == 0 then color(0.123,0.15,0.16,1)
        else color(0.102,0.122,0.13,1) end
        rect(1,y-ROW+1,W-1,y)
        color(t.color)
        rect(8,y-ROW+4,12,y-4)
        color(1,1,1,1)
        ui.IconRect(t.icon,19,cy-11,41,cy+11)
        text(t.name,50,cy,17,nil,t.winner and ui.accent or ui.text,175)
        for j,col in ipairs(columns) do
            text(t.stats[j],col[3],cy,17,"rxn",j == 6 and ui.accent or ui.text)
        end
        y = y-ROW
    end
    if #order > ROWS then
        local pos = y+ROWS*ROW-(first-1)*ROWS*ROW/#order
        color(0.5,0.52,0.54,1)
        rect(W-6,pos-ROWS*ROWS*ROW/#order,W-2,pos)
    end
    return y
end

local function drawAwards(y)
    for i,p in ipairs(prizes) do
        local width = (W-24)/#prizes
        local x = 12+(i-1)*width
        color(0.135,0.16,0.17,1)
        rect(x+3,y-68-(ranks-1)*21,x+width-3,y)
        color(1,1,1,1)
        ui.IconRect(p.icon,x+10,y-57,x+58,y-9)
        text(p.label,x+65,y-19,16,nil,ui.accent)
        for rank,entry in ipairs(p) do
            local cy = y-46-(rank-1)*21
            local tint = rank == 1 and ui.text or ui.muted
            if rank > 1 then text(rank..".",x+44,cy,15,nil,tint) end
            text(entry.name,x+65,cy,16,nil,tint,width-160)
            text(entry.score,x+width-16,cy,16,"rxn",tint)
        end
    end
    for i,m in ipairs(mentions) do
        local width = (W-24)/#mentions
        local x = 12+(i-1)*width
        local right = x+width-12
        if m.value == "" then
            color(1,1,1,1)
            ui.IconRect("LuaRules/Images/cow.png",x+4,63,x+43,102)
            x = x+40
        end
        local left = x+9
        local nameRight = right-ui.Width(m.value,16)-12
        if #mentions == 3 then
            text(m.label,left,94,15,nil,ui.muted)
            text(m.name,left,75,16,nil,ui.text,nameRight-left)
            text(m.value,right,75,16,"rxn",ui.text)
        else
            text(m.label,left,83,15,nil,ui.muted)
            text(m.name,nameRight,83,16,"rxn",ui.text,nameRight-left-ui.Width(m.label,15)-10)
            text(m.value,right,83,16,"rxn",ui.text)
        end
    end
end

function win.paint()
    local top = win.height-43
    drawBanner(top-BANNER,top)
    ui.BeginText()
    text(Game.mapName,W-142,top+22,16,"rxn",ui.muted,W-300)
    text(duration,W-60,top+22,17,"rxn",ui.accent)
    text(winners,24,top-BANNER+30,19,nil,ui.text,418)
    local y = drawTeams(top-BANNER)
    drawAwards(y-9)
    if remaining then
        text("Autoquit in "..remaining.."s     Move mouse to stay",17,29,16,nil,ui.muted)
    end
    win.button("map","View map",414,534)
    win.button("graphs","Show graphs",542,674)
    win.button("quit","Quit",682,W-16,true)
    ui.EndText()
end

function win.hit(x,y)
    if y < 12 or y > 46 then return end
    if x >= 414 and x <= 534 then return "map" end
    if x >= 542 and x <= 674 then return "graphs" end
    if x >= 682 and x <= W-16 then return "quit" end
end

function widget:DrawScreen()
    local seconds = WG.autoquit and WG.autoquit.remaining()
    if remaining ~= seconds then remaining, win.dirty = seconds, true end
    win.draw()
end

function widget:ViewResize()
    if win.visible then layout() end
end

function widget:KeyPress(key)
    if win.visible and key == escape and not Spring.IsUserWriting() then
        toggle(false)
        return true
    end
    return false
end

function widget:IsAbove(x,y) return win.contains(x,y) end

function widget:MousePress(x,y,button)
    if not win.press(x,y,button) then return false end
    cancelExit()
    return true
end

function widget:MouseMove(x,y)
    win.position:Move(x,y)
end

function widget:MouseRelease(x,y,button)
    local action = win.release(x,y,button)
    if action == "graphs" then toggle(false) Spring.SendCommands("endgraph 1")
    elseif action == "quit" then Spring.SendCommands("quitforce")
    elseif action == "map" or action == "close" then toggle(false) end
    return -1
end

function widget:MouseWheel(up)
    if not win.contains(Spring.GetMouseState()) then return false end
    cancelExit()
    first = max(1,min(#order-ROWS+1,first+(up and -1 or 1)))
    win.dirty = true
    return true
end
