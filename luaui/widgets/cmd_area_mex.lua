local versionNumber = "v2.4 - Doo Edit, BA specific"

function widget:GetInfo()
  return {
    name      = "Area Mex",
    desc      = versionNumber .. " Adds a command to cap mexes in an area.",
    author    = "Google Frog, NTG (file handling), Chojin (metal map), Doo Edit on Dec 13, 2017 (multiple enhancements)",
    date      = "Oct 23, 2010",
    license   = "GNU GPL, v2 or later",
    handler   = true,
    layer     = 0,
    enabled   = true  --  loaded by default?
  }
end

--changelog (starting from 2.4)
-- v2.4 (03/19/18 - Doo)
-- Using WG.metalSpots instead of analyzing map at initialize()
-- Erased non BA configs (since this version is only packed within BA)

local batch = VFS.Include("LuaUI/Widgets/Include/OrderBatch.lua")
local CMD_AREA_MEX = 10100
local spGetGroundHeight = Spring.GetGroundHeight
local spTestBuildOrder = Spring.TestBuildOrder
local spGetUnitDefID = Spring.GetUnitDefID
local fogEnabled = Spring.GetModOptions().mo_fogofwar
local toggledMetal, retoggleLos

local mexRate = {}
for defID, ud in pairs(UnitDefs) do
	if ud.extractsMetal and ud.extractsMetal > 0 then mexRate[defID] = ud.extractsMetal end
end

