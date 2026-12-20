--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  file:    gui_selbuttons.lua
--  brief:   adds a selected units button control panel
--  author:  Dave Rodgers
--
--  Copyright (C) 2007.
--  Licensed under the terms of the GNU GPL, v2 or later.
--
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function widget:GetInfo()
  return {
    name      = "Selected Units Buttons fix",
    desc      = "Buttons for the current selection",
    author    = "trepan, Floris",
    date      = "28 may 2015",
    license   = "GNU GPL, v2 or later",
    layer     = 0,
    enabled   = true  --  loaded by default?
  }
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local spGetModKeyState         = Spring.GetModKeyState
local spGetMouseState          = Spring.GetMouseState
local spGetMyTeamID            = Spring.GetMyTeamID
local spGetSelectedUnits       = Spring.GetSelectedUnits
local spGetSelectedUnitsCounts = Spring.GetSelectedUnitsCounts
local spGetSelectedUnitsSorted = Spring.GetSelectedUnitsSorted
local spGetTeamUnitsSorted     = Spring.GetTeamUnitsSorted
local spSelectUnitArray        = Spring.SelectUnitArray
local spSelectUnitMap          = Spring.SelectUnitMap
local spSendCommands           = Spring.SendCommands
local spGetSelectedUnitsCount  = Spring.GetSelectedUnitsCount
local columns, pitch, scale
local hoverClock

local unitTypes = 0
local activePress = false
local mouseIcon = -1
local unitCounts = {}
local rectMinX, rectMaxX, rectMinY, rectMaxY
local pictures = {}

local playSounds = true
local leftclick = 'LuaUI/Sounds/buildbar_add.wav'
local middleclick = 'LuaUI/Sounds/buildbar_click.wav'
local rightclick = 'LuaUI/Sounds/buildbar_rem.wav'

local guishaderDisabled = true
local unitDefIDs = {}  -- List for storing unitDefIDs in order
local oldIcons = WG.OtaIcons
local checkSelectedUnits = spGetSelectedUnitsCount() > 0
local sec = 0

local vsx, vsy = widgetHandler:GetViewSizes()

-- Keep hit testing current even before the next DrawScreen.
local function layout()
  if unitTypes == 0 then
    ui.Release(pictures)
    if not guishaderDisabled and WG.guishader_api then
      WG.guishader_api.RemoveRect('selectionbuttons')
      guishaderDisabled = true
    end
    return
  end

  rectMinX, rectMinY, rectMaxX, rectMaxY, columns, pitch = ui.UnitGridBounds(vsx, vsy, scale, unitTypes)
  pictures.dirty = true
  if WG.guishader_api then
    WG.guishader_api.InsertRect(rectMinX, rectMinY, rectMaxX, rectMaxY, 'selectionbuttons')
    guishaderDisabled = false
  end
end

local function drawPictures()
  ui.DrawUnitGrid(unitDefIDs, unitCounts, rectMinX, rectMinY, rectMaxX, rectMaxY, columns, pitch)
end

