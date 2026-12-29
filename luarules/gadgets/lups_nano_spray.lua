-- $Id: lups_nano_spray.lua 3171 2008-11-06 09:06:29Z det $
-------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------

function gadget:GetInfo()
  return {
    name      = "LupsNanoSpray",
    desc      = "Wraps the nano spray to LUPS",
    author    = "jK",
    date      = "2008-2012",
    license   = "GNU GPL, v2 or later",
    layer     = 0,
    enabled   = true
  }
end

if (gadgetHandler:IsSyncedCode()) then
-------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------
  --// bw-compability
  local alreadyWarned = 0
  local function WarnDeprecated()
	if (alreadyWarned<10) then
		alreadyWarned = alreadyWarned + 1
		Spring.Log("LUPS", LOG.WARNING, "LUS/COB: QueryNanoPiece is deprecated! Use Spring.SetUnitNanoPieces() instead!")
	end
  end

  function gadget:Initialize()
	GG.LUPS = GG.LUPS or {}
	GG.LUPS.QueryNanoPiece = WarnDeprecated
	gadgetHandler:RegisterGlobal("QueryNanoPiece", WarnDeprecated)
  end

  function gadget:Shutdown()
	gadgetHandler:DeregisterGlobal("QueryNanoPiece")
  end

-------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------
else
------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------

local Lups  --// Lua Particle System

-------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------

-- Only the unsynced emitter uses build speeds and command tags.
local builderWorkTime = {}
for id, def in pairs(UnitDefs) do
	if def.isBuilder then
		local speed = def.buildSpeed or 220
		builderWorkTime[id] = ((speed - 5000) * (0.2 - 2.2)) / (220 - 5000) + 2.2
	end
end

local GetFactoryCommands = Spring.GetFactoryCommands
local GetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local GetUnitRadius = Spring.GetUnitRadius
local GetFeatureRadius = Spring.GetFeatureRadius
local spGetTeamColor = Spring.GetTeamColor
local spGetGameFrame = Spring.GetGameFrame
local type = type
local pairs = pairs

local function GetCmdTag(unitID)
	-- A factory's production queue is distinct from orders given to new units.
	local factory = GetFactoryCommands(unitID, 1)
	local cmd = factory and factory[1]
	if cmd and cmd.tag ~= 0 then return cmd.tag end
	local _, _, tag = GetUnitCurrentCommand(unitID)
	return tag or 0
end

local function CopyTable(outtable,intable)
  for i,v in pairs(intable) do
    if (type(v)=='table') then
      if (type(outtable[i])~='table') then outtable[i] = {} end
      CopyTable(outtable[i],v)
    else
      outtable[i] = v
    end
  end
end


local supportedFxs = {}
local function fxSupported(fxclass)
  if (supportedFxs[fxclass]~=nil) then
    return supportedFxs[fxclass]
  else
    supportedFxs[fxclass] = Lups.HasParticleClass(fxclass)
    return supportedFxs[fxclass]
  end
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
-- Lua StrFunc parsing and execution
--

local loadstring = loadstring
local pcall = pcall
local function ParseLuaStrFunc(strfunc)
  local luaCode = [[
    return function(count,inversed)
      local limcount = (count/6)
            limcount = limcount/(limcount+1)
      return ]] .. strfunc .. [[
    end
  ]]

  local luaFunc = loadstring(luaCode)
  local success,ret = pcall(luaFunc)

  if (success) then
    return ret
  else
    Spring.Echo("LUPS(NanoSpray): parsing error in user function: \n" .. ret)
    return function() return 0 end
  end
end

local function ParseLuaCode(t)
  for i,v in pairs(t) do
    if (type(v)=="string")and(i~="texture")and(i~="fxtype") then
      t[i] = ParseLuaStrFunc(v)
    end
  end
end

local function ExecuteLuaCode(t)
  for i,v in pairs(t) do
    if (type(v)=="function") then
      t[i]=v(t.count,t.inversed)
    end
  end
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  �� NanoSpray handling ��
--

local currentNanoEffect
local maxNewNanoEmitters

local NanoFxNone = 3
local NanoFx = {
  lasers = {
    fxtype          = "NanoLasers",
    alpha           = "0.2+count/120",
    corealpha       = "0.2+count/60",
    corethickness   = "count/120",
    streamThickness = "0.5+10*count/40",
    streamSpeed     = "limcount*0.15",
    priority        = 1,
  },
  particles = {
    fxtype      = "NanoParticles",
    alpha       = 0.50,
    delaySpread = 5,
    size        = 6,
    sizeSpread  = 4,
    sizeGrowth  = 0.65,
    rotSpeed    = 0.1,
    rotSpread   = 360,
    --texture     = "bitmaps/Other/Poof.png",
    texture     = "bitmaps/nano.tga",
    particles   = 1.5,
    priority    = 1,
  },
}

NanoFx.default = NanoFx.particles

-------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------

-- Visit each builder on its original (unitID + frame) % 30 == 0 tick.
local updateFramerate = 30
local buildersByFrame = {}
local builderSlots = {}

