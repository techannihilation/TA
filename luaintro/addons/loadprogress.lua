
if addon.InGetInfo then
	return {
		name    = "LoadProgress",
		desc    = "",
		author  = "jK",
		date    = "2012",
		license = "GPL2",
		layer   = 0,
		enabled = true,
	}
end

------------------------------------------

require "savetable.lua"

local startTime = Spring.GetTimer()
local cachedLoadTimes = VFS.FileExists("loadprogress_cached.lua") and VFS.Include("loadprogress_cached.lua") or {}
local cachedTotalTime = cachedLoadTimes[Game.mapName]

function SG.GetLoadProgress()
    if not cachedTotalTime or cachedTotalTime <= 0 then return -1 end
    return math.min(1, Spring.DiffTimers(Spring.GetTimer(), startTime) / cachedTotalTime)
end

function addon.Shutdown()
    if not Game.mapName then return end
    cachedLoadTimes[Game.mapName] = Spring.DiffTimers(Spring.GetTimer(), startTime)
    table.save(cachedLoadTimes, "loadprogress_cached.lua")
end
