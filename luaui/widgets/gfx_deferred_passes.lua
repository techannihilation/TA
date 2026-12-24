function widget:GetInfo()
  return {
    name = "Deferred pass control",
    desc = "Skip unused map and model G-buffers when no lights are visible.",
    author = "Tech Annihilation contributors",
    license = "GPL V2",
    layer = 1000000000, -- After light collection, before Recoil prepares the frame.
    enabled = true,
    handler = true,
  }
end

-- Map scripts and local shaders can read the G-buffers outside the lighting
-- widget. Recoil does not track those readers. Leave their passes alone.
local function usesDeferred(source)
  return source and (source:find("_gbuffer_", 1, true) or source:find("%$%w+_gb_")
    or source:find("Draw%w*Deferred") or source:find("SetMapShader", 1, true))
end

local function mapNeedsBuffers()
  for _, dir in ipairs({"LuaRules", "LuaGaia", "LuaUI"}) do
    for _, path in ipairs(VFS.DirList(dir, "*.lua", VFS.MAP, true)) do
      if usesDeferred(VFS.LoadFile(path, VFS.MAP)) then return true end
    end
  end
  return false
end

local function otherConsumers()
  for _, w in ipairs(widgetHandler.widgets) do
    local name = w.whInfo.name
    local info = widgetHandler.knownWidgets[name]
    if name == "SSAO" or name == "Bloom Shader Deferred" then return true end
    if info and not info.fromZip and usesDeferred(VFS.LoadFile(info.filename)) then return true end
  end
  return false
end

local enabled = true
local external, widgetCount

local function setPasses(on)
  if enabled == on then return end
  -- Keep forward rendering unchanged and retain the allocated buffers.
  Spring.SetDrawGroundDeferred(on)
  Spring.SetDrawModelsDeferred(on, on)
  enabled = on
end

-- Only TA lights need the reduced model pass. Maps, local widgets and
-- deferred call-ins can also consume diffuse, emissive or material data.
local function lightsOnly()
  return external == false and #widgetHandler.DrawGroundDeferredList == 0
    and #widgetHandler.DrawUnitsPostDeferredList == 0
    and #widgetHandler.DrawFeaturesPostDeferredList == 0
end

function widget:Initialize()
  if Spring.GetConfigInt("AllowDeferredMapRendering", 0) == 0
      or Spring.GetConfigInt("AllowDeferredModelRendering", 0) == 0 or mapNeedsBuffers() then
    widgetHandler:RemoveWidget(self)
    return
  end
  widgetHandler:RegisterGlobal(self, "CUSLightsOnly", lightsOnly)
end

function widget:Update()
  if widgetCount ~= #widgetHandler.widgets then
    widgetCount = #widgetHandler.widgets
    external = otherConsumers()
  end
  setPasses(WG.deferredLightsActive == true or not lightsOnly())
end

function widget:Shutdown()
  setPasses(true)
end
