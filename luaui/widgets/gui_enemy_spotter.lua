--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  file:    gui_enemy_spotter.lua
--  brief:   Draws transparent smoothed donuts under enemy units
--  author:  Dave Rodgers (orig. TeamPlatter edited by TradeMark)
--
--  Copyright (C) 2007.
--  Licensed under the terms of the GNU GPL, v2 or later.
--
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function widget:GetInfo()
   return {
      name      = "EnemySpotter",
      desc      = "Draws transparent smoothed donuts under enemy units (with teamcolors or predefined colors, depending on situation)",
      author    = "TradeMark  (Floris: added multiple ally color support)",
      date      = "17.03.2013",
      license   = "GNU GPL, v2 or later",
      layer     = 5,
      enabled   = false
   }
end

local spotterColor = {                            -- default color values
   {0,0,1} , {1,0,1} , {0,1,1} , {0,1,0} , {1,0.5,0} , {0,1,1} , {1,1,0} , {1,1,1} , {0.5,0.5,0.5} , {0,0,0} , {0.5,0,0} , {0,0.5,0} , {0,0,0.5} , {0.5,0.5,0} , {0.5,0,0.5} , {0,0.5,0.5} , {1,0.5,0.5} , {0.5,0.5,0.1} , {0.5,0.1,0.5},
}

-- One indexed disc for every visible enemy. The centre and outer edge fade
-- to transparent, with the original 0.13 opacity at the model radius.
local sectors = 12
local vertices, indices, instances, vao, shader, cameraPos
local capacity, dirty = 0, false
local radii, colors = {}, {}
local slots, ids, data = {}, {}, {}
local changedTeams = {}
local lastFrame, lastTick, myAlly, fullView
local validUnitID = Spring.ValidUnitID

