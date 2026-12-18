-- Run from the repository root with lua5.1 tests/sharing/run.lua.
-- Load the real gadget handler, option normalization and sharing gadgets.
local function noop() end
local function run(disabled)
	local activity, commands = {}, {}
	local balances = {
		[0] = {metal = 70, energy = 15}, -- inactive ally
		[1] = {metal = 60, energy = 15}, -- active player
		[2] = {metal = 30, energy = 70}, -- active enemy
	}
	local transfers = 0
	Game = {gameVersion = "$VERSION", gameSpeed = 30, textColorCodes = {}}
	LOG = {INFO = "info", ERROR = "error"}
	SendToUnsynced = noop
	Script = {
		GetName = function() return "LuaRules" end,
		GetSynced = function() return true end,
		UpdateCallIn = noop,
	}
	Spring = {
		GetModOptions = function() return {mo_noshare = disabled and "1" or "0"} end,
		IsDevLuaEnabled = function() return false end,
		IsCheatingEnabled = function() return false end,
		SetGameRulesParam = noop,
		SendMessageToTeam = noop,
		Log = function(_, level, msg) assert(level ~= LOG.ERROR, msg) end,
		GetGaiaTeamID = function() return 3 end,
		GetTeamList = function(ally) return ally and {0, 1} or {0, 1, 2, 3, 4, 5} end,
		GetTeamInfo = function(id) return id, 0, false, id >= 4, "arm", id < 2 and 0 or id end,
		GetTeamAllyTeamID = function(id) return id < 2 and 0 or id end,
		GetTeamLuaAI = function(id)
			if id == 4 then return "TechAI: Normal" end
		end,
		GetAIInfo = function(id) assert(id == 5) return 0, "Hosted AI", 1 end,
		GetTeamUnits = function() return {} end,
		GetPlayerList = function() return {1, 2} end,
		GetPlayerInfo = function(id) return "Test", true, false, id, id == 1 and 0 or 2, 0 end,
		SetTeamRulesParam = function(id, _, count) activity[id] = count end,
		GetTeamRulesParam = function(id) return activity[id] end,
		AreTeamsAllied = function(a, b) return a < 2 and b < 2 end,
		GetTeamResources = function(id, kind) return balances[id][kind], 100, 0, 0, 0, 0.8 end,
		ShareTeamResource = function(from, to, kind, amount)
			assert(amount > 0 and amount <= balances[from][kind], "invalid transfer")
			balances[from][kind] = balances[from][kind] - amount
			balances[to][kind] = balances[to][kind] + amount
			transfers = transfers + 1
		end,
	}
	System = {Spring = Spring, Game = Game, math = math, ipairs = ipairs, pairs = pairs,
		select = select, tonumber = tonumber, string = string}
	VFS = {
		Include = function(path)
			if path == "LuaGadgets/actions.lua" then
				return {AddChatAction = function(_, cmd, fn) commands[cmd] = fn end}
			end
			if path:match("^LuaGadgets/") then return end
			path = path:gsub("^LuaRules/", "luarules/")
			return dofile(path)
		end,
		DirList = function(dir)
			if dir ~= "LuaRules/Gadgets/" then return {} end
			return {
				"luarules/gadgets/game_prevent_excessive_share.lua",
				"luarules/gadgets/cmd_idle_players.lua",
				"luarules/gadgets/mo_noshare.lua",
			}
		end,
		LoadFile = function(path)
			local file = assert(io.open(path))
			local source = file:read("*a")
			file:close()
			return source
		end,
	}
	dofile("luarules/main.lua")
	assert(Spring.GetModOptions().mo_noshare == disabled)
	RecvLuaMsg("idleplayers 0", 1)
	RecvLuaMsg("idleplayers 0", 2)
	GameFrame(15)
	assert(activity[0] == 0 and activity[1] == 1 and activity[2] == 1)
	assert(activity[3] == 1 and activity[4] == 1 and activity[5] == 1, "Gaia and AI activity")

	-- Oversized requests must pass every restriction before the cap sends anything.
	assert(not AllowResourceTransfer(1, 0, "m", 50), "inactive recipient")
	assert(not AllowResourceTransfer(1, 2, "e", 15), "enemy recipient")
	assert(AllowResourceTransfer(0, 1, "m", 20) == not disabled, "exact capacity")
	assert(AllowUnitTransfer(99, 1, 0, 1, false) == not disabled, "unit sharing")
	assert(AllowUnitTransfer(99, 1, 2, 1, true), "capture")
	assert(transfers == 0, "unauthorized transfer")

	commands.take2("take2", "0", {"0"}, 1)
	assert(transfers == (disabled and 0 or 2), "direct transfers must be checked before sending")
	assert(balances[1].metal == (disabled and 60 or 80), "capped metal")
	assert(balances[1].energy == (disabled and 15 or 30), "uncapped energy")
	balances[1].metal = 90
	commands.take2("take2", "0", {"0"}, 1)
	assert(transfers == (disabled and 0 or 2), "overfull storage or double transfer")

	-- A player share above the limit must replace the original with one smaller transfer.
	balances[1].metal = 72.5
	assert(not AllowResourceTransfer(0, 1, "m", 40), "uncapped player transfer")
	assert(balances[1].metal == (disabled and 72.5 or 80), "fractional capacity")
	assert(balances[0].metal == (disabled and 70 or 42.5), "incorrect debit")
	assert(transfers == (disabled and 0 or 3), "duplicate player transfer")

	-- Energy uses a separate engine resource code and its own remaining capacity.
	balances[0].energy = 15
	balances[1].energy = 75
	assert(not AllowResourceTransfer(0, 1, "e", 15), "uncapped energy transfer")
	assert(balances[1].energy == (disabled and 75 or 80), "energy threshold")
	assert(balances[0].energy == (disabled and 15 or 10), "incorrect energy debit")
	assert(transfers == (disabled and 0 or 4), "duplicate energy transfer")
end

run(false)
run(true)
print("Sharing regression checks passed")
