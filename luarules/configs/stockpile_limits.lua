-- TA interception masks: 1 = T2 and enriched, 4 = T4. Tactical missiles use 8.
local strategicMask = 1 + 4
local bitAnd = math.bit_and
local limits = {}

-- These interceptors have historically held nine missiles. The rest hold ten.
local nineMissiles = {
	armamd = true, armamd1 = true, armamd2 = true, armcarry = true,
	corfmd = true, corfmd1 = true, corfmd2 = true, corcarry = true,
	tllantinuke = true, tllantinuke1 = true, tllantinuke2 = true, tllcarry = true,
	talon_damascus = true, talon_damascus1 = true, talon_damascus2 = true, talon_carry = true,
	rumad_antinuke = true, rumad_antinuke1 = true, rumad_antinuke2 = true, rumad_mantinuke = true,
}

for id, ud in pairs(UnitDefs) do
	local weapon = WeaponDefs[ud.stockpileWeaponDef]
	if weapon then
		if bitAnd(weapon.interceptor, strategicMask) ~= 0 then
			limits[id] = nineMissiles[ud.name] and 9 or 10
		elseif bitAnd(weapon.targetable, strategicMask) ~= 0 then
			limits[id] = 4
		end
	end
end

return limits
