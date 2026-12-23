-- The player's own HUD: health, armour, the weapon in hand and the stars.
-- The game's versions of the same things are hidden once ours is on screen,
-- so a player is never left without either.

local NAMES = { -- from FasterMP's stock weapons list
	["362c337e"] = "Pistol", ["7f0243fe"] = "Pistol", ["13a8dc79"] = "Rifle", a13bcf8e = "Assault rifle", ["241c85a2"] = "W-10",
	["01b42dd9"] = "Hind", ["29e48687"] = "Bat", ["0208ac5f"] = "Golf club", ["027df103"] = "Sledgehammer", ed6e6008 = "Machete",
	["6b992eee"] = "Hunting knife", d39bacd9 = "Crowbar", ["517ab3f0"] = "Molotov", ["25eae03c"] = "Sticky bomb",
	c24e18bf = "Grenade", ["82ace2d4"] = "Flash grenade", eba4bbde = "Flashlight", ["9b1c613c"] = "Binoculars", ccca787d = "Fishing rod",
}
local HANDS = "5595784f"
local PARTS = { "health", "wanted", "badges", "weapon", "cash" }

local last, hidden = nil, false

local function read(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, a, b = pcall(fn, ...)
	if ok then return a, b end
	return nil
end

local function hide_stock(on)
	if type(hud) ~= "table" or type(hud.hide) ~= "function" then return end
	for _, part in ipairs(PARTS) do pcall(hud.hide, part, on) end
	hidden = on
end

set_interval(150, function()
	if not IsNuiReady() then return end
	if not hidden then hide_stock(true) end
	local health, most = read(ped.health), read(ped.max_health)
	if not health or not most or most <= 0 then return end
	local armour, armour_most = nil, nil
	if type(_G.armour) == "table" then armour, armour_most = read(_G.armour.get) end
	local hand = read(weapon.current)
	local armed = hand ~= nil and hand ~= HANDS
	local rounds = nil
	if armed and type(ammo) == "table" then rounds = read(ammo.count) end
	local view = {
		action = "vitals",
		health = math.max(0, math.min(100, math.ceil(health / most * 100))),
		armour = armour and armour_most and armour_most > 0 and math.ceil(armour / armour_most * 100) or 0,
		weapon = armed and (NAMES[hand] or "Weapon") or nil,
		rounds = rounds,
		stars = type(wanted) == "table" and read(wanted.get) or 0,
	}
	local sign = table.concat({ view.health, view.armour, tostring(view.weapon), tostring(view.rounds), view.stars }, "|")
	if sign ~= last then
		last = sign
		SendNUIMessage(view)
	end
end)

on("nui_ready", function() last = nil end)
on("resource_started", function()
	if type(SetNuiPersistent) == "function" then SetNuiPersistent(true) end
end)
on("resource_stopping", function() hide_stock(false) end)
