-- Offline harness: plays whole heists against tests/mock.lua.
-- Run from the repo root: python3 tests/run_heist_harness.py

dofile("tests/mock.lua")
local put, gun = Mock.put, Mock.gun

Mock.server_api()
for id, name in ipairs({ "Alice", "Bob", "Carl", "Dora", "Eve" }) do Mock.join(id, name) end

local h = Mock.vm()
h.stored.banks = { { id = "old", name = "Old Bank", entrance = { x = 5000, y = 0, z = 0 }, vault = { x = 5010, y = 0, z = 0 } } }
for _, file in ipairs({ "config", "server_places", "server_crew", "server_job", "server_admin", "server" }) do dofile("resources/heist/" .. file .. ".luau") end
local C = HEIST_CONFIG
local function from(id, name, ...) h.net_events[name](id, ...) end
local function act(id, op, value)
	from(id, "heist:do", op, value)
	if op == "go" then h.run(0.5) end
end
local function hud(id) return h.last(id, "heist:hud") or { visible = false } end
local function prompts(id) return h.last(id, "heist:prompts") or {} end
local function prompt(id, key)
	for _, p in ipairs(prompts(id)) do if p.key == key then return p.label end end
end
local function board(id) return h.last(id, "heist:board") end
local function heat(id) return h.last(id, "heist:heat") end
local function told(id, text) return h.said(id, "heist:feed", function(l) return string.find(l.text, text, 1, true) ~= nil end) end
-- Hold a key for a while, then let go.
local function hold(id, key, seconds)
	h.run(0.5)
	from(id, "heist:hold", key, true)
	h.run(seconds)
	from(id, "heist:hold", key, false)
end

check(Places.find("old") and Places.usable(Places.find("old")), "banks from the first version still work")

---------------------------------------------------------------- marking places
-- The bank: door at 0,0; lobby goes north; the staff area starts at y 16.
local SPOTS = {
	{ "staff", 0, 10, 180 }, { "staff", 4, 10, 180 }, { "guards", 6, 4, 90 }, { "guards", 6, 14, 90 },
	{ "alarm", -8, 18 }, { "back", 10, 24 }, { "vault", 0, 26 }, { "phoneline", 20, 0 }, { "cameras", 0, 20 }, { "customers", -3, 3 }, { "park", 30, 0 },
}
local function admin(id, data) from(id, "heist:admin", data) end
local BASE = 1000
put(2, BASE, 0) admin(2, { op = "create", name = "First", kind = "bank" })
check(not Places.find("first"), "only admins mark places")
put(1, BASE, 0) admin(1, { op = "create", name = "First National", kind = "bank", door = "00aa" })
for _, s in ipairs(SPOTS) do
	put(1, BASE + s[2], s[3], s[4])
	admin(1, { op = "set", place = "first-national", point = s[1], door = s[1] == "back" and "00bb" or nil })
