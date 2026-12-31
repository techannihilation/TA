-- Recoil draws all allied builders as one pass after DrawWorld. Changing
-- allyBuildBox alone still reveals underwater outlines. Replace this pass
-- only for hidden orders or a dynamic alliance outside the lobby group.
local colors = {buildbox = {0, 1, 0, 0.9}, allybuildbox = {0.8, 0.8, 0.2, 0.9}}
local onShift = true
for line in (VFS.LoadFile("cmdcolors.txt", VFS.RAW_FIRST) or ""):gmatch("[^\r\n]+") do
	local key, r, g, b, a = line:lower():match("^%s*(%w+)%s+(%S+)%s*(%S*)%s*(%S*)%s*(%S*)")
	if key == "buildboxesonshift" then onShift = tonumber(r) ~= 0 end
	if colors[key] and tonumber(r) and tonumber(g) and tonumber(b) then
		colors[key] = {tonumber(r), tonumber(g), tonumber(b), tonumber(a) or 1}
	end
end
local builders = {}
for id, def in pairs(UnitDefs) do
	if def.isBuilder and not def.isFactory then builders[#builders + 1] = id end
end
local suppressed, frame, outlines, hidden
local function restore()
	if suppressed then Spring.LoadCmdColorsConfig("buildBox " .. table.concat(colors.buildbox, " ")) end
	suppressed = false
end

local function collect(ally, team, bots)
	outlines, hidden = {}, false
	for _, owner in ipairs(Spring.GetTeamList(ally)) do
		for _, id in ipairs(Spring.GetTeamUnitsByDefs(owner, builders) or {}) do
			for i = 1, Spring.GetUnitCommandCount(id) or 0 do
				local cmd, _, _, x, _, z, facing = Spring.GetUnitCurrentCommand(id, i)
				if cmd and cmd < 0 and z then
					if not WG.Fog.CanBuild(-cmd, x, z, facing) then
						hidden = true
					elseif not bots[owner] then
						local def = UnitDefs[-cmd]
						local dx, dz = def.xsize * Game.squareSize / 2, def.zsize * Game.squareSize / 2
						if (facing or 0) % 2 == 1 then dx, dz = dz, dx end
						local bx, by, bz = Spring.Pos2BuildPos(-cmd, x, 0, z, facing or 0)
						outlines[#outlines + 1] = {bx - dx, bz - dz, bx + dx, bz + dz, by + 1,
							owner == team and colors.buildbox or colors.allybuildbox}
					end
				end
			end
		end
	end
end

local function rectangle(box)
	gl.Vertex(box[1], box[5], box[2])
	gl.Vertex(box[3], box[5], box[2])
	gl.Vertex(box[3], box[5], box[4])
	gl.Vertex(box[1], box[5], box[4])
end

local function draw(ally, team, bots, outsideAlly)
	local _, command = Spring.GetActiveCommand()
	local _, _, _, shift = Spring.GetModKeyState()
	if colors.buildbox[4] <= 0 or Spring.GetSelectedUnitsCount() == 0
		or not ((command and command < 0) or (onShift and shift)) then return restore() end
	local current = Spring.GetGameFrame()
	if frame ~= current then
		collect(ally, team, bots)
		frame = current
	end
	if not hidden and not outsideAlly then return restore() end
	if not suppressed then Spring.LoadCmdColorsConfig("buildBox 0 1 0 0") end
	suppressed = true
	gl.PushAttrib(GL.ENABLE_BIT + GL.CURRENT_BIT + GL.COLOR_BUFFER_BIT)
	gl.DepthTest(false)
	gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
	for _, box in ipairs(outlines) do
		gl.Color(box[6])
		gl.BeginEnd(GL.LINE_LOOP, rectangle, box)
	end
	gl.PopAttrib()
end

return {Draw = draw, Restore = restore}
