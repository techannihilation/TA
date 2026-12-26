function widget:GetInfo()
  return {
    name      = "GroupMove",
    desc      = "Expands destination of multiple unit movement (1.0)",
    author    = "TheFatController",
    date      = "16 August, 2010",
    license   = "MIT",
    layer     = 0,
    enabled   = true  --  loaded by default?
  }
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local GetSelectedUnits = Spring.GetSelectedUnits
local GetUnitPosition = Spring.GetUnitPosition
local GiveOrderArrayToUnitArray = Spring.GiveOrderArrayToUnitArray
local CMD_MOVE = CMD.MOVE
local sqrt = math.sqrt
-- A homogeneous MOVE pair needs 14 bytes. Keep packets below Recoil's 8192-byte limit.
local batchSize = 512

function widget:CommandNotify(id, params, options)
	if id ~= CMD_MOVE or options.alt or not params[3] or not options.coded then
		return false
	end

	local units = GetSelectedUnits()
	local n = #units
	if n <= 1 then return false end

	local mx, my, mz = params[1], params[2], params[3]
	local tx, tz = 0, 0
	local minx, minz = math.huge, math.huge
	local maxx, maxz = 0, 0
	local xs, zs = {}, {}
	for i = 1, n do
		local x, _, z = GetUnitPosition(units[i])
		xs[i], zs[i] = x, z
		tx, tz = tx + x, tz + z
		if x < minx then minx = x end
		if x > maxx then maxx = x end
		if z < minz then minz = z end
		if z > maxz then maxz = z end
	end
	tx, tz = tx / n, tz / n

	local gather = (mx < maxx and mx > minx and mz < maxz and mz > minz) and 0.666 or 1
	local maxOffset = 4 + math.min(n * 6, 300)
	local maxOffsetSq = maxOffset * maxOffset
	local ids, orders = {}, {}
	for first = 1, n, batchSize do
		local count = math.min(batchSize, n - first + 1)
		for j = 1, count do
			local i = first + j - 1
			local dx, dz = (xs[i] - tx) * gather, (zs[i] - tz) * gather
			local distSq = dx * dx + dz * dz
			if distSq > maxOffsetSq then
				local scale = maxOffset / sqrt(distSq)
				dx, dz = dx * scale, dz * scale
			end
			ids[j] = units[i]
			-- Recoil copies the packet immediately. Reuse its Lua tables for the next chunk.
			if orders[j] then
				local target = orders[j][2]
				target[1], target[3] = mx + dx, mz + dz
			else
				orders[j] = {CMD_MOVE, {mx + dx, my, mz + dz}, options.coded}
			end
		end
		for j = count + 1, #ids do ids[j], orders[j] = nil, nil end
		GiveOrderArrayToUnitArray(ids, orders, true)
	end
	return true
end
