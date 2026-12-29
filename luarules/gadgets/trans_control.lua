-------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------

function gadget:GetInfo()
  return {
    name      = "Trans Control",
    desc      = "Locks com transport for a set time at game start",
    author    = "Nixtux",
    date      = "Nov 13, 2014",
    license   = "GNU GPL, v2 or later",
    layer     = 0,
    enabled   = true  --  loaded by default?
  }
end

-------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------
local unlockTime = (Spring.GetModOptions().mo_comtranslock or 0) * 60
if not gadgetHandler:IsSyncedCode() or unlockTime <= 0 then return false end

local commanders = VFS.Include("luarules/configs/comDefIDs.lua")

-- This check also runs for passengers chosen by area and queued orders.
function gadget:AllowUnitTransport(_, _, _, passenger, defID)
    return not commanders[defID] or Spring.GetGameSeconds() >= unlockTime
end

function gadget:AllowCommand(_, _, team, cmdID, params)
    if cmdID ~= CMD.LOAD_UNITS or #params ~= 1 then return true end
    local remaining = unlockTime - Spring.GetGameSeconds()
    if remaining <= 0 or not commanders[Spring.GetUnitDefID(params[1])] then return true end
    Spring.SendMessageToTeam(team, "Commander transport locked for " .. math.ceil(remaining) .. " seconds")
    return false
end
