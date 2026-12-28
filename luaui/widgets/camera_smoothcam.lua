local versionNumber = "0.5"

function widget:GetInfo()
  return {
    name      = "SmoothCam",
    desc      = "[v" .. string.format("%s", versionNumber ) .. "] Moves camera smoothly",
    author    = "very_bad_soldier",
    date      = "August, 8, 2010",
    license   = "GNU GPL, v2 or later",
    layer     = 0,
    handler   = true,
    enabled   = true
  }
end


--------------------------------------------------------------------------------
----------------------------Configuration---------------------------------------
local camSpeed   = 0.27
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
local spSetCameraState   	= Spring.SetCameraState
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
function widget:Update()
  -- Recoil uses the current controller state for nil. Keep the same transition
  -- without allocating and parsing a camera table on every rendered frame.
  spSetCameraState(nil, camSpeed)
end

