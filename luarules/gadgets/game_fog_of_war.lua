function gadget:GetInfo()
	return {
		name = "Fog of War",
		desc = "Remember ground LOS for each lobby ally team and validate construction orders",
		author = "Tech Annihilation",
		layer = -50,
		enabled = true,
	}
end

if not Spring.GetModOptions().mo_fogofwar then return false end

local Fog = VFS.Include("common/fog_view.lua")
local function historyKey(ally)
	return "fogHistory_" .. ally
end

if gadgetHandler:IsSyncedCode() then
	local states, teams, exempt, units = {}, {}, {}, {}
	local gaia = Spring.GetGaiaTeamID()
	local size, width, height = Fog.size, Fog.width, Fog.height
	local floor, min, max = math.floor, math.min, math.max
	local getPosition = Spring.GetUnitPosition
	local getRadius = Spring.GetUnitSensorRadius
	local inLos = Spring.IsPosInLos

	local function resources()
		return GG.startResources
	end

	local function addTeam(teamID)
		local _, _, _, isAI, _, ally = Spring.GetTeamInfo(teamID, false)
		if not ally or teamID == gaia then return end
		teams[teamID] = ally
		-- An AI host's player number can also be attached to a bot command.
		-- Exempt the controlled AI team, never its entire alliance or host.
		exempt[teamID] = isAI or (Spring.GetTeamLuaAI(teamID) or "") ~= ""
		if states[ally] then return end
		local view = Fog.New(resources)
		view.Reset(ally, nil, false)
		states[ally] = {view = view, known = {}, tested = {}, covered = {}, delta = {}}
		-- A snapshot is only copied on first view or spectator team changes.
		_G[historyKey(ally)] = view.GetGrid()
	end

	function gadget:Initialize()
		for _, teamID in ipairs(Spring.GetTeamList()) do addTeam(teamID) end
		for _, id in ipairs(Spring.GetAllUnits()) do
			units[id] = teams[Spring.GetUnitTeam(id)]
		end
	end

	function gadget:TeamChanged(teamID)
		addTeam(teamID)
	end

	function gadget:UnitFinished(id, defID, teamID)
		units[id] = teams[teamID]
	end

	function gadget:UnitGiven(id, defID, teamID)
		units[id] = teams[teamID]
	end

	function gadget:UnitDestroyed(id)
		units[id] = nil
	end

	-- Probe only the bounds of current ground sensors. The engine is the sole
	-- authority on visibility, including occlusion and changing terrain.
	-- A known cell links to the next candidate so entire discovered stretches
	-- can be skipped. Overlapping sensors probe a hidden cell once per frame.
	local function scan(state, ally, cx, cz, radius, frame)
		local key = cz * width + cx
		if (state.covered[key] or 0) >= radius then return end
		local known, tested, delta = state.known, state.tested, state.delta
		local left, right = max(0, cx - radius), min(width - 1, cx + radius)
		local complete = true
		for row = max(0, cz - radius), min(height - 1, cz + radius) do
			local base = row * width
			local index, last = base + left, base + right
			local first = index
			while index <= last do
				local jump = known[index]
				if jump then
					index = jump
				elseif tested[index] ~= frame and inLos((index - base + 0.5) * size, 0, (row + 0.5) * size, ally) then
					known[index] = index + 1
					delta[#delta + 1] = index
					index = index + 1
				else
					if first < index then known[first] = index end
					tested[index] = frame
					complete = false
					index = index + 1
					first = index
				end
			end
			if first < index then known[first] = index end
		end
		if complete then state.covered[key] = radius end
	end

	function gadget:GameFramePost(frame)
		if frame <= 0 then return end
		for ally, state in pairs(states) do
			state.global = Spring.GetGlobalLos(ally)
		end
		for id, ally in pairs(units) do
			local state = states[ally]
			if not state.global then
				local radius = floor((getRadius(id, "los") or 0) / size)
				if radius > 0 then
					-- ILosType::UpdateUnit uses the unit midpoint.
					local _, _, _, x, _, z = getPosition(id, true)
					if x then scan(state, ally, floor(x / size), floor(z / size), radius, frame) end
				end
			end
		end
		for ally, state in pairs(states) do
			if #state.delta > 0 then
				state.view.Append(state.delta)
				SendToUnsynced("FogCells", ally, #state.view.GetGrid(), state.delta)
				state.delta = {}
			end
		end
	end

	local function canBuild(teamID, defID, x, z, facing)
		if exempt[teamID] or teamID == gaia then return true end
		local state = states[teams[teamID]]
		return state and state.view.CanBuild(defID, x, z, facing, teamID) or false
	end

	function gadget:AllowCommand(id, defID, teamID, cmd, params)
		local offset = 0
		if cmd == CMD.INSERT then
			-- ExecuteInsert constructs its inner command without a second
			-- AllowCommand. params[1..3] are queue position, ID and options.
			cmd, offset = math.ceil(params[2] or 0), 3
		end
		if cmd >= 0 or exempt[teamID] then return true end
		if #params < offset + 3 then return UnitDefs[defID].isFactory end
		local facing = #params == offset + 4 and params[offset + 4] or 0
		return canBuild(teamID, -cmd, params[offset + 1], params[offset + 3], facing)
	end

	function gadget:AllowUnitCreation(defID, builderID, teamID, x, y, z, facing)
		-- Factory production has no build site. Recheck positioned builds in
		-- case a queued builder changed hands after the order was accepted.
		return x == nil or canBuild(teamID, defID, x, z, facing)
	end

	function gadget:Shutdown()
		for ally in pairs(states) do _G[historyKey(ally)] = nil end
	end

else
	local resourceRevision, resources
	local function getResources()
		return GG.startResources or resources
	end

	local view = Fog.New(getResources)
	local ally, team, full
	local startX, startZ
	local sent, received = 0, {}

	local function reset()
		received = view.Reset(ally, team, full)
		for source in pairs(received) do
			local history = SYNCED[historyKey(source)]
			if history then
				view.Append(history)
				received[source] = #history
			end
		end
		sent = 0
	end

	local function updateView()
		local spec, all = Spring.GetSpectatingState()
		local newAlly, newTeam = Spring.GetMyAllyTeamID(), Spring.GetMyTeamID()
		if ally ~= newAlly or team ~= newTeam or full ~= (spec and all) then
			ally, team, full = newAlly, newTeam, spec and all
			reset()
		end
		local revision = SYNCED.startResourcesRevision
		if resourceRevision ~= revision then
			resourceRevision, resources = revision, SYNCED.startResources
			view.LayoutChanged()
		end
		if Spring.GetGameFrame() <= 0 and team >= 0 then
			local x, _, z = Spring.GetTeamStartPosition(team)
			if startX ~= x or startZ ~= z then
				startX, startZ = x, z
				view.LayoutChanged()
			end
		end
	end

	local function receive(_, source, count, delta)
		local offset = received[source]
		if not offset or count == offset then return end
		if offset + #delta ~= count then
			reset()
			return
		end
		received[source] = count
		view.Append(delta)
	end

	-- LuaUI only has Script.LuaUI on this engine. Push the selected view
	-- through a registered widget callback. A new UI requests one snapshot
	-- after /luaui reload, otherwise only new discoveries cross Lua states.
	local function publish()
		if not Script.LuaUI("FogReceive") then
			sent = 0
			return
		end
		local cells = view.GetGrid()
		local delta
		if sent < #cells then
			delta = {}
			for i = sent + 1, #cells do delta[i - sent] = cells[i] end
		end
		if not Script.LuaUI.FogReceive(ally, team, full, view.Revision(), sent, delta) then
			Script.LuaUI.FogReceive(ally, team, full, view.Revision(), 0, cells)
		end
		sent = #cells
	end

	function gadget:Initialize()
		updateView()
		GG.Fog = view
		gadgetHandler:AddSyncAction("FogCells", receive)
	end

	function gadget:PlayerChanged()
		updateView()
	end

	function gadget:DrawGenesis()
		updateView()
		publish()
	end

	function gadget:Shutdown()
		gadgetHandler:RemoveSyncAction("FogCells")
		GG.Fog = nil
	end
end
