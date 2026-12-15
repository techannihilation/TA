function gadget:GetInfo()
  return {
    name      = "Version Warning",
    desc      = "Reports a mismatch with the tested Recoil release",
    author    = "Bluestone",
    date      = "Horses",
    license   = "",
    layer     = math.huge,
    enabled   = true  --  loaded by default?
  }
end

if gadgetHandler:IsSyncedCode() then return false end

local currentVersion = "2026.11.10"
local legacyVersion = "2025.06.05"

function gadget:GameStart()
    if Engine.version ~= currentVersion and Engine.version ~= legacyVersion then
        Spring.Echo("\255\255\128\1Tech Annihilation was tested with Recoil " .. currentVersion .. " and " .. legacyVersion ..
            ". You are running " .. Engine.version .. ".")
    end
end