-- Cache the original build menu order per type, including types without mexes.
local byDef = {}
local function builderOptions(defID)
	if byDef[defID] == nil then
		local options = {}
		for _, option in ipairs(UnitDefs[defID].buildOptions) do
			if mexRate[option] then options[#options + 1] = option end
		end
		byDef[defID] = options[1] and options or false
	end
	return byDef[defID]
end

function widget:Update()
	local _, cmd = Spring.GetActiveCommand()
	if cmd == CMD_AREA_MEX then
		local mode = Spring.GetMapDrawMode()
		if mode ~= 'metal' then
			if mode == 'los' then retoggleLos = true end
			Spring.SendCommands({'ShowMetalMap'})
			toggledMetal = true
		end
	elseif toggledMetal then
		Spring.SendCommands({'ShowStandard'})
		if retoggleLos then Spring.SendCommands("togglelos") end
		toggledMetal, retoggleLos = false, false
	end
end

local function distanceSq(x, z, spot)
	local dx, dz = x - spot.x, z - spot.z
	return dx * dx + dz * dz
end

local function hasAlliedMex(spot, rate, team)
	for _, id in ipairs(Spring.GetUnitsInCylinder(spot.x, spot.z, Game.extractorRadius)) do
		local existing = mexRate[spGetUnitDefID(id)]
		if existing and existing >= rate and Spring.AreTeamsAllied(team, Spring.GetUnitTeam(id)) then
			return true
		end
	end
	return false
end

local function nearer(a, b)
	return a.d < b.d
end

local function route(mexes, params, rate, x, z)
	local team = Spring.GetMyTeamID()
	local radiusSq = math.max(params[4] or 0, Game.extractorRadius)^2
	local remaining, spots = {}, {}
	for _, mex in pairs(mexes) do
		if distanceSq(params[1], params[3], mex) < radiusSq and not hasAlliedMex(mex, rate, team) then
			remaining[#remaining + 1] = {x = mex.x, z = mex.z}
		end
	end
	-- Keep the same nearest-neighbour ordering, including ties on symmetric maps.
	while #remaining > 0 do
		for i = 1, #remaining do
			local spot = remaining[i]
			spot.d = distanceSq(x, z, spot)
		end
		table.sort(remaining, nearer)
		local nextSpot = table.remove(remaining, 1)
		spots[#spots + 1] = nextSpot
		x, z = nextSpot.x, nextSpot.z
	end
	return spots
end

local function canBuild(defID, x, z)
	-- Area orders omit facing, which means south in Recoil.
	local facing = fogEnabled and 0 or 1
	if fogEnabled and not WG.Fog.CanBuild(defID, x, z, facing) then return false end
	return spTestBuildOrder(defID, x, spGetGroundHeight(x, z), z, facing) ~= 0
end

local function findSite(defID, spot)
	local x, z = spot.x, spot.z
	if canBuild(defID, x, z) then return x, z end

	-- Preserve the existing blocked-site search. Only a positive-offset
	-- hit commits a site. Other quadrants end the row or move the search origin.
	local radius = Game.extractorRadius
	-- The fog test checks the whole footprint. Avoid repeating it at every
	-- world coordinate within the same snapped build square.
	local step = fogEnabled and Game.squareSize * 2 or 1
	for dx = 0, radius, step do
		local limit = math.sqrt(radius * radius - dx * dx)
		for dz = 0, limit, step do
			if canBuild(defID, x + dx, z + dz) then
				return x + dx, z + dz
			elseif canBuild(defID, x - dx, z + dz) or canBuild(defID, x + dx, z - dz) then
				break
			elseif canBuild(defID, x - dx, z - dz) then
				x, z = x - dx, z - dz
				spot.x, spot.z = x, z
				break
			end
		end
	end
end

local function buildQueue(spots, options, first, step)
	local orders, moved = {}, false
	for i = first, #spots, step do
		local spot = spots[i]
		local startX, startZ = spot.x, spot.z
		for j = 1, #options do
			local defID = options[j]
			local x, z = findSite(defID, spot)
			if x then
				orders[#orders + 1] = {-defID, {x, spGetGroundHeight(x, z), z}, CMD.OPT_SHIFT}
				break
			end
		end
		if spot.x ~= startX or spot.z ~= startZ then moved = true end
	end
	return orders, moved
end

local function planMexes(builders, menus, spots, split)
	-- Ctrl/Meta deals spots round-robin, or builders round-robin if there
	-- are more builders. Identical menus on the same route share one queue.
	local step = split and math.min(#builders, #spots) or 1
	local groups, cache, active = {}, {}, {}
	for i = 1, #builders do
		local id = builders[i]
		local menu = menus[id]
		local first = (i - 1) % step + 1
		local routes = cache[menu]
		if not routes then
			routes = {}
			cache[menu] = routes
		end
		local group = routes[first]
		if not group then
			local orders, moved = buildQueue(spots, menu, first, step)
			group = {ids = {}, orders = orders}
			if #orders > 0 then groups[#groups + 1] = group end
			if moved then
				cache = {}
			else
				routes[first] = group
			end
		end
		if #group.orders > 0 then
			group.ids[#group.ids + 1] = id
			active[id] = true
		end
	end
	return groups, active
end

local function buildMexes(groups)
	local ids, orders = {}, {}
	for i = 1, #groups do
		local group = groups[i]
		if #group.ids == 1 and #group.orders == 1 then
			local unitID = group.ids[1]
			if Spring.GetUnitNoSelect(unitID) == false then
				ids[#ids + 1], orders[#orders + 1] = unitID, group.orders[1]
			end
		else
			batch.queue(group.ids, group.orders)
		end
	end
	batch.paired(ids, orders)
end

function widget:CommandNotify(id, params, options)
	if id ~= CMD_AREA_MEX then return end
	if fogEnabled and not WG.Fog then return true end
	local mexes = WG.GetMetalSpots and WG.GetMetalSpots()
	if not mexes then return end

	local units = Spring.GetSelectedUnits()
	local menus, rate, lead = {}, 0, nil
	for i = 1, #units do
		local unitID = units[i]
		local menu = builderOptions(spGetUnitDefID(unitID))
		if menu then
			menus[unitID] = menu
			if mexRate[menu[1]] > rate then
				rate, lead = mexRate[menu[1]], unitID
			end
		end
	end
	if not lead then return end

	-- Weaker builders guard the preceding best builder, or the first best
	-- builder for helpers at the start of the selection.
	local builders, helpers, guards = {}, {}, {}
	local x, z = 0, 0
	local guard = {CMD.GUARD, {lead}, CMD.OPT_SHIFT}
	for i = 1, #units do
		local unitID = units[i]
		local menu = menus[unitID]
		if menu and mexRate[menu[1]] == rate then
			local ux, _, uz = Spring.GetUnitPosition(unitID)
			x, z = x + ux, z + uz
			builders[#builders + 1] = unitID
			lead = unitID
		elseif menu and Spring.GetUnitNoSelect(unitID) == false then
			if guard[2][1] ~= lead then guard = {CMD.GUARD, {lead}, CMD.OPT_SHIFT} end
			helpers[#helpers + 1] = unitID
			guards[#guards + 1] = guard
		end
	end

	-- Do not interrupt an existing queue, including a helper's, until the
	-- builder has at least one known and buildable deposit on its route.
	local spots = route(mexes, params, rate, x / #builders, z / #builders)
	if #spots == 0 then return true end
	local groups, active = planMexes(builders, menus, spots, options.ctrl or options.meta)
	if #groups == 0 then return true end
	for i = #builders, 1, -1 do
		if not active[builders[i]] then table.remove(builders, i) end
	end
	for i = #helpers, 1, -1 do
		if not active[guards[i][2][1]] then
			table.remove(helpers, i)
			table.remove(guards, i)
		end
	end
	if #helpers > 0 then
		if guards[1] == guards[#guards] then
			if options.shift then
				batch.same(helpers, CMD.GUARD, guards[1][2], CMD.OPT_SHIFT)
			else
				batch.queue(helpers, {{CMD.STOP, {}, CMD.OPT_RIGHT}, guards[1]})
			end
		else
			if not options.shift then batch.same(helpers, CMD.STOP, {}, CMD.OPT_RIGHT) end
			batch.paired(helpers, guards)
		end
	end

	if not options.shift then batch.same(builders, CMD.STOP, {}, CMD.OPT_RIGHT) end
	buildMexes(groups)
	return true
end

function widget:CommandsChanged()
	for defID in pairs(Spring.GetSelectedUnitsCounts()) do
		if builderOptions(defID) then
			table.insert(widgetHandler.customCommands, {
				id      = CMD_AREA_MEX,
				type    = CMDTYPE.ICON_AREA,
				tooltip = 'Define an area to make mexes in',
				name    = 'Area\n Mex',
				cursor  = 'Repair',
				action  = 'areamex',
			})
			return
		end
	end
end

function widget:Initialize()
	if not WG.metalSpots then
		Spring.Echo("<Area Mex> This widget requires the 'Metalspot Finder' widget to run.")
		widgetHandler:RemoveWidget(self)
	end
end
