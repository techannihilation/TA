-- Recoil drops NETMSG_AICOMMANDS above 8192 bytes. The header is 17 bytes,
-- each unit ID costs 2, and our orders have at most 4 floats + 7 metadata bytes.
local giveOne = Spring.GiveOrderToUnitArray
local giveMany = Spring.GiveOrderArrayToUnitArray

local function slice(list, first, limit)
	if first == 1 and #list <= limit then return list end
	local part = {}
	for i = first, math.min(first + limit - 1, #list) do
		part[i - first + 1] = list[i]
	end
	return part
end

local function same(ids, cmd, params, options)
	for i = 1, #ids, 4000 do
		giveOne(slice(ids, i, 4000), cmd, params, options)
	end
end

-- All units receive the entire queue, in order.
local function queue(ids, orders)
	if #orders == 1 then
		local order = orders[1]
		return same(ids, order[1], order[2], order[3])
	end
	for i = 1, #ids, 1024 do
		local group = slice(ids, i, 1024)
		for j = 1, #orders, 256 do
			giveMany(group, slice(orders, j, 256), false)
		end
	end
end

-- Only pass selectable units. Recoil filters IDs independently of the orders.
local function paired(ids, orders)
	for i = 1, #ids, 320 do
		giveMany(slice(ids, i, 320), slice(orders, i, 320), true)
	end
end

return { same = same, queue = queue, paired = paired }
