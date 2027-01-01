function widget:GetInfo()
	return {
		name = "Fog of War Placement",
		desc = "Suspend the terrain-dependent engine build preview outside known ground",
		author = "Tech Annihilation",
		layer = -90000,
		enabled = true,
		required = true,
		handler = true,
	}
end

if not Spring.GetModOptions().mo_fogofwar then return false end

-- SetEngineBuildSquareRendering(false) only hides the grid. Recoil would
-- still draw a red/green model based on the actual terrain and features.
local suspended, queued, switching
local escape = Spring.GetKeyCode("esc")

local function selectCommand(index)
	switching = true
	local success = Spring.SetActiveCommand(index)
	switching = false
	return success
end

local function allowed(id, mx, my)
	local def = UnitDefs[-id]
	local _, pos = Spring.TraceScreenRay(mx, my, true, true, false, not def.floatOnWater)
	if not pos or not WG.Fog then return false end
	local x, z = pos[1], pos[3]
	-- A starting deposit may be known on an otherwise black patch. Do not
	-- call Mex Snap from here, as that can select a distant deposit.
	if def.extractsMetal > 0 and WG.Fog.IsExplored(x, z) then return true end
	if def.needGeo then
		return WG.Fog.IsScouted(x, z) or WG.Fog.CanBuild(-id, x, z, Spring.GetBuildFacing())
	end
	return WG.Fog.CanBuild(-id, x, z, Spring.GetBuildFacing())
end

local function update(click)
	if Spring.GetGameFrame() <= 0 or Spring.GetSpectatingState() then return end
	local _, active, kind = Spring.GetActiveCommand()
	if active and (active >= 0 or kind ~= CMDTYPE.ICON_BUILDING) then
		suspended, queued = nil, nil
		return
	end
	local id = active or suspended
	if not id then return end
	-- Clearing the engine command resets CGuiHandler::needShift. Preserve
	-- its usual release behavior across a suspended or restored queue.
	if queued == id and not select(4, Spring.GetModKeyState()) then
		if active then selectCommand(nil) end
		suspended, queued = nil, nil
		return
	end
	local mx, my, left, _, right = Spring.GetMouseState()
	if not allowed(id, mx, my) then
		if active and selectCommand(nil) then suspended = id end
	elseif suspended and (click or (not left and not right)) then
		local index = Spring.GetCmdDescIndex(id)
		local desc = index and Spring.GetActiveCmdDesc(index)
		if desc and desc.type == CMDTYPE.ICON_BUILDING then selectCommand(index) end
		suspended = nil
	end
end

-- Update before context-build alternatives and recheck after camera motion,
-- before Recoil's world and minimap draw passes.
function widget:Update()
	update()
end

function widget:DrawWorldPreUnit()
	update()
end

function widget:ActiveCommandChanged()
	if not switching then suspended, queued = nil, nil end
end

function widget:SelectionChanged()
	suspended, queued = nil, nil
end

function widget:CommandNotify(id, params, options)
	if id < 0 and id == select(2, Spring.GetActiveCommand()) and options.shift and not Spring.GetInvertQueueKey() then
		queued = id
	end
end

function widget:KeyPress(key)
	if suspended and key == escape and not Spring.IsUserWriting() then
		suspended, queued = nil, nil
		return true
	end
end

function widget:MousePress(x, y, button)
	if (button ~= 1 and button ~= 3) or Spring.GetGameFrame() <= 0 then return end
	if not suspended then
		local _, _, kind = Spring.GetActiveCommand()
		if kind ~= CMDTYPE.ICON_BUILDING then return end
	end
	if widgetHandler:WidgetAt(x, y) then return end
	update(true)
	if not suspended then return end
	if button == 3 then suspended, queued = nil, nil end
	-- Do not turn a rejected build into a selection or a default move.
	return true
end