local function refreshSelection()
  local counts, n = spGetSelectedUnitsCounts()
  -- A different group (or a death elsewhere) can leave every count unchanged.
  if n == unitTypes and (pictures.list or pictures.ready) then
    local unchanged = true
    for i = 1, n do
      local id = unitDefIDs[i]
      if counts[id] ~= unitCounts[id] then
        unchanged = false
        break
      end
    end
    if unchanged then return end
  end
  oldIcons = WG.OtaIcons
  unitDefIDs = {}
  for id in pairs(counts) do
    unitDefIDs[#unitDefIDs + 1] = id
    -- Resolve new portraits before recording the panel.
    gl.TextureInfo(ui.Icon(id))
  end
  unitCounts, unitTypes = counts, #unitDefIDs
  table.sort(unitDefIDs)
  layout()
end

function widget:ViewResize(viewSizeX, viewSizeY)
  vsx = viewSizeX
  vsy = viewSizeY
  
  scale = 0.8 * ui.Scale(vsx, vsy)
  if unitTypes > 0 then layout() end
end

function widget:DrawScreen()
  if unitTypes > 0 then
    if Spring.IsGUIHidden() then return end
    -- Composite the whole selection once. Hover and presses stay live.
    if pictures.dirty then
      ui.Cache(pictures, drawPictures, rectMinX, rectMinY, rectMaxX - rectMinX, rectMaxY - rectMinY)
      pictures.dirty = false
    end
    ui.DrawCached(pictures)
    local x,y,lb,mb,rb = spGetMouseState()
    mouseIcon = MouseOverIcon(x, y)
    if mouseIcon >= 0 then
      local x1 = rectMinX + mouseIcon % columns * pitch
      local y1 = rectMinY + math.floor(mouseIcon / columns) * pitch
      if rb then gl.Color(1, 0.4, 0.35, 0.25)
      elseif lb or mb then gl.Color(1, 0.8, 0.4, 0.25)
      else gl.Color(1, 1, 1, 0.13) end
      gl.Rect(x1 + 1, y1 + 1, x1 + pitch - 1, y1 + pitch - 1)
      gl.Color(1, 1, 1, 1)
      if hoverClock == nil then hoverClock = os.clock() end
      if WG['tooltip'] ~= nil and os.clock() - hoverClock > 0.6 then
        WG['tooltip'].ShowTooltip('selectedunitbuttons', "\255\215\255\215Selected units\n \255\255\255\255Left click\255\210\210\210: Remove all other unit types\n \255\255\255\255Left click + CTRL\255\210\210\210: Select all units of this type on map\n \255\255\255\255Left click + ALT\255\210\210\210: Remove all by 1 unit of this unit type\n \255\255\255\255Right click\255\210\210\210: Remove that unit type from the selection\n \255\255\255\255Right click + CTRL\255\210\210\210: Only remove 1 unit from that unit type\n \255\255\255\255Middle click\255\210\210\210: Move to the center location of the selected unit(s)\n \255\255\255\255Middle click + CTRL\255\210\210\210: Move to the center off whole selection")
      end
    else
      hoverClock = nil
    end
  end
end

-- Command state changes do not affect the per-type selection counts.
function widget:SelectionChanged()
  checkSelectedUnits = spGetSelectedUnitsCount() > 0
  if not checkSelectedUnits and unitTypes > 0 then
    unitTypes, unitCounts = 0, {}
    hoverClock, activePress = nil, false
    layout()
  end
end

function widget:UnitDestroyed(unitID, unitDefID)
  if unitCounts[unitDefID] then checkSelectedUnits = true end
end

function widget:Update(dt)
  if oldIcons ~= WG.OtaIcons then
    oldIcons = WG.OtaIcons
    if unitTypes > 0 then
      for _, id in ipairs(unitDefIDs) do gl.TextureInfo(ui.Icon(id)) end
      pictures.dirty = true
    end
  end
  sec = sec + dt
  if checkSelectedUnits and sec > 0.09 then
    sec = 0
    checkSelectedUnits = false
    if spGetSelectedUnitsCount() > 0 then
      refreshSelection()
    else
      self:SelectionChanged()
    end
  end
end

function widget:Initialize()
  widget:ViewResize(vsx, vsy)
end

function widget:Shutdown()
  unitTypes = 0
  layout()
end

function widget:MousePress(x, y, button)
  mouseIcon = MouseOverIcon(x, y)
  activePress = (mouseIcon >= 0)
  return activePress
end

-------------------------------------------------------------------------------

local function LeftMouseButton(unitDefID, unitTable)
  local alt, ctrl, meta, shift = spGetModKeyState()
  local acted = false
  if (not ctrl) then
    -- Select units of icon type
    if (alt or meta) then
      acted = true
      spSelectUnitArray({ unitTable[1] })  -- Only 1
    else
      acted = true
      spSelectUnitArray(unitTable)
    end
  else
    -- Select all units of the icon type
    local sorted = spGetTeamUnitsSorted(spGetMyTeamID())
    local units = sorted[unitDefID]
    if (units) then
      acted = true
      spSelectUnitArray(units, shift)
    end
  end
  if acted and playSounds then
    Spring.PlaySoundFile(leftclick, 0.75, 'ui')
  end
end

local function MiddleMouseButton(unitDefID, unitTable)
  local alt, ctrl, meta, shift = spGetModKeyState()
  -- Center the view
  if (ctrl) then
    -- Center the view on the entire selection
    spSendCommands({"viewselection"})
  else
    -- Center the view on this type of unit
    local selUnits = spGetSelectedUnits()
    spSelectUnitArray(unitTable)
    spSendCommands({"viewselection"})
    spSelectUnitArray(selUnits)
  end
  if playSounds then
    Spring.PlaySoundFile(middleclick, 0.75, 'ui')
  end
end

local function RightMouseButton(unitDefID, unitTable)
  local alt, ctrl, meta, shift = spGetModKeyState()
  -- Remove selected units of icon type
  local selUnits = spGetSelectedUnits()
  local map = {}
  for _, uid in ipairs(selUnits) do map[uid] = true end
  for _, uid in ipairs(unitTable) do
    map[uid] = nil
    if (ctrl) then break end -- Only remove 1 unit
  end
  spSelectUnitMap(map)
  if playSounds then
    Spring.PlaySoundFile(rightclick, 0.75, 'ui')
  end
end

-------------------------------------------------------------------------------

function widget:MouseRelease(x, y, button)
  if (not activePress) then
    return -1
  end
  activePress = false
  local icon = MouseOverIcon(x, y)

  if icon < 0 then return -1 end
  local unitDefID = unitDefIDs[icon + 1]
  local unitTable = spGetSelectedUnitsSorted()[unitDefID]
  
  if unitTable == nil then
    return -1
  end
  
  if (button == 1) then
    LeftMouseButton(unitDefID, unitTable)
  elseif (button == 2) then
    MiddleMouseButton(unitDefID, unitTable)
  elseif (button == 3) then
    RightMouseButton(unitDefID, unitTable)
  end

  return -1
end

function MouseOverIcon(x, y)
  if not (pictures.list or pictures.ready) or unitTypes == 0 then return -1 end
  if x < rectMinX or x >= rectMaxX or y < rectMinY or y >= rectMaxY then return -1 end
  local index = math.floor((y - rectMinY) / pitch) * columns + math.floor((x - rectMinX) / pitch)
  return index < unitTypes and index or -1
end

function widget:IsAbove(x, y)
  local icon = MouseOverIcon(x, y)
  if (icon < 0) then
    return false
  end
  return true
end

function widget:GetTooltip(x, y)
  local ud = UnitDefs[unitDefIDs[MouseOverIcon(x, y) + 1]]
  if (not ud) then
    return ''
  end
  return ud.humanName .. ' - ' .. ud.tooltip
end

-------------------------------------------------------------------------------
-------------------------------------------------------------------------------
