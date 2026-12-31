--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  file:    widgets.lua
--  brief:   the widget manager, a call-in router
--  author:  Dave Rodgers
--
--  Copyright (C) 2007.
--  Licensed under the terms of the GNU GPL, v2 or later.
--
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------


function pwl() -- ???  (print widget list)
  for k,v in ipairs(widgetHandler.widgets) do
    print(k, v.whInfo.layer, v.whInfo.name)
  end
end


include("utils.lua")
include("system.lua")
include("callins.lua")
include("savetable.lua")


local gl = gl

local CONFIG_FILENAME    = LUAUI_DIRNAME .. 'Config/' .. Game.modShortName .. '.lua'
local WIDGET_DIRNAME     = LUAUI_DIRNAME .. 'Widgets/'

local SELECTOR_BASENAME = 'widget_selector.lua'

local SAFEWRAP = 1
-- 0: disabled
-- 1: enabled, but can be overriden by widget.GetInfo().unsafe
-- 2: always enabled

local SAFEDRAW = false  -- requires SAFEWRAP to work
local glPopAttrib  = gl.PopAttrib
local glPushAttrib = gl.PushAttrib
local section = 'widgets.lua'


--------------------------------------------------------------------------------

-- Bind the widget selector instead of the default screenshot action.

Spring.SendCommands({
  "unbindkeyset Any+f11",
  "bind f11 luaui selector",
  "echo LuaUI: bound F11 to the widget selector"
})


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  the widgetHandler object
--

widgetHandler = {

  widgets = {},

  configData = {},
  orderList = {},

  knownWidgets = {},
  knownCount = 0,
  knownChanged = true,

  commands = {},
  customCommands = {},
  inCommandsChanged = false,

  autoUserWidgets = true,

  actionHandler = include("actions.lua"),

  WG = {}, -- shared table for widgets

  globals = {}, -- global vars/funcs

  mouseOwner = nil,
  ownedButton = 0,


  xViewSize    = 1,
  yViewSize    = 1,
  xViewSizeOld = 1,
  yViewSizeOld = 1,
}


-- these call-ins are set to 'nil' if not used
-- they are setup in UpdateCallIns()
local flexCallIns = {
  'GamePreload',
  'GameStart',
  'GameOver',
  'GamePaused',
  'GameFrame',
  'GameFramePost',
  'GameSetup',
  'TeamDied',
  'TeamChanged',
  'PlayerChanged',
  'PlayerAdded',
  'PlayerRemoved',
  'ShockFront',
  'WorldTooltip',
  'MapDrawCmd',
  'ActiveCommandChanged',
  'CameraRotationChanged',
  'CameraPositionChanged',
  'DefaultCommand',
  'UnitCreated',
  'UnitFinished',
  'UnitFromFactory',
   'UnitReverseBuilt',
  'UnitDestroyed',
  'UnitDestroyedByTeam',
  'RenderUnitDestroyed',
  'UnitExperience',
  'UnitTaken',
  'UnitGiven',
  'UnitIdle',
  'UnitCommand',
  'UnitCmdDone',
  'UnitDamaged',
  'UnitStunned',
  'UnitEnteredRadar',
  'UnitEnteredLos',
  'UnitLeftRadar',
  'UnitLeftLos',
  'UnitEnteredWater',
  'UnitEnteredAir',
  'UnitLeftWater',
  'UnitLeftAir',
  'UnitSeismicPing',
  'UnitLoaded',
  'UnitUnloaded',
  'UnitCloaked',
  'UnitDecloaked',
  'UnitMoveFailed',
  'MetaUnitAdded',
  'MetaUnitRemoved',
  'StockpileChanged',
  'SelectionChanged',
  'DrawGenesis',
  'DrawGroundDeferred',
  'DrawWorld',
  'DrawWorldPreUnit',
  'DrawPreDecals',
  'DrawWorldPreParticles',
  'DrawWorldShadow',
  'DrawWorldReflection',
  'DrawWorldRefraction',
  'DrawUnitsPostDeferred',
  'DrawFeaturesPostDeferred',
  'DrawScreenEffects',
  'DrawScreenPost',
  'DrawInMiniMap',
  'DrawOpaqueUnitsLua',
  'DrawOpaqueFeaturesLua',
  'DrawAlphaUnitsLua',
  'DrawAlphaFeaturesLua',
  'DrawShadowUnitsLua',
  'DrawShadowFeaturesLua',
  'SunChanged',
  'FeatureCreated',
  'FeatureDestroyed',
  'UnsyncedHeightMapUpdate',
  'RecvSkirmishAIMessage',
}
local flexCallInMap = {}
for _,ci in ipairs(flexCallIns) do
  flexCallInMap[ci] = true
end

local callInLists = {
  'FontsChanged',
  'GameProgress', -- needed for automation even with the top bar disabled
  'RecvLuaMsg',
  'Shutdown',
  'Update',
  'TextCommand',
  'CommandNotify',
  'AddConsoleLine',
  'ViewResize',
  'DrawScreen',
  'KeyPress',
  'KeyRelease',
  'MousePress',
  'MouseWheel',
  'ControllerAdded',
  'ControllerRemoved',
  'ControllerConnected',
  'ControllerDisconnected',
  'ControllerRemapped',
  'ControllerButtonUp',
  'ControllerButtonDown',
  'ControllerAxisMotion',
  'JoyAxis',
  'JoyHat',
  'JoyButtonDown',
  'JoyButtonUp',
  'IsAbove',
  'GetTooltip',
  'GroupChanged',
  'CommandsChanged',
  'LanguageChanged',
  'UnitBlocked',
  'VisibleUnitAdded',
  'VisibleUnitRemoved',
  'VisibleUnitsChanged',
  'AlliedUnitAdded',
  'AlliedUnitRemoved',
  'AlliedUnitsChanged',
  'UnitSale',
  'UnitSold',
  'VisibleExplosion',
  'Barrelfire',
  'CrashingAircraft',
  'ClearMapMarks',
  'RecvFromSynced',
  'TextInput',
  'DownloadQueued',
  'DownloadStarted',
  'DownloadFinished',
  'DownloadFailed',
  'DownloadProgress',
-- these use mouseOwner instead of lists
--  'MouseMove',
--  'MouseRelease',
}

-- append the flex call-ins
for _,uci in ipairs(flexCallIns) do
  table.insert(callInLists, uci)
end


-- initialize the call-in lists
do
  for _,listname in ipairs(callInLists) do
    widgetHandler[listname..'List'] = {}
  end
end


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  Reverse integer iterator for drawing
--

local function rev_iter(t, key)
  if (key <= 1) then
    return nil
  else
    local nkey = key - 1
    return nkey, t[nkey]
  end
end

