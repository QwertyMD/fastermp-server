-- Offline harness: mocks the FasterMP API and plays the scripts.
-- Run from the repo root: python3 tests/run_heist_harness.py

local function check(cond, message)
	if not cond then error("FAIL: " .. message, 2) end
	print("ok - " .. message)
end

local clock = 0
function now() return clock end

-- Loads one side of a resource with fresh mocks; returns what it registered.
local function vm()
	local v = { commands = {}, events = {}, net_events = {}, intervals = {}, sent = {}, stored = {} }
	register_command = function(name, fn, opts) v.commands[name] = { fn = fn, opts = opts or {} } end
	on = function(name, fn) v.events[name] = fn end
	set_interval = function(_, fn) table.insert(v.intervals, fn) end
	net = {
		on = function(name, fn) v.net_events[name] = fn end,
		limit = function() end,
		emit = function(...) table.insert(v.sent, { ... }) end,
	}
	store = {
		get = function(key) return v.stored[key] end,
		set = function(key, value) v.stored[key] = value end,
	}
	return v
end

---------------------------------------------------------------- heist, server
local P = {}
for id, name in ipairs({ "Alice", "Bob", "Carl" }) do
	P[id] = { id = id, name = name, key = "key-" .. id, zone = 0, pos = { x = 0, y = 0, z = 0 } }
end
function player(id) return P[id] end
function players() return { P[1], P[2], P[3] } end
local notes, stars, kicks = {}, {}, {}
function notice(id, text) notes[id] = text end
function kick(id, reason) kicks[id] = reason end
wanted = {
	set = function(id, level) stars[id] = level end,
	clear = function(id) stars[id] = 0 end,
}

local h = vm()
dofile("resources/heist/config.luau")
dofile("resources/heist/server.luau")

local function advance(seconds)
	for _ = 1, seconds * 2 do
		clock = clock + 0.5
		h.intervals[1]()
	end
end
local function hud(id)
	for i = #h.sent, 1, -1 do
		if h.sent[i][1] == id and h.sent[i][2] == "heist:hud" then return h.sent[i][3] end
	end
	return { visible = false }
end
local function at(id, x) P[id].pos = { x = x, y = 0, z = 0 } end
local function press_e(id) h.net_events["heist:interact"](id) end
local function bank(...) h.commands.heistbank.fn(1, { ... }) end

local ENTRANCE, VAULT, FAR = 1000, 1020, 1300
check(h.commands.heistbank.opts.restricted, "only admins mark banks")
at(1, ENTRANCE) bank("create", "Test", "Bank")
at(1, VAULT) bank("vault", "test", "bank")
check(h.stored.banks[1].name == "Test Bank" and h.stored.banks[1].vault.x == VAULT, "bank marked and saved")

at(1, 0) press_e(1)
check(not hud(1).visible, "E away from a bank does nothing")

-- Two players, start to finish.
at(1, ENTRANCE) at(2, ENTRANCE)
press_e(1) press_e(2)
check(hud(1).objective == "Crack the vault" and hud(2).crew == "Alice, Bob", "started, friend joined")
check(stars[1] == 3 and stars[2] == 3, "police are after both")
advance(40)
check(hud(1).timer == 30, "vault waits while nobody is there")
check(h.events.impact(1, { target = { player = 2 } }) == false, "crew can't hurt each other")
check(h.events.impact(3, { target = { player = 2 } }) == nil, "others can")
at(1, VAULT) advance(30)
check(hud(1).objective == "Grab the loot", "vault cracked")
advance(20)
check(hud(1).objective == "Escape", "loot grabbed")
at(3, ENTRANCE) press_e(3)
check(not hud(3).visible, "nobody joins during the escape")
at(1, FAR) advance(20)
check(hud(1).objective == "Escape", "everyone has to get away")
P[2].pos = nil advance(20)
check(hud(1).objective == "Escape", "an unknown position is no escape")
at(2, FAR) advance(10)
check(hud(2).objective == "Lie low", "lying low")
advance(5)
check(not hud(1).visible and not hud(2).visible, "heist over")
check(stars[1] == 0 and notes[3] == "The crew got away from Test Bank.", "won, stars cleared, announced")

