-- Heist settings, read by the server and every player's game.
-- Change a value, then type `restart heist` in the server console.
-- Money here is a score for the job. There is no wallet and no shop.

HEIST_CONFIG = {
	max_crew = 4,
	max_preps = 3, -- how many prep jobs one crew can do before a heist

	-- What is inside, dollars: a number between the two is picked each time
	bank_cash = { 180000, 320000 },
	store_cash = { 900, 2600 },
	delivery_bonus = 1.6, -- on a cash delivery day

	-- Bags, dollars
	bag_size = 90000,
	big_bag_size = 150000,
	bag_speed = 6000, -- per second at a bank
	till_speed = 220, -- per second at a store

	-- Getting into the vault, seconds
	hack_seconds = 70, -- quiet, with a phone
	hack_device_seconds = 35, -- quiet, with the hacking device
	drill_seconds = 45, -- loud, with hand tools
	big_drill_seconds = 22, -- loud, with the drill
	manager_seconds = 10, -- the manager opens it for you
	time_lock_seconds = 40, -- some vaults wait this long after they are cracked

	-- Doors and the security panel, seconds
	keycard_seconds = 1.5,
	lockpick_seconds = 12,
	panel_seconds = 10,
	night_alarm_seconds = 35, -- to reach the panel after a night break-in

	-- Calling the police, seconds
	alarm_button_seconds = 5, -- a teller reaches the button
	phone_seconds = 11, -- a call from the desk phone
	mobile_seconds = 28, -- the phone line is cut: a mobile phone instead
	passerby_seconds = 25, -- someone outside heard shots or a drill
	dispatch_seconds = 25, -- from the end of the call to the first stars
	unwatched_seconds = 11, -- staff with hands up go for a phone after this
	stars_step_seconds = 55, -- one more star each time, while you are still there

	-- Stars when the police arrive
	stars_quiet = 1,
	stars_loud = 2,
	stars_most = 4,

	-- Getting away
	away_metres = 250,
	hide_seconds = 15,
	plan_minutes = 45, -- a plan nobody starts is dropped after this
	live_minutes = 25, -- a job is over after this, whatever happens

	cooldown_seconds = 900, -- before the same bank can be robbed again
	store_cooldown_seconds = 480,

	surprise_chance = 0.35, -- something is different on the day
	tip_minutes = 12, -- a tip about a cash delivery this often
	skip_time = true, -- the clock jumps when a crew plans for day or night

	keys = { act = "e", other = "g" },
	pad = { act = "right", other = "left" }, -- the same on a controller: D-pad right and left

	-- Who stands in the places. Models are in FasterMP's stock peds.txt.
	models = {
		teller = { "3e75eeb143493024", "d8fda990e6dbf97a", "0d68d46ca7d2123c", "535377de8a249db3" },
		manager = { "7085fb0de41ca88a", "083cf77d618d74f4" },
		guard = { "7a0560e1931c1ece", "19c1dcf503e4d576" },
		customer = { "e8f40118498aed8f", "6f3265ba09a9ff12", "3b629271b16a085e", "3d4b2fc9141785f8" },
		clerk = { "b51fde13738c9b82", "8844f05e3a7164c4" },
		contact = { "f469f100a0c99134", "1a3f9b3a2c2f3a52", "5811c7659f82fbab", "d7bef0bf9aedc957" },
		uniform = { Man = "7a0560e1931c1ece", Woman = "19c1dcf503e4d576" },
	},
	-- What they do while nothing happens: the game's own scenarios
	scenarios = {
		teller = "3F8BB89E", manager = "7F5C846D", guard = "AD5C9085",
		customer = "924F0761", clerk = "3F8BB89E", contact = "8EC5546E", calling = "8EC5546E",
	},
	guard_weapon = "362c337e",
	guard_hits = 3, -- shots that put a guard out of the fight
	getaway_car = "4a107770fe63d53a",
}

