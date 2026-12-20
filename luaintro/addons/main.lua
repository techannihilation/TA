if addon.InGetInfo then
    return {
        name = "Main",
        desc = "Classic match briefing and loading progress",
        author = "jK, TechA contributors",
        license = "GPL2",
        layer = 0,
        depend = {"LoadProgress"},
        enabled = true,
    }
end

local options = Spring.GetModOptions() or {}
local objectives = {
    com = "Destroy all enemy Commanders to win.",
    own_com = "Destroy enemy Commanders. Losing yours eliminates you.",
    killall = "Destroy every enemy unit to win.",
    none = "Open-ended game. Teams are never eliminated.",
}
local objective = objectives[options.deathmode or "com"] or objectives.none
local map = (Game.mapName or ""):gsub("%.[sS][mM][fF]$", ""):gsub("_", " ")
local modifiers = {}
local function flag(key, message)
    if tonumber(options[key]) == 1 then modifiers[#modifiers+1] = message end
end
local metal = tonumber(options.startmetal) or 1000
local energy = tonumber(options.startenergy) or 1000
if metal ~= 1000 or energy ~= 1000 then
    modifiers[1] = ("Starting resources    %g metal    %g energy"):format(metal, energy)
end
flag("mo_greenfields", "Metal extraction disabled")
flag("disablemapdamage", "Map damage and terraforming disabled")
flag("mo_comgate", "Commander teleport enabled")
flag("mo_nanoframedecay", "Nanoframe decay disabled")
flag("mo_superecostart", "Super economy start")
flag("exp_spamlimit", "Unit spam limit enabled")
flag("disable_bombers", "Bombers disabled")
flag("noair", "Aircraft disabled")

-- Keep diagnostic paths and subsystem names out of the briefing.
local stage = "Loading battlefield"
function addon.LoadProgress(message)
    local msg = message:lower()
    if msg:find("path") or msg:find("pfs") then
        stage = "Calculating movement paths"
    elseif msg:find("luaui") then
        stage = "Preparing interface"
    elseif msg:find("lua") or msg:find("skirmish") then
        stage = "Initializing match"
    elseif msg:find("model") or msg:find("unit") or msg:find("weapon") then
        stage = "Loading units and weapons"
    elseif msg:find("texture") or msg:find("tile") or msg:find("ground") or msg:find("water") then
        stage = "Preparing terrain"
    elseif msg:find("sound") then
        stage = "Loading audio"
    end
end

local title = gl.LoadFont("LuaUI/Fonts/microgrammadbold.ttf", 84)
local body = gl.LoadFont("LuaUI/Fonts/FreeSansBold.otf", 32)
local gold, white, muted = {1, 0.81, 0.49, 1}, {0.98, 0.99, 1, 1}, {0.81, 0.85, 0.88, 1}
local start = Spring.GetTimer()
local min, max = math.min, math.max
local color, rect = gl.Color, gl.Rect

function addon.DrawLoadScreen()
    local w, h = gl.GetViewSizes()
    local s = min(w / 1600, h / 900)
    local margin = w * 0.06
    local length = w - 2*margin
    local progress = SG.GetLoadProgress()
    local elapsed = Spring.DiffTimers(Spring.GetTimer(), start)

    gl.PushMatrix()
    gl.Scale(1/w, 1/h, 1)
    gl.Translate(margin, 0, 0)
    local y = h*0.63
    local line = min(w*0.326, 600*s)
    local size = line / title:GetTextWidth("ANNIHILATION")
    local tech = size * 1.33
    title:Begin()
    title:SetTextColor(gold)
    title:Print("TECH", 0, y+tech*0.72, tech, "v")
    title:SetTextColor(white)
    title:Print("ANNIHILATION", 0, y-size*0.16, size, "v")
    title:End()
    color(gold)
    local endX = title:GetTextWidth("TECH")*tech + 16*s
    rect(endX, y+tech*0.68, line, y+tech*0.72)
    color(0.83, 0.89, 0.95, 0.25)
    rect(0, y-size, line, y-size+s)

    local mapY = y-size-39*s
    body:Begin()
    body:SetTextColor(gold)
    body:Print("BATTLEFIELD", 0, mapY, 14*s, "v")
    body:Print("OBJECTIVE", 0, mapY-42*s, 14*s, "v")
    body:SetTextColor(white)
    local room = line-127*s
    body:Print(map, 127*s, mapY, min(22*s, room/max(1,body:GetTextWidth(map))), "v")
    body:Print(objective, 127*s, mapY-42*s, min(21*s, room/body:GetTextWidth(objective)), "v")
    body:SetTextColor(muted)
    for i, text in ipairs(modifiers) do
        body:Print(text, 0, mapY-(65+22*i)*s, 16*s, "v")
    end
    body:SetTextColor(white)
    body:Print(stage, 0, 93*s, 19*s, "v")
    body:End()

    local bar = 64*s
    color(0.79, 0.85, 0.89, 0.28)
    rect(0, bar, length, bar+5*s)
    color(gold)
    if progress >= 0 then
        local pct = min(progress, 0.99)
        rect(0, bar, length*pct, bar+5*s)
        title:Begin()
        title:SetTextColor(gold)
        title:Print(("%.0f%%"):format(100*pct), length, 93*s, 20*s, "rv")
        title:End()
    else
        -- A new map has no recorded load time yet.
        local x = (0.5-0.5*math.cos(elapsed*3)) * length*0.85
        rect(x, bar, x+length*0.15, bar+5*s)
    end
    color(1, 1, 1, 1)
    gl.PopMatrix()
end

function addon.Shutdown()
    gl.DeleteFont(body)
    gl.DeleteFont(title)
end