-- Cooldown, then a heist with a death, then one nobody survives.
at(1, ENTRANCE) at(2, ENTRANCE)
press_e(1)
check(not hud(1).visible, "cooldown holds")
bank("reset", "Test", "Bank")
press_e(1) press_e(2)
h.events.player_died(P[2])
press_e(2)
check(not hud(2).visible and stars[2] == 0, "the dead are out for good")
at(1, VAULT) advance(50) at(1, FAR) advance(15)
check(notes[3] == "The crew got away from Test Bank.", "the survivor wins")
bank("reset", "Test", "Bank")
at(1, ENTRANCE) press_e(1)
h.events.player_left(P[1])
check(notes[3] == "The robbery at Test Bank failed.", "fails when nobody is left")
bank("reset", "Test", "Bank")
press_e(1) advance(301)
check(not hud(1).visible, "fails when too slow")
bank("delete", "Test", "Bank")
check(#h.stored.banks == 0, "bank deleted")
h.commands.heist.fn(0, {})

h.net_events["sixm:mode"](2, true)
P[3].zone = 1 advance(11)
check(kicks[2] and kicks[3] and not kicks[1], "story mode is kicked, free roam is not")

--------------------------------------------------------- qwerty-core, server
local s = vm()
dofile("resources/qwerty-core/characters.luau")
dofile("resources/qwerty-core/server.luau")
s.net_events["qwerty-core:ready"](1)
check(s.sent[1][4] == true, "a new player is asked for a character")
s.net_events["qwerty-core:chosen"](1)
s.net_events["qwerty-core:ready"](1)
check(s.sent[2][4] == false, "a returning player is not")

--------------------------------------------------------- qwerty-core, client
local c = vm()
local focus, ready, messages, callbacks, model = false, false, {}, {}, nil
function me() return { id = 1, name = "Alice" } end
ui = { notify = function() end }
skin = { set = function(hex) model = hex end }
teleport = { busy = function() return false end }
function IsNuiReady() return ready end
function IsNuiFocused() return focus end
function SetNuiFocus(on) focus = on return true end
function SendNUIMessage(m) table.insert(messages, m) return true end
function RegisterNUICallback(name, fn) callbacks[name] = fn end
dofile("resources/qwerty-core/client.luau")
c.events.resource_started()
check(c.sent[1][1] == "qwerty-core:ready", "the game asks the server when it is ready")
c.net_events["qwerty-core:welcome"]("hi", true)
check(not focus, "the page waits for the browser")
ready = true c.intervals[1]()
check(focus and messages[1].action == "open" and #messages[1].characters == #CHARACTERS, "the page opens")
local answer
callbacks.choose({ number = 99 }, function(a) answer = a end)
check(answer.ok == false and focus, "a bad choice is refused")
callbacks.choose({ number = 2 }, function(a) answer = a end)
check(answer.ok and model == CHARACTERS[2].model and not focus, "a choice changes the player and closes the page")
check(c.sent[2][1] == "qwerty-core:chosen", "and is remembered")
c.commands.character.fn(1, { "5" })
check(model == CHARACTERS[5].model, "/character 5 works without the page")
for _, ch in ipairs(CHARACTERS) do assert(#ch.model == 16 and ch.model:match("^%x+$"), ch.name) end

------------------------------------------------------------- weapons, client
local w = vm()
local carried, rounds, busy = nil, 0, 0
weapon = { carried = function() return carried end }
ammo = {
	count = function() return rounds end,
	fill = function(n) rounds = math.max(rounds, n) end,
}
function weapon_step(key, way)
	if key then
		assert(key == "362c337e" and way == "give")
		busy = 2
		return "waiting"
	end
	busy = busy - 1
	if busy > 0 then return "waiting" end
	table.insert(carried, "362c337e")
	return "Equipment given."
end
dofile("resources/weapons/client.luau")
local function beat() w.intervals[1]() for _ = 1, 5 do w.events.tick() end end
beat()
check(carried == nil, "no pistol before the player is in the world")
carried = {} beat() beat()
check(#carried == 1 and rounds == 60, "one pistol, 60 rounds")
rounds = 12 beat()
check(rounds == 12, "no refill while there are rounds left")
rounds = 0 beat()
check(rounds == 60, "refill when dry")
carried = {} beat()
check(#carried == 1, "the pistol comes back after a death")

print("ALL HARNESS CHECKS PASSED")
