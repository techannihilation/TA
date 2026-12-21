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

local builderWorkTime = {}
local min, max = 5000,0
for uDefID, uDef in pairs(UnitDefs) do
  if uDef.isBuilder then
    local buildSpeed = uDef.buildSpeed or 220
    if buildSpeed > max then max = buildSpeed end
    if buildSpeed < min then max = buildSpeed end

    local OldMax, OldMin, NewMax, NewMin = 220,5000,0.2,2.2
    local OldRange = (OldMax - OldMin)
    local NewRange = (NewMax - NewMin)
    buildSpeed = (((buildSpeed - OldMin) * NewRange) / OldRange) + NewMin
    --Spring.Echo(uDef.name, uDef.buildSpeed,value)
    builderWorkTime[uDefID] = buildSpeed
  end
end
--Spring.Echo("min buildpower is ", min) --220
--Spring.Echo("max buildpower is ", max) --5000

local spGetFactoryCommands = Spring.GetFactoryCommands
local spGetUnitCommands    = Spring.GetUnitCommands

local function GetCmdTag(unitID)
    local cmdTag = 0
    local cmds = spGetFactoryCommands(unitID,1)
	if (cmds) then
		local cmd = cmds[1]
		if cmd then
			cmdTag = cmd.tag
		end
	end
	if cmdTag == 0 then
		local cmds = spGetUnitCommands(unitID,1)
		if (cmds) then
			local cmd = cmds[1]
			if cmd then
				cmdTag = cmd.tag
			end
        end
	end
	return cmdTag
end


-------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------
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

--// Speed-ups
local GetUnitRadius        = Spring.GetUnitRadius
local GetFeatureRadius     = Spring.GetFeatureRadius
local spGetFeatureDefID    = Spring.GetFeatureDefID
local spGetTeamColor       = Spring.GetTeamColor
local spGetGameFrame       = Spring.GetGameFrame
local spIsUnitInView       = Spring.IsUnitInView

local type  = type
local pairs = pairs

-------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------

if (not GetFeatureRadius) then
  GetFeatureRadius = function(featureID)
    local fDefID = spGetFeatureDefID(featureID)
    return (FeatureDefs[fDefID].radius or 0)
  end
end


local function SetTable(table,arg1,arg2,arg3,arg4)
  table[1] = arg1
  table[2] = arg2
  table[3] = arg3
  table[4] = arg4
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


local function CopyMergeTables(table1,table2)
  local ret = {}
  CopyTable(ret,table2)
  CopyTable(ret,table1)
  return ret
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  �� some basic functions ��
--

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

local terraformerNanoPieces = VFS.Include("luarules/configs/terraformerNanoPieces.lua") or {}

