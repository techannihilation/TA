function widget:GetInfo()
    return {
        name      = "Nano Range",
        desc      = "Draws range for nanos if placing buildings/units",
        author    = "Nixtux", --based on rings widget by Niobium
        date      = "06/07/2014",
        license   = "Public Domain",
        layer     = 0,
        enabled   = true  --  loaded by default?
     }
end

local ringsDefs = {}
for defID, def in pairs(UnitDefs) do
    if def.isBuilder and not def.canMove and not def.isFactory then
        ringsDefs[defID] = {
            r = def.nanoColorR, g = def.nanoColorG, b = def.nanoColorB,
            radius = def.buildDistance,
        }
    end
end

local rangeRings = VFS.Include("LuaUI/Widgets/Include/RangeRings.lua")
local drawRings = rangeRings(widget, widgetHandler, ringsDefs, "SetOpacity_Nanorings")
local getActiveCommand = Spring.GetActiveCommand

function widget:DrawWorld()
    local _, cmdID = getActiveCommand()
    if cmdID and cmdID < 0 then drawRings() end
end
