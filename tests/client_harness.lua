-- The scripts that run in a player's game, against a game made of tables.
-- Run by heist_harness.lua.

local G = {} -- what the game was told
local pressed, down, focused = {}, {}, false
local me_pos = { x = 0, y = 0, z = 0 }

local function client_api(v)
	G = { places = nil, acts = {}, attacks = {}, waypoint = nil, stars = 0, cap = nil, skin = { "f469f100a0c99134", "aaaa1111" }, hidden = {}, photos = 0 }
	focused, pressed, down = false, {}, {}
	me = function() return { id = 1, name = "Alice" } end
	player = function() return { id = 1, name = "Alice", pos = me_pos, heading = 0 } end
	ui = { notify = function() end }
	input = {
		overlay_busy = function() return false end, down = function(k) return down[k] == true end,
		pressed = function(k) local p = pressed[k] pressed[k] = nil return p == true end,
		action_pressed = function(k) local p = pressed[k] pressed[k] = nil return p == true end,
	}
	input.pad = function() return G.pad end
	input.pad_pressed = function(k) local p = G.tap == k if p then G.tap = nil end return p end
	input.hide_pad = function(k, on) G.kept = G.kept or {} G.kept[k] = on end
	IsNuiReady = function() return true end
	IsNuiFocused = function() return focused end
	SetNuiFocus = function(k) focused = k return true end
	SetNuiPersistent = function() return true end
	peds = {
		place = function(list) G.places = list return true end, clear = function() G.places = nil return true end,
		act = function(i, act) G.acts[i] = act return true end, attack = function(i, id, o) G.attacks[i] = o.weapon return true end,
		aimed = function() return G.aimed end, presets = function() return { "00000001", "00000002", "00000003" } end,
	}
	ped = { aiming = function() return G.aiming == true end, shooting = function() return G.shooting == true end,
		health = function() return 150 end, max_health = function() return 200 end, set = function(o) G.frozen = o.frozen return true end }
	wanted = { get = function() return G.stars end, set = function(n) G.stars = n return true end, clear = function() G.stars = 0 end, set_max = function(n) G.cap = n end }
	skin = { current = function() return G.skin[1] end, preset = function() return G.skin[2] end, set = function(m, p) G.skin = { m, p } end }
	map = { marks = function(l) G.marks = l return true end, waypoint = function(x) G.waypoint = x return true, 1 end, waypoint_release = function() G.waypoint = nil return true end }
	marker = { set = function() return true end, clear = function() return true end }
	label = { set = function() return true end, clear = function() return true end }
	camera = { get = function() return { x = me_pos.x, y = me_pos.y, z = 0, heading = G.look or 0, pitch = 0, fov = 50 } end,
		set = function(at, look) G.camera = look return true end, clear = function() G.camera = nil return true end }
	screen = { fade = function() return true end }
	phone = { state = function() return -1, "away" end, photo = function() G.photos = G.photos + 1 return true end, photo_poll = function() return "cGljdHVyZQ==" end,
		available = function() return true end, app_add = function() return "app1" end, capture = function() end, screen_texts = function() end,
		screen_list = function(_, words) G.phone_list = words end, events = function() local e = G.phone_events or {} G.phone_events = nil return e end }
	weapon = { current = function() return "362c337e" end, carried = function() return G.carried end }
	ammo = { count = function() return G.rounds or 12 end, fill = function(n) G.rounds = n end }
	armour = { get = function() return 0, 100 end }
	hud = { hide = function(part, on) G.hidden[part] = on end }
	teleport = { busy = function() return false end }
	world = { ground = function() return -1 end, raycast = function(_, to) if G.walls then return to end end, doors = function() return { { id = "00cc" } } end }
	call = function(resource, name) if name == "body" then return "Woman" end end
	v.nui_call = function(name, data) local answer v.nui[name](data, function(a) answer = a end) return answer end
end