-- What the planning board offers.
HEIST_PLAN = {
	approach = {
		{ id = "quiet", name = "Quiet", text = "Guns away. Staff stay calm until they notice something." },
		{ id = "disguise", name = "In uniform", text = "Walk in as security. Staff areas are far less suspicious.", needs = "uniforms" },
		{ id = "loud", name = "Loud", text = "Guns out from the first second. Guards are caught off guard, the clock starts at once." },
	},
	entry = {
		{ id = "front", name = "Front door", text = "Through the lobby, past everyone." },
		{ id = "back", name = "Back door", text = "Straight to the staff area.", find = "back" },
	},
	time = {
		{ id = "day", name = "By day", text = "Open doors, staff, customers." },
		{ id = "night", name = "By night", text = "Nobody at the desks. Locked doors, an armed alarm, a guard on patrol." },
	},
	roles = {
		{ id = "hacker", name = "Hacker", text = "Panel and vault go 30% faster." },
		{ id = "watcher", name = "Lookout", text = "Keeps staff calm from further away and sees a silent alarm." },
		{ id = "driver", name = "Driver", text = "Listens to the police radio, so the crew knows about a call." },
		{ id = "muscle", name = "Muscle", text = "Bags cash 30% faster and ties people up in half the time." },
	},
	preps = {
		{ id = "keycard", name = "Keycard", text = "Opens the back door without a sound.", find = "back", how = "Lift it from a guard who is off duty. Stay behind them." },
		{ id = "device", name = "Hacking device", text = "Halves the quiet hack and gets past the vault sensor.", how = "Pick it up from a contact." },
		{ id = "drill", name = "Heavy drill", text = "Cuts the time of the loud drill in half.", how = "Pick it up from a contact." },
		{ id = "uniforms", name = "Security uniforms", text = "Lets the crew go in as security.", how = "Pick them up from a contact." },
		{ id = "bags", name = "Bigger bags", text = "Each of you carries far more.", how = "Pick them up from a contact." },
		{ id = "line", name = "Cut the phone line", text = "Staff need a mobile phone, so a call takes much longer.", find = "phoneline", how = "Cut it at the box outside the bank." },
		{ id = "car", name = "Getaway car", text = "Waits by the bank. Police look for people on foot, not for this car.", how = "Take it and park it by the bank." },
	},
}

-- The spots an admin marks at a place (/heistadmin). many: more than one.
HEIST_POINTS = {
	bank = {
		{ id = "entrance", name = "Front door", needed = true },
		{ id = "vault", name = "Vault", needed = true },
		{ id = "staff", name = "Desk with staff", needed = true, many = 6 },
		{ id = "guards", name = "Guard post", many = 3 },
		{ id = "alarm", name = "Security panel" },
		{ id = "back", name = "Back door" },
		{ id = "phoneline", name = "Phone box outside" },
		{ id = "cameras", name = "Camera", many = 4 },
		{ id = "customers", name = "Waiting customer", many = 3 },
		{ id = "park", name = "Getaway parking" },
	},
	store = {
		{ id = "entrance", name = "Front door", needed = true },
		{ id = "vault", name = "Till", needed = true },
		{ id = "staff", name = "Clerk", needed = true, many = 1 },
		{ id = "customers", name = "Customer", many = 2 },
	},
	city = {
		{ id = "safehouse", name = "Safehouse" },
		{ id = "jobs", name = "Prep job spot", needed = true, many = 8 },
		{ id = "drops", name = "Drop-off", many = 6 },
	},
}

-- What scouting can find at a bank, and what it tells the crew.
HEIST_FINDS = {
	{ id = "vault", name = "Vault" },
	{ id = "alarm", name = "Security panel" },
	{ id = "back", name = "Back door" },
	{ id = "staff", name = "Staff", spot = "Desk" },
	{ id = "guards", name = "Guards", spot = "Guard post" },
	{ id = "cameras", name = "Cameras", spot = "Camera" },
	{ id = "phoneline", name = "Phone box" },
}

-- Small helpers both sides use.
Heist = {}
Geo = {}
function Geo.dist(a, b)
	if not a or not b then return math.huge end
	local dx, dy, dz = a.x - b.x, a.y - b.y, (a.z or 0) - (b.z or 0)
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end
-- Degrees between where someone faces (0 north, counter-clockwise) and a spot.
function Geo.off(from, heading, to)
	local want = math.deg(math.atan2(-(to.x - from.x), to.y - from.y))
	return math.abs((want - heading + 180) % 360 - 180)
end
function Geo.heading(from, to)
	return math.deg(math.atan2(-(to.x - from.x), to.y - from.y)) % 360
end
