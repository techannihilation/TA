function widget:GetInfo()
	return {
	version   = "8",
	name      = "BG color",
	desc      = "BG Color",
	author    = "Nixtux",
	date      = "Apr 16, 2017", --last change August 29,2009
	license   = "GNU GPL, v2 or later",
	layer     = 0,
	enabled   = true,
	}
end

-- Keep the existing API for third-party widgets. The Classic palette has
-- explicit opacity, so the first frame no longer needs synchronous readback.
function widget:Initialize()
    local alpha = Spring.GetConfigFloat("TechaHUDOpacity", 0.82)
    WG.background_opacity_custom = WG.background_opacity_custom or {0, 0, 0, alpha}
    WG.background_opacity = WG.background_opacity_custom[4]
end

function widget:GetConfigData()
	local data = {}
	data["background_opacity_custom"] = WG["background_opacity_custom"]
	return data
end

function widget:SetConfigData(data) 
	if (data ~= nil) then
		if ( data["background_opacity_custom"] ~= nil ) then
			WG["background_opacity_custom"] = {0,0,0,data["background_opacity_custom"][4]}
		end
	end
end