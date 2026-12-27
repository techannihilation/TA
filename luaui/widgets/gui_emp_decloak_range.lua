function widget:GetInfo()
    return {
        name      = "EMP + decloak range",
        desc      = "When spy or HoldFire is selected, it displays its decloack range (orange) and emp range (blue)",
        author    = "[teh]decay aka [teh]undertaker",
        date      = "14 feb 2015",
        license   = "The BSD License",
        layer     = 0,
        version   = 5,
        enabled   = true  -- loaded by default
    }
end

-- project page on github: https://github.com/jamerlan/spy_range

--Changelog
-- v2 [teh]decay Don't draw circles when GUI is hidden
-- v3 [teh]decay Added HoldFire decloack range + set them on hold fire and hold pos
-- v4 Floris Added fade on camera distance changed to thicker and more transparant line style + options + onlyDrawRangeWhenSelected
-- v5 Floris: Renamed to EMP + decloack range and disabled autocloack


--------------------------------------------------------------------------------
-- OPTIONS
--------------------------------------------------------------------------------

local onlyDrawRangeWhenSelected	= true
local fadeOnCameraDistance		= true
local showLineGlow 				= true		-- a ticker but faint 2nd line will be drawn underneath
local opacityMultiplier			= 1.3
local fadeMultiplier			= 1.2		-- lower value: fades out sooner
local circleDivs				= 64		-- detail of range circle
local autoCloackSpy				= false

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local glColor 				= gl.Color
local glLineWidth 			= gl.LineWidth
local glDepthTest			= gl.DepthTest
local glDrawGroundCircle	= gl.DrawGroundCircle
local spIsGUIHidden = Spring.IsGUIHidden
local spGetCameraPosition = Spring.GetCameraPosition
local spGetUnitPosition = Spring.GetUnitPosition
local spIsSphereInView = Spring.IsSphereInView
local diag = math.diag
local batch = VFS.Include("LuaUI/Widgets/Include/OrderBatch.lua")

local spies  = {
    [UnitDefNames.armspy.id] = true,
    [UnitDefNames.corspy.id] = true,
    [UnitDefNames.tllspy.id] = true,
    [UnitDefNames.gok_spy.id] = true,
    [UnitDefNames.talon_spy.id] = true,
    [UnitDefNames.rumad_spy.id] = true,
}

local holdfireunits  = {
    [UnitDefNames.armst.id] = true,
    [UnitDefNames.talon_ogopogo.id] = true,
    [UnitDefNames.tlltraq.id] = true,
    [UnitDefNames.gok_mask.id] = true,
}

-- Ranges are shared by every unit of a given type, including spectators' selections.
local ranges = {}
for defID in pairs(spies) do
	local ud = UnitDefs[defID]
	local selfD = WeaponDefNames[string.lower(ud.selfDExplosion)]
	ranges[defID] = {ud.decloakDistance, selfD.damageAreaOfEffect}
end
for defID in pairs(holdfireunits) do
	ranges[defID] = {UnitDefs[defID].decloakDistance, 0}
end

local units, pending = {}

local function refreshRanges(ids)
	units = {}
	for i = 1, #ids do
		local id = ids[i]
		local range = ranges[Spring.GetUnitDefID(id)]
		if range then units[id] = range end
	end
end

function widget:Initialize()
	refreshRanges(onlyDrawRangeWhenSelected and Spring.GetSelectedUnits() or Spring.GetAllUnits())
end

if onlyDrawRangeWhenSelected then
	function widget:SelectionChanged(ids)
		refreshRanges(ids)
	end
else
	widget.PlayerChanged = widget.Initialize

	function widget:UnitEnteredLos(id)
		units[id] = ranges[Spring.GetUnitDefID(id)]
	end

	function widget:UnitLeftLos(id)
		units[id] = nil
	end
end

