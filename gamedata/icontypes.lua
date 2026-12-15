-- Keep the built-in radar dot on Recoil 2025. CustomIcons registers the
-- textures later on that engine. Recoil 2026 needs them in its startup atlas.
if Engine.version == "2025.06.05" then
  return {}
end

return VFS.Include("gamedata/unit_icons.lua")
