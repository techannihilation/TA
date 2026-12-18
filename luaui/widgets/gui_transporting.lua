--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  file:    gui_transporting.lua
--  brief:   Display the units currently being transported
--  author:  Dave Rodgers
--
--  Copyright (C) 2007.
--  Licensed under the terms of the GNU GPL, v2 or later.
--
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function widget:GetInfo()
  return {
    name      = "Transporting",
    desc      = "Display the units being transported",
    author    = "trepan",
    date      = "Jan 8, 2007",
    license   = "GNU GPL, v2 or later",
    layer     = 0,
    enabled   = true  --  loaded by default?
  }
end

-------------------------------------------------------------------------------
-------------------------------------------------------------------------------

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local vsx, vsy = widgetHandler:GetViewSizes()
local transportID, cargoFrame, passengers
local ids, counts, pictures = {}, {}, {}
local oldIcons = WG.OtaIcons

function widget:ViewResize(w, h)
  vsx, vsy = w, h
  pictures.dirty = true
end

function widget:SelectionChanged(units)
  transportID, cargoFrame, passengers = nil, nil, nil
  if #units == 1 then
    local def = UnitDefs[Spring.GetUnitDefID(units[1])]
    if def and def.transportCapacity > 0 and def.transportMass > 0 then
      transportID = units[1]
    end
  end
  if not transportID then ui.Release(pictures) end
end

function widget:Initialize()
  if Spring.GetSelectedUnitsCount() == 1 then
    self:SelectionChanged(Spring.GetSelectedUnits())
  end
end

-- Passengers can die without an unload event. Read the manifest at most
-- once per simulation frame and only rebuild portraits when it changes.
local function updateCargo()
  local frame = Spring.GetGameFrame()
  if frame == cargoFrame then return end
  cargoFrame = frame

  local units = Spring.GetUnitIsTransporting(transportID)
  if not units or #units == 0 then
    if #ids > 0 then
      ids, counts = {}, {}
      ui.Release(pictures)
    end
    passengers = nil
    return
  end
  if passengers and #units == #passengers then
    local same = true
    for i = 1, #units do
      if units[i] ~= passengers[i] then same = false break end
    end
    if same then return end
  end
  passengers, ids, counts = units, {}, {}
  for _, uid in ipairs(units) do
    local id = Spring.GetUnitDefID(uid)
    if id then
      if not counts[id] then ids[#ids + 1] = id end
      counts[id] = (counts[id] or 0) + 1
    end
  end
  table.sort(ids)
  pictures.dirty = true
end

function widget:DrawScreen()
  if not transportID or Spring.IsGUIHidden() then return end
  updateCargo()
  if #ids == 0 then return end

  if pictures.dirty or oldIcons ~= WG.OtaIcons then
    local x, y, right, top, columns, pitch = ui.UnitGridBounds(vsx, vsy, ui.Scale(vsx, vsy), #ids, true)
    for _, id in ipairs(ids) do gl.TextureInfo(ui.Icon(id)) end
    local function drawCargo()
      ui.DrawUnitGrid(ids, counts, x, y, right, top, columns, pitch)
    end
    ui.Cache(pictures, drawCargo, x, y, right - x, top - y)
    pictures.dirty, oldIcons = false, WG.OtaIcons
  end
  ui.DrawCached(pictures)
end

function widget:Shutdown()
  ui.Release(pictures)
end
