function widget:GetInfo()
  return {
    name      = "Morph Indicator",
    desc      = "Shows ability to morph next to allied units",
    author    = "numpty based on trepan's rank widget",
    date      = "01 May 2010",
    license   = "GNU GPL, v2 or later",
    layer     = 5,
    enabled   = true
  }
end

include('Headers/billboard.lua')

local GetUnitExperience = Spring.GetUnitExperience
local glTexture = gl.Texture
local glDrawFuncAtUnit = gl.DrawFuncAtUnit
local glTranslate = gl.Translate
local glBillboard = gl.BillboardFixed
local glTexRect = gl.TexRect

local CMD_MORPH = 31410
local iconsize = 33
local iconoffset = 14
local rankTexBase = 'LuaUI/Images/Ranks/'
local rankTextures = {
  rankTexBase .. 'rank1.png',
  rankTexBase .. 'rank3.png',
  rankTexBase .. 'star.png',
}

-- Keep the four-second XP refresh, spread over smaller groups of eligible units.
local groupCount = 16
local interval = 4 / groupCount
local elapsed, group = 0, 0
local morphTypes = {}
local tracked = {}
local ready = {}
local notified = {}
local myAllyTeamID
local tooHigh, highPing = true, false

local function DrawStatus(high, fps, ping)
  tooHigh, highPing = high, ping
end

local function LoadMorphTypes()
  local defs = VFS.Include('LuaRules/Configs/morph_defs_techa.lua', nil, VFS.RAW_FIRST)
  for name, options in pairs(defs) do
    local ud = UnitDefNames[name]
    if ud then
      if options.into then options = {options} end
      local levels, seen = {}, {}
      for _, option in ipairs(options) do
        if option.xp and not seen[option.xp] then
          levels[#levels + 1] = option.xp
          seen[option.xp] = true
        end
      end
      if #levels > 0 then
        table.sort(levels)
        morphTypes[ud.id] = {levels = levels, height = ud.height + iconoffset, name = ud.humanName}
      end
    end
  end
end

local function SetUnitRank(unitID, morph)
  local xp = GetUnitExperience(unitID)
  if not xp then
    tracked[unitID % groupCount][unitID] = nil
    ready[unitID], notified[unitID] = nil, nil
    return
  end

  local rank = 0
  for i = 1, #morph.levels do
    if xp < morph.levels[i] then break end
    rank = i
    if rank == #rankTextures then break end
  end
  ready[unitID] = rankTextures[rank]
end

local function TrackUnit(unitID, morph)
  tracked[unitID % groupCount][unitID] = morph
  SetUnitRank(unitID, morph)
end

local function RefreshAllies(allyTeamID)
  myAllyTeamID = allyTeamID
  ready, notified = {}, {}
  for i = 0, groupCount - 1 do tracked[i] = {} end
  for _, teamID in ipairs(Spring.GetTeamList(allyTeamID)) do
    local byDef = Spring.GetTeamUnitsSorted(teamID)
    for defID, morph in pairs(morphTypes) do
      if byDef[defID] then
        -- Unit indices can be sparse across definitions.
        for _, unitID in pairs(byDef[defID]) do
          TrackUnit(unitID, morph)
        end
      end
    end
  end
end

function widget:Initialize()
  widgetHandler:RegisterGlobal('DrawManager_mphi', DrawStatus)
  LoadMorphTypes()
  RefreshAllies(Spring.GetMyAllyTeamID())
end

function widget:Shutdown()
  widgetHandler:DeregisterGlobal('DrawManager_mphi')
  for _, texture in ipairs(rankTextures) do gl.DeleteTexture(texture) end
end

function widget:Update(deltaTime)
  elapsed = elapsed + deltaTime
  if elapsed < interval then return end
  elapsed = elapsed % interval

  local allyTeamID = Spring.GetMyAllyTeamID()
  if allyTeamID ~= myAllyTeamID then
    RefreshAllies(allyTeamID)
    return
  end

  for unitID, morph in pairs(tracked[group]) do
    SetUnitRank(unitID, morph)
  end
  group = (group + 1) % groupCount
end

function widget:UnitCreated(unitID, unitDefID)
  local morph = morphTypes[unitDefID]
  if morph and Spring.IsUnitAllied(unitID) then
    TrackUnit(unitID, morph)
  end
end

function widget:UnitDestroyed(unitID, unitDefID)
  if not morphTypes[unitDefID] then return end
  tracked[unitID % groupCount][unitID] = nil
  ready[unitID], notified[unitID] = nil, nil
end

function widget:UnitGiven(unitID, unitDefID)
  self:UnitDestroyed(unitID, unitDefID)
  self:UnitCreated(unitID, unitDefID)
end

function widget:GameFrame(frame)
  if not next(ready) then return end

  if frame % 4 == 0 and WG.hoverID and WG.hoverID >= CMD_MORPH and WG.hoverID <= CMD_MORPH + 200 then
    local morphable = {}
    for _, unitID in ipairs(Spring.GetSelectedUnits()) do
      if ready[unitID] then morphable[#morphable + 1] = unitID end
    end
    if #morphable > 0 then Spring.SelectUnitArray(morphable, false) end
  end

  if frame % 129 == 0 then
    local myTeam = Spring.GetMyTeamID()
    for unitID in pairs(ready) do
      if not notified[unitID] and Spring.GetUnitTeam(unitID) == myTeam then
        local morph = tracked[unitID % groupCount][unitID]
        Spring.Echo("\255\255\225\001" .. morph.name .. " Is Ready For Morph")
        notified[unitID] = true
      end
    end
  end
end

local function DrawUnitFunc(yshift)
  glTranslate(0, yshift, 0)
  glBillboard()
  glTexRect(-iconsize + 10.5, -9, 10.5, iconsize - 9)
end

function widget:DrawWorld()
  if tooHigh or highPing or not next(ready) or Spring.IsGUIHidden() then return end

  gl.CreateBillboard()
  gl.DepthMask(true)
  gl.DepthTest(true)
  gl.AlphaTest(GL.GREATER, 0.01)
  local bound
  for unitID, texture in pairs(ready) do
    if texture ~= bound then
      glTexture(texture)
      bound = texture
    end
    local morph = tracked[unitID % groupCount][unitID]
    glDrawFuncAtUnit(unitID, false, DrawUnitFunc, morph.height)
  end
  glTexture(false)
  gl.AlphaTest(false)
  gl.DepthTest(false)
  gl.DepthMask(false)
end
