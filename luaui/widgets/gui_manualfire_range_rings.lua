function widget:GetInfo()
  return {
    name      = "Manualfire range rings",
    desc      = "Add range rings for non dgun manual fire weapon",
    author    = "nixtux",
    date      = "Aug 12, 2018",
    license   = "GNU GPL, v2 or later",
    layer     = 0,
    enabled   = true  --  loaded by default?
  }
end

local ringsToDraw = {
    [UnitDefNames["coruppercut"].id] = 1,
    [UnitDefNames["armmarlin"].id] = 1,
    [UnitDefNames["armhcar"].id] = 3,
    [UnitDefNames["corhcar"].id] = 3,
    [UnitDefNames["tllhcar"].id] = 3,
    [UnitDefNames["talon_hcar"].id] = 3,
    [UnitDefNames["tllswordfish"].id] = 1,
    [UnitDefNames["corarbritator"].id] = 1,
    [UnitDefNames["gok_hcar"].id] = 3,
}

local ringsDefs = {}
for defID, slot in pairs(ringsToDraw) do
    local weapon = WeaponDefs[UnitDefs[defID].weapons[slot].weaponDef]
    ringsDefs[defID] = {r = 1, g = 0, b = 0, radius = weapon.range}
end

local rangeRings = VFS.Include("LuaUI/Widgets/Include/RangeRings.lua")
local drawRings = rangeRings(widget, widgetHandler, ringsDefs, "SetOpacity_Missingrings")
local getActiveCommand = Spring.GetActiveCommand
local manualFire = CMD.MANUALFIRE

function widget:DrawWorld()
    local _, cmdID = getActiveCommand()
    if cmdID == manualFire or WG.drawAOErings then drawRings() end
end
