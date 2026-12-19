function gadget:GetInfo()
	return {
		name = "Lups Shield",
		desc = "Displays shield domes and expanding impact waves",
		author = "GoogleFrog, Tech Annihilation contributors",
		license = "GNU GPL, v2 or later",
		layer = 1500,
		enabled = true,
	}
end

local hitAction = "ShieldDomeHit"
if gadgetHandler:IsSyncedCode() then
	function gadget:ShieldPreDamaged(projectileID, ownerID, shieldSlot, unitID, bounce, beamSlot, beamUnit,
		startX, startY, startZ, hitX, hitY, hitZ)
		-- Subsequent repulsion ticks may carry an empty contact position.
		if hitX ~= 0 or hitY ~= 0 or hitZ ~= 0 then
			-- Base damage only controls the visual intensity. The engine resolves the hit.
			local damage
			if projectileID >= 0 then
				damage = Spring.GetProjectileDamages(projectileID, 0)
			elseif beamUnit and beamSlot then
				damage = Spring.GetUnitWeaponDamages(beamUnit, beamSlot, 0)
			end
			local strength = math.sqrt(math.min(1, math.max(0.09, (damage or 100) / 400)))
			SendToUnsynced(hitAction, unitID, Spring.GetGameFrame(), hitX, hitY, hitZ, strength)
		end
		return false
	end
	return
end

local definitions = include("LuaRules/Configs/lups_shield_fxs.lua")
local lups
local shields = {}
local enemyShields = {}
local myAllyTeam = Spring.GetMyAllyTeamID()
local _, fullView = Spring.GetSpectatingState()
local diagonal = 1 / math.sqrt(2)
local sampleOffsets = {{1,0}, {-1,0}, {0,1}, {0,-1},
	{diagonal,diagonal}, {-diagonal,diagonal}, {diagonal,-diagonal}, {-diagonal,-diagonal}}

local function updateEnemyVisibility(unitID, fx)
	local x, _, z = Spring.GetUnitPosition(unitID)
	local visible = false
	if x then
		visible = Spring.IsPosInAirLos(x, 0, z, myAllyTeam)
		local radius = fx.size + 16
		for i = 1, (fx.size > 250 and 8 or 4) do
			if visible then break end
			local offset = sampleOffsets[i]
			visible = Spring.IsPosInAirLos(x + radius * offset[1], 0, z + radius * offset[2], myAllyTeam)
		end
	end
	fx.visibleToMyAllyTeam = visible
end

local function updateAlliance(unitID, fx)
	if fullView or Spring.GetUnitAllyTeam(unitID) == myAllyTeam then
		enemyShields[unitID] = nil
		fx.visibleToMyAllyTeam = true
	else
		enemyShields[unitID] = fx
		updateEnemyVisibility(unitID, fx)
	end
end

function gadget:UnitFinished(unitID, unitDefID)
	local def = definitions[unitDefID]
	if not lups or not def or shields[unitID] then return end
	local id = lups.AddParticles("ShieldDome", {
		unit = unitID, layer = -34, priority = 1, size = def.size, radius = def.size,
		pos = def.pos, colormap1 = def.colormap1, shieldCapacity = def.shieldCapacity,
		shieldWeaponNum = def.shieldWeaponNum,
	})
	local fx = lups.GetParticles(id)
	if fx then
		shields[unitID] = fx
		updateAlliance(unitID, fx)
	end
end

function gadget:UnitEnteredLos(unitID, unitTeam, allyTeam, unitDefID)
	if definitions[unitDefID] and not shields[unitID] and not Spring.GetUnitIsBeingBuilt(unitID) then
		self:UnitFinished(unitID, unitDefID)
	end
end

function gadget:UnitDestroyed(unitID)
	local fx = shields[unitID]
	if fx then
		lups.RemoveParticles(fx.id)
		shields[unitID] = nil
		enemyShields[unitID] = nil
	end
end

function gadget:UnitGiven(unitID)
	local fx = shields[unitID]
	if fx then updateAlliance(unitID, fx) end
end

function gadget:PlayerChanged()
	myAllyTeam = Spring.GetMyAllyTeamID()
	_, fullView = Spring.GetSpectatingState()
	for unitID, fx in pairs(shields) do
		updateAlliance(unitID, fx)
	end
end

function gadget:GameFrame(frame)
	if frame % 10 == 0 then
		for unitID, fx in pairs(enemyShields) do
			updateEnemyVisibility(unitID, fx)
		end
	end
end

local function shieldHit(_, unitID, frame, x, y, z, strength)
	local fx = shields[unitID]
	if not fx or not fx.visibleToMyAllyTeam then return end
	if enemyShields[unitID] and not Spring.IsPosInLos(x, y, z, myAllyTeam) then return end
	fx:AddImpact(frame, x, y, z, strength)
end

function gadget:Initialize()
	gadgetHandler:AddSyncAction(hitAction, shieldHit)
end

function gadget:Update()
	if not GG.Lups or Spring.GetGameFrame() < 1 then return end
	lups = GG.Lups
	for _, id in ipairs(Spring.GetAllUnits()) do
		local defID = Spring.GetUnitDefID(id)
		if definitions[defID] and not Spring.GetUnitIsBeingBuilt(id) then
			self:UnitFinished(id, defID)
		end
	end
	gadgetHandler:RemoveCallIn("Update")
end

function gadget:Shutdown()
	gadgetHandler:RemoveSyncAction(hitAction)
	for unitID in pairs(shields) do self:UnitDestroyed(unitID) end
end
