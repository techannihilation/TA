-- The UnitDef supplies the open shape. A second shape is needed only for
-- models that retract when the unit script enables ARMORED.
-- Sizes use world units. The midpoint is half the current height above the base.
-- Offsets are relative to that midpoint and aimY is relative to the base.
local function box(width, height, depth, offsetY, offsetZ, aimY)
	return { width, height, depth, 0, offsetY or 0, offsetZ or 0, 2, 1, 0, aimY = aimY }
end

local function cylinder(diameter, height, offsetY, aimY)
	return { diameter, height, diameter, 0, offsetY or 0, 0, 1, 1, 1, aimY = aimY }
end

local function sphere(diameter, offsetY, aimY)
	return { diameter, diameter, diameter, 0, offsetY or 0, 0, 3, 1, 0, aimY = aimY }
end

local volumes = {}
local function popup(name, closed, openAimY)
	volumes[UnitDefNames[name].id] = {closed = closed, openAimY = openAimY}
end

-- The optional last argument overrides the aim height while open.
-- Weapons
popup("armamb",         cylinder(48, 14, -4, 5), 16)
popup("armanni",        box(54, 56, 54))
popup("armanni1",       box(108, 112, 108))
popup("armclaw",        sphere(32, -5, 6), 25)
popup("armpb",          cylinder(36, 32, -10, 10), 25)
popup("armpack",        cylinder(48, 14, -4, 6), 16)
popup("cormaw",         sphere(32, -5, 6), 24)
popup("corshiva",       box(54, 38, 56, 0, -1))
popup("cortoast",       box(44, 8, 44), 16)
popup("corvipe",        box(30, 6, 30))
popup("rumad_hotshot",  box(46, 26, 38))
-- The Kraken dives below the waterline in its armored state.
popup("tllkrak",        cylinder(60, 28, -39, -25), 0)

-- Sensors and targeting facilities
popup("armarad",        box(28, 32, 30))
popup("armason",        cylinder(26, 34, 10, 26), 26)
popup("armtarg",        cylinder(54, 38))
popup("cortarg",        cylinder(38, 20))
popup("talon_rad",      box(26, 30, 26))
popup("talon_arad",     box(34, 32, 34))

-- Economy
popup("armmmkr",        cylinder(60, 46, -4))
popup("armsolar",       cylinder(50, 38))
popup("corfmkr",        cylinder(48, 28))
popup("cormmkr",        cylinder(56, 46))
popup("corsolar",       cylinder(56, 24))
popup("rumad_solar",    box(32, 34, 32))

-- Factories
popup("armlab",         box(94, 20, 90, -3))
popup("armplat",        box(105, 44, 105, 0, 0, 30), 40)
popup("armvp",          box(90, 34, 92))
popup("corgant",        box(112, 44, 106, 0, -10))
popup("corplat",        cylinder(112, 34, 3))
popup("tllsy",          box(122, 54, 116, -14, 2, 20), 20)
popup("tllasy",         box(152, 62, 123, -16, 0, 24), 24)
popup("tllap",          box(110, 48, 110))
popup("tllaap",         box(110, 56, 110))

return volumes