function gadget:UnitFinished(unitID, unitDefID)
	if not Lups or currentNanoEffect == NanoFxNone or not builderWorkTime[unitDefID] or builderSlots[unitID] then
		return
	end
	local builders = buildersByFrame[(-unitID) % updateFramerate]
	builders[#builders + 1] = unitID
	builderSlots[unitID] = #builders
end

function gadget:UnitDestroyed(unitID)
	local slot = builderSlots[unitID]
	if not slot then return end
	local builders = buildersByFrame[(-unitID) % updateFramerate]
	local last = builders[#builders]
	builders[slot] = last
	builderSlots[last] = slot
	builders[#builders] = nil
	builderSlots[unitID] = nil
end

local function emitNano(unitID, unitDefID, strength, fullView, remaining)
	local action, target, isFeature = Spring.Utilities.GetUnitNanoTarget(unitID)
	if not target then return 0 end
	local allyID = Spring.GetUnitAllyTeam(unitID)
	if not fullView then
		local viewer = Spring.GetMyAllyTeamID()
		local ownBeam = viewer == allyID and (not Spring.IsUnitIcon(unitID)
			or (not isFeature and not Spring.IsUnitIcon(target)))
		if not ownBeam and viewer ~= Spring.GetUnitAllyTeam(target) then return 0 end
	end

	-- Reserve the complete emitter group before reading its command and color.
	local pieces = Spring.GetUnitNanoPieces(unitID)
	local count = pieces and #pieces or 0
	if count == 0 or count > remaining then return count end
	local getRadius = isFeature and GetFeatureRadius or GetUnitRadius
	local radius = (getRadius(target) or 1) * 0.80
	local cmdTag = GetCmdTag(unitID)
	local teamID = Spring.GetUnitTeam(unitID)
	local r, g, b, a = spGetTeamColor(teamID)

	for j = 1, count do
		local settings = {
			targetID = target, isFeature = isFeature,
			unitpiece = pieces[j], nanopiece = pieces[j],
			unitID = unitID, unitDefID = unitDefID,
			teamID = teamID, allyID = allyID,
			count = strength * updateFramerate,
			streamThickness = 4 + strength * 0.34,
			color = {r, g, b, a},
			type = action, targetradius = radius,
			inversed = action == "reclaim", cmdTag = cmdTag,
		}
		CopyTable(settings, NanoFx.default)
		ExecuteLuaCode(settings)
		Lups.AddParticles(settings.fxtype, settings)
	end
	return count
end

function gadget:GameFrame(frame)
	if not Lups or currentNanoEffect == NanoFxNone then return end
	local builders = buildersByFrame[frame % updateFramerate]
	if #builders == 0 then return end

	local remaining = maxNewNanoEmitters
	local _, fullView = Spring.GetSpectatingState()
	for i = 1, #builders do
		if remaining <= 0 then break end
		local unitID = builders[i]
		local unitDefID = Spring.GetUnitDefID(unitID)
		local buildpower = builderWorkTime[unitDefID]
		if buildpower then
			local strength = (Spring.GetUnitCurrentBuildPower(unitID) or 1) * buildpower
			if strength > 0 then
				remaining = remaining - emitNano(unitID, unitDefID, strength, fullView, remaining)
			end
		end
	end
end

local function InitNanoEffects()
	builderSlots = {}
	buildersByFrame = {}
	if currentNanoEffect == NanoFxNone then return end

	NanoFx.default = currentNanoEffect == 2 and NanoFx.particles or NanoFx.lasers
	for i = 0, updateFramerate - 1 do
		buildersByFrame[i] = {}
	end
	for _, unitID in ipairs(Spring.GetAllUnits()) do
		gadget:UnitFinished(unitID, Spring.GetUnitDefID(unitID))
	end

  --// init user custom nano fxs
    for _,fx in pairs(Lups.Config or {}) do
    if (fx and (type(fx)=='table') and fx.fxtype) then
      local fxType = fx.fxtype
      local fxSettings = fx

            if (fxType)and
                    ((fxType:lower()=="nanolasers")or
                            (fxType:lower()=="nanoparticles"))and
         (fxSupported(fxType))and
         (fxSettings)
      then
                NanoFx.default = fxSettings
      end
    end
  end

    for fxname,fx in pairs(NanoFx) do
        local NanoEffx = NanoFx[fxname]
        NanoEffx.delaySpread = 30
        NanoEffx.fxtype = NanoEffx.fxtype:lower()
        if ((Spring.GetConfigInt("NanoEffect",1) or 1) == 1) and ((NanoEffx.fxtype=="nanolasers") or (NanoEffx.fxtype=="nanolasersshader")) then
            NanoEffx.flare = true
        end

        --// parse lua code in the table, so we can execute it later
        ParseLuaCode(NanoEffx)
    end
    end

function gadget:Update()
	if spGetGameFrame() < 1 then return end
	if not GG.Lups then
		Lups = nil
		return
	end

	maxNewNanoEmitters = Spring.GetConfigInt("NanoBeamAmount", 6) or 6
	local effect = Spring.GetConfigInt("LupsNanoEffect", 1) or 1
	if Lups ~= GG.Lups or currentNanoEffect ~= effect then
		Lups = GG.Lups
		currentNanoEffect = effect
		InitNanoEffects()
	end
end

-------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------
end
