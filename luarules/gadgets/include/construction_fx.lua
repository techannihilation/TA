-- ARM, TALON and RUMAD share a single particle draw.
-- The engine streams position and CUS streams progress in the model SSBO.
-- One point per unit, no per-frame Lua position/visibility queries.
local fx = {}
local ids, slots = {}, {}
local changed, capacity = 0, 0
local shader, viewport, vao, vbo

function fx.Add(id)
	if slots[id] then return end
	local index = #ids + 1
	ids[index], slots[id] = id, index
	changed = changed == 0 and index or -1
end

function fx.Remove(id)
	local index = slots[id]
	if not index then return end
	local last = #ids
	if index ~= last then
		local moved = ids[last]
		ids[index], slots[moved] = moved, index
		changed = changed == 0 and index or -1
	end
	ids[last], slots[id] = nil, nil
end

local function releaseBuffer()
	if vao then vao:Delete() end
	if vbo then vbo:Delete() end
	vao, vbo, capacity = nil, nil, 0
end

function fx.Shutdown()
	releaseBuffer()
	if shader then gl.DeleteShader(shader) end
	shader, viewport = nil, nil
	ids, slots, changed = {}, {}, 0
end

local function initialize()
	shader = gl.CreateShader({
		vertex = [[
			#version 430 compatibility
		]] .. gl.GetEngineUniformBufferDef(1) .. [[

			layout(location=0) in uvec4 instData;
			// Same model buffer as cus_gl4.vert.glsl.
			struct Model {
				uvec4 flags;
				vec4 health;
				vec4 drawPos;
				vec4 speed;
				vec4 userDefined[4];
			};
			layout(std140, binding=1) readonly buffer Models { Model models[]; };
			out vec4 build;
			out float particleScale;
			out vec3 particleTeam;
			uniform vec2 halfView;
			void main() {
				uint id = instData.y;
				particleTeam = teamColor[instData.z & 0x07FFu].rgb;
				vec3 pos = models[id].drawPos.xyz;
				vec3 dims = models[id].userDefined[3].yzw;
				pos.y += dims.x;
				// Offset ARM sparks per unit and freeze them when simulation time stops.
				float phase = fract(float(models[id].flags.x >> 16) * 0.618034) * 37.0;
				build = vec4(models[id].userDefined[1].w, dims.yz, timeInfo.z + phase);
				gl_Position = vec4(pos, 1.0); // world space until particle expansion
				vec4 center = gl_ModelViewProjectionMatrix * vec4(pos + vec3(0, dims.y*0.5, 0), 1);
				// Scale widths with the projected model.
				float diameter = 2.0 * dims.z * halfView.y * abs(gl_ProjectionMatrix[1][1]);
				particleScale = (center.w > 0.0 && (models[id].flags.x & 1u) != 0u)
					? min(1.0, diameter / (360.0 * center.w)) : 0.0;
			}
		]],
		geometry = VFS.LoadFile("modelmaterials_gl4/construction_fx.geom.glsl"),
		fragment = VFS.LoadFile("modelmaterials_gl4/construction_fx.frag.glsl"),
	})
	if not shader then
		Spring.Echo("[CUS GL4] Construction particles unavailable", gl.GetShaderLog())
		shader = false
		return
	end
	viewport = gl.GetUniformLocation(shader, "halfView")
end

function fx.Draw()
	local n = #ids
	if n == 0 or shader == false then return end
	if not shader then initialize() end
	if not shader then return end
	if n > capacity then
		releaseBuffer()
		capacity = 64
		while capacity < n do capacity = capacity * 2 end
		vbo = gl.GetVBO(GL.ARRAY_BUFFER, true)
		vbo:Define(capacity, {{id=0, name="instData", type=GL.UNSIGNED_INT, size=4}})
		vao = gl.GetVAO()
		vao:AttachVertexBuffer(vbo)
		changed = -1
	end
	-- Patch a single swap/append, batch larger changes in one upload.
	if changed == -1 then
		vbo:InstanceDataFromUnitIDs(ids, 0)
	elseif changed > 0 and changed <= n then
		vbo:InstanceDataFromUnitIDs(ids[changed], 0, changed - 1)
	end
	changed = 0

	local w, h = gl.GetViewSizes()
	gl.DepthTest(true)
	gl.DepthMask(false)
	gl.Blending(GL.ONE, GL.ONE)
	gl.UseShader(shader)
	gl.Uniform(viewport, w * 0.5, h * 0.5)
	vao:DrawArrays(GL.POINTS, n)
	gl.UseShader(0)
	gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
	gl.DepthTest(false)
end

return fx
