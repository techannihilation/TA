function widget:GetInfo()
	return {
		name      = "Build Split",
		desc      = "Splits builds over cons, and vice versa (use shift+space to activate)",
		author    = "Niobium",
		version   = "v1.0",
		date      = "Jan 11, 2009",
		license   = "GNU GPL, v2 or later",
		layer     = 0,
		enabled = true  --  loaded by default?
	}
end

local floor = math.floor
local spGetSpecState = Spring.GetSpectatingState
local spTestBuildOrder = Spring.TestBuildOrder
local fogEnabled = Spring.GetModOptions().mo_fogofwar
local spGetSelUnitCount = Spring.GetSelectedUnitsCount
local spGetSelUnitsSorted = Spring.GetSelectedUnitsSorted
local batch = VFS.Include("LuaUI/Widgets/Include/OrderBatch.lua")

local unitBuildOptions = {}
for udefID, def in ipairs(UnitDefs) do
	if #def.buildOptions > 0 then
		unitBuildOptions[udefID] = def.buildOptions
	end
end

local buildID = 0
local buildLocs = {}
local buildCount = 0

local gameStarted

local function maybeRemoveSelf()
    if Spring.GetSpectatingState() and (Spring.GetGameFrame() > 0 or gameStarted) then
        widgetHandler:RemoveWidget()
    end
end

function widget:GameStart()
    gameStarted = true
    maybeRemoveSelf()
end

function widget:PlayerChanged(playerID)
    maybeRemoveSelf()
end

function widget:Initialize()
    if Spring.IsReplay() or Spring.GetGameFrame() > 0 then
        maybeRemoveSelf()
    end
end

function widget:CommandNotify(cmdID, cmdParams, cmdOpts) -- 3 of 3 parameters
	if not (cmdID < 0 and cmdOpts.shift and cmdOpts.meta) then return false end -- Note: All multibuilds require shift
	if spGetSelUnitCount() < 2 then return false end

	if #cmdParams < 3 then return false end
	if fogEnabled and (not WG.Fog or not WG.Fog.CanBuild(-cmdID, cmdParams[1], cmdParams[3], cmdParams[4])) then
		return true
	end
	if spTestBuildOrder(-cmdID, cmdParams[1], cmdParams[2], cmdParams[3], cmdParams[4]) == 0 then return false end

	local areSpec = spGetSpecState()
	if areSpec then
		widgetHandler:RemoveWidget()
		return false
	end

	buildID = -cmdID
	buildCount = buildCount + 1
	buildLocs[buildCount] = cmdParams

	return true
end

function widget:Update()
	if buildCount == 0 then return end

	local selUnits = spGetSelUnitsSorted()
	selUnits.n = nil

	local builders = {}
	local builderCount = 0
	for uDefID, uIDs in pairs(selUnits) do
		local uBuilds = unitBuildOptions[uDefID]
		if uBuilds then
			for bi=1, #uBuilds do
				if uBuilds[bi] == buildID then
					for ui=1, #uIDs do
						builderCount = builderCount + 1
						builders[builderCount] = uIDs[ui]
					end
					break
				end
			end
		end
	end

	local groups = math.min(builderCount, buildCount)
	if groups > 0 then
		local moreBuilders = builderCount > buildCount
		local total = math.max(builderCount, buildCount)
		local ratio, excess = floor(total / groups), total % groups
		local ids, orders = {}, {}
		local first = 1
		for i = 1, groups do
			local count = ratio + (i <= excess and 1 or 0)
			if moreBuilders and count > 1 then
				local group = {}
				for j = 1, count do group[j] = builders[first + j - 1] end
				batch.same(group, -buildID, buildLocs[i], CMD.OPT_SHIFT)
			else
				-- Repeated IDs append consecutive sites to one builder. Include
				-- the one-to-one remainder even when builders outnumber sites.
				local unitID = builders[moreBuilders and first or i]
				local site = moreBuilders and i or first
				if Spring.GetUnitNoSelect(unitID) == false then
					for j = site, site + count - 1 do
						ids[#ids + 1] = unitID
						orders[#orders + 1] = {-buildID, buildLocs[j], CMD.OPT_SHIFT}
					end
				end
			end
			first = first + count
		end
		batch.paired(ids, orders)
	end

	buildLocs, buildCount = {}, 0
end
