-- $Id: unit_explosion_spawner.lua 3171 2008-11-06 09:06:29Z det $
function gadget:GetInfo()
	return {
		name = "Unit Explosion Spawner",
		desc = "Spawns units using an explosion as a trigger.",
		author = "KDR_11k (David Becker), lurker",
		date = "2007-11-18",
		license = "None",
		layer = 50,
		enabled = true
	}
end

if (gadgetHandler:IsSyncedCode()) then

--SYNCED

local wantedList = {}
local spawn_defs_id = {}
local createList = {}
local expireList = {}
local GetGroundBlocked = Spring.GetGroundBlocked
local UseUnitResource = Spring.UseUnitResource

function gadget:Initialize()
	local spawn_defs_name = VFS.Include("LuaRules/Configs/explosion_spawn_defs.lua")
	for weapon,spawn_def in pairs(spawn_defs_name) do
		if WeaponDefNames[weapon] then
			local weaponID = WeaponDefNames[weapon].id
			if (UnitDefNames[spawn_def.name] and not spawn_def.feature) or (FeatureDefNames[spawn_def.name] and spawn_def.feature) then
				spawn_defs_id[weaponID] = spawn_def
				wantedList[#wantedList + 1] = weaponID
				Script.SetWatchExplosion(weaponID, true)
			end
		end
	end
end

function gadget:Explosion_GetWantedWeaponDef()
	return wantedList
end

local MAX_SPIRAL_T = 20
local mapX = Game.mapSizeX
local mapZ = Game.mapSizeZ
function gadget:Explosion(w, x, y, z, owner)
	local def = spawn_defs_id[w]
	if not def or not owner then return false end
	-- A shield can deflect a projectile outside the map.
	if x < 0 or x > mapX or z < 0 or z > mapZ then return false end

	local initX, initZ = x, z
	for t = 1, MAX_SPIRAL_T do
		if not GetGroundBlocked(x, z) then
			if UseUnitResource(owner, "m", def.cost) then
				createList[#createList+1] = {def = def, owner = owner, x = x, y = y, z = z}
			end
			break
		end
		x = initX + math.cos(t)
		z = initZ + math.sin(t)
	end
	return false
end

function gadget:UnitDestroyed(unitID, unitDefID, teamID, attackerID, attackerDefID, attackerTeamID)
  expireList[unitID] = nil
end


function gadget:GameFrame(f)
	for i,c in pairs(createList) do
		if c.def.feature then
            Spring.CreateFeature(c.def.name, c.x, c.y, c.z, 0, Spring.GetUnitTeam(c.owner))
        else
            local unitID = Spring.CreateUnit(c.def.name, c.x, c.y, c.z, 0, Spring.GetUnitTeam(c.owner))
            if (c.def.expire > 0) and unitID then
                expireList[unitID] = f + c.def.expire * 32
            end
        end
		createList[i]=nil
	end
  if ((f+6)%64<0.1) then
    for i, e in pairs(expireList) do
      if (f > e) then
        Spring.DestroyUnit(i, true)
      end
    end
  end
end

end