local function GetTerraformNanoPieces(unitID, unitDefID)
	local nanoPieces = Spring.GetUnitNanoPieces(unitID)
	if nanoPieces and #nanoPieces > 0 then
		return nanoPieces
	end

	local configuredPieceNames = terraformerNanoPieces[unitDefID]
	if configuredPieceNames then
		local pieceMap = Spring.GetUnitPieceMap(unitID) or {}
		nanoPieces = {}
		for i = 1, #configuredPieceNames do
			local pieceName = configuredPieceNames[i]
			local pieceID = pieceMap[pieceName]
			if pieceID ~= nil then
				nanoPieces[#nanoPieces + 1] = pieceID
			end
		end
		if #nanoPieces > 0 then
			return nanoPieces
		end
	end

	local fallbackPiece = Spring.GetUnitRootPiece(unitID)
	if fallbackPiece ~= nil then
		nanoPieces = {fallbackPiece}
		return nanoPieces
	end
	return {}
end

local function AddTerraformNanoEffect(task, frame, totalNanoEmitters, myFullview)
	if task.state ~= "working" then
		return totalNanoEmitters
	end

	local unitID = tonumber(task.unitID)
	if not unitID or (unitID + frame) % updateFramerate ~= 0 or not Spring.ValidUnitID(unitID) then
		return totalNanoEmitters
	end

	local unitDefID = Spring.GetUnitDefID(unitID)
	local teamID = Spring.GetUnitTeam(unitID)
	local allyID = Spring.GetUnitAllyTeam(unitID)
	if not unitDefID or not teamID or not allyID then
		return totalNanoEmitters
	end
	if not myFullview and Spring.GetMyAllyTeamID() ~= allyID then
		return totalNanoEmitters
	end
	if Spring.IsUnitIcon(unitID) then
		return totalNanoEmitters
	end

	local cmdTag = GetCmdTag(unitID)
	if cmdTag == 0 then
		return totalNanoEmitters
	end

	local nanoPieces = GetTerraformNanoPieces(unitID, unitDefID)
	totalNanoEmitters = totalNanoEmitters + #nanoPieces
	if totalNanoEmitters > maxNewNanoEmitters then
		return totalNanoEmitters
	end

	local strength = builderWorkTime[unitDefID] or 1
	local teamColor = {Spring.GetTeamColor(teamID)}
	local endpos = {task.anchorX, task.nanoY or task.anchorY, task.anchorZ}
	for i = 1, #nanoPieces do
		local nanoPieceID = nanoPieces[i]
		local nanoParams = {
			targetID = -1,
			isFeature = false,
			unitpiece = nanoPieceID,
			unitID = unitID,
			unitDefID = unitDefID,
			teamID = teamID,
			allyID = allyID,
			nanopiece = nanoPieceID,
			targetpos = endpos,
			count = strength * updateFramerate,
			streamThickness = 4 + strength * 0.34,
			color = teamColor,
			type = "restore",
			targetradius = 30,
			terraform = true,
			inversed = false,
			cmdTag = cmdTag,
		}

		local nanoSettings = CopyMergeTables(NanoFx.default, nanoParams)
		ExecuteLuaCode(nanoSettings)
		Lups.AddParticles(nanoSettings.fxtype, nanoSettings)
	end
	return totalNanoEmitters
end

function gadget:GameFrame(frame)
	if not Lups or currentNanoEffect == NanoFxNone then return end

	local builders = buildersByFrame[frame % updateFramerate]
	local terraformTasks = SYNCED.terraformPreviewTasks
	if #builders == 0 and not terraformTasks then return end

	local totalNanoEmitters = 0
	local _, myFullview = Spring.GetSpectatingState()
	for _, task in pairs(terraformTasks or {}) do
		totalNanoEmitters = AddTerraformNanoEffect(task, frame, totalNanoEmitters, myFullview)
		if totalNanoEmitters >= maxNewNanoEmitters then return end
	end

	for i = 1, #builders do
		if totalNanoEmitters >= maxNewNanoEmitters then break end
		local unitID = builders[i]
		local unitDefID = Spring.GetUnitDefID(unitID)
		local buildpower = builderWorkTime[unitDefID]
		if buildpower then
			local strength = (Spring.GetUnitCurrentBuildPower(unitID) or 1) * buildpower
			if (strength > 0) then
				local type, target, isFeature = Spring.Utilities.GetUnitNanoTarget(unitID)
				if (target) then
					--Spring.Echo("IsUnitIcon", Spring.IsUnitIcon(unitID), unitID, "   Is Target Icon", Spring.IsUnitIcon(target),target)
                        if not Spring.IsUnitIcon(unitID) and (myFullview or Spring.GetMyAllyTeamID() == Spring.GetUnitAllyTeam(unitID)) or
                        not isFeature and not (Spring.IsUnitIcon(unitID) and Spring.IsUnitIcon(target)) and (myFullview or Spring.GetMyAllyTeamID() == Spring.GetUnitAllyTeam(unitID)) or (myFullview or Spring.GetMyAllyTeamID() == Spring.GetUnitAllyTeam(target)) then
						local endpos
						local radius = 30
						if (type=="restore") then
							endpos = target
							radius = target[4]
							target = -1
						elseif (not isFeature) then
							radius = (GetUnitRadius(target) or 1) * 0.80
						else
							radius = (GetFeatureRadius(target) or 1) * 0.80
						end

						local terraform = false
						local inversed  = false
						if (type=="restore") then
							terraform = true
						elseif (type=="reclaim") then
							inversed  = true
						end

						--[[
						if (type=="reclaim") and (strength > 0) then
							--// reclaim is done always at full speed
							strength = 1
						end
						]]--

						local cmdTag = GetCmdTag(unitID)
						local teamID = Spring.GetUnitTeam(unitID)
						local allyID = Spring.GetUnitAllyTeam(unitID)
						local teamColor = {Spring.GetTeamColor(teamID)}
						local nanoPieces = Spring.GetUnitNanoPieces(unitID) or {}

						totalNanoEmitters = totalNanoEmitters + #nanoPieces
						if totalNanoEmitters > maxNewNanoEmitters then
							break
						end

						for j=1,#nanoPieces do
							local nanoPieceID = nanoPieces[j]
							--local nanoPieceIDAlt = Spring.GetUnitScriptPiece(unitID, nanoPieceID)
							--if (unitID+frame)%60 == 0 then
							--	Spring.Echo("Nanopiece nums (output)", j, UnitDefs[unitDefID].name, nanoPieceID, nanoPieceIDAlt)
							--end

							local nanoParams = {
								targetID     = target,
								isFeature    = isFeature,
								unitpiece    = nanoPieceID,
								unitID       = unitID,
								unitDefID    = unitDefID,
								teamID       = teamID,
								allyID       = allyID,
								nanopiece    = nanoPieceID,
								targetpos    = endpos,
								count        = strength*updateFramerate,
								streamThickness = 4+strength*0.34,
								color        = teamColor,
								type         = type,
								targetradius = radius,
								terraform    = terraform,
								inversed     = inversed,
								cmdTag       = cmdTag, --//used to end the fx when the command is finished
							}

							local nanoSettings = CopyMergeTables(NanoFx.default, nanoParams)
							ExecuteLuaCode(nanoSettings)
							Lups.AddParticles(nanoSettings.fxtype, nanoSettings)
						end
					end
				end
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
