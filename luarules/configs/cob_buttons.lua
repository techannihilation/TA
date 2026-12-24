-- One command ID per action. Recoil shares identical descriptions across units.
return {
	{
		id = 34520,
		name = "Shield",
		cob = "Shield",
		tooltip = "Toggle shield activation",
		offParam = "nolupsdraw",
		labels = {"Shield Off", "Shield On"},
		units = {
			-- Core
			"corcom1", "corcom2", "corcom3", "corgate", "corgate1",
			"corgate2", "corgate3", "corgate4", "corflshd", "corfgate1",
			"corshieldgen", "cormonkeylord", "corcrab", "corsingularity",
			-- Arm
			"armcom1", "armcom2", "armcom3", "armgate", "armgate1",
			"armgate2", "armgate3", "armgate4", "armflosh", "armfgate1",
			"armpraet", "armorco", "armexo", "armbeetle", "armshieldgen",
			"armvengence",
			-- The lost legacy
			"tllcom1", "tllcom2", "tllcom3", "tllgate", "tllfgate",
			"tllfgate1", "tllgate1", "tllgate2", "tllgate3", "tllgate4",
			"tllirritator", "tllgorgon", "tllmako",
			-- Talon
			"talon_com1", "talon_com2", "talon_com3", "talon_gate", "talon_gate1",
			"talon_gate2", "talon_gate3", "talon_gate4", "talon_fgate", "talon_fgate1",
			"talon_obelisk", "talon_pyramid", "talon_boxer", "talon_mythril", "talon_repentance",
			"talon_shieldgen", "talon_seth",
			-- Gok
			"gok_com1", "gok_com2", "gok_com3", "gok_gate", "gok_gate1",
			"gok_gate2", "gok_gate3", "gok_gate4", "gok_fgate", "gok_fgate1",
			"gok_bats", "gok_valefor", "gok_satan", "gok_slanesh", "gok_antichrist",
			"gok_archon", "gok_darkarchonte", "gok_eck", "gok_ucp", "gok_azaroth",
			-- Rumad
			"rumad_king1", "rumad_king2", "rumad_king3", "rumad_gala", "rumad_mcv2",
		},
	},
	{
		id = 34521,
		name = "dive_tri",
		cob = "Dive",
		tooltip = "Dive Underwater",
		offParam = "cobDiveOff",
		labels = {"Surface", "Dive"},
		units = {"tllkrak"},
	},
	{
		id = 34522,
		name = "weapon_toggle_olympus",
		cob = "Dive",
		tooltip = "Amunition change",
		offParam = "cobPlasmaOff",
		labels = {"Gauss", "Plasma"},
		units = {"armolympus"},
	},
}
