
function widget:GetInfo()
  return {
    name      = "Take Proxy",
    desc      = "Use /take2 to take over abandoned units and resources",
    author    = "BD",
    date      = "2012",
    license   = "WTFPL",
    layer     = 0,
    enabled   = true  -- loaded by default
  }
end

function widget:PlayerChanged(playerID)
	if Spring.GetSpectatingState() and Spring.GetGameFrame() > 0 then
		widgetHandler:RemoveWidget(self)
	end
end

function widget:GameStart()
	widget:PlayerChanged()
end

local function TakeTeam()
	Spring.SendCommands({"luarules take2"})
end

function widget:Initialize()
	widgetHandler:AddAction("take2", TakeTeam)
	self:PlayerChanged()
end

function widget:Shutdown()
	widgetHandler:RemoveAction('take2')
end
