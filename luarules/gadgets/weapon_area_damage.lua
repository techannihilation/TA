function gadget:GetInfo()
	return {
		name = "Area Denial",
		desc = "Lets a weapon's damage persist in an area",
		author = "KDR_11k (David Becker), Google Frog",
		date = "2007-08-26",
		license = "Public domain",
		layer = 21,
		enabled = true
	}
end

if (gadgetHandler:IsSyncedCode()) then

--SYNCED

local frameNum
local explosionList = {}
local DAMAGE_PERIOD ,weaponInfo = include("LuaRules/Configs/area_damage_defs.lua")
local SpAddUnitDamage = Spring.AddUnitDamage
local SpGetUnitsInSphere = Spring.GetUnitsInSphere
local SpGetUnitPosition = Spring.GetUnitPosition
local SpGetUnitTeam = Spring.GetUnitTeam
local SpGetUnitAllyTeam = Spring.GetUnitAllyTeam
local SpGetUnitDefID = Spring.GetUnitDefID
local sqrt = math.sqrt
local pairs = pairs

local scouts = {

	--Scouts
  [UnitDefNames["armflea"].id] = true,
  [UnitDefNames["armfav"].id] = true,
  [UnitDefNames["corpunk"].id] = true,
  [UnitDefNames["corfav"].id] = true,
  [UnitDefNames["tllbug"].id] = true,
  [UnitDefNames["tllgladius"].id] = true,
	[UnitDefNames["gok_cut"].id] = true,
	[UnitDefNames["gok_negator"].id] = true,
	[UnitDefNames["rumad_meyes"].id] = true,
	[UnitDefNames["talon_topaz"].id] = true,

	--Infantry Talon
  [UnitDefNames["talon_infantry"].id] = true,
	[UnitDefNames["talon_rebel"].id] = true,
	[UnitDefNames["talon_sniper"].id] = true,
	[UnitDefNames["talon_mercenary"].id] = true,

	-- Rez Bot
	--[UnitDefNames["armrectr"].id] = true,
	--[UnitDefNames["cornecro"].id] = true,
	--[UnitDefNames["tllsham"].id] = true,
	--[UnitDefNames["talon_fox"].id] = true,

	-- Scout Planes
	[UnitDefNames["talon_recon"].id] = true,
	[UnitDefNames["armpeep"].id] = true,
	[UnitDefNames["corfink"].id] = true,
	[UnitDefNames["tllprob"].id] = true,
	[UnitDefNames["gok_vision"].id] = true,
	[UnitDefNames["rumad_ascout_lvl1"].id] = true,

	--Mines Layer
	[UnitDefNames["armmin"].id] = true,
	[UnitDefNames["cormin"].id] = true,
	[UnitDefNames["tlltsetse"].id] = true,
	[UnitDefNames["talon_carbon"].id] = true,
	[UnitDefNames["gok_min"].id] = true,
	[UnitDefNames["rumad_min"].id] = true,

	[UnitDefNames["armmlv"].id] = true,
	[UnitDefNames["cormlv"].id] = true,
	[UnitDefNames["tllmlv"].id] = true,
	[UnitDefNames["talon_mlv"].id] = true,
	[UnitDefNames["gok_mlv"].id] = true,

	--T1 Radar
	[UnitDefNames["armrad"].id] = true,
	[UnitDefNames["corrad"].id] = true,
	[UnitDefNames["tllradar"].id] = true,
	[UnitDefNames["talon_rad"].id] = true,
	[UnitDefNames["gok_rad"].id] = true,

	--T2 Radar
	[UnitDefNames["armarad"].id] = true,
	[UnitDefNames["corarad"].id] = true,
	[UnitDefNames["tllarad"].id] = true,
	[UnitDefNames["talon_arad"].id] = true,
	[UnitDefNames["gok_arad"].id] = true,

	--T3 Jammer
	[UnitDefNames["armomni"].id] = true,
	[UnitDefNames["coromni"].id] = true,
	[UnitDefNames["tllomni"].id] = true,
	[UnitDefNames["talon_conspiracy2"].id] = true,
	[UnitDefNames["gok_ejam"].id] = true,

	--T2 Jammer
	[UnitDefNames["armveil"].id] = true,
	[UnitDefNames["corshroud"].id] = true,
	[UnitDefNames["tllajam"].id] = true,
	[UnitDefNames["talon_conspiracy1"].id] = true,
	[UnitDefNames["gok_jam"].id] = true,

	--T1 Jammer
	[UnitDefNames["armjamt"].id] = true,
	[UnitDefNames["corjamt"].id] = true,
	[UnitDefNames["tlljam"].id] = true,
	[UnitDefNames["talon_conspiracy"].id] = true,
	[UnitDefNames["gok_jam1"].id] = true,

	-- Eyes Perimeter & watch Tower
	[UnitDefNames["armeyes"].id] = true,
	[UnitDefNames["coreyes"].id] = true,
	[UnitDefNames["gok_eyes"].id] = true,
	[UnitDefNames["rumad_eyes"].id] = true,
	[UnitDefNames["tlltower"].id] = true,
	[UnitDefNames["talon_eye"].id] = true,

}

function gadget:Explosion(weaponID, px, py, pz, ownerID)
	if ownerID == nil then return end
	local def = weaponInfo[weaponID]
	if def then
		explosionList[#explosionList+1] = {
			def = def, id = weaponID, damage = def.damage,
			expiry = frameNum + def.duration,
			x = px, y = py, z = pz,
			owner = ownerID,
			allyID = def.allyScale and SpGetUnitAllyTeam(ownerID),
		}
	end
	return false
end

function gadget:GameFrame(f)
	frameNum = f
	if f % DAMAGE_PERIOD ~= 0 then return end
	for i, w in pairs(explosionList) do
		local def = w.def
		local units = SpGetUnitsInSphere(w.x, w.y, w.z, def.radius)
		for j = 1, #units do
			local u = units[j]
			if u ~= w.owner then
				-- Scouts take a fixed amount. Juno does no other damage.
				if scouts[SpGetUnitDefID(u)] then
					SpAddUnitDamage(u, def.scoutDmg or 1, 0, w.owner, w.id, 0, 0, 0)
				elseif w.damage ~= 0 then
					local damage = w.damage
					if def.rangeFall ~= 0 then
						local ux, uy, uz = SpGetUnitPosition(u)
						local dx, dy, dz = ux - w.x, uy - w.y, uz - w.z
						damage = damage - damage * def.rangeFall * sqrt(dx*dx + dy*dy + dz*dz) / def.radius
					end
					if def.teamScale or def.allyScale then
						-- Ownership may change during the field's lifetime.
						if SpGetUnitTeam(u) == SpGetUnitTeam(w.owner) then
							damage = damage * (def.teamScale or 1)
						elseif def.allyScale and SpGetUnitAllyTeam(u) == w.allyID then
							damage = damage * def.allyScale
						end
					end
					if damage > 0 then
						SpAddUnitDamage(u, damage, 0, w.owner, w.id, 0, 0, 0)
					end
				end
			end
		end
		w.damage = w.damage - def.timeLoss
		if f >= w.expiry then explosionList[i] = nil end
	end
end

function gadget:Initialize()
	for w,_ in pairs(weaponInfo) do
		Script.SetWatchExplosion(w, true)
	end
end

end
