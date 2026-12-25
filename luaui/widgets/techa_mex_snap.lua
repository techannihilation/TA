-- Inspired by the original Mex Snap widget by Niobium.
function widget:GetInfo()
	return {
		name = "techa_mex_snap",
		desc = "Snap extractors to full spots or the best nearby yield on veins",
		author = "TechA contributors",
		license = "GNU GPL, v2 or later",
		layer = -2, -- Resolve the order before Build Split and CommandInsert.
		enabled = true,
		handler = true,
	}
end

local floor, min, max = math.floor, math.min, math.max
local getMetal = Spring.GetMetalAmount
local cell = Game.metalMapSquareSize
local width, height = Spring.GetMetalMapSize()
local radius = Game.extractorRadius
local step = Game.squareSize * 2
local pull = 96
local reach = radius + pull
local radiusSq, reachSq = radius * radius, reach * reach
local offsets = {}

-- Offsets from Pos2BuildPos preserve the footprint's grid alignment in every facing.
for dz = -pull, pull, step do
	for dx = -pull, pull, step do
		local d = dx*dx + dz*dz
		if d > 0 and d <= pull*pull then
			offsets[#offsets+1] = {dx = dx, dz = dz, distance = d}
		end
	end
end
table.sort(offsets, function(a, b)
	if a.distance ~= b.distance then return a.distance < b.distance end
	if a.dz ~= b.dz then return a.dz < b.dz end
	return a.dx < b.dx
end)

local function covers(spot, x, z)
	for i = 1, #spot do
		local point = spot[i]
		local dx, dz = point.x - x, point.z - z
		-- Recoil tests cell centres strictly inside the extraction circle.
		if dx*dx + dz*dz >= radiusSq then return false end
	end
	return true
end

-- Follow the entire connected spot, even when its far end is outside
-- the search window. Stop as soon as it is too long for one extractor.
local function readSpot(cx, cz, seen, x, z)
	local spot = {{x = cx, z = cz}}
	seen[cz * width + cx] = spot
	local left, right, top, bottom = cx, cx, cz, cz
	local i = 1
	while i <= #spot do
		local point = spot[i]
		local px, pz = point.x, point.z
		left, right = min(left, px), max(right, px)
		top, bottom = min(top, pz), max(bottom, pz)
		if (right-left)*cell >= 2*radius or (bottom-top)*cell >= 2*radius then return end
		for nz = max(0, pz - 1), min(height - 1, pz + 1) do
			for nx = max(0, px - 1), min(width - 1, px + 1) do
				local key = nz * width + nx
				-- Only a vein can have an unfinished flood fill. Do not
				-- mistake the rest of that vein for another small spot.
				if seen[key] and seen[key] ~= spot then return end
				if not seen[key] and getMetal(nx, nz) > 0 then
					seen[key] = spot
					spot[#spot+1] = {x = nx, z = nz}
				end
			end
		end
		point.x, point.z = (px + 0.5) * cell, (pz + 0.5) * cell
		i = i + 1
	end
	-- A diagonal vein can exceed the diameter while fitting in the bounding
	-- square. Only borderline shapes need an exact fit test on the build grid.
	local w, h = (right-left)*cell + step, (bottom-top)*cell + step
	if w*w + h*h < 4*radiusSq then return spot end
	local x0 = x + step * math.ceil(((right + 0.5)*cell - radius - x) / step)
	local z0 = z + step * math.ceil(((bottom + 0.5)*cell - radius - z) / step)
	for pz = z0, (top + 0.5)*cell + radius, step do
		for px = x0, (left + 0.5)*cell + radius, step do
			if covers(spot, px, pz) then return spot end
		end
	end
end

local function isMetalField(left, right, top, bottom)
	-- A few empty cells in a noisy field should not turn it into a vein.
	local holes = (right - left + 1) * (bottom - top + 1) * 0.1
	for cz = top, bottom do
		for cx = left, right do
			if getMetal(cx, cz) <= 0 then
				holes = holes - 1
				if holes < 0 then return false end
			end
		end
	end
	return true
end

-- Long veins have no 100% placement. Sum the actual metal under each
-- extraction circle, keeping the nearest buildable position on ties.
local function bestOnVein(defID, x, y, z, facing, top, bottom)
	-- Prefix sums let every candidate reuse the same strip of metal
	-- readings. Pad off-map columns with zero instead of clamping the metal.
	local left, right = floor((x - reach)/cell), floor((x + reach)/cell)
	local rows = {}
	for cz = top, bottom do
		local row, sum = {[left - 1] = 0}, 0
		for cx = left, right do
			if cx >= 0 and cx < width then sum = sum + getMetal(cx, cz) end
			row[cx] = sum
		end
		if sum > 0 then rows[cz] = row end
	end

	-- All candidate centres differ by whole metal cells. Calculate the
	-- circle's open interval once per row, then translate it with the building.
	local spans = {}
	for cz = floor((z - radius)/cell), floor((z + radius)/cell) do
		local dz = (cz + 0.5) * cell - z
		if dz*dz < radiusSq then
			local half = math.sqrt(radiusSq - dz*dz)
			spans[#spans+1] = {z = cz, before = floor((x-half)/cell - 0.5),
				last = math.ceil((x+half)/cell - 0.5) - 1}
		end
	end
	local function yieldAt(dx, dz)
		local total = 0
		for i = 1, #spans do
			local span = spans[i]
			local row = rows[span.z + dz]
			if row then total = total + (row[span.last + dx] - row[span.before + dx]) end
		end
		return total
	end
	local best, bestX, bestZ = yieldAt(0, 0)
	for i = 1, #offsets do
		local dx, dz = offsets[i].dx, offsets[i].dz
		local px, pz = x + dx, z + dz
		local amount = yieldAt(dx / cell, dz / cell)
		if amount > best and Spring.TestBuildOrder(defID, px, y, pz, facing) > 0 then
			best, bestX, bestZ = amount, px, pz
		end
	end
	if bestX then return Spring.Pos2BuildPos(defID, bestX, y, bestZ, facing) end
end

local function findPosition(defID, x, y, z, facing)
	local left = max(0, floor((x - reach) / cell))
	local right = min(width - 1, floor((x + reach) / cell))
	local top = max(0, floor((z - reach) / cell))
	local bottom = min(height - 1, floor((z + reach) / cell))

	-- No magnet on continuous metal, including a noisy field or a map edge.
	if isMetalField(left, right, top, bottom) then return end
	local spots, seen, vein = {}, {}, false
	for cz = top, bottom do
		local dz = (cz + 0.5) * cell - z
		for cx = left, right do
			local dx = (cx + 0.5) * cell - x
			if dx*dx + dz*dz < reachSq and not seen[cz * width + cx] and getMetal(cx, cz) > 0 then
				local spot = readSpot(cx, cz, seen, x, z)
				if spot then
					if covers(spot, x, z) then return end
					spots[#spots+1] = spot
				else
					vein = true
				end
			end
		end
	end
	if vein then return bestOnVein(defID, x, y, z, facing, top, bottom) end
	if #spots == 0 then return end
	for i = 1, #offsets do
		local offset = offsets[i]
		local px, pz = x + offset.dx, z + offset.dz
		for j = 1, #spots do
			if covers(spots[j], px, pz) then
				if Spring.TestBuildOrder(defID, px, y, pz, facing) > 0 then
					return Spring.Pos2BuildPos(defID, px, y, pz, facing)
				end
				break
			end
		end
	end
end

-- Share one short-lived preview with Initial Queue and Prospector. Read
-- live metal again on click, including during start-position selection.
local preview = {}
local function buildPosition(defID, x, y, z, facing, confirm)
	local bx, by, bz = Spring.Pos2BuildPos(defID, x, y, z, facing)
	local now = Spring.GetDrawSeconds()
	if confirm or preview.id ~= defID or preview.facing ~= facing
		or preview.x ~= bx or preview.z ~= bz or now >= preview.expires then
		preview.id, preview.facing, preview.x, preview.z = defID, facing, bx, bz
		preview.expires = now + 0.1
		preview.sx, preview.sy, preview.sz = findPosition(defID, bx, by, bz, facing)
	end
	if preview.sx then return preview.sx, preview.sy, preview.sz, bx, by, bz end
	return bx, by, bz
end

function widget:Initialize()
	if Spring.GetSpectatingState() then
		widgetHandler:RemoveWidget(self)
		return
	end
	WG.techa_mex_snap = buildPosition
end

function widget:Shutdown()
	WG.techa_mex_snap = nil
end

function widget:GameStart()
	preview.id = nil
end

function widget:PlayerChanged()
	if Spring.GetSpectatingState() then widgetHandler:RemoveWidget(self) end
end

local function isExtractor(cmd)
	return cmd and cmd < 0 and UnitDefs[-cmd] and UnitDefs[-cmd].extractsMetal > 0
end

local function line(x, y, z, bx, by, bz)
	gl.Vertex(x, y, z)
	gl.Vertex(bx, by, bz)
end

function widget:DrawWorld()
	local _, cmd = Spring.GetActiveCommand()
	if not isExtractor(cmd) then return end
	local mx, my = Spring.GetMouseState()
	local _, pos = Spring.TraceScreenRay(mx, my, true, true)
	if not pos then return end
	local facing = Spring.GetBuildFacing()
	local x, y, z, bx, by, bz = buildPosition(-cmd, pos[1], pos[2], pos[3], facing)
	if not bx then return end

	gl.DepthTest(false)
	gl.Color(1, 1, 0, 0.5)
	gl.LineWidth(1.5)
	gl.BeginEnd(GL.LINES, line, x, y, z, bx, by, bz)
	gl.LineWidth(1)
	gl.DepthTest(GL.LEQUAL)
	gl.Color(1, 1, 1, 0.5)
	gl.PushMatrix()
	gl.Translate(x, y, z)
	gl.Rotate(90 * facing, 0, 1, 0)
	gl.UnitShape(-cmd, Spring.GetMyTeamID(), false, true, true)
	gl.PopMatrix()
	gl.Color(1, 1, 1, 1)
	gl.DepthTest(false)
end

local forwarding = false
function widget:CommandNotify(cmd, params, options)
	if forwarding or not isExtractor(cmd) or not params[3] then return end
	local facing = params[4] or Spring.GetBuildFacing()
	local x, y, z, moved = buildPosition(-cmd, params[1], params[2], params[3], facing, true)
	if not moved then return end

	local order = {x, y, z, facing}
	forwarding = true
	local handled = widgetHandler:CommandNotify(cmd, order, options)
	forwarding = false
	if not handled then Spring.GiveOrder(cmd, order, options.coded) end
	return true
end