local function ripairs(t)
  return rev_iter, t, (1 + #t)
end


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function widgetHandler:LoadConfigData()
  -- The first run uses widget defaults until SaveConfigData creates the file.
  if not VFS.FileExists(CONFIG_FILENAME, VFS.RAW_ONLY) then return end
  local chunk, err = loadfile(CONFIG_FILENAME)
  if not chunk then
    Spring.Log(section, LOG.ERROR, err)
    return
  end
  setfenv(chunk, {math = {huge = math.huge}})
  local ok, config = pcall(chunk)
  if not ok or type(config) ~= "table" then
    Spring.Log(section, LOG.ERROR, ok and "Invalid widget configuration" or config)
    return
  end
  self.orderList = config.order or {}
  self.configData = config.data or {}
  self.knownChanged = true
end


function widgetHandler:SaveConfigData()
--  self:LoadConfigData()
  if self.blankOutConfig or self.__blankOutConfig then
    local filetable = {
      order = {},
      data = {},
    }
    table.save(filetable, CONFIG_FILENAME, '-- Widget Custom data and order, order = 0 disabled widget')
    return
  end

  local filetable = {}
  for i,w in ipairs(self.widgets) do
    if (w.GetConfigData) then
      self.configData[w.whInfo.name] = select(2, pcall(w.GetConfigData))
    end
    self.orderList[w.whInfo.name] = i
  end
  filetable.order = self.orderList
  filetable.data = self.configData
  table.save( filetable, CONFIG_FILENAME, '-- Widget Custom data and order, order = 0 disabled widget')
end


function widgetHandler:SendConfigData()
  self:LoadConfigData()
  for i,w in ipairs(self.widgets) do
    local data = self.configData[w.whInfo.name]
    if (w.SetConfigData and data) then
      w:SetConfigData(data)
    end
  end
end


--------------------------------------------------------------------------------


local function GetWidgetInfo(name, mode)

  do return end -- FIXME

  local lines = VFS.LoadFile(name, mode)

  local infoLines = {}

  for line in lines:gmatch('([^\n]*)\n') do
    if (not line:find('^%s*%-%-')) then
      if (line:find('[^\r]')) then
        break -- not commented, not a blank line
      end
    end
    local s, e, source = line:find('^%s*%-%-%>%>(.*)')
    if (source) then
      table.insert(infoLines, source)
    end
  end

  local info = {}
  local chunk, err = loadstring(table.concat(infoLines, '\n'))
  if (not chunk) then
    Spring.Log(section, LOG.INFO, 'not loading ' .. name .. ': ' .. err)
  else
    setfenv(chunk, info)
    local success, err = pcall(chunk)
    if (not success) then
      Spring.Log(section, LOG.INFO, 'not loading ' .. name .. ': ' .. err)
    end
  end

  for k,v in pairs(info) do
    Spring.Log(section, LOG.INFO, name, k, 'type: ' .. type(v), '<'..tostring(v)..'>')
  end
end


function widgetHandler:Initialize()
  self:LoadConfigData()

  local autoUserWidgets = Spring.GetConfigInt('LuaAutoEnableUserWidgets', 1)
  self.autoUserWidgets = (autoUserWidgets ~= 0)

  -- create the "LuaUI/Config" directory
  Spring.CreateDir(LUAUI_DIRNAME .. 'Config')

  local unsortedWidgets = {}

  -- stuff the raw widgets into unsortedWidgets
  local widgetFiles = VFS.DirList(WIDGET_DIRNAME, "*.lua", VFS.RAW_ONLY)
  for k,wf in ipairs(widgetFiles) do
    GetWidgetInfo(wf, VFS.RAW_ONLY)
    local widget = self:LoadWidget(wf, false)
    if (widget) then
      table.insert(unsortedWidgets, widget)
    end
  end

  -- stuff the zip widgets into unsortedWidgets
  local widgetFiles = VFS.DirList(WIDGET_DIRNAME, "*.lua", VFS.ZIP_ONLY)
  for k,wf in ipairs(widgetFiles) do
    GetWidgetInfo(wf, VFS.ZIP_ONLY)
    local widget = self:LoadWidget(wf, true)
    if (widget) then
      table.insert(unsortedWidgets, widget)
    end
  end

  -- sort the widgets
  table.sort(unsortedWidgets, function(w1, w2)
    local l1 = w1.whInfo.layer
    local l2 = w2.whInfo.layer
    if (l1 ~= l2) then
      return (l1 < l2)
    end
    local n1 = w1.whInfo.name
    local n2 = w2.whInfo.name
    local o1 = self.orderList[n1]
    local o2 = self.orderList[n2]
    if (o1 ~= o2) then
      return (o1 < o2)
    else
      return (n1 < n2)
    end
  end)

  -- add the widgets
  for _,w in ipairs(unsortedWidgets) do
    local name = w.whInfo.name
    local basename = w.whInfo.basename
    local source = self.knownWidgets[name].fromZip and "mod: " or "user:"
    Spring.Log(section, LOG.INFO, string.format("Loading widget from %s  %-18s  <%s> ...", source, name, basename))

    widgetHandler:InsertWidget(w)
  end

  -- save the active widgets, and their ordering
  self:SaveConfigData()
end


function widgetHandler:LoadWidget(filename, fromZip)
  -- The game publishes the fog-filtered layout in place of this map widget.
  if filename:lower() == "luaui/widgets/techno_metal.lua"
      and Game.mapName == "Techno Lands 1.01" and Spring.GetModOptions().mo_fogofwar then
    return nil
  end
  local basename = Basename(filename)
  local text = VFS.LoadFile(filename)
  if (text == nil) then
    Spring.Log(section, LOG.ERROR, 'Failed to load: ' .. basename .. '  (missing file: ' .. filename ..')')
    return nil
  end
  local chunk, err = loadstring(text, filename)
  if (chunk == nil) then
    Spring.Log(section, LOG.ERROR, 'Failed to load: ' .. basename .. '  (' .. err .. ')')
    return nil
  end

  local widget = widgetHandler:NewWidget()
  setfenv(chunk, widget)
  local success, err = pcall(chunk)
  if (not success) then
    Spring.Log(section, LOG.ERROR, 'Failed to load: ' .. basename .. '  (' .. err .. ')')
    return nil
  end
  if (err == false) then
    return nil -- widget asked for a silent death
  end

  -- raw access to widgetHandler
  if (widget.GetInfo and widget:GetInfo().handler) then
    widget.widgetHandler = self
  end

  self:FinalizeWidget(widget, filename, basename)
  local name = widget.whInfo.name
  if (basename == SELECTOR_BASENAME) then
    self.orderList[name] = 1  --  always enabled
  end

  err = self:ValidateWidget(widget)
  if (err) then
    Spring.Log(section, LOG.ERROR, 'Failed to load: ' .. basename .. '  (' .. err .. ')')
    return nil
  end

  local knownInfo = self.knownWidgets[name]
  if (knownInfo) then
    if (knownInfo.active) then
      Spring.Log(section, LOG.ERROR, 'Failed to load: ' .. basename .. '  (duplicate name)')
      return nil
    end
  else
    -- create a knownInfo table
    knownInfo = {}
    knownInfo.desc     = widget.whInfo.desc
    knownInfo.author   = widget.whInfo.author
    knownInfo.basename = widget.whInfo.basename
    knownInfo.filename = widget.whInfo.filename
    --knownInfo.enabled  = widget.whInfo.enabled
    knownInfo.fromZip  = fromZip
    self.knownWidgets[name] = knownInfo
    self.knownCount = self.knownCount + 1
    self.knownChanged = true
  end
  knownInfo.active = true

  if (widget.GetInfo == nil) then
    Spring.Log(section, LOG.ERROR, 'Failed to load: ' .. basename .. '  (no GetInfo() call)')
    return nil
  end

  local info  = widget:GetInfo()
  -- Active game rules rely on these interfaces even when a previous
  -- widget configuration has disabled them.
  knownInfo.required = fromZip and info.required
  if knownInfo.required then self.orderList[name] = 1 end
  local order = self.orderList[name]
  if (((order ~= nil) and (order > 0)) or
      ((order == nil) and  -- unknown widget
       (info.enabled and (knownInfo.fromZip or self.autoUserWidgets)))) then
    -- this will be an active widget
    if (order == nil) then
      self.orderList[name] = 12345  -- back of the pack
    else
      self.orderList[name] = order
    end
  else
    self.orderList[name] = 0
    self.knownWidgets[name].active = false
    return nil
  end

  -- load the config data
  local config = self.configData[name]
  if (widget.SetConfigData and config) then
    widget:SetConfigData(config)
  end

  return widget
end


function widgetHandler:NewWidget()
  local widget = {}
  if (true) then
    -- copy the system calls into the widget table
    for k,v in pairs(System) do
      widget[k] = v
    end
    widget["SendToUnsynced"] = Spring.SendToUnsynced
  else
    -- use metatable redirection
    setmetatable(widget, {
      __index = System,
      __metatable = true,
    })
  end
  widget._G = _G         -- the global table
  widget.WG = self.WG    -- the shared table
  widget.widget = widget -- easy self referencing

  -- wrapped calls (closures)
  widget.widgetHandler = {}
  local wh = widget.widgetHandler
  local self = self
  widget.include  = function (f) return include(f, widget) end
  wh.ForceLayout  = function (_) self:ForceLayout() end
  wh.RaiseWidget  = function (_) self:RaiseWidget(widget) end
  wh.LowerWidget  = function (_) self:LowerWidget(widget) end
  wh.RemoveWidget = function (_) self:RemoveWidget(widget) end
  wh.GetCommands  = function (_) return self.commands end
  wh.GetViewSizes = function (_) return self:GetViewSizes() end
  wh.GetHourTimer = function (_) return self:GetHourTimer() end
  wh.IsMouseOwner = function (_) return (self.mouseOwner == widget) end
  wh.DisownMouse  = function (_)
    if (self.mouseOwner == widget) then
      self.mouseOwner = nil
    end
  end

  wh.UpdateCallIn = function (_, name)
    self:UpdateWidgetCallIn(name, widget)
  end
  wh.RemoveCallIn = function (_, name)
    self:RemoveWidgetCallIn(name, widget)
  end

  wh.AddAction    = function (_, cmd, func, data, types)
    return self.actionHandler:AddAction(widget, cmd, func, data, types)
  end
  wh.RemoveAction = function (_, cmd, types)
    return self.actionHandler:RemoveAction(widget, cmd, types)
  end

  wh.AddSyncAction = function(_, cmd, func, help)
    return self.actionHandler:AddSyncAction(widget, cmd, func, help)
  end
  wh.RemoveSyncAction = function(_, cmd)
    return self.actionHandler:RemoveSyncAction(widget, cmd)
  end

  wh.AddLayoutCommand = function (_, cmd)
    if (self.inCommandsChanged) then
      table.insert(self.customCommands, cmd)
    else
      Spring.Log(section, LOG.ERROR, "AddLayoutCommand() can only be used in CommandsChanged()")
    end
  end

  wh.RegisterGlobal = function(_, name, value)
    return self:RegisterGlobal(widget, name, value)
  end
  wh.DeregisterGlobal = function(_, name)
    return self:DeregisterGlobal(widget, name)
  end
  wh.SetGlobal = function(_, name, value)
    return self:SetGlobal(widget, name, value)
  end

  wh.ConfigLayoutHandler = function(_, d) self:ConfigLayoutHandler(d) end

  return widget
end


function widgetHandler:AddWidgetSyncAction(widget, cmd, func, help)
  return self.actionHandler:AddSyncAction(widget, cmd, func, help)
end

function widgetHandler:RemoveWidgetSyncAction(widget, cmd)
  return self.actionHandler:RemoveSyncAction(widget, cmd)
end


function widgetHandler:FinalizeWidget(widget, filename, basename)
  local wi = {}

  wi.filename = filename
  wi.basename = basename
  if (widget.GetInfo == nil) then
    wi.name  = basename
    wi.layer = 0
  else
    local info = widget:GetInfo()
    wi.name    = info.name    or basename
    wi.layer   = info.layer   or 0
    wi.desc    = info.desc    or ""
    wi.author  = info.author  or ""
    wi.license = info.license or ""
    wi.enabled = info.enabled or false
  end

  widget.whInfo = {}  --  a proxy table
  local mt = {
    __index = wi,
    __newindex = function() error("whInfo tables are read-only") end,
    __metatable = "protected"
  }
  setmetatable(widget.whInfo, mt)
end


function widgetHandler:ValidateWidget(widget)
  if (widget.GetTooltip and not widget.IsAbove) then
    return "Widget has GetTooltip() but not IsAbove()"
  end
  return nil
end


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

-- Forward pcall results directly. Packing and removing the first result used
-- to allocate a table on every widget call and lost trailing nil results.
local function finishCall(w, funcName, restoreGL, ok, ...)
  if restoreGL then glPopAttrib() end
  if ok then return ... end

  local err = ...
  if funcName ~= 'Shutdown' then
    widgetHandler:RemoveWidget(w)
  else
    Spring.Log(section, LOG.ERROR, 'Error in Shutdown()')
  end
  Spring.Log(section, LOG.ERROR, 'Error in ' .. funcName .. '(): ' .. tostring(err))
  Spring.Log(section, LOG.ERROR, 'Removed widget: ' .. w.whInfo.name)
  return nil
end


local function SafeWrapFunc(func, funcName)
  local protectGL = SAFEDRAW and string.sub(funcName, 1, 4) == 'Draw'
  -- These high-frequency call-ins do not return values to the handler.
  if not protectGL and (funcName == 'Update' or funcName == 'DrawScreen') then
    return function(w, ...)
      local ok, err = pcall(func, w, ...)
      if not ok then finishCall(w, funcName, false, false, err) end
    end
  end
  return function(w, ...)
    if protectGL then glPushAttrib(GL.ALL_ATTRIB_BITS) end
    return finishCall(w, funcName, protectGL, pcall(func, w, ...))
  end
end


local function SafeWrapWidget(widget)
  if (SAFEWRAP <= 0) then
    return
  elseif (SAFEWRAP == 1) then
    if (widget.GetInfo and widget.GetInfo().unsafe) then
      Spring.Log(section, LOG.INFO, 'LuaUI: loaded unsafe widget: ' .. widget.whInfo.name)
      return
    end
  end

  for _,ciName in ipairs(callInLists) do
    if (widget[ciName]) then
      widget[ciName] = SafeWrapFunc(widget[ciName], ciName)
    end
  end

  if (widget.Initialize) then
    widget.Initialize = SafeWrapFunc(widget.Initialize, 'Initialize')
  end
end


--------------------------------------------------------------------------------

-- Cache the iteration order of callbacks that can modify their own list.
-- Removing a widget also cancels its pending turn in the current dispatch.
local snapshots = {}
local function InvalidateListeners(list, removed)
  local listeners = snapshots[list]
  if not listeners then return end
  listeners.dirty = true
  if removed then
    for i = 1, #listeners do
      if listeners[i] == removed then
        listeners[i] = false
        break
      end
    end
  end
end

local function ArrayInsert(t, f, w)
  if (f) then
    local layer = w.whInfo.layer
    local index = 1
    for i,v in ipairs(t) do
      if (v == w) then
        return -- already in the table
      end
      if (layer >= v.whInfo.layer) then
        index = i + 1
      end
    end
    table.insert(t, index, w)
    InvalidateListeners(t)
  end
end


local function ArrayRemove(t, w)
  for k,v in ipairs(t) do
    if (v == w) then
      table.remove(t, k)
      InvalidateListeners(t, w)
      return
    end
  end
end


function widgetHandler:InsertWidget(widget)
  if (widget == nil) then
    return
  end

  SafeWrapWidget(widget)

  ArrayInsert(self.widgets, true, widget)
  for _,listname in ipairs(callInLists) do
    local func = widget[listname]
    if (type(func) == 'function') then
      ArrayInsert(self[listname..'List'], func, widget)
    end
  end
  self:UpdateCallIns()

  if (widget.Initialize) then
    widget:Initialize()
  end
end


function widgetHandler:RemoveWidget(widget)
  if (widget == nil) then
    return
  end

  local name = widget.whInfo.name
  if (widget.GetConfigData) then
    self.configData[name] = widget:GetConfigData()
  end
  self.knownWidgets[name].active = false
  self.knownChanged = true
  if (widget.Shutdown) then
    widget:Shutdown()
  end
  ArrayRemove(self.widgets, widget)
  self:RemoveWidgetGlobals(widget)
  self.actionHandler:RemoveWidgetActions(widget)
  for _,listname in ipairs(callInLists) do
    ArrayRemove(self[listname..'List'], widget)
  end
  self:UpdateCallIns()

  if (widget.whInfo.basename == SELECTOR_BASENAME) then
    Spring.SendCommands({"luaui update"})
  end
end


--------------------------------------------------------------------------------

-- The wrapper calls the handler, which reads the current listener list.
-- A change to that list alone does not require another engine registration.
local registered, wrappers = {}, {}

function widgetHandler:UpdateCallIn(name)
  local list = self[name .. 'List']
  -- Profilers can also edit a list directly before calling UpdateCallIn.
  local listeners = snapshots[list]
  if listeners and #listeners ~= #list then listeners.dirty = true end
  -- main.lua owns Update and DrawScreen. ConfigureLayout routes TextCommand.
  if name == 'Update' or name == 'DrawScreen' or name == 'TextCommand' then return end

  local enabled = #list > 0 or not flexCallInMap[name] or name == 'RecvFromSynced'
    or (name == 'GotChatMsg' and actionHandler.HaveChatAction())
  local method = enabled and self[name] or false
  if registered[name] == method and _G[name] == wrappers[name] then return end

  local wrapper
  if method then
    wrapper = function(...)
      return method(self, ...)
    end
  elseif enabled then
    Spring.Log(section, LOG.ERROR, 'UpdateCallIn: ' .. name .. ' is not implemented')
  end
  registered[name], wrappers[name] = method, wrapper
  _G[name] = wrapper
  Script.UpdateCallIn(name)
end


function widgetHandler:UpdateWidgetCallIn(name, w)
  local listName = name .. 'List'
  local ciList = self[listName]
  if (ciList) then
    local func = w[name]
    if (type(func) == 'function') then
      ArrayInsert(ciList, func, w)
    else
      ArrayRemove(ciList, w)
    end
    self:UpdateCallIn(name)
  else
    Spring.Log(section, LOG.ERROR, 'UpdateWidgetCallIn: bad name: ' .. name)
  end
end


function widgetHandler:RemoveWidgetCallIn(name, w)
  local listName = name .. 'List'
  local ciList = self[listName]
  if (ciList) then
    ArrayRemove(ciList, w)
    self:UpdateCallIn(name)
  else
    Spring.Log(section, LOG.ERROR, 'RemoveWidgetCallIn: bad name: ' .. name)
  end
end


function widgetHandler:UpdateCallIns()
  for _,name in ipairs(callInLists) do
    self:UpdateCallIn(name)
  end
end


function widgetHandler:SelectorActive()
  for _,w in ipairs(self.widgets) do
    if (w.whInfo.basename == SELECTOR_BASENAME) then
      return true
    end
  end
  return false
end
--------------------------------------------------------------------------------

function widgetHandler:IsWidgetKnown(name)
  return self.knownWidgets[name] and true or false
end

function widgetHandler:EnableWidget(name)
  local ki = self.knownWidgets[name]
  if not ki then
    Spring.Echo("EnableWidget(), could not find widget: " .. tostring(name))
    return false
  end
  if not ki.active then
    Spring.Echo('Loading:  ' .. ki.filename)
    self.knownChanged = true
    local order = widgetHandler.orderList[name]
    if not order or order <= 0 then
      self.orderList[name] = 1
    end
    local w = self:LoadWidget(ki.filename)
    if not w then
      return false
    end
    self:InsertWidget(w)
    self:SaveConfigData()
  end
  return true
end

function widgetHandler:DisableWidget(name)
  local ki = self.knownWidgets[name]
  if ki and ki.required then return false end
  if not ki then
    Spring.Echo("DisableWidget(), could not find widget: " .. tostring(name))
    return false
  end
  if ki.active then
    local w = self:FindWidget(name)
    if not w then
      return false
    end
    Spring.Echo('Removed:  ' .. ki.filename)
    self:RemoveWidget(w)     -- deactivate
    self.orderList[name] = 0 -- disable
    self:SaveConfigData()
  end
  return true
end

function widgetHandler:ToggleWidget(name)
  local ki = self.knownWidgets[name]
  if not ki then
    Spring.Echo("ToggleWidget(), could not find widget: " .. tostring(name))
    return
  end
  if ki.active then
    return self:DisableWidget(name)
  elseif self.orderList[name] <= 0 then
    return self:EnableWidget(name)
  else
    -- the widget is not active, but enabled; disable it
    self.orderList[name] = 0
    self.knownChanged = true
    self:SaveConfigData()
  end
  return true
end


--------------------------------------------------------------------------------

local function FindWidgetIndex(t, w)
  for k,v in ipairs(t) do
    if (v == w) then
      return k
    end
  end
  return nil
end


local function DispatchListeners(list, name, ...)
  local listeners = snapshots[list]
  if not listeners or listeners.dirty then
    listeners = {}
    for i = 1, #list do listeners[i] = list[i] end
    snapshots[list] = listeners
  end
  for i = 1, #listeners do
    local w = listeners[i]
    if w then w[name](w, ...) end
  end
end


local function FindLowestIndex(t, i, layer)
  for x = (i - 1), 1, -1 do
    if (t[x].whInfo.layer < layer) then
      return x + 1
    end
  end
  return 1
end


function widgetHandler:RaiseWidget(widget)
  if (widget == nil) then
    return
  end
  local function Raise(t, f, w)
    if (f == nil) then return end
    local i = FindWidgetIndex(t, w)
    if (i == nil) then return end
    local n = FindLowestIndex(t, i, w.whInfo.layer)
    if (n and (n < i)) then
      table.remove(t, i)
      table.insert(t, n, w)
      InvalidateListeners(t)
    end
  end
  Raise(self.widgets, true, widget)
  for _,listname in ipairs(callInLists) do
    Raise(self[listname..'List'], widget[listname], widget)
  end
end


local function FindHighestIndex(t, i, layer)
  local ts = #t
  for x = (i + 1),ts do
    if (t[x].whInfo.layer > layer) then
      return (x - 1)
    end
  end
  return ts
end


function widgetHandler:LowerWidget(widget)
  if (widget == nil) then
    return
  end
  local function Lower(t, f, w)
    if (f == nil) then return end
    local i = FindWidgetIndex(t, w)
    if (i == nil) then return end
    local n = FindHighestIndex(t, i, w.whInfo.layer)
    if (n and (n > i)) then
      table.remove(t, i)
      table.insert(t, n, w)
      InvalidateListeners(t)
    end
  end
  Lower(self.widgets, true, widget)
  for _,listname in ipairs(callInLists) do
    Lower(self[listname..'List'], widget[listname], widget)
  end
end


function widgetHandler:FindWidget(name)
  if (type(name) ~= 'string') then
    return nil
  end
  for k,v in ipairs(self.widgets) do
    if (name == v.whInfo.name) then
      return v,k
    end
  end
  return nil
end


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  Global var/func management
--

function widgetHandler:RegisterGlobal(owner, name, value)
  if ((name == nil)        or
      (_G[name])           or
      (self.globals[name]) or
      (CallInsMap[name])) then
    return false
  end
  _G[name] = value
  self.globals[name] = owner
  return true
end


function widgetHandler:DeregisterGlobal(owner, name)
  if (name == nil) then
    return false
  end
  _G[name] = nil
  self.globals[name] = nil
  return true
end


function widgetHandler:SetGlobal(owner, name, value)
  if ((name == nil) or (self.globals[name] ~= owner)) then
    return false
  end
  _G[name] = value
  return true
end


function widgetHandler:RemoveWidgetGlobals(owner)
  local count = 0
  for name, o in pairs(self.globals) do
    if (o == owner) then
      _G[name] = nil
      self.globals[name] = nil
      count = count + 1
    end
  end
  return count
end


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  Helper facilities
--

local hourTimer = 0


function widgetHandler:GetHourTimer()
  return hourTimer
end


function widgetHandler:GetViewSizes()
  return self.xViewSize, self.yViewSize
end


function widgetHandler:ForceLayout()
  forceLayout = true  --  in main.lua
end


function widgetHandler:ConfigLayoutHandler(data)
  ConfigLayoutHandler(data)
end


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  The call-in distribution routines
--

function widgetHandler:Shutdown()
  self:SaveConfigData()
  for _,w in ipairs(self.ShutdownList) do
    w:Shutdown()
  end
  return
end

function widgetHandler:Update()
  local deltaTime = Spring.GetLastUpdateSeconds()
  -- update the hour timer
  hourTimer = (hourTimer + deltaTime) % 3600.0
  DispatchListeners(self.UpdateList, 'Update', deltaTime)
end


function widgetHandler:ConfigureLayout(command)
  if (command == 'reconf') then
    self:SendConfigData()
    return true
  elseif (command == 'selector') then
    if (self:SelectorActive()) then
      return true  -- there can only be one
    end
    local sw = self:LoadWidget(WIDGET_DIRNAME .. SELECTOR_BASENAME) -- load BAs widget_selector.lua, instead of the default selector.lua 
    self:InsertWidget(sw)
    self:RaiseWidget(sw)
    return true
  elseif (string.find(command, 'togglewidget') == 1) then
    self:ToggleWidget(string.sub(command, 14))
    return true
  elseif (string.find(command, 'enablewidget') == 1) then
    self:EnableWidget(string.sub(command, 14))
    return true
  elseif (string.find(command, 'disablewidget') == 1) then
    self:DisableWidget(string.sub(command, 15))
    return true
  end

  if (self.actionHandler:TextAction(command)) then
    return true
  end

  for _,w in ipairs(self.TextCommandList) do
    if (w:TextCommand(command)) then
      return true
    end
  end
  return false
end


function widgetHandler:ActiveCommandChanged(id, cmdType)
  for _,w in ipairs(self.ActiveCommandChangedList) do
    w:ActiveCommandChanged(id, cmdType)
  end
  return
end


function widgetHandler:CameraRotationChanged(rotx, roty, rotz)
  for _,w in ipairs(self.CameraRotationChangedList) do
    w:CameraRotationChanged(rotx, roty, rotz)
  end
  return
end


function widgetHandler:CameraPositionChanged(posx, posy, posz)
  for _,w in ipairs(self.CameraPositionChangedList) do
    w:CameraPositionChanged(posx, posy, posz)
  end
  return
end


function widgetHandler:CommandNotify(id, params, options)
  for _,w in ipairs(self.CommandNotifyList) do
    if (w:CommandNotify(id, params, options)) then
      return true
    end
  end
  return false
end


function widgetHandler:AddConsoleLine(msg, priority)
  for _,w in ipairs(self.AddConsoleLineList) do
    w:AddConsoleLine(msg, priority)
  end
  return
end


function widgetHandler:GroupChanged(groupID)
  for _,w in ipairs(self.GroupChangedList) do
    w:GroupChanged(groupID)
  end
  return
end


function widgetHandler:LanguageChanged()
  for _,w in ipairs(self.LanguageChangedList) do
    w:LanguageChanged()
  end
  return
end


function widgetHandler:UnitBlocked(unitDefID, reasons)
  for _,w in ipairs(self.UnitBlockedList) do
    w:UnitBlocked(unitDefID, reasons)
  end
  return
end


function widgetHandler:CommandsChanged()
  if (self:UpdateSelection()) then
    return
  end

  self.inCommandsChanged = true
  self.customCommands = {}
  for _,w in ipairs(self.CommandsChangedList) do
    w:CommandsChanged()
  end
  self.inCommandsChanged = false
  return
end

local oldSelection = {}

function widgetHandler:UpdateSelection()
  local changed
  local newSelection = Spring.GetSelectedUnits()

  if (#newSelection == #oldSelection) then
    for i = 1, #oldSelection do
      if (newSelection[i] ~= oldSelection[i]) then
        changed = true
        break
      end
    end
  else
    changed = true
  end

  if (changed) then
    local subselection = true
    if (#newSelection > #oldSelection) then
      subselection = false
    else
      local oldSelectionMap = {}
      for i = 1, #oldSelection do
        oldSelectionMap[oldSelection[i]] = true
      end
      for i = 1, #newSelection do
        if (not oldSelectionMap[newSelection[i]]) then
          subselection = false
          break
        end
      end
    end

    if (self:SelectionChanged(newSelection, subselection)) then
      return true
    end
  end

  oldSelection = newSelection
  return false
end

function widgetHandler:SelectionChanged(selectedUnits, subselection)
  for _,w in ipairs(self.SelectionChangedList) do
    local unitArray = w:SelectionChanged(selectedUnits, subselection)
    if (unitArray) then
      Spring.SelectUnitArray(unitArray)
      return true
    end
  end
  return false
end


--------------------------------------------------------------------------------
--
--  Drawing call-ins
--


-- generates ViewResize() calls for the widgets
function widgetHandler:SetViewSize(vsx, vsy)
  self.xViewSize = vsx
  self.yViewSize = vsy
  if ((self.xViewSizeOld ~= vsx) or
      (self.yViewSizeOld ~= vsy)) then
    widgetHandler:ViewResize(vsx, vsy)
    self.xViewSizeOld = vsx
    self.yViewSizeOld = vsy
  end
end


function widgetHandler:ViewResize(vsx, vsy)
  if (type(vsx) == 'table') then
    vsy = vsx.viewSizeY
    vsx = vsx.viewSizeX
    print('real ViewResize') -- FIXME
  end

  for _,w in ipairs(self.ViewResizeList) do
    w:ViewResize(vsx, vsy)
  end
  return
end


function widgetHandler:DrawScreen()
  local list = self.DrawScreenList
  for i = #list, 1, -1 do
    list[i]:DrawScreen()
  end
  return
end


function widgetHandler:DrawGenesis()
  for _,w in ripairs(self.DrawGenesisList) do
    w:DrawGenesis()
  end
  return
end


function widgetHandler:DrawGroundDeferred()
  for _,w in ripairs(self.DrawGroundDeferredList) do
    w:DrawGroundDeferred()
  end
  return
end


function widgetHandler:DrawWorld()
  for _,w in ripairs(self.DrawWorldList) do
    w:DrawWorld()
  end
  return
end


function widgetHandler:DrawWorldPreUnit()
  for _,w in ripairs(self.DrawWorldPreUnitList) do
    w:DrawWorldPreUnit()
  end
  return
end


function widgetHandler:DrawOpaqueUnitsLua(deferredPass, drawReflection, drawRefraction)
  for _,w in ripairs(self.DrawOpaqueUnitsLuaList) do
    w:DrawOpaqueUnitsLua(deferredPass, drawReflection, drawRefraction)
  end
  return
end


function widgetHandler:DrawOpaqueFeaturesLua(deferredPass, drawReflection, drawRefraction)
  for _,w in ripairs(self.DrawOpaqueFeaturesLuaList) do
    w:DrawOpaqueFeaturesLua(deferredPass, drawReflection, drawRefraction)
  end
  return
end


function widgetHandler:DrawAlphaUnitsLua(drawReflection, drawRefraction)
  for _,w in ripairs(self.DrawAlphaUnitsLuaList) do
    w:DrawAlphaUnitsLua(drawReflection, drawRefraction)
  end
  return
end


function widgetHandler:DrawAlphaFeaturesLua(drawReflection, drawRefraction)
  for _,w in ripairs(self.DrawAlphaFeaturesLuaList) do
    w:DrawAlphaFeaturesLua(drawReflection, drawRefraction)
  end
  return
end


function widgetHandler:DrawShadowUnitsLua()
  for _,w in ripairs(self.DrawShadowUnitsLuaList) do
    w:DrawShadowUnitsLua()
  end
  return
end


function widgetHandler:DrawShadowFeaturesLua()
  for _,w in ripairs(self.DrawShadowFeaturesLuaList) do
    w:DrawShadowFeaturesLua()
  end
  return
end


function widgetHandler:DrawPreDecals()
  for _,w in ripairs(self.DrawPreDecalsList) do
    w:DrawPreDecals()
  end
  return
end


function widgetHandler:DrawWorldPreParticles(drawAboveWater, drawBelowWater, drawReflection, drawRefraction)
  for _,w in ripairs(self.DrawWorldPreParticlesList) do
    w:DrawWorldPreParticles(drawAboveWater, drawBelowWater, drawReflection, drawRefraction)
  end
  return
end


function widgetHandler:DrawWorldShadow()
  for _,w in ripairs(self.DrawWorldShadowList) do
    w:DrawWorldShadow()
  end
  return
end


function widgetHandler:DrawWorldReflection()
  for _,w in ripairs(self.DrawWorldReflectionList) do
    w:DrawWorldReflection()
  end
  return
end


function widgetHandler:DrawWorldRefraction()
  for _,w in ripairs(self.DrawWorldRefractionList) do
    w:DrawWorldRefraction()
  end
  return
end


function widgetHandler:DrawUnitsPostDeferred()
  for _,w in ripairs(self.DrawUnitsPostDeferredList) do
    w:DrawUnitsPostDeferred()
  end
  return
end


function widgetHandler:DrawFeaturesPostDeferred()
  for _,w in ripairs(self.DrawFeaturesPostDeferredList) do
    w:DrawFeaturesPostDeferred()
  end
  return
end


function widgetHandler:DrawScreenEffects(vsx, vsy)
  for _,w in ripairs(self.DrawScreenEffectsList) do
    w:DrawScreenEffects(vsx, vsy)
  end
  return
end


function widgetHandler:DrawScreenPost(vsx, vsy)
  for _,w in ripairs(self.DrawScreenPostList) do
    w:DrawScreenPost(vsx, vsy)
  end
  return
end


function widgetHandler:DrawInMiniMap(xSize, ySize)
  for _,w in ripairs(self.DrawInMiniMapList) do
    w:DrawInMiniMap(xSize, ySize)
  end
  return
end


function widgetHandler:SunChanged()
  local nightModeParams = _G['NightModeParams']
  for _,w in ripairs(self.SunChangedList) do
    w:SunChanged(nightModeParams)
  end
  return
end


function widgetHandler:FontsChanged()
  for _,w in ripairs(self.FontsChangedList) do
    w:FontsChanged()
  end
  return
end


--------------------------------------------------------------------------------
--
--  Keyboard call-ins
--

function widgetHandler:KeyPress(key, mods, isRepeat, label, unicode)
  if (self.actionHandler:KeyAction(true, key, mods, isRepeat)) then
    return true
  end

  for _,w in ipairs(self.KeyPressList) do
    if (w:KeyPress(key, mods, isRepeat, label, unicode)) then
      return true
    end
  end
  return false
end


function widgetHandler:KeyRelease(key, mods, label, unicode)
  if (self.actionHandler:KeyAction(false, key, mods, false)) then
    return true
  end

  for _,w in ipairs(self.KeyReleaseList) do
    if (w:KeyRelease(key, mods, label, unicode)) then
      return true
    end
  end
  return false
end

function widgetHandler:TextInput(utf8, ...)
  for _,w in ipairs(self.TextInputList) do
    if (w:TextInput(utf8, ...)) then
      return true
    end
  end
  return false
end

--------------------------------------------------------------------------------
--
--  Mouse call-ins
--

-- local helper (not a real call-in)
function widgetHandler:WidgetAt(x, y)
  for _,w in ipairs(self.IsAboveList) do
    if (w:IsAbove(x, y)) then
      return w
    end
  end
  return nil
end


function widgetHandler:MousePress(x, y, button)
  local mo = self.mouseOwner
  if (mo) then
    mo:MousePress(x, y, button)
    return true  --  already have an active press
  end
  for _,w in ipairs(self.MousePressList) do
    if (w:MousePress(x, y, button)) then
      self.mouseOwner = w
      return true
    end
  end
  return false
end


function widgetHandler:MouseMove(x, y, dx, dy, button)
  local mo = self.mouseOwner
  if (mo and mo.MouseMove) then
    return mo:MouseMove(x, y, dx, dy, button)
  end
end


function widgetHandler:MouseRelease(x, y, button)
  local mo = self.mouseOwner
  local mx, my, lmb, mmb, rmb = Spring.GetMouseState()
  if (not (lmb or mmb or rmb)) then
    self.mouseOwner = nil
  end

  if (mo and mo.MouseRelease) then
    return mo:MouseRelease(x, y, button)
  end
  return -1
end


function widgetHandler:MouseWheel(up, value)
  for _,w in ipairs(self.MouseWheelList) do
    if (w:MouseWheel(up, value)) then
      return true
    end
  end
  return false
end

function widgetHandler:ControllerAdded(deviceIndex)
  for _,w in ipairs(self.ControllerAddedList) do
    if (w:ControllerAdded(deviceIndex)) then
      return true
    end
  end
  return false
end

function widgetHandler:ControllerRemoved(instanceId)
  for _,w in ipairs(self.ControllerRemovedList) do
    if (w:ControllerRemoved(instanceId)) then
      return true
    end
  end
  return false
end

function widgetHandler:ControllerConnected(instanceId)
  for _,w in ipairs(self.ControllerConnectedList) do
    if (w:ControllerConnected(instanceId)) then
      return true
    end
  end
  return false
end

function widgetHandler:ControllerDisconnected(instanceId)
  for _,w in ipairs(self.ControllerDisconnectedList) do
    if (w:ControllerDisconnected(instanceId)) then
      return true
    end
  end
  return false
end

function widgetHandler:ControllerRemapped(instanceId)
  for _,w in ipairs(self.ControllerRemappedList) do
    if (w:ControllerRemapped(instanceId)) then
      return true
    end
  end
  return false
end

function widgetHandler:ControllerButtonUp(instanceId, button, state, name)
  for _,w in ipairs(self.ControllerButtonUpList) do
    if (w:ControllerButtonUp(instanceId, button, state, name)) then
      return true
    end
  end
  return false
end

function widgetHandler:ControllerButtonDown(instanceId, button, state, name)
  for _,w in ipairs(self.ControllerButtonDownList) do
    if (w:ControllerButtonDown(instanceId, button, state, name)) then
      return true
    end
  end
  return false
end

function widgetHandler:ControllerAxisMotion(instanceId, axis, value, name)
  for _,w in ipairs(self.ControllerAxisMotionList) do
    if (w:ControllerAxisMotion(instanceId, axis, value, name)) then
      return true
    end
  end
  return false
end

function widgetHandler:JoyAxis(axis, value)
	for _,w in ipairs(self.JoyAxisList) do
		if (w:JoyAxis(axis, value)) then
		return true
		end
	end
	return false
end

function widgetHandler:JoyHat(hat, value)
	for _,w in ipairs(self.JoyHatList) do
		if (w:JoyHat(hat, value)) then
		return true
		end
	end
	return false
end

function widgetHandler:JoyButtonDown(button, state)
	for _,w in ipairs(self.JoyButtonDownList) do
		if (w:JoyButtonDown(button, state)) then
		return true
		end
	end
	return false
end

function widgetHandler:JoyButtonUp(button, state)
	for _,w in ipairs(self.JoyButtonUpList) do
		if (w:JoyButtonUp(button, state)) then
		return true
		end
	end
	return false
end

function widgetHandler:IsAbove(x, y)
  return (widgetHandler:WidgetAt(x, y) ~= nil)
end


function widgetHandler:GetTooltip(x, y)
  for _,w in ipairs(self.GetTooltipList) do
    if (w:IsAbove(x, y)) then
      local tip = w:GetTooltip(x, y)
      if ((type(tip) == 'string') and (#tip > 0)) then
        return tip
      end
    end
  end
  return ""
end


--------------------------------------------------------------------------------
--
--  Game call-ins
--

function widgetHandler:GamePreload()
  DispatchListeners(self.GamePreloadList, 'GamePreload')
end

function widgetHandler:GameStart()
  DispatchListeners(self.GameStartList, 'GameStart')
end

function widgetHandler:GameOver(winningAllyTeams)
  DispatchListeners(self.GameOverList, 'GameOver', winningAllyTeams)
end


function widgetHandler:GamePaused(playerID, paused)
  for _,w in ipairs(self.GamePausedList) do
    w:GamePaused(playerID, paused)
  end
  return
end


function widgetHandler:TeamDied(teamID)
  for _,w in ipairs(self.TeamDiedList) do
    w:TeamDied(teamID)
  end
  return
end


function widgetHandler:TeamChanged(teamID)
  for _,w in ipairs(self.TeamChangedList) do
    w:TeamChanged(teamID)
  end
  return
end


function widgetHandler:PlayerChanged(playerID)
  DispatchListeners(self.PlayerChangedList, 'PlayerChanged', playerID)
end


function widgetHandler:PlayerAdded(playerID)
  for _,w in ipairs(self.PlayerAddedList) do
    w:PlayerAdded(playerID)
  end
  return
end


function widgetHandler:PlayerRemoved(playerID, reason)
  for _,w in ipairs(self.PlayerRemovedList) do
    w:PlayerRemoved(playerID, reason)
  end
  return
end


-- Recoil delivers the server frame ahead of the buffered simulation. Only
-- suspend automatic orders. Unit tracking, manual input and LuaRules stay live.
local progressFrame, progressTime, pendingStamp
local resumeGap = 5
local progressInterval = 5 * Game.gameSpeed

local function setCatchUp(frame)
  progressFrame = frame
  progressTime = frame and Spring.GetTimer()
  widgetHandler.WG.catchingUp = frame ~= nil
end

function widgetHandler:GameFrame(frameNum)
  if frameNum == 1 and not Spring.IsReplay() then
    -- Share the existing top bar timestamp even if the HUD is disabled.
    local now = os.date("!*t")
    self.WG.rejoinStamp = now.hour * 3600 + now.min * 60 + now.sec
    pendingStamp = not progressFrame and self.WG.rejoinStamp
    Spring.SendLuaUIMsg("rejnProg " .. self.WG.rejoinStamp)
  elseif frameNum == progressInterval then
    pendingStamp = nil
  end
  if progressFrame and frameNum >= progressFrame - resumeGap then
    -- The server keeps running between samples. Bound the estimate to one
    -- broadcast interval so a missing update cannot leave automation disabled.
    local elapsed = Spring.DiffTimers(Spring.GetTimer(), progressTime)
    local _, speed = Spring.GetGameSpeed()
    local advance = math.min(elapsed * speed * Game.gameSpeed, progressInterval)
    if frameNum >= progressFrame + advance - resumeGap then
      setCatchUp(nil)
    end
  end
  DispatchListeners(self.GameFrameList, 'GameFrame', frameNum)
end

function widgetHandler:GameFramePost(frameNum)
  DispatchListeners(self.GameFramePostList, 'GameFramePost', frameNum)
end

function widgetHandler:GameProgress(frame)
  pendingStamp = nil
  if not Spring.IsReplay() then
    local localFrame = Spring.GetGameFrame()
    local gap = frame - localFrame
    if gap > resumeGap and (progressFrame or localFrame == 0 or gap >= 4 * Game.gameSpeed) then
      setCatchUp(frame)
    elseif progressFrame and gap <= resumeGap then
      setCatchUp(nil)
    end
  end
  for _,w in ipairs(self.GameProgressList) do
    w:GameProgress(frame)
  end
  return
end

function widgetHandler:UnsyncedHeightMapUpdate(x1, z1, x2, z2)
  for _,w in ipairs(self.UnsyncedHeightMapUpdateList) do
    w:UnsyncedHeightMapUpdate(x1, z1, x2, z2)
  end
  return
end

function widgetHandler:ShockFront(power, dx, dy, dz)
  for _,w in ipairs(self.ShockFrontList) do
    w:ShockFront(power, dx, dy, dz)
  end
  return
end

function widgetHandler:RecvSkirmishAIMessage(aiTeam, dataStr)
  for _,w in ipairs(self.RecvSkirmishAIMessageList) do
    local dataRet = w:RecvSkirmishAIMessage(aiTeam, dataStr)
    if (dataRet) then
      return dataRet
    end
  end
end

function widgetHandler:WorldTooltip(ttType, ...)
  for _,w in ipairs(self.WorldTooltipList) do
    local tt = w:WorldTooltip(ttType, ...)
    if ((type(tt) == 'string') and (#tt > 0)) then
      return tt
    end
  end
  return
end


function widgetHandler:MapDrawCmd(playerID, cmdType, px, py, pz, ...)
  local retval = false
  for _,w in ipairs(self.MapDrawCmdList) do
    local takeEvent = w:MapDrawCmd(playerID, cmdType, px, py, pz, ...)
    if (takeEvent) then
      retval = true
    end
  end
  return retval
end


function widgetHandler:ClearMapMarks()
  for _,w in ipairs(self.ClearMapMarksList) do
    w:ClearMapMarks()
  end
  return
end


function widgetHandler:GameSetup(state, ready, playerStates)
  for _,w in ipairs(self.GameSetupList) do
    local success, newReady = w:GameSetup(state, ready, playerStates)
    if (success) then
      return true, newReady
    end
  end
  return false
end


function widgetHandler:DefaultCommand(...)
  for _,w in ripairs(self.DefaultCommandList) do
    local result = w:DefaultCommand(...)
    if (type(result) == 'number') then
      return result
    end
  end
  return nil  --  not a number, use the default engine command
end


--------------------------------------------------------------------------------
--
--  Unit call-ins
--

function widgetHandler:MetaUnitAdded(unitID, unitDefID, unitTeam)
  for _,w in ipairs(self.MetaUnitAddedList) do
    w:MetaUnitAdded(unitID, unitDefID, unitTeam)
  end
  return
end


function widgetHandler:MetaUnitRemoved(unitID, unitDefID, unitTeam)
  for _,w in ipairs(self.MetaUnitRemovedList) do
    w:MetaUnitRemoved(unitID, unitDefID, unitTeam)
  end
  return
end


function widgetHandler:UnitCreated(unitID, unitDefID, unitTeam, builderID)
  widgetHandler:MetaUnitAdded(unitID, unitDefID, unitTeam)

  for _,w in ipairs(self.UnitCreatedList) do
    w:UnitCreated(unitID, unitDefID, unitTeam, builderID)
  end
  return
end


function widgetHandler:UnitFinished(unitID, unitDefID, unitTeam)
  for _,w in ipairs(self.UnitFinishedList) do
    w:UnitFinished(unitID, unitDefID, unitTeam)
  end
  return
end


function widgetHandler:UnitFromFactory(unitID, unitDefID, unitTeam,
                                       factID, factDefID, userOrders)
  for _,w in ipairs(self.UnitFromFactoryList) do
    w:UnitFromFactory(unitID, unitDefID, unitTeam,
                      factID, factDefID, userOrders)
  end
  return
end


function widgetHandler:UnitReverseBuilt(unitID, unitDefID, unitTeam)
  for _,w in ipairs(self.UnitReverseBuiltList) do
    w:UnitReverseBuilt(unitID, unitDefID, unitTeam)
  end
  return
end


function widgetHandler:UnitDestroyed(unitID, unitDefID, unitTeam, attackerID, attackerDefID, attackerTeam, weaponDefID)
  widgetHandler:MetaUnitRemoved(unitID, unitDefID, unitTeam)

  for _,w in ipairs(self.UnitDestroyedList) do
    w:UnitDestroyed(unitID, unitDefID, unitTeam, attackerID, attackerDefID, attackerTeam, weaponDefID)
  end
  return
end


function widgetHandler:UnitDestroyedByTeam(unitID, unitDefID, unitTeam, attackerTeamID)
  for _,w in ipairs(self.UnitDestroyedByTeamList) do
    w:UnitDestroyedByTeam(unitID, unitDefID, unitTeam, attackerTeamID)
  end
  return
end


function widgetHandler:RenderUnitDestroyed(unitID, unitDefID, unitTeam)
  for _,w in ipairs(self.RenderUnitDestroyedList) do
    w:RenderUnitDestroyed(unitID, unitDefID, unitTeam)
  end
  return
end


function widgetHandler:UnitExperience(unitID, unitDefID, unitTeam, experience, oldExperience)
  for _,w in ipairs(self.UnitExperienceList) do
    w:UnitExperience(unitID, unitDefID, unitTeam, experience, oldExperience)
  end
  return
end


function widgetHandler:UnitTaken(unitID, unitDefID, unitTeam, newTeam)
  widgetHandler:MetaUnitRemoved(unitID, unitDefID, unitTeam)

  for _,w in ipairs(self.UnitTakenList) do
    w:UnitTaken(unitID, unitDefID, unitTeam, newTeam)
  end
  return
end


function widgetHandler:UnitGiven(unitID, unitDefID, unitTeam, oldTeam)
  widgetHandler:MetaUnitAdded(unitID, unitDefID, unitTeam)

  for _,w in ipairs(self.UnitGivenList) do
    w:UnitGiven(unitID, unitDefID, unitTeam, oldTeam)
  end
  return
end


function widgetHandler:UnitIdle(unitID, unitDefID, unitTeam)
  for _,w in ipairs(self.UnitIdleList) do
    w:UnitIdle(unitID, unitDefID, unitTeam)
  end
  return
end


function widgetHandler:UnitCommand(unitID, unitDefID, unitTeam, cmdId, cmdParams, cmdOpts, cmdTag, playerID, fromSynced, fromLua)
  for _,w in ipairs(self.UnitCommandList) do
    w:UnitCommand(unitID, unitDefID, unitTeam, cmdId, cmdParams, cmdOpts, cmdTag, playerID, fromSynced, fromLua)
  end
  return
end


function widgetHandler:UnitCmdDone(unitID, unitDefID, unitTeam, cmdID, cmdParams, cmdOpts, cmdTag)
  for _,w in ipairs(self.UnitCmdDoneList) do
    w:UnitCmdDone(unitID, unitDefID, unitTeam, cmdID, cmdParams, cmdOpts, cmdTag)
  end
  return
end


function widgetHandler:UnitDamaged(unitID, unitDefID, unitTeam,
                                   damage, paralyzer)
  for _,w in ipairs(self.UnitDamagedList) do
    w:UnitDamaged(unitID, unitDefID, unitTeam, damage, paralyzer)
  end
  return
end


function widgetHandler:UnitStunned(unitID, unitDefID, unitTeam, stunned)
  for _,w in ipairs(self.UnitStunnedList) do
    w:UnitStunned(unitID, unitDefID, unitTeam, stunned)
  end
  return
end


function widgetHandler:UnitEnteredRadar(unitID, unitTeam)
  for _,w in ipairs(self.UnitEnteredRadarList) do
    w:UnitEnteredRadar(unitID, unitTeam)
  end
  return
end


function widgetHandler:UnitEnteredLos(unitID, unitTeam)
  for _,w in ipairs(self.UnitEnteredLosList) do
    w:UnitEnteredLos(unitID, unitTeam)
  end
  return
end


function widgetHandler:UnitLeftRadar(unitID, unitTeam)
  for _,w in ipairs(self.UnitLeftRadarList) do
    w:UnitLeftRadar(unitID, unitTeam)
  end
  return
end


function widgetHandler:UnitLeftLos(unitID, unitTeam)
  for _,w in ipairs(self.UnitLeftLosList) do
    w:UnitLeftLos(unitID, unitTeam)
  end
  return
end


function widgetHandler:UnitEnteredWater(unitID, unitDefID, unitTeam)
  for _,w in ipairs(self.UnitEnteredWaterList) do
    w:UnitEnteredWater(unitID, unitDefID, unitTeam)
  end
  return
end


function widgetHandler:UnitEnteredAir(unitID, unitDefID, unitTeam)
  for _,w in ipairs(self.UnitEnteredAirList) do
    w:UnitEnteredAir(unitID, unitDefID, unitTeam)
  end
  return
end


function widgetHandler:UnitLeftWater(unitID, unitDefID, unitTeam)
  for _,w in ipairs(self.UnitLeftWaterList) do
    w:UnitLeftWater(unitID, unitDefID, unitTeam)
  end
  return
end


function widgetHandler:UnitLeftAir(unitID, unitDefID, unitTeam)
  for _,w in ipairs(self.UnitLeftAirList) do
    w:UnitLeftAir(unitID, unitDefID, unitTeam)
  end
  return
end


function widgetHandler:UnitSeismicPing(x, y, z, strength, allyTeam, unitID, unitDefID)
  for _,w in ipairs(self.UnitSeismicPingList) do
    w:UnitSeismicPing(x, y, z, strength, allyTeam, unitID, unitDefID)
  end
  return
end


function widgetHandler:UnitLoaded(unitID, unitDefID, unitTeam,
                                  transportID, transportTeam)
  for _,w in ipairs(self.UnitLoadedList) do
    w:UnitLoaded(unitID, unitDefID, unitTeam,
                 transportID, transportTeam)
  end
  return
end


function widgetHandler:UnitUnloaded(unitID, unitDefID, unitTeam,
                                    transportID, transportTeam)
  for _,w in ipairs(self.UnitUnloadedList) do
    w:UnitUnloaded(unitID, unitDefID, unitTeam,
                   transportID, transportTeam)
  end
  return
end


function widgetHandler:UnitCloaked(unitID, unitDefID, unitTeam)
  for _,w in ipairs(self.UnitCloakedList) do
    w:UnitCloaked(unitID, unitDefID, unitTeam)
  end
  return
end


function widgetHandler:UnitDecloaked(unitID, unitDefID, unitTeam)
  for _,w in ipairs(self.UnitDecloakedList) do
    w:UnitDecloaked(unitID, unitDefID, unitTeam)
  end
  return
end


function widgetHandler:UnitMoveFailed(unitID, unitDefID, unitTeam)
  for _,w in ipairs(self.UnitMoveFailedList) do
    w:UnitMoveFailed(unitID, unitDefID, unitTeam)
  end
  return
end


function widgetHandler:RecvLuaMsg(msg, playerID)
  -- The first progress packet can arrive after several historical frames.
  -- Only our own cached start message can bridge that gap. Never use another
  -- player's clock or extrapolate a whole match from a wall-clock timestamp.
  if pendingStamp and playerID == Spring.GetMyPlayerID() then
    local stamp = tonumber(msg:match("^rejnProg (%d+)$"))
    if stamp and stamp < 86400 then
      if stamp ~= pendingStamp then setCatchUp(progressInterval) end
      pendingStamp = nil
    end
  end
  local retval = false
  for _,w in ipairs(self.RecvLuaMsgList) do
    if (w:RecvLuaMsg(msg, playerID)) then
      retval = true
    end
  end
  return retval  --  FIXME  --  another actionHandler type?
end


function widgetHandler:RecvFromSynced(...)
  local retval = false
  if (self.actionHandler:RecvFromSynced(...)) then
    retval = true
  end
  for _,w in ipairs(self.RecvFromSyncedList) do
    if (w:RecvFromSynced(...)) then
      retval = true
    end
  end
  return retval
end


function widgetHandler:StockpileChanged(unitID, unitDefID, unitTeam,
                                        weaponNum, oldCount, newCount)
  for _,w in ipairs(self.StockpileChangedList) do
    w:StockpileChanged(unitID, unitDefID, unitTeam,
                       weaponNum, oldCount, newCount)
  end
  return
end

function widgetHandler:UnitSale(unitID, unitDefID, unitTeam, buyerID)
  for _,w in ipairs(self.UnitSaleList) do
    w:UnitSale(unitID, unitDefID, unitTeam, buyerID)
  end
  return
end

function widgetHandler:UnitSold(unitID, unitDefID, unitTeam, buyerID)
  for _,w in ipairs(self.UnitSoldList) do
    w:UnitSold(unitID, unitDefID, unitTeam, buyerID)
  end
  return
end

function widgetHandler:VisibleUnitAdded(unitID, unitDefID, unitTeam, reason)
  for _,w in ipairs(self.VisibleUnitAddedList) do
    w:VisibleUnitAdded(unitID, unitDefID, unitTeam, reason)
  end
  return
end

function widgetHandler:VisibleUnitRemoved(unitID, unitDefID, unitTeam, reason)
  for _,w in ipairs(self.VisibleUnitRemovedList) do
    w:VisibleUnitRemoved(unitID, unitDefID, unitTeam, reason)
  end
  return
end

function widgetHandler:VisibleUnitsChanged(visibleUnits, numVisibleUnits)
  for _,w in ipairs(self.VisibleUnitsChangedList) do
    w:VisibleUnitsChanged(visibleUnits, numVisibleUnits)
  end
  return
end

function widgetHandler:AlliedUnitAdded(unitID, unitDefID, unitTeam)
  for _,w in ipairs(self.AlliedUnitAddedList) do
    w:AlliedUnitAdded(unitID, unitDefID, unitTeam)
  end
  return
end

function widgetHandler:AlliedUnitRemoved(unitID, unitDefID, unitTeam)
  for _,w in ipairs(self.AlliedUnitRemovedList) do
    w:AlliedUnitRemoved(unitID, unitDefID, unitTeam)
  end
  return
end

function widgetHandler:AlliedUnitsChanged(visibleUnits, numVisibleUnits)
  for _,w in ipairs(self.AlliedUnitsChangedList) do
    w:AlliedUnitsChanged(visibleUnits, numVisibleUnits)
  end
  return
end


--------------------------------------------------------------------------------
--
--  GFX call-ins
--

function widgetHandler:VisibleExplosion(px, py, pz, weaponID, ownerID)
  for _,w in ipairs(self.VisibleExplosionList) do
    w:VisibleExplosion(px, py, pz, weaponID, ownerID)
  end
  return
end

function widgetHandler:Barrelfire(px, py, pz, weaponID, ownerID)
  for _,w in ipairs(self.BarrelfireList) do
    w:Barrelfire(px, py, pz, weaponID, ownerID)
  end
  return
end

function widgetHandler:CrashingAircraft(unitID, unitDefID, unitTeam)
  for _,w in ipairs(self.CrashingAircraftList) do
    w:CrashingAircraft(unitID, unitDefID, unitTeam)
  end
  return
end


--------------------------------------------------------------------------------
--
--  Feature call-ins
--

function widgetHandler:FeatureCreated(featureID, allyTeam)
  for _,w in ipairs(self.FeatureCreatedList) do
    w:FeatureCreated(featureID, allyTeam)
  end
  return
end

function widgetHandler:FeatureDestroyed(featureID, allyTeam)
  for _,w in ipairs(self.FeatureDestroyedList) do
    w:FeatureDestroyed(featureID, allyTeam)
  end
  return
end


--------------------------------------------------------------------------------
--
--  Download call-ins
--

function widgetHandler:DownloadStarted(id)
  for _,w in ipairs(self.DownloadStartedList) do
    w:DownloadStarted(id)
  end
end


function widgetHandler:DownloadQueued(id)
  for _,w in ipairs(self.DownloadQueuedList) do
    w:DownloadQueued(id)
  end
end


function widgetHandler:DownloadFinished(id)
  for _,w in ipairs(self.DownloadFinishedList) do
    w:DownloadFinished(id)
  end
end


function widgetHandler:DownloadFailed(id, errorid)
  for _,w in ipairs(self.DownloadFailedList) do
    w:DownloadFailed(id, errorid)
  end
end


function widgetHandler:DownloadProgress(id, downloaded, total)
  for _,w in ipairs(self.DownloadProgressList) do
    w:DownloadProgress(id, downloaded, total)
  end
end


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

widgetHandler:Initialize()

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
