--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
function gadget:GetInfo()
	return {
		name = "Projectile Lups",
		desc = "Attaches Lups FX to projectiles",
		author = "KingRaptor (L.J. Lim)",
		date = "2013-06-28",
		license = "GNU GPL, v2 or later",
		layer = 1,
		enabled = true
	}
end
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
local weapons = include("LuaRules/Configs/lups_projectile_fxs.lua")

if (gadgetHandler:IsSyncedCode()) then

--------------------------------------------------------------------------------
-- SYNCED
--------------------------------------------------------------------------------
local projectiles = {}

function gadget:ProjectileCreated(proID, proOwnerID, weaponID)
	if weapons[weaponID] then
		projectiles[proID] = true;
		SendToUnsynced("lupsProjectiles_AddProjectile", proID, proOwnerID, weaponID)
	end
end	

function gadget:ProjectileDestroyed(proID)
	if projectiles[proID] then
		SendToUnsynced("lupsProjectiles_RemoveProjectile", proID)
		projectiles[proID] = nil
	end
end

function gadget:Initialize()
	for weaponID in pairs(weapons) do
		Script.SetWatchProjectile(weaponID, true)
	end
end

function gadget:Shutdown()
	for weaponID in pairs(weapons) do
		Script.SetWatchProjectile(weaponID, false)
	end
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
else
--------------------------------------------------------------------------------
-- unsynced
--------------------------------------------------------------------------------

local projectiles = {}

local function AddProjectile(_, proID, proOwnerID, weaponID)
  local lups = GG.Lups
  if not lups then return end
  local def = weapons[weaponID]
  local ids
  for i = 1, #def do
    local fx = def[i]
    if lups.IsEffectEnabled(fx.class, fx.options) then
      local options = {projectile = proID, weapon = weaponID}
      for key, value in pairs(fx.options) do options[key] = value end
      local id = lups.AddParticles(fx.class, options)
      if id ~= -1 then
        -- A single ribbon is the common case. Allocate a list only for multiple effects.
        if not ids then
          ids = id
        elseif type(ids) == "number" then
          ids = {ids, id}
        else
          ids[#ids+1] = id
        end
      end
    end
  end
  projectiles[proID] = ids
end

local function removeEffect(lups, id)
  local fx = lups.GetParticles(id)
  if not fx then return end
  if fx.persistAfterDeath then
    fx.isvalid = nil
  else
    lups.RemoveParticles(id)
  end
end

local function RemoveProjectile(_, proID)
  local ids = projectiles[proID]
  projectiles[proID] = nil
  local lups = GG.Lups
  if not ids or not lups then return end
  if type(ids) == "number" then
    removeEffect(lups, ids)
  else
    for i = 1, #ids do removeEffect(lups, ids[i]) end
  end
end

function gadget:Initialize()
  gadgetHandler:AddSyncAction("lupsProjectiles_AddProjectile", AddProjectile)
  gadgetHandler:AddSyncAction("lupsProjectiles_RemoveProjectile", RemoveProjectile)
end


function gadget:Shutdown()
  gadgetHandler:RemoveSyncAction("lupsProjectiles_AddProjectile")
  gadgetHandler:RemoveSyncAction("lupsProjectiles_RemoveProjectile")
end
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
end
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------