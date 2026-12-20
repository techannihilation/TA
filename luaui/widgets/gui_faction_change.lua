function widget:GetInfo()
    return {
        name = "Faction Change",
        desc = "Choose a faction before deployment",
        author = "Niobium, TechA contributors",
        license = "GNU GPL v2",
        layer = -100,
        enabled = true,
    }
end

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local factions = {
    {name="ARM",   id=UnitDefNames.armcom.id},
    {name="CORE",  id=UnitDefNames.corcom.id},
    {name="TLL",   id=UnitDefNames.tllcom.id},
    {name="TALON", id=UnitDefNames.talon_com.id},
    {name="GOK",   id=UnitDefNames.gok_com.id},
    {name="RUMAD", id=UnitDefNames.rumad_com.id},
}
local byCommander = {}
for _, faction in ipairs(factions) do
    faction.icon = "LuaUI/Images/" .. faction.name:lower() .. ".png"
    byCommander[faction.id] = faction
end

local team = Spring.GetMyTeamID()
local teams = Spring.GetTeamList()
local selected = Spring.GetTeamRulesParam(team, "startUnit")
local cache, drag = {}, ui.WindowDrag()
local color, rect = gl.Color, gl.Rect
local floor = math.floor
local scale, pitch, pad, band, left, bottom, width, height
local dirty = true

function widget:ViewResize()
    local w, h = widgetHandler:GetViewSizes()
    scale = ui.Scale(w, h)
    pitch = math.max(1, floor(34*scale + 0.5))
    pad, band = floor(4*scale + 0.5), floor(20*scale + 0.5)
    width, height = #factions*pitch + 2*pad, band + pitch + pad
    left, bottom = w-width, floor(0.63*h)
    drag:SetBounds(w, h, left, bottom, w, bottom+height)
    dirty = true
end

function widget:Initialize()
    if Spring.GetSpectatingState() or Spring.GetGameFrame() > 0
        or Spring.GetTeamRulesParam(team, "isNewbie") == 1 then
        widgetHandler:RemoveWidget()
        return
    end
    self:ViewResize()
end

local function groundIcon(x, y, z, r)
    gl.TexCoord(0, 0) gl.Vertex(x-r, y, z-r)
    gl.TexCoord(1, 0) gl.Vertex(x+r, y, z-r)
    gl.TexCoord(1, 1) gl.Vertex(x+r, y, z+r)
    gl.TexCoord(0, 1) gl.Vertex(x-r, y, z+r)
end

function widget:DrawWorld()
    color(1, 1, 1, 0.5)
    gl.DepthTest(false)
    for _, id in ipairs(teams) do
        local x, _, z = Spring.GetTeamStartPosition(id)
        if x and x > 0 then
            local faction = byCommander[Spring.GetTeamRulesParam(id, "startUnit")]
            if faction then
                gl.Texture(faction.icon)
                gl.BeginEnd(GL.QUADS, groundIcon, x, Spring.GetGroundHeight(x,z), z,
                    faction == factions[1] and 80 or 64)
            end
        end
    end
    gl.Texture(false)
    color(1, 1, 1, 1)
end

local function paint()
    ui.Panel(0, 0, width, height)
    local y = height - band/2
    color(ui.accent)
    rect(0, height-math.max(1, floor(scale)), 34*scale, height)
    ui.Text("SELECT FACTION", 2*pad, y, 11.5*scale, "v")
    color(0.78, 0.83, 0.85, 0.24)
    rect(96*scale, floor(y), width-2*pad, floor(y)+1)
    local inset = math.max(1, floor(scale*0.6))
    for i, side in ipairs(factions) do
        local x = pad + (i-1)*pitch
        local cx = x+pitch/2
        local active = selected == side.id
        ui.Button(x+inset, pad, x+pitch-inset, pad+pitch, active, false)
        ui.IconRect(side.icon, cx-pitch*0.31, pad+pitch*0.32, cx+pitch*0.31, pad+pitch*0.94)
        color(active and ui.accent or ui.text)
        ui.Text(side.name, cx, pad+pitch*0.19, 9.5*scale, "cv")
    end
    color(1, 1, 1, 1)
end

local function tile(x, y)
    y = y-bottom-drag.y-pad
    if y < 0 or y >= pitch then return end
    local i = floor((x-left-drag.x-pad)/pitch)+1
    if factions[i] then return i end
end

function widget:DrawScreen()
    if Spring.GetSpectatingState() then
        widgetHandler:RemoveWidget()
        return
    end
    if Spring.IsGUIHidden() then return end
    if dirty then
        for _, side in ipairs(factions) do gl.Texture(side.icon) end
        gl.Texture(false)
        ui.Cache(cache, paint, 0, 0, width, height)
        dirty = false
    end
    gl.PushMatrix()
    gl.Translate(left+drag.x, bottom+drag.y, 0)
    ui.DrawCached(cache)
    local i = tile(Spring.GetMouseState())
    if i then
        local x = pad + (i-1)*pitch
        color(1, 0.84, 0.54, 0.14)
        rect(x, pad, x+pitch, pad+pitch)
        color(ui.accent)
        rect(x, pad+pitch-scale, x+pitch, pad+pitch)
        color(1, 1, 1, 1)
    end
    gl.PopMatrix()
end

function widget:IsAbove(x, y)
    return drag:Contains(x, y)
end

function widget:MousePress(x, y, button)
    if not self:IsAbove(x,y) or Spring.GetSpectatingState() then return false end
    if button == 2 or button == 3 then
        drag:Start(x,y)
    elseif button == 1 then
        local i = tile(x,y)
        if i and factions[i].id ~= selected then
            selected = factions[i].id
            Spring.SendLuaRulesMsg("\138" .. selected)
            if WG.faction_change then WG.faction_change(selected) end
            dirty = true
        end
    end
    return true
end

function widget:MouseMove(x, y)
    drag:Move(x,y)
end

function widget:MouseRelease()
    drag:Stop()
end

function widget:GameStart()
    widgetHandler:RemoveWidget()
end

function widget:Shutdown()
    ui.Release(cache)
end