local function createDisc()
	local mesh, elements = {0, 0, 0}, {}
	for i = 0, sectors - 1 do
		local angle = i * (2 * math.pi / sectors)
		local x, z = math.sin(angle), math.cos(angle)
		local n = #mesh
		mesh[n+1], mesh[n+2], mesh[n+3] = x, z, 0.13
		mesh[n+4], mesh[n+5], mesh[n+6] = 1.3*x, 1.3*z, 0
		local a, b = 2*i+1, 2*((i+1) % sectors)+1
		n = #elements
		elements[n+1], elements[n+2], elements[n+3] = 0, a, b
		elements[n+4], elements[n+5], elements[n+6] = a, b, b+1
		elements[n+7], elements[n+8], elements[n+9] = a, b+1, a+1
	end
	vertices = assert(gl.GetVBO(GL.ARRAY_BUFFER, false))
	vertices:Define(#mesh / 3, {{id = 0, name = "disc", size = 3}})
	vertices:Upload(mesh)
	indices = assert(gl.GetVBO(GL.ELEMENT_ARRAY_BUFFER, false))
	indices:Define(#elements, GL.UNSIGNED_INT)
	indices:Upload(elements)
end

local function resetView()
	myAlly = Spring.GetMyAllyTeamID()
	fullView = select(2, Spring.GetSpectatingState())
	local allies, index, useTeamColor = Spring.GetAllyTeamList(), 0, false
	colors = {}
	for i = 1, #allies do
		local ally = allies[i]
		if ally ~= myAlly then
			index = index + 1
			local teams = Spring.GetTeamList(ally)
			-- Keep the original palette order and small-team colour rule.
			if #allies > 1 and #teams > 0 and #teams <= 3 then useTeamColor = true end
			if useTeamColor and teams[1] then
				colors[ally] = {Spring.GetTeamColor(teams[1])}
			else
				colors[ally] = spotterColor[(index - 1) % #spotterColor + 1]
			end
		end
	end
	lastFrame = nil
end

function widget:Initialize()
	local model = gl.GetEngineModelUniformDataDef():match("{(.-)}")
	shader = gl.CreateShader({
		vertex = "#version 430 compatibility\nstruct Model {" .. model .. [[};
			layout(std140, binding = 1) readonly buffer Models { Model models[]; };
			layout(location = 0) in vec3 disc;
			layout(location = 1) in uvec4 instanceData;
			layout(location = 2) in vec4 tintRadius;
			uniform vec3 cameraPos;
			out vec4 tint;
			void main() {
				vec3 pos = models[instanceData.y].drawPos.xyz;
				vec3 delta = pos - cameraPos;
				tint = vec4(tintRadius.rgb, disc.z);
				if (dot(delta, delta) >= 5500000.0) {
					gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
					return;
				}
				pos.xz += disc.xy * tintRadius.w;
				gl_Position = gl_ModelViewProjectionMatrix * vec4(pos, 1.0);
			}
		]],
		fragment = [[#version 430 compatibility
			in vec4 tint;
			out vec4 color;
			void main() { color = tint; }
		]],
	})
	if not shader then error("EnemySpotter: " .. gl.GetShaderLog()) end
	cameraPos = gl.GetUniformLocation(shader, "cameraPos")
	createDisc()
	resetView()
end

local function releaseInstances()
	if vao then vao:Delete() end
	if instances then instances:Delete() end
end

function widget:Shutdown()
	releaseInstances()
	if vertices then vertices:Delete() end
	if indices then indices:Delete() end
	if shader then gl.DeleteShader(shader) end
end

local function upload(count)
	if count > capacity then
		releaseInstances()
		capacity = math.max(64, count, 2 * capacity)
		instances = assert(gl.GetVBO(GL.ARRAY_BUFFER, true))
		instances:Define(capacity, {
			{id = 1, name = "instanceData", size = 4, type = GL.UNSIGNED_INT},
			{id = 2, name = "tintRadius", size = 4},
		})
		vao = assert(gl.GetVAO())
		vao:AttachVertexBuffer(vertices)
		vao:AttachIndexBuffer(indices)
		vao:AttachInstanceBuffer(instances)
	end
	instances:InstanceDataFromUnitIDs(ids, 1)
	instances:Upload(data, 2, 0, 1, count * 4)
	dirty = false
end

local function remove(id)
	local slot = slots[id]
	if not slot then return end
	local last = #ids
	if slot ~= last then
		local other = ids[last]
		ids[slot], slots[other] = other, slot
		local to, from = 4 * (slot-1), 4 * (last-1)
		for j = 1, 4 do data[to+j] = data[from+j] end
		dirty = true
	end
	ids[last], slots[id] = nil, nil
end

local function add(id)
	if slots[id] then return end
	local color = colors[Spring.GetUnitAllyTeam(id)]
	if not color then return end
	local defID = Spring.GetUnitDefID(id)
	if not defID then return end
	local radius = radii[defID]
	if not radius then
		local dims = Spring.GetUnitDefDimensions(defID)
		if not dims then return end
		radius = dims.radius
		radii[defID] = radius
	end
	local slot = #ids + 1
	ids[slot], slots[id] = id, slot
	local n = 4 * (slot - 1)
	data[n+1], data[n+2], data[n+3], data[n+4] = color[1], color[2], color[3], radius
	dirty = true
end

function widget:PlayerChanged()
	if myAlly ~= Spring.GetMyAllyTeamID() or fullView ~= select(2, Spring.GetSpectatingState()) then
		resetView()
	end
end

function widget:RenderUnitDestroyed(id)
	changedTeams[id] = nil
	remove(id)
end

function widget:UnitGiven(id)
	-- A transfer can change the colour without changing any draw flags.
	remove(id)
	changedTeams[id] = true
end
widget.UnitTaken = widget.UnitGiven

function widget:DrawWorldPreUnit()
	local frame, tick = Spring.GetDrawFrame(), Spring.GetGameFrame()
	-- Flags 1 and 2 are the main opaque/alpha passes. They exclude radar
	-- contacts and icons. Recoil's changes cover only the preceding draw.
	if not lastFrame or frame ~= (lastFrame + 1) % 65536 then
		slots, ids, changedTeams = {}, {}, {}
		local visible = Spring.GetRenderUnits(3)
		for i = 1, #visible do add(visible[i]) end
	else
		-- Removed objects no longer occur in the draw changes. LuaUI only
		-- receives RenderUnitDestroyed for allies and full-view spectators.
		-- Validate the dense enemy set once per simulation tick.
		if not fullView and tick ~= lastTick then
			for i = #ids, 1, -1 do
				if not validUnitID(ids[i]) then remove(ids[i]) end
			end
		end
		local changed, flags = Spring.GetRenderUnitsDrawFlagChanged(true)
		for i = 1, #changed do
			if flags[i] % 4 ~= 0 then add(changed[i]) else remove(changed[i]) end
		end
		for id in pairs(changedTeams) do
			if (Spring.GetUnitDrawFlag(id) or 0) % 4 ~= 0 then add(id) end
			changedTeams[id] = nil
		end
	end
	lastFrame, lastTick = frame, tick
	local count = #ids
	if count == 0 then return end
	if dirty then upload(count) end
	gl.DepthTest(true)
	gl.PolygonOffset(-100, -2)
	gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
	gl.UseShader(shader)
	gl.Uniform(cameraPos, Spring.GetCameraPosition())
	vao:DrawElements(GL.TRIANGLES, 9 * sectors, 0, count)
	gl.UseShader(0)
	gl.PolygonOffset(false)
	gl.DepthTest(false)
end
