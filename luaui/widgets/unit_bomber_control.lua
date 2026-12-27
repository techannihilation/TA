function widget:GetInfo()
	return {
		name	= "Bomber control",
		desc	= "Makes bombers execute queue properly [v1.1]",
		author	= "dizekat",
		date	= "2010-02-04",
		license	= "GPL v2 or later",
		layer	= 5,
		enabled	= true
	}
end

local bombers = {
	armlance = true, armsb = true, armcyclone = true, armpnix = true, armcybr = true,
	armgripn = true, armthund = true, armseap = true, corhurc = true, corsb = true,
	corshad = true, cortitan = true, coreclipse = true, corseap = true,
	tllbomber = true, tllabomber = true, tlltorpp = true, tllseab = true,
}

local getWeaponState = Spring.GetUnitWeaponState
local getCommand = Spring.GetUnitCurrentCommand
local getStates = Spring.GetUnitStates
local getNoSelect = Spring.GetUnitNoSelect
local batch = VFS.Include("LuaUI/Widgets/Include/OrderBatch.lua")

local CMD_ATTACK = CMD.ATTACK
local CMD_WANTED_SPEED = 38825
local CMD_REMOVE = CMD.REMOVE
local SHIFT = CMD.OPT_SHIFT

local primaryWeapon = {}
local tracked = {}
local myTeam
local refreshAfterCatchUp = false

local function track(id, defID)
	local weapon = primaryWeapon[defID]
	if weapon then
		tracked[id] = {weapon = weapon, reloadFrame = getWeaponState(id, weapon, "reloadFrame")}
	end
end

function widget:UnitCreated(id, defID, team)
	if team == myTeam then track(id, defID) end
end

function widget:UnitDestroyed(id)
	tracked[id] = nil
end

widget.UnitGiven = widget.UnitCreated
widget.UnitTaken = widget.UnitDestroyed

function widget:PlayerChanged()
	if Spring.IsReplay() or (Spring.GetSpectatingState() and Spring.GetGameFrame() > 0) then
		widgetHandler:RemoveWidget(self)
		return
	end
	local team = Spring.GetMyTeamID()
	if team == myTeam then return end
	myTeam = team
	tracked = {}
	for _, id in ipairs(Spring.GetTeamUnits(team)) do
		track(id, Spring.GetUnitDefID(id))
	end
end

widget.GameStart = widget.PlayerChanged

function widget:Initialize()
	for defID, def in pairs(UnitDefs) do
		if bombers[def.name] then
			local longest = 0
			for i = 1, #def.weapons do
				local reload = WeaponDefs[def.weapons[i].weaponDef].reload
				if reload > longest then
					longest, primaryWeapon[defID] = reload, i
				end
			end
		end
	end
	self:PlayerChanged()
end

local function hasNextOrder(id)
	for index = 2, 50 do
		local cmd = getCommand(id, index)
		if not cmd then return false end
		if cmd ~= CMD_WANTED_SPEED then return true end
	end
	return false
end

-- Rebase after catch-up without polling the entire fleet during replayed
-- frames. A previous bombing run must not consume a new attack.
function widget:GameFramePost(frame)
	if WG.catchingUp then
		refreshAfterCatchUp = true
		return
	end
	if frame % 3 ~= 0 and not refreshAfterCatchUp then return end
	local ids, orders
	for id, state in pairs(tracked) do
		local previous = state.reloadFrame
		local reloadFrame = getWeaponState(id, state.weapon, "reloadFrame")
		state.reloadFrame = reloadFrame
		-- EMP also advances reloadFrame, but the weapon stays on cooldown.
		if previous and previous <= frame and reloadFrame and reloadFrame > frame and not refreshAfterCatchUp then
			local cmd, _, tag = getCommand(id)
			if cmd == CMD_ATTACK and tag and hasNextOrder(id) and getNoSelect(id) == false then
				if not ids then ids, orders = {}, {} end
				ids[#ids + 1] = id
				orders[#orders + 1] = {CMD_REMOVE, {tag}, 0}
				local _, _, _, repeating = getStates(id, false, true)
				if repeating then
					ids[#ids + 1] = id
					orders[#orders + 1] = {CMD_ATTACK, {select(4, getCommand(id))}, SHIFT}
				end
			end
		end
	end
	refreshAfterCatchUp = false
	if ids then batch.paired(ids, orders) end
end
