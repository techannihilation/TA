-- Read resolved weapons so map-specific shield radii and capacity are respected.
local definitions = {}
local defaultColors = {{0.2, 1, 0.2, 0.2}, {1, 0.2, 0.2, 0.2}}

for unitDefID, unitDef in pairs(UnitDefs) do
	local params = unitDef.customParams
	for slot, weapon in ipairs(unitDef.weapons) do
		local shield = WeaponDefs[weapon.weaponDef]
		if shield and shield.type == "Shield" then
			definitions[unitDefID] = {
				size = shield.shieldRadius,
				pos = {0, tonumber(params.shield_emit_height) or 0, tonumber(params.shield_emit_offset) or 0},
				shieldCapacity = shield.shieldPower,
				shieldWeaponNum = slot,
				colormap1 = params.shield_color1 and loadstring("return " .. params.shield_color1)() or defaultColors,
			}
			break -- TA units have one shield emitter.
		end
	end
end

return definitions
