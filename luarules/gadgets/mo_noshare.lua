function gadget:GetInfo()
  return {
    name = "mo_noshare",
    desc = "mo_noshare",
    author = "TheFatController",
    date = "19 Jan 2008",
    license = "GNU GPL, v2 or later",
    layer = 0,
    enabled = true --  loaded by default?

  }
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
if not gadgetHandler:IsSyncedCode() then return end

local sharingDisabled = Spring.GetModOptions().mo_noshare

local AreTeamsAllied = Spring.AreTeamsAllied
local SendMessageToTeam = Spring.SendMessageToTeam
local IsCheatingEnabled = Spring.IsCheatingEnabled

function gadget:AllowResourceTransfer(oldTeam, newTeam, type, amount)
  if sharingDisabled then
    SendMessageToTeam(oldTeam, "Resource sharing to allies and enemies has been disabled.")

    return false
  end

  if AreTeamsAllied(newTeam, oldTeam) or IsCheatingEnabled() then
    return true
  end
  SendMessageToTeam(oldTeam, "Resource sharing to enemies has been disabled.")

  return false
end

function gadget:AllowUnitTransfer(unitID, unitDefID, oldTeam, newTeam, capture)
  if capture then return true end
  if sharingDisabled then
    SendMessageToTeam(oldTeam, "Unit sharing to allies and enemies has been disabled.")

    return false
  end

  if AreTeamsAllied(newTeam, oldTeam) or IsCheatingEnabled() then
    return true
  end
  SendMessageToTeam(oldTeam, "Unit sharing to enemies has been disabled.")

  return false
end
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------