function widget:GetInfo()
    return {
        name = "Game info",
        desc = "Map, game rules and lobby options (I)",
        author = "Floris, TechA contributors",
        layer = -100009,
        enabled = true,
    }
end

local win = VFS.Include("LuaUI/Widgets/Include/MatchWindow.lua")
local ui, text = win.ui, win.text
local color, rect = gl.Color, gl.Rect
local floor, min, max = math.floor, math.min, math.max
local infoKey, escape = Spring.GetKeyCode("i"), Spring.GetKeyCode("esc")
local W, H = 592, 452
local TOP, ROW, ROWS = 334, 24, 11
local BOTTOM = TOP - ROWS * ROW
local tabs = {"Map", "Game Rules", "Mod Options"}
local tab, first, dragOffset = 1, 1
local pages, mapStats, gameTitle, description
local fogOfWar = Spring.GetModOptions().mo_fogofwar
local previewRect
win.title = "Game info"

local function number(n)
    -- Lobby values may arrive as floats such as 1.89999998.
    if n == floor(n) then return tostring(n) end
    return (string.format("%.4f", n):gsub("%.?0+$", ""))
end

local units = {minspeed = "x", maxspeed = "x", mo_comtranslock = " min"}

local function optionValue(def, value)
    if value == nil then return "-" end
    local raw = tostring(value)
    if def.type == "bool" or def.key == "expscaleenabled" then
        if raw == "true" or raw == "1" then return "On" end
        if raw == "false" or raw == "0" then return "Off" end
    elseif def.type == "number" and tonumber(raw) then
        return number(tonumber(raw)) .. (units[def.key:lower()] or "")
    elseif def.type == "list" then
        if def.key == "deathmode" then
            if raw == "com" then return "Kill enemy commanders" end
            if raw == "own_com" then return "Resign on commander loss" end
        end
        for _, item in ipairs(def.items) do
            if raw == item.key then return item.name end
        end
    end
    return raw
end

