function widget:GetInfo()
    return {
        name = "Unit Count Indicator",
        desc = "Warn when fewer than five percent of the unit slots remain",
        author = "nixtux",
        license = "GNU GPL, v2 or later",
        layer = 10,
        enabled = true,
    }
end

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local label, right, top, scale

local function refresh()
    label = nil
    if Spring.GetSpectatingState() then return end
    local team = Spring.GetMyTeamID()
    local count = Spring.GetTeamUnitCount(team)
    local limit = Spring.GetTeamMaxUnits(team) or Game.maxUnits
    if count and limit and limit > 0 and count >= limit * 0.95 then
        label = "Units   " .. count .. " / " .. limit
    end
end

function widget:ViewResize(vsx, vsy)
    scale = ui.Scale(vsx, vsy)
    right, top = vsx, vsy - 36 * scale
end

function widget:Initialize()
    self:ViewResize(Spring.GetViewGeometry())
    refresh()
end

function widget:PlayerChanged()
    refresh()
end

function widget:GameFrame(frame)
    if frame % 30 == 8 then refresh() end
end

function widget:DrawScreen()
    if not label or Spring.IsGUIHidden() then return end
    ui.Panel(right - 123 * scale, top - 23 * scale, right, top)
    gl.Color(ui.red)
    ui.Text(label, right - 61 * scale, top - 11 * scale, 13 * scale, "cv")
    gl.Color(1, 1, 1, 1)
end