------------------------------------------------------------------ heist
local c = Mock.vm()
client_api(c)
for _, file in ipairs({ "config", "client_input", "client_people", "client_phone", "client" }) do dofile("resources/heist/" .. file .. ".luau") end
c.fire("resource_started", "heist")
check(c.last("heist:ready", nil) or c.sent[1][1] == "heist:ready", "the game asks for the places")
c.net_events["heist:places"]({ list = { { id = "first", name = "First", kind = "bank", x = 0, y = 0, z = 0, finds = { { id = "back", x = 0, y = 5, z = 0 } } } }, known = {} })
c.run(1)
check(#G.marks == 1 and G.phone_list[1] == "First", "the bank is on the map and in the phone")
check(c.paged("prompts").list[1].label == "Plan a job at First", "a prompt at the front door")
pressed.e = true c.step(0.25)
check(c.sent[#c.sent][1] == "heist:open", "E asks for the board")
c.net_events["heist:board"]({ list = {}, name = "First" })
check(focused and c.paged("board"), "the board opens")
c.nui_call("do", { op = "go" })
check(c.sent[#c.sent][1] == "heist:do" and c.sent[#c.sent][2] == "go", "the board's buttons reach the server")
c.nui_call("mark")
check(c.sent[#c.sent][1] == "heist:mark", "an admin gets to the marks from the board")
c.nui_call("close")
check(not focused and c.sent[#c.sent][1] == "heist:closed", "Escape gives the mouse back")
c.run(6) c.net_events["heist:board"]({ list = {} })
check(not focused, "a late answer does not open the board again")

-- The same with a controller
check(G.kept.right == true and not G.kept.left, "D-pad right is ours at the door, left stays the game's")
G.pad = { connected = true, right = true } G.tap = "right" c.step(0.25)
check(c.sent[#c.sent][1] == "heist:open" and c.paged("input").pad == true, "D-pad right opens it and the symbols change")
c.net_events["heist:board"]({ list = {} })
check(c.paged("board").pad == true, "the board starts in controller mode")
c.nui_call("close") c.run(6)
local count = #c.sent
G.pad = { connected = true, right = true, lb = true } G.tap = "right" c.step(0.25)
check(#c.sent == count, "LB + right is the chat, not ours")
G.pad, G.tap = nil, nil
down.w = true c.step(0.25) down.w = nil
check(c.paged("input").pad == false, "back to the keyboard's symbols")

-- People, scouting, aiming
c.net_events["heist:scene"]({ place = "first", kind = "bank", people = {
	{ key = "staff1", role = "teller", model = "aa", x = 0, y = 4, z = 0, h = 180, act = "hands_up" },
	{ key = "gone1", role = "customer", model = "bb", x = 0, y = 4, z = 0, h = 180, gone = true },
	{ key = "guard1", role = "guard", model = "cc", x = 3, y = 4, z = 0, h = 180, act = "hostile" } } })
c.run(3)
check(#G.places == 2 and G.acts[1] == "hands_up", "people stand where the server says")
check(G.attacks[2] == nil, "a guard does not fight somebody who is only looking")
local function sent(name) for i = #c.sent, 1, -1 do if c.sent[i][1] == name then return c.sent[i] end end end
check(sent("heist:spotted")[3] == "back", "looking at the back door for a moment finds it")
c.net_events["heist:found"]("first", "back", true) c.run(1)
check(c.paged("photo").find == "back" and G.photos == 1, "and takes a photo for the board")
c.net_events["heist:hud"]({ visible = true, name = "First" })
G.aiming, G.aimed, G.shooting = true, 2, true c.run(1)
check(sent("heist:aim")[4] == "guard1" and sent("heist:hit")[2] == "guard1" and G.attacks[2], "a fight with a guard")
G.aiming, G.aimed, G.shooting = false, nil, false c.run(1)
check(sent("heist:aim")[2] == false, "the gun goes down")

-- Holding keys, police, clothes
c.net_events["heist:prompts"]({ { key = "act", label = "Bag the cash", hold = 0, stream = true } })
down.e = true c.step(0.25)
check(sent("heist:hold")[3] == true, "holding E")
c.net_events["heist:prompts"]({}) c.step(0.25)
check(sent("heist:hold")[3] == false, "it ends when there is nothing to do")
c.net_events["heist:prompts"]({ { key = "act", label = "Bag", hold = 0, stream = true }, { key = "other", label = "Drill", hold = 1 } })
G.pad = { connected = true, left = true } c.step(0.25)
check(sent("heist:hold")[2] == "other" and sent("heist:hold")[3] == true and G.kept.left, "holding D-pad left is the second action")
G.pad = { connected = true } c.step(0.25)
check(sent("heist:hold")[3] == false, "and letting go ends it")
G.pad = nil c.net_events["heist:prompts"]({}) c.step(0.25)
G.stars = 2 c.net_events["heist:heat"]({ hold = true })
check(G.cap == 0 and G.stars == 0, "the game's police wait for a call")
c.net_events["heist:heat"]({ level = 2 }) c.run(1)
check(G.cap == nil and G.stars == 2, "then the stars come")
c.run(10) c.net_events["heist:uniform"]({ on = true, models = HEIST_CONFIG.models.uniform }) c.run(1)
check(G.skin[1] == HEIST_CONFIG.models.uniform.Woman and sent("heist:look")[2].model == "f469f100a0c99134", "a uniform that fits")
c.net_events["heist:uniform"]({ on = false }) c.run(10)
check(G.skin[1] == "f469f100a0c99134" and G.skin[2] == "aaaa1111", "and the same clothes as before")
G.phone_events = { { kind = "select", app = "app1", index = 0 } } c.run(1)
check(sent("heist:open"), "the phone opens the board")
c.fire("resource_stopping")
check(G.places == nil and G.cap == nil and not G.kept.right and not G.kept.left, "nothing stays behind")

------------------------------------------------------------------ qwerty-core
local s = Mock.vm()
Mock.server_api()
dofile("resources/qwerty-core/characters.luau")
dofile("resources/qwerty-core/server.luau")
s.net_events["qwerty-core:ready"](1)
check(s.sent[1][4] == true, "a new player is asked who they want to be")
s.net_events["qwerty-core:chosen"](1) s.net_events["qwerty-core:ready"](1)
check(s.sent[2][4] == false, "a returning player is not")
s.run(4)
check(Mock.ran[1] == "stop peds", "the stock menus are stopped")

local q = Mock.vm()
client_api(q)
for _, file in ipairs({ "characters", "client_hud", "client" }) do dofile("resources/qwerty-core/" .. file .. ".luau") end
call = function() return nil end
q.fire("resource_started", "qwerty-core")
q.run(1)
check(q.paged("vitals").health == 75 and q.paged("vitals").weapon == "Pistol" and G.hidden.health, "our own HUD in place of the game's")
q.net_events["qwerty-core:welcome"]({ server = "S", name = "Alice" }, true) q.run(6)
check(focused and #G.places == #CHARACTERS and q.paged("open").stage and G.frozen, "all characters stand around the player")
local first = G.camera
q.nui_call("look", { number = 3 })
check(G.camera.x ~= first.x or G.camera.y ~= first.y, "the camera turns to the next one")
q.nui_call("choose", { number = 3 }) q.run(2)
check(G.skin[1] == CHARACTERS[3].model and G.skin[2] == "00000003", "the player gets the look they saw")
check(not focused and G.places == nil and G.camera == nil and G.frozen == false, "and the stage is put away")
G.walls = true q.commands.character.fn(1, {}) q.run(2)
check(focused and G.places == nil and q.paged("open").stage == false, "no room: just the page")
focused = false q.step(0.25)
check(q.paged("close"), "the page closes when the mouse is taken back")
q.commands.character.fn(1, { "5" })
check(G.skin[1] == CHARACTERS[5].model, "/character 5 works too")
q.fire("resource_stopping")
check(G.hidden.health == false, "the game's HUD comes back")

------------------------------------------------------------------ weapons
local w = Mock.vm()
client_api(w)
local steps = {}
weapon_step = function(key) table.insert(steps, key or "again") return #steps < 3 and "waiting" or "done" end
dofile("resources/weapons/client.luau")
G.carried = {} w.run(3)
check(steps[1] == "362c337e" and G.rounds == 60, "everybody gets a pistol with 60 rounds")
G.carried, G.rounds = { "362c337e" }, 0 w.run(3)
check(G.rounds == 60, "and new rounds when it is empty")
