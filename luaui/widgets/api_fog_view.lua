function widget:GetInfo()
	return {
		name = "Fog of War View",
		desc = "Share the current lobby alliance's exploration with the interface",
		author = "Tech Annihilation",
		layer = -100000,
		enabled = true,
		required = true,
	}
end

if not Spring.GetModOptions().mo_fogofwar then return false end

local Fog = VFS.Include("common/fog_view.lua")
local view = Fog.New(function() return WG.startResources end)
local ally, team, full, revision
local bots, boxes, outsideAlly = {}

function view.HideOrders(id)
	return not full and (bots[id] or (id and Spring.GetTeamAllyTeamID(id) ~= ally))
end

function widget:TeamChanged()
	if boxes then boxes.Restore() end
	boxes, outsideAlly = nil, false
	if full then return end
	local alliedBot = false
	for _, id in ipairs(Spring.GetTeamList()) do
		if id ~= Spring.GetGaiaTeamID() then
			bots[id] = select(4, Spring.GetTeamInfo(id, false)) or (Spring.GetTeamLuaAI(id) or "") ~= ""
			if Spring.GetTeamAllyTeamID(id) == ally then
				alliedBot = alliedBot or bots[id]
			elseif Spring.AreTeamsAllied(id, team) then
				-- The native queue pass includes dynamic alliances. Other
				-- lobby alliances do not share their exploration with us.
				outsideAlly = true
			end
		end
	end
	if alliedBot or outsideAlly then boxes = VFS.Include("LuaUI/Widgets/Include/FogBuildBoxes.lua") end
end

local function reset()
	local spec, all = Spring.GetSpectatingState()
	ally, team, full = Spring.GetMyAllyTeamID(), Spring.GetMyTeamID(), spec and all
	revision = nil
	view.Reset(ally, team, full)
	widget:TeamChanged()
end

local function receive(source, owner, all, version, offset, delta)
	if ally ~= source or team ~= owner or full ~= all then reset() end
	if ally ~= source or team ~= owner or full ~= all then return false end
	if version == revision then return true end
	if offset == 0 then
		view.Reset(ally, team, full, delta)
	elseif offset ~= #view.GetGrid() then
		return false
	else
		view.Append(delta or {})
	end
	revision = version
	return true
end

function widget:Initialize()
	reset()
	WG.Fog = view
	widgetHandler:RegisterGlobal("FogReceive", receive)
end

function widget:PlayerChanged()
	local spec, all = Spring.GetSpectatingState()
	if ally ~= Spring.GetMyAllyTeamID() or team ~= Spring.GetMyTeamID() or full ~= (spec and all) then reset() end
end

function widget:DrawWorld()
	if boxes then boxes.Draw(ally, team, bots, outsideAlly) end
end

function widget:Shutdown()
	if boxes then boxes.Restore() end
	widgetHandler:DeregisterGlobal("FogReceive")
	WG.Fog = nil
end