local function readOptions()
    local rules, options, values = {}, {}, {}
    for key, value in pairs(Spring.GetModOptions()) do
        values[key:lower()] = value
    end
    -- Recoil defaults to 0 when the launch script omits the lobby option.
    if values.disablemapdamage == nil then values.disablemapdamage = "0" end
    local labels = {
        deathmode = "Victory condition",
        maxunits = "Requested unit limit",
        mo_enemycomcount = "Enemy commander count",
        mo_nanoframedecay = "Disable nanoframe decay",
        mo_comtranslock = "Commander transport lock",
        mo_preventdraw = "Prevent draws on commander loss",
        expscaleenabled = "Experience scaling",
    }
    local rulesKeys = {deathmode = true, startmetal = true, startenergy = true}
    local starts = {[0] = "Fixed", "Random", "Choose in game", "Choose in lobby"}
    rules[1] = {label = "Start positions", current = starts[Game.startPosType] or "-", default = "-"}
    for _, file in ipairs({"modoptions.lua", "engineoptions.lua"}) do
        for _, def in ipairs(VFS.Include(file)) do
            if def.type ~= "section" then
                local key = def.key:lower()
                local rows = (rulesKeys[key] or file == "engineoptions.lua") and rules or options
                local current = optionValue(def, values[key])
                local default = optionValue(def, def.def)
                rows[#rows+1] = {
                    label = labels[key] or def.name, current = current, default = default,
                    changed = values[key] ~= nil and current ~= default,
                }
                values[key] = nil
            end
        end
    end
    -- Ignore obsolete host settings in saved launch scripts.
    values.mo_terraforming = nil
    -- Keep additional host settings visible, without guessing their defaults.
    for key, value in pairs(values) do
        local label, current = key, tostring(value)
        if key == "relayhoststartpostype" then
            label, current = "Host start positions", starts[tonumber(value)] or current
        end
        options[#options+1] = {label = label, current = current, default = "-"}
    end
    table.sort(options, function(a,b) return a.label:lower() < b.label:lower() end)
    pages = {[2] = rules, [3] = options}
end

local function prepare()
    readOptions()
    gameTitle = Game.gameName
    if Game.gameMutator ~= "" then gameTitle = gameTitle.." ("..Game.gameMutator..")" end
    if Game.gameVersion ~= "" and Game.gameVersion ~= "$VERSION" then
        gameTitle = gameTitle.." "..Game.gameVersion
    end
    local wind = number(Game.windMin)
    if Game.windMin ~= Game.windMax then wind = wind.." - "..number(Game.windMax) end
    mapStats = {
        {"Wind speed", wind},
        {"Tidal strength", number(Game.tidal)},
        {"Extractor radius", number(Game.extractorRadius)},
        {"Gravity", number(Game.gravity)},
        {"Terrain deformation", Game.mapDamage and "On" or "Off"},
        {"Water damage", number(Game.waterDamage)},
    }
    description = {}
    if Game.mapDescription ~= Game.mapName then
        local line = ""
        for word in Game.mapDescription:gmatch("%S+") do
            local nextLine = line == "" and word or line.." "..word
            if #description == 0 and line ~= "" and ui.Width(nextLine,16) > W-32 then
                description[1], line = line, word
            else
                line = nextLine
            end
        end
        if line ~= "" then description[#description+1] = line end
    end
end

local function toggle(on)
    if on == nil then on = not win.visible end
    if win.visible == on then return end
    if on then
        for _, name in ipairs({"options", "keybinds", "changelog", "commands", "teamstats"}) do
            if WG[name] and WG[name].toggle then WG[name].toggle(false) end
        end
        if not pages then prepare() end
        win.resize(W,H)
    end
    dragOffset = nil
    win.show(on)
end

local function drawMap()
    text(Game.mapName,16,345,21,nil,ui.accent,W-132)
    text(Game.mapX.." x "..Game.mapY,W-16,345,19,"rxn")
    for i, line in ipairs(description) do text(line,16,341-20*i,16,nil,ui.muted,W-32) end
    local top = 322-20*#description
    local side = top-BOTTOM
    local scale = (side-2)/max(Game.mapSizeX, Game.mapSizeZ)
    local halfW, halfH = Game.mapSizeX*scale/2, Game.mapSizeZ*scale/2
    local cx, cy = 16+side/2, BOTTOM+side/2
    color(0.04,0.05,0.06,1)
    rect(16,BOTTOM,16+side,top)
    color(1,1,1,1)
    if fogOfWar then
        previewRect = {cx-halfW,cy-halfH,cx+halfW,cy+halfH}
    else
        ui.IconRect("$minimap",cx-halfW,cy-halfH,cx+halfW,cy+halfH)
    end
    local left, step = 38+side, side/#mapStats
    for i, stat in ipairs(mapStats) do
        local y = top-step*(i-0.5)
        if i > 1 then
            color(0.16,0.19,0.20,1)
            rect(left,y+step/2,W-16,y+step/2+1)
        end
        text(stat[1],left,y,17,nil,ui.muted)
        text(stat[2],W-16,y,17,"rxn")
    end
    text("Engine  "..Engine.version,16,29,16,nil,ui.muted,W-160)
end

local function scrollbar()
    local count = #pages[tab]
    local height = max(20,(TOP-BOTTOM)*ROWS/count)
    local travel = TOP-BOTTOM-height
    return TOP-travel*(first-1)/(count-ROWS), height, travel
end

local function drawOptions()
    local rows = pages[tab]
    text("Setting",20,352,16,nil,ui.muted)
    text("Default",371,352,16,"rxn",ui.muted)
    text("Current",W-28,352,16,"rxn",ui.muted)
    for i = first,min(#rows,first+ROWS-1) do
        local row = rows[i]
        local top = TOP-(i-first)*ROW
        local y = top-ROW/2
        if row.changed then
            color(0.19,0.17,0.14,1)
            rect(10,top-ROW,W-20,top)
            color(ui.accent)
            rect(10,top-ROW,13,top)
        elseif (i-first)%2 == 0 then
            color(0.11,0.13,0.14,1)
            rect(10,top-ROW,W-20,top)
        end
        local defaultWidth = min(175,max(85,ui.Width(row.default,16)))
        text(row.label,20,y,16,nil,ui.text,340-defaultWidth)
        text(row.default,371,y,16,"rxn",ui.muted,defaultWidth)
        text(row.current,W-28,y,16,"rxn",row.changed and ui.accent or ui.text,182)
    end
    if #rows > ROWS then
        local top, height = scrollbar()
        color(0.16,0.18,0.20,1)
        rect(W-14,BOTTOM,W-9,TOP)
        color((dragOffset or win.hover == "scroll") and ui.accent or ui.muted)
        rect(W-14,top-height,W-9,top)
    end
    local teamLimit = tab == 2 and Spring.GetTeamMaxUnits(Spring.GetMyTeamID())
    if teamLimit then
        text("Team unit limit  "..teamLimit,16,29,16,nil,ui.muted)
    else
        text("Gold marks changes from defaults",16,29,16,nil,ui.muted)
    end
end

function win.paint()
    ui.BeginText()
    text(gameTitle,W-58,H-21,16,"rxn",ui.muted,W-184)
    for i, name in ipairs(tabs) do
        local left, right = 1+floor((i-1)*(W-2)/3), 1+floor(i*(W-2)/3)
        if tab == i then color(0.21,0.20,0.17,1)
        elseif win.hover == i then color(0.18,0.20,0.21,1)
        else color(0.11,0.13,0.14,1) end
        rect(left,371,right,409)
        if tab == i then
            color(ui.accent)
            rect(left,371,right,373)
        end
        text(name,(left+right)/2,390,17,"cxn",tab == i and ui.accent or ui.text)
    end
    if tab == 1 then drawMap() else drawOptions() end
    win.button("dismiss","Close",W-124,W-16)
    ui.EndText()
end

function win.hit(x,y)
    if y >= 371 and y <= 409 then return min(3,1+floor(x*3/W)) end
    if y >= 12 and y <= 46 and x >= W-124 and x <= W-16 then return "dismiss" end
    if x >= W-20 and y >= BOTTOM and y <= TOP and tab ~= 1 and #pages[tab] > ROWS then
        return "scroll"
    end
end

local function scrollTo(index)
    index = max(1,min(index,#pages[tab]-ROWS+1))
    if first ~= index then first,win.dirty = index,true end
end

local function scrollDrag(y)
    local _,_,travel = scrollbar()
    scrollTo(1+floor((TOP-y-dragOffset)*(#pages[tab]-ROWS)/travel+0.5))
end

function widget:Initialize()
    win.show(false)
    WG.gameinfo = {toggle = toggle}
    widgetHandler:AddAction("customgameinfo", function() toggle() return true end, nil, "t")
end

function widget:Shutdown()
    WG.gameinfo = nil
    widgetHandler:RemoveAction("customgameinfo")
    ui.Release(win.cache)
end

function widget:ViewResize()
    if win.visible then win.resize(W,H) end
end

function widget:KeyPress(key,mods,repeated)
    if key ~= infoKey and (key ~= escape or not win.visible) then return false end
    if Spring.IsUserWriting() or Spring.IsGUIHidden() then return false end
    if key == infoKey and (mods.alt or mods.ctrl or mods.meta or mods.shift) then return false end
    if not repeated then toggle(key == infoKey and not win.visible) end
    return true
end

function widget:DrawScreen()
    win.draw()
    -- Draw outside the cached panel so a perspective change cannot keep a
    -- full-view overview on screen while the player is following a team.
    if not previewRect or tab ~= 1 or not win.visible or Spring.IsGUIHidden() then return end
    local pos = win.position
    local spec, full = Spring.GetSpectatingState()
    gl.PushMatrix()
    gl.Translate(pos.left + pos.x, pos.bottom + pos.y, 0)
    gl.Scale(win.scale, win.scale, 1)
    color(1,1,1,1)
    local showMap = (spec and full) or (WG.Fog and WG.Fog.IsMapExplored())
    ui.IconRect(showMap and "$minimap" or "$pub:taFogOverview", unpack(previewRect))
    gl.PopMatrix()
end
function widget:IsAbove(x,y) return win.contains(x,y) end

function widget:MouseWheel(up)
    if not win.contains(Spring.GetMouseState()) then return false end
    if tab ~= 1 then scrollTo(first+(up and -3 or 3)) end
    return true
end

function widget:MousePress(x,y,button)
    if not win.press(x,y,button) then return false end
    if button == 1 and win.pressed == "scroll" then
        local _,sy = win.coords(x,y)
        local top,height = scrollbar()
        dragOffset = (sy <= top and sy >= top-height) and top-sy or height/2
        scrollDrag(sy)
        win.dirty = true
    end
    return true
end

function widget:MouseMove(x,y)
    if dragOffset then
        local _,sy = win.coords(x,y)
        scrollDrag(sy)
    else
        win.position:Move(x,y)
    end
end

function widget:MouseRelease(x,y,button)
    local action = win.release(x,y,button)
    if button == 1 and dragOffset then dragOffset,win.dirty = nil,true end
    if action == "close" or action == "dismiss" then
        toggle(false)
    elseif type(action) == "number" and tab ~= action then
        tab,first,win.dirty = action,1,true
    end
    return -1
end
