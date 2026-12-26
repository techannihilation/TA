function gadget:GetInfo()
	return {
		name = "Commander hats",
		desc = "Seasonal hats on visible commanders",
		author = "TechA contributors",
		license = "GNU GPL, v2 or later",
		layer = 1500, -- after the LuaRules LUPS wrapper
		enabled = true,
	}
end

if gadgetHandler:IsSyncedCode() then return false end
local month = os.date("*t").month
if month ~= 12 and month ~= 1 then return false end

-- Head offsets for each model, from the starting commander through Supreme.
local hats = {}
local function family(name, heights, forward, upright)
	for level = 1, 4 do
		local def = UnitDefNames[name .. (level == 1 and "" or level - 1)]
		if def then
			hats[def.id] = {
				piece = "head", priority = 1, level = level,
				pos = {0, heights[level], forward[level]},
				emitVector = upright and level == 1 and {0.1, 1, 0} or {0.3, 1, 0.2},
			}
		end
	end
end

family("armcom",     {4, 4, 5, 6},         {0.35, 0.35, 0.35, 2})
family("corcom",     {0, 0, 0, 0},         {0.35, 0.35, 0.35, 0.35})
family("tllcom",     {8.8, 8.8, 8.8, 8.8}, {0.35, 0.35, 0.35, 0.35})
family("talon_com",  {7, 7, 7, 7},         {2, 2, 2, 2}, true)
family("gok_com",    {9, 9, 10, 11},       {2, 2, 2, 2}, true)
family("rumad_king", {9, 9, 10, 11},       {2, 2, 2, 2}, true)

local lups
local attached = {}

function gadget:UnitFinished(unitID, unitDefID)
	local options = hats[unitDefID]
	if not options or attached[unitID] then return end
	options.unit = unitID
	local id = lups.AddParticles("SantaHat", options)
	options.unit = nil
	if id ~= -1 then attached[unitID] = id end
end

function gadget:UnitDestroyed(unitID)
	local id = attached[unitID]
	if id then
		lups.RemoveParticles(id)
		attached[unitID] = nil
	end
end

function gadget:Initialize()
	lups = GG.Lups
	if not lups then
		gadgetHandler:RemoveGadget(self)
		return
	end
	-- Pick up finished commanders on a LuaRules reload.
	for _, unitID in ipairs(Spring.GetAllUnits()) do
		local defID = Spring.GetUnitDefID(unitID)
		if hats[defID] and not Spring.GetUnitIsBeingBuilt(unitID) then
			self:UnitFinished(unitID, defID)
		end
	end
end

function gadget:Shutdown()
	for unitID in pairs(attached) do self:UnitDestroyed(unitID) end
end
