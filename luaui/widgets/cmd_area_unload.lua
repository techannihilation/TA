
function widget:GetInfo()
  return {
    name      = "Area unload",
    desc      = "Makes area unloads deterministic with equal distanced drops (not random) ",
    author    = "Doo",
    date      = "April 2018",
    license   = "GNU GPL, v2 or later",
    handler   = true,
    layer     = 0,
    enabled   = true  --  loaded by default?
  }
end

local batch = VFS.Include("LuaUI/Widgets/Include/OrderBatch.lua")
local phiSquared = ((math.sqrt(5) + 1) / 2)^2

function widget:CommandNotify(id, params, options)
	if id ~= CMD.UNLOAD_UNITS then return end
	local radius = params[4]
	if not radius or radius < 64 then return false end

	local _, _, _, shift = Spring.GetModKeyState()
	local selected = Spring.GetSelectedUnits()
	local units = {}
	for i = 1, #selected do
		local unitID = selected[i]
		if Spring.FindUnitCmdDesc(unitID, id) and Spring.GetUnitNoSelect(unitID) == false then
			units[#units + 1] = unitID
		end
	end

	local n = #units
	if n == 0 then return true end
	if not shift then batch.same(units, CMD.STOP, {}, 0) end

	-- Keep the original spiral and its outer ring in selection order.
	local ring = math.floor(math.sqrt(n))
	local scale = math.sqrt(n - (ring + 1) / 2)
	local orders = {}
	for k = 1, n do
		local r = k > n - ring and 1 or math.sqrt(k - 0.5) / scale
		local theta = 2 * math.pi * k / phiSquared
		local x = params[1] + r * math.cos(theta) * radius
		local z = params[3] + r * math.sin(theta) * radius
		orders[k] = {CMD.UNLOAD_UNIT, {x, Spring.GetGroundHeight(x, z), z}, CMD.OPT_SHIFT}
	end
	batch.paired(units, orders)
	return true
end
