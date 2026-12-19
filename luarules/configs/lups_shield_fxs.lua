-- Read resolved weapons so map-specific shield radii and capacity are respected.
local definitions = {}
local defaultColors = {{0.2, 1, 0.2, 0.2}, {1, 0.2, 0.2, 0.2}}

local function shieldColors(params, shield)
	if params.shield_color1 then
		return loadstring("return " .. params.shield_color1)()
	end
	-- Broad-spectrum shields without a visual override use their weapon color.
	if shield.shieldInterceptType == 31 then
		return {
			{shield.shieldGoodColorR, shield.shieldGoodColorG, shield.shieldGoodColorB, shield.shieldGoodColorA},
			defaultColors[2],
		}
	end
	return defaultColors
end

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
				colormap1 = shieldColors(params, shield),
			}
			break -- TA units have one shield emitter.
		end
	end
end

return definitions