end
local bank = Places.find("first-national")
check(#Places.missing(bank) == 0 and #bank.points.staff == 2, "a bank marked from the panel")
put(1, BASE + 500, 0) admin(1, { op = "set", place = "first-national", point = "vault" })
check(bank.points.vault.x == BASE, "a spot too far from the door is refused")
put(1, 2000, 0) admin(1, { op = "create", name = "Corner Shop", kind = "store" })
put(1, 2000, 6) admin(1, { op = "set", place = "corner-shop", point = "vault" })
put(1, 2000, 7, 180) admin(1, { op = "set", place = "corner-shop", point = "staff" })
put(1, 1500, 0, 0) admin(1, { op = "set", place = "city", point = "jobs" })
put(1, 1700, 0) admin(1, { op = "set", place = "city", point = "safehouse" })
check(h.stored.places[3].name == "Corner Shop" and h.stored.city.safehouse.x == 1700, "places are saved")
local DROP = 1700

-- A day as the test wants it.
local function today(place, roll)
	Mock.hour = roll.hour or 12
	Places.new_day(place)
	local scene = Places.scene(place)
	scene.roll = { cash = roll.cash or 100000, guards = roll.guards or 0, patrol = false, silent = roll.silent == true, time_lock = roll.time_lock == true,
		manager = roll.manager == true, brave = roll.brave == true, delivery = false, guard_temper = roll.temper or "calm" }
	Places.refill(place, scene)
	place.ready_at = 0
	C.surprise_chance = 0
	for id = 1, 5 do gun(id, false) Mock.stars[id] = 0 end
	return scene
end
local function state(scene, key) return Places.person(scene, key).state end
local function away() for id = 1, 5 do put(id, 9000 + id * 10, 0) end end

---------------------------------------------------------------- scouting and the plan
away() today(bank, {})
put(1, BASE, 2) h.run(1)
check(#h.last(1, "heist:scene").people == 3, "staff and a customer stand in the bank by day")
from(1, "heist:open", "first-national")
check(#board(1).facts == 0 and board(1).finds[1].known == false, "nothing is known before scouting")
from(1, "heist:spotted", "first-national", "back")
check(not board(1).finds[3].known, "too far away to see the back door")
act(1, "plan", "first-national") act(2, "join", "first-national")
act(1, "entry", "back")
check(told(1, "Find it first"), "the back door has to be found first")
put(1, BASE + 4, 18)
for _, find in ipairs({ "back", "alarm", "vault", "guards", "staff" }) do from(1, "heist:spotted", "first-national", find) end
act(1, "entry", "back")
check(Jobs.of[1].plan.entry == "back" and #board(1).facts >= 5, "scouting opens the back door on the board")
local function text_of(steps) local out = "" for _, s in ipairs(steps) do out = out .. s.name .. s.text end return out end
local before = text_of(Jobs.steps(Jobs.of[1]))
act(1, "approach", "loud")
check(text_of(Jobs.steps(Jobs.of[1])) ~= before, "the steps follow the plan")
act(2, "approach", "quiet")
check(told(2, "The leader picks the plan"), "only the leader changes the plan")
act(1, "approach", "disguise")
check(told(1, "Get the security uniforms first"), "uniforms are needed for the disguise")
act(1, "role", "hacker") act(2, "role", "hacker")
check(Jobs.of[1].crew[1].role == "hacker" and Jobs.of[1].crew[2].role == nil, "one player for each role")

-- Prep jobs
act(1, "prep", "keycard") act(1, "prep", "car") act(1, "prep", "uniforms") act(1, "prep", "bags")
check(told(1, "3 prep jobs at most"), "three prep jobs at most")
check(h.last(1, "heist:goal").x == 1500, "the map shows the first prep job")
put(1, 1500, 1.5) h.run(0.5)
check(prompt(1, "act") == "Get behind them first", "a keycard can't be lifted from the front")
put(1, 1500, -1.5) hold(1, "act", 5)
check(Jobs.done(Jobs.of[1], "keycard"), "keycard lifted from behind")
put(1, 1508, 0) hold(1, "act", 2)
check(Jobs.done(Jobs.of[1], "uniforms"), "uniforms picked up")
local car = Jobs.of[1].car
Mock.players[2].car = { object = car, driver = true } h.run(0.5)
Mock.cars[car].pos = { x = BASE + 30, y = 0, z = 0 } Mock.players[2].car = false h.run(0.5)
check(Jobs.done(Jobs.of[1], "car") and Mock.cars[car].locked, "getaway car parked and locked")

---------------------------------------------------------------- quiet, in uniform, through the back
local scene = today(bank, { guards = 1, temper = "brave" })
act(1, "approach", "disguise") act(1, "go")
check(hud(1).visible and hud(2).visible and heat(1).hold and heat(2).hold, "the job starts and the police stay out of it")
check(h.last(1, "heist:uniform").on and Mock.cars[car].locked == false, "uniforms on, car unlocked")
check(Mock.doors["00bb"] == true, "the back door is locked")
put(1, BASE + 10, 25) put(2, BASE + 9, 25) h.run(0.5)
check(prompt(1, "act") == "Use the keycard", "the keycard works at the back door")
hold(1, "act", 2)
check(Mock.doors["00bb"] == false, "the back door opens")
put(1, BASE - 8, 19) hold(1, "act", 8)
check(told(2, "Alarm and cameras are off"), "the panel is off")
put(1, BASE, 27) put(2, BASE + 1, 27) hold(1, "act", 2)
check(hud(1).vault and hud(1).objective == "Stay close to the vault", "the hack runs by itself")
h.run(52)
check(hud(1).objective == "Bag the cash", "vault open, a hacker needs 49 seconds")
hold(1, "act", 5)
local seen = hud(2)
check(seen.taken > 25000 and seen.taken + seen.left == 100000, "everyone sees what is bagged and what is left")
from(1, "heist:hold", "act", true) h.run(20) from(1, "heist:hold", "act", false)
check(hud(1).taken == 90000 and prompt(1, "act") == "Your bag is full", "one bag holds 90,000")
hold(2, "act", 4)
check(hud(1).left == 0, "the second bag takes the rest")
check(Jobs.of[1].report == nil and heat(1).level == nil, "nobody called, no stars")
put(1, DROP, 0) put(2, DROP, 0) h.run(12)
local result = h.last(1, "heist:result")
check(result and result.taken == 100000 and result.grade == "S" and not result.reported, "a clean job ends with an S")
check(h.last(1, "heist:uniform").on == false and heat(1).free, "own clothes and the game's police back")
check(Jobs.of[1] == nil and Places.ready_in(bank) > 0, "the bank is closed for a while")

---------------------------------------------------------------- noticed: a call that is stopped, and one that is not
away() scene = today(bank, {})
act(1, "plan", "first-national") act(3, "join", "first-national") act(1, "go")
put(1, BASE, 5) gun(1, true) h.run(3)
check(hud(1).call and hud(1).call.text == "A teller is reaching for the alarm", "a gun in hand makes a teller reach for the alarm")
gun(1, false) put(1, BASE, 9) hold(1, "act", 1)
check(not hud(1).call and told(1, "No call went out") and Jobs.of[1].report == nil, "taking the phone away stops it")
put(1, BASE, 25) h.run(1)
local calm = hud(1).suspicion
put(1, BASE - 2, 12) h.run(1)
check(hud(1).why == nil and hud(1).suspicion < calm, "suspicion goes down where nobody minds")
put(1, BASE, 5) gun(1, true) put(3, 9000, 0) h.run(9)
check(Jobs.of[1].report and not Jobs.of[1].dispatched and heat(1).hold, "the call went out, the police need time")
check(hud(1).police and hud(1).police > 0 and hud(1).bell, "the bell tells the crew")
h.run(26)
check(heat(1).level == 1 and heat(3).free, "stars for who is there, none for who was never seen")
h.run(60)
check(heat(1).level == 2, "more stars the longer they stay")
act(1, "leave") act(3, "leave")
check(Jobs.at(bank) == nil and heat(1).free, "leaving ends the job")

---------------------------------------------------------------- loud
away() scene = today(bank, { guards = 2, temper = "brave", manager = true, time_lock = true })
act(1, "plan", "first-national") act(2, "join", "first-national") act(3, "join", "first-national") act(4, "join", "first-national") act(5, "join", "first-national")
check(Jobs.size(Jobs.of[1]) == 4 and told(5, "The crew is full"), "four in a crew")
act(1, "approach", "loud") act(1, "go")
put(1, BASE, 6) put(2, BASE + 3, 8) gun(1, true) h.run(0.5)
from(1, "heist:aim", true, "first-national", "staff1") h.run(0.5)
check(hud(1).loud and state(scene, "staff1") == "hands_up", "aiming makes it loud and the staff put their hands up")
check(state(scene, "guard1") == "hostile", "a brave guard fights")
from(1, "heist:hit", "guard1")
check(Places.person(scene, "guard1").hits == 0, "a hit without a shot does not count")
for _ = 1, 3 do h.fire("player_fired", Mock.players[1]) from(1, "heist:hit", "guard1") end
check(state(scene, "guard1") == "down", "three hits put the guard out of the fight")
h.run(0.5) put(1, BASE + 4, 9) h.run(0.5)
check(prompt(1, "other") == "Make the manager open the vault", "the manager can open the vault")
hold(1, "other", 3)
put(1, BASE, 26) put(2, BASE + 1, 9) h.run(13)
check(hud(1).objective == "Wait for the time lock", "the time lock counts down")
h.run(41) hold(1, "act", 6)
check(hud(1).taken > 30000, "cash bagged")
check(Jobs.of[1].dispatched and heat(1).level >= 3, "shots outside bring more stars")
h.fire("player_died", Mock.players[1])
check(Jobs.of[1] == nil and told(2, "is on the ground"), "who dies is out and leaves the bag")
put(2, BASE, 26) hold(2, "act", 1.5)
check(Jobs.of[2].crew[2].bag > 30000, "a friend picks the bag up")
Mock.stars[2] = 3 put(2, DROP, 0) put(3, 9000, 0) put(4, 9000, 0) h.run(8)
check(hud(2).objective == "Lose the police", "no drop-off with police behind you")
Mock.stars[2] = 0 h.run(12)
result = h.last(2, "heist:result")
check(result and result.taken > 30000 and result.left > 0 and result.reported and result.loud, "results say what was left behind")

---------------------------------------------------------------- unwatched staff, cut line, silent alarm
away() scene = today(bank, { silent = true })
put(1, BASE + 20, 0) from(1, "heist:spotted", "first-national", "phoneline")
act(1, "plan", "first-national") act(1, "prep", "line") hold(1, "act", 7)
check(Jobs.done(Jobs.of[1], "line"), "phone line cut at the box")
act(1, "go") Jobs.of[1].alarm_on = false
put(1, BASE, 5) gun(1, true) h.run(0.5) from(1, "heist:aim", true, "first-national", "staff1") from(1, "heist:aim", false)
put(1, BASE, 27) h.run(13)
check(Jobs.of[1].call and Jobs.of[1].call.need == C.mobile_seconds, "nobody watched them, and a call takes longer without a line")
act(1, "leave")
away() scene = today(bank, { silent = true })
act(1, "plan", "first-national") act(1, "go")
Jobs.of[1].cameras_on = false put(1, BASE, 26.5) hold(1, "act", 2) h.run(72)
check(Jobs.of[1].report and Jobs.of[1].report.how == "vault" and not Jobs.of[1].report.known and hud(1).police == nil, "a silent alarm nobody told them about")
act(1, "leave")

---------------------------------------------------------------- a guard, from behind
away() scene = today(bank, { guards = 1 })
act(1, "plan", "first-national") act(1, "go")
put(1, BASE + 7.5, 4) h.run(0.5)
check(prompt(1, "act") == "Take the guard down quietly", "a guard can be taken down from behind")
hold(1, "act", 2)
check(state(scene, "guard1") == "down" and Jobs.of[1].mood == "calm", "quietly")
act(1, "leave")

---------------------------------------------------------------- night
away() today(bank, { guards = 1 })
act(1, "plan", "first-national") act(1, "time", "night") act(1, "go")
scene = Places.scene(bank)
check(Mock.hour == 22 and h.last(1, "heist:skip").text == "Later that night", "the crew waits for the night")
check(Places.person(scene, "staff1") == nil and Places.person(scene, "guard1").patrol, "no staff, one guard on a round")
check(Mock.doors["00aa"] == true, "the front door is locked at night")
put(1, BASE, -1) hold(1, "act", 13)
check(hud(1).call and hud(1).call.text == "The alarm goes off unless the panel is turned off", "the alarm counts down after a break-in")
put(1, BASE - 8, 18) hold(1, "act", 11)
check(not hud(1).call and Jobs.of[1].report == nil, "in time at the panel")
act(1, "leave")

---------------------------------------------------------------- a store, without a plan
local shop = Places.find("corner-shop")
away() scene = today(shop, { cash = 1000 })
act(1, "plan", "corner-shop")
check(told(1, "Stores need no plan"), "stores need no plan")
put(1, 2000, 3) gun(1, true) h.run(0.5) from(1, "heist:aim", true, "corner-shop", "staff1") h.run(0.5)
check(hud(1).visible and hud(1).kind == "store" and state(scene, "staff1") == "hands_up", "aiming at the clerk starts it")
hold(1, "act", 6)
check(hud(1).taken == 1000 and hud(1).left == 0, "the till is empty")
from(1, "heist:aim", false) put(1, 2300, 0) h.run(18)
result = h.last(1, "heist:result")
check(result.name == "Corner Shop" and result.taken == 1000, "got away from the store")
from(1, "heist:aim", true, "corner-shop", "staff1")
check(Jobs.of[1] == nil, "not twice in a row")

---------------------------------------------------------------- walking in and aiming at a bank
away() scene = today(bank, {})
put(2, BASE, 5) gun(2, true) h.run(0.5) from(2, "heist:aim", true, "first-national", "staff1")
check(Jobs.of[2] and Jobs.of[2].mood == "loud", "a bank can be robbed without a plan")
put(3, BASE, 4) gun(3, true) from(3, "heist:aim", true, "first-national", "staff2")
check(Jobs.of[3] == Jobs.of[2], "a second gun joins in")
check(h.fire("impact", 2, { target = { player = 3 } }) == false, "a crew can't hurt each other")
check(h.fire("impact", 1, { target = { player = 3 } }) == nil, "others can")
h.fire("player_left", Mock.players[3]) h.fire("player_busted", Mock.players[2])
check(Jobs.at(bank) == nil, "arrested and gone: the job is over")

---------------------------------------------------------------- the rest of the server
away() today(bank, {}) act(1, "plan", "first-national")
check(Jobs.at(bank) ~= nil, "a new plan")
Jobs.at(bank).opened = now() - 46 * 60 h.run(1)
check(Jobs.at(bank) == nil and Jobs.of[1] == nil, "a forgotten plan frees the bank")
Mock.players[4].zone = 1 h.run(12)
check(Mock.kicks[4] ~= nil, "story players are sent to free roam")
away() today(bank, {}) Mock.random = function(a, b) if a == 1 and b == 2 then return 2 end end
Heist.tip()
Mock.random = nil
check(Places.scene(bank).roll.delivery or Places.scene(Places.find("old")).roll.delivery, "a tip about a cash delivery")
for _ = 1, 40 do Places.roll(bank) end
admin(1, { op = "delete", place = "first-national" })
check(not Places.find("first-national"), "a place can be deleted")
h.fire("resource_stopping")

dofile("tests/client_harness.lua")
print("ALL HARNESS CHECKS PASSED")
