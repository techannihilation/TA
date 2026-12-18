--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  file:    defs.lua
--  brief:   entry point for unitdefs, featuredefs, and weapondefs parsing
--  author:  Dave Rodgers
--  notes:   Spring.GetModOptions() is available
--
--  Copyright (C) 2007.
--  Licensed under the terms of the GNU GPL, v2 or later.
--
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

-- Script.IsEngineMinVersion checks the commit count, not the release patch.
local major = tonumber(Engine.versionMajor)
local minor = tonumber(Engine.versionMinor)
local patch = tonumber(Engine.versionPatchSet)
if major < 2026 or (major == 2026 and (minor < 11 or (minor == 11 and patch < 10))) then
  error("Tech Annihilation requires Recoil 2026.11.10 or newer. Running " .. Engine.version .. ".", 0)
end

DEFS = {}

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
local section='defs.lua'

local function LoadDefs(name)
  local filename = 'gamedata/' .. name .. '.lua'
  local success, result = pcall(VFS.Include, filename)
  if (not success) then
    Spring.Log(section, LOG.ERROR, 'Failed to load ' .. name)
    error(result)
  end
  if (result == nil) then
    error('Missing lua table for ' .. name)
  end
  return result
end


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

Spring.TimeCheck('Loading all definitions: ', function()

  DEFS.unitDefs    = LoadDefs('unitDefs')

  DEFS.featureDefs = LoadDefs('featureDefs')

  DEFS.weaponDefs  = LoadDefs('weaponDefs')

  DEFS.armorDefs   = LoadDefs('armorDefs')

  DEFS.moveDefs    = LoadDefs('moveDefs')

end)


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
local modDefs = "gamedata/modDefs.lua"

if (VFS.FileExists(modDefs)) then
  Spring.Echo("FOUND modDefs")
  VFS.Include(modDefs)
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
-- ACME HORSE COVFEFE
local ACME = "gamedata/acme_mutate-a-mod.lua"
if (VFS.FileExists(ACME)) then
  Spring.Echo("FOUND ACME")
  VFS.Include(ACME)
else
  --Spring.Echo("Something has gone horribly wrong")
end
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  NOTE: the keys have to be lower case
--

return {
  unitdefs    = DEFS.unitDefs,
  featuredefs = DEFS.featureDefs,
  weapondefs  = DEFS.weaponDefs,
  armordefs   = DEFS.armorDefs,
  movedefs    = DEFS.moveDefs,
}

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------