if Spring.GetModOptions then
	local modOptions = Spring.GetModOptions()
	local modOptionsFile = VFS.Include('modoptions.lua')

	for _, modOption in ipairs(modOptionsFile) do
		local key = modOption.key

		if modOption.type ~= "section" then
			if modOptions[key] == nil then
				modOptions[key] = modOption.def
			end

			if (modOption.type == 'bool') and (type(modOptions[key]) ~= 'boolean') then
				local value = tonumber(modOptions[key])
				modOptions[key] = value == 1 and true or false
			end

			if modOption.type == 'number' then
				modOptions[key] = tonumber(modOptions[key])
			end
		end
	end

	local path = "techaoptions.lua"
	if VFS.FileExists(path, VFS.MAP) then
		-- Read map settings without exposing game globals or merging arbitrary keys.
		local ok, options = pcall(VFS.Include, path, {}, VFS.MAP)
		if not ok or type(options) ~= "table" then
			Spring.Echo("Ignoring invalid techaoptions.lua", options)
		elseif type(options.mo_startspots) == "boolean" then
			modOptions.mo_startspots = options.mo_startspots
		end
	end

	Spring.GetModOptions = function ()
		-- Returning the table itself would allow callers to mutate the table
		-- Copying it ensures each caller gets its own copy
		return table.copy(modOptions)
	end
end