-- Receiving a unit calls UnitGiven after UnitTaken. Only the new owner sets defaults.
function widget:UnitCreated(id, defID, team)
	if not ranges[defID] then return end
	if not onlyDrawRangeWhenSelected then units[id] = ranges[defID] end
	if not WG.catchingUp and team == Spring.GetMyTeamID() then
		pending = pending or {}
		pending[id] = defID
	end
end

widget.UnitGiven = widget.UnitCreated

function widget:UnitFinished(id, defID, team)
	if holdfireunits[defID] or autoCloackSpy then self:UnitCreated(id, defID, team) end
end

function widget:UnitDestroyed(id)
	if units[id] then units[id] = nil end
	if pending and pending[id] then pending[id] = nil end
end

local cloak = {37382, {1}, 0}
local hold = {CMD.MOVE_STATE, {0}, 0}
local silent = {CMD.FIRE_STATE, {0}, 0}
local commands = {
	{cloak}, {hold}, {cloak, hold}, {silent},
	{cloak, silent}, {hold, silent}, {cloak, hold, silent},
}

-- Coalesce creation and completion. A factory can change the states before
-- completion, so check the requested states once at the end of the frame.
function widget:GameFramePost()
	if not pending then return end
	local work = pending
	pending = nil
	if WG.catchingUp or Spring.GetSpectatingState() then return end
	local groups, team = {}, Spring.GetMyTeamID()
	for id, defID in pairs(work) do
		if Spring.GetUnitTeam(id) == team and Spring.GetUnitDefID(id) == defID then
			local mask = Spring.GetUnitRulesParam(id, "wantcloak") == 1 and 0 or 1
			if holdfireunits[defID] then
				local fire, move = Spring.GetUnitStates(id, false)
				if move ~= 0 then mask = mask + 2 end
				if fire ~= 0 then mask = mask + 4 end
			end
			if mask ~= 0 then
				local ids = groups[mask]
				if not ids then
					ids = {}
					groups[mask] = ids
				end
				ids[#ids + 1] = id
			end
		end
	end
	for mask, ids in pairs(groups) do batch.queue(ids, commands[mask]) end
end

function widget:DrawWorldPreUnit()
	if not next(units) or spIsGUIHidden() then return end
	local camX, camY, camZ = spGetCameraPosition()

    glDepthTest(true)

    for unitID, property in pairs(units) do
        local x,y,z = spGetUnitPosition(unitID)
		if x and spIsSphereInView(x,y,z,math.max(property[1],property[2])) then
			local camDistance = diag(camX-x, camY-y, camZ-z)

			local lineWidthMinus = (camDistance/2000)
			if lineWidthMinus > 2 then
				lineWidthMinus = 2
			end
			local lineOpacityMultiplier = 0.9
			if fadeOnCameraDistance then
				lineOpacityMultiplier = (1100/camDistance)*fadeMultiplier
				if lineOpacityMultiplier > 1 then
					lineOpacityMultiplier = 1
				end
			end
			if lineOpacityMultiplier > 0.15 then
				if showLineGlow then
					glLineWidth(10)
					if property[1] > 0 then
						glColor(1, .6, .3, .03*lineOpacityMultiplier*opacityMultiplier)
						glDrawGroundCircle(x, y, z, property[1], circleDivs)
					end
					if property[2] > 0 then
						glColor(0, 0, 1, .03*lineOpacityMultiplier*opacityMultiplier)
						glDrawGroundCircle(x, y, z, property[2], circleDivs)
					end
				end
				glLineWidth(2.2-lineWidthMinus)
				if property[1] > 0 then
					glColor(1, .6, .3, .44*lineOpacityMultiplier*opacityMultiplier)
					glDrawGroundCircle(x, y, z, property[1], circleDivs)
				end
				if property[2] > 0 then
					glColor(0, 0, 1, .44*lineOpacityMultiplier*opacityMultiplier)
					glDrawGroundCircle(x, y, z, property[2], circleDivs)
				end
			end
		end
    end

    glDepthTest(false)
end
