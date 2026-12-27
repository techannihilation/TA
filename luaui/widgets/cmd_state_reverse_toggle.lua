function widget:GetInfo()
  return {
    name      = "State Reverse Toggle",
    desc      = "Makes all buttons with 3 or more states reverse toggleable",
    author    = "Google Frog, Deadnight Warrior",
    date      = "Oct 2, 2009",
    license   = "GNU GPL, v2 or later",
    layer     = 0,
    enabled   = true  --  loaded by default?
  }
end

local spGetSelectedUnits = Spring.GetSelectedUnits
local batch = VFS.Include("LuaUI/Widgets/Include/OrderBatch.lua")
local spGetActiveCmdDesc = Spring.GetActiveCmdDesc
local spGetCmdDescIndex = Spring.GetCmdDescIndex

function widget:Initialize()
	if Spring.IsReplay() or Spring.GetGameFrame() > 0 then
	    widget:PlayerChanged()
  	end
end

function widget:PlayerChanged(playerID)
	if Spring.GetSpectatingState() and Spring.GetGameFrame() > 0 then
		widgetHandler:RemoveWidget(self)
	end
end

function widget:GameStart()
	widget:PlayerChanged()
end

function widget:CommandNotify(id, params, options)
	if not options.right then return end
	local index = spGetCmdDescIndex(id)
	local button = index and spGetActiveCmdDesc(index)
	if not (button and button.params and #button.params > 3) then return end

	local state = params[1] - 2
	if state < 0 then state = state + #button.params - 1 end
	batch.same(spGetSelectedUnits(), id, {state}, 0)
	return true
end
