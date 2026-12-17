local Fixture = dofile("tests/terraform/fixture.lua")

local function start(height, speed)
	local f = Fixture.Create()
	UnitDefs[f.unitDefID].buildSpeed = speed or 300
	f:LoadGadget()
	assert(f:Start(f:Wall(height)))
	return f
end

local function near(actual, expected)
	return math.abs(actual - expected) < 1e-8
end

-- This short wall covers 35 grid samples of 8 x 8 elmos each.
for _, height in ipairs({6, -6}) do
	local f = start(height)
	assert(f:Task().remainingFrames == 240)
	f:Step(239)
	assert(f.writes == 0 and near(f.energySpent, 239 * 1.68))
	f:Step()
	assert(not f:Task() and near(f.energySpent, 35 * 64 * 6 * 0.03))
	assert(f.heights[256][256] == height)
end

local f = start(6)
f.energy = 0
f:Step(15)
assert(f:Task().remainingFrames == 240 and f:Task().state == "paused")
f.energy = 0.84
f:Step()
assert(f:Task().remainingFrames == 239.5 and f.energy == 0)
f.energy = 20000
f.stunned = true
f:Step(5)
assert(f.energySpent == 0.84)
f.stunned = false
f:Step(240)
assert(not f:Task() and near(f.energySpent, 403.2))

-- Above the minimum duration, scale the original rounded frame count.
f = start(6, 2)
assert(f:Task().remainingFrames == 8 * math.ceil(210 / (2 * 40) * 30))
f:Step(1)
local spent = f.energySpent
f.command = nil
f:Step(800)
assert(not f:Task() and f.energySpent == spent and f.writes == 0)

-- Recoil drops the footprint when the script move type is destroyed, even
-- if the player cancelled before the gadget changed the height map.
local function checkFootprint(name, cancel, initiallyBlocking)
	local world = Fixture.Create()
	local id, def = 12, UnitDefNames[name].id
	UnitDefs[def] = {isBuilding = true, xsize = 6, zsize = 6, customParams = {}}
	local enabled, tag, blocking = false, 0, initiallyBlocking
	Spring.ValidUnitID = function(unit) return unit == id or unit == world.unitID end
	Spring.GetUnitBuildFacing = function() return 0 end
	Spring.GetUnitBlocking = function(unit)
		assert(unit == id)
		return blocking, true, true, true, false, false, true
	end
	Spring.SetUnitBlocking = function(unit, value)
		assert(unit == id)
		blocking = value
	end
	Spring.MoveCtrl = {
		IsEnabled = function(unit) return unit == id and enabled end,
		Enable = function(unit) assert(unit == id) enabled = true end,
		Disable = function() enabled, blocking = false, false end,
		SetNoBlocking = function(_, value) blocking = not value end,
		SetTag = function(_, value) tag = value end,
		GetTag = function() return tag end,
		SetPosition = function() end,
	}
	world:LoadGadget()
	world.gadget:UnitCreated(id, def)
	assert(world:Start(world:Wall(6)))
	assert(enabled and blocking == initiallyBlocking)
	if cancel then world.command = nil end
	world:Step(cancel and 1 or world:Task().remainingFrames)
	assert(not enabled and not world:Task())
	assert(blocking == initiallyBlocking, name .. " lost its original blocking state")
end

checkFootprint("armgeo_mini", false, true)
checkFootprint("armgeo", true, true)
checkFootprint("armsolar", false, true)
checkFootprint("armsolar", false, false)
print("Manual terraform tests passed")
