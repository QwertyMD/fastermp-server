-- The staff, guards and customers around the player, as the server says.
-- Every player near a place stands the same people and shows the same acts.
-- Also here: what the player aims at, and what they find while scouting.

local CFG = HEIST_CONFIG

People = { place = nil, live = false, known = {}, finds = {} }

local wanted_list, wanted_keys = {}, {} -- what the server asks for
local placed_keys, by_key = {}, {} -- what this game has accepted
local shown = {} -- key -> the act it was last given
local last_place, last_hit = 0, 0
local aim = { on = false, key = nil, sent = 0 }
local look = { id = nil, since = 0 }
local photo = nil

local function has(name) return type(peds) == "table" and type(peds[name]) == "function" end

local function try(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, a, b = pcall(fn, ...)
	if ok then return a, b end
	return nil
end
People.try = try

net.on("heist:scene", function(scene)
	if People.place ~= scene.place then shown = {} end
	People.place = scene.place
	wanted_list, wanted_keys, by_key = {}, {}, {}
	for _, p in ipairs(type(scene.people) == "table" and scene.people or {}) do
		by_key[p.key] = p
		if not p.gone then
			table.insert(wanted_list, { x = p.x, y = p.y, z = p.z, heading = p.h, model = p.model, scenario = p.scenario, walk = p.walk })
			table.insert(wanted_keys, p.key)
		end
	end
	last_place = 0
end)

local function place_people()
	if not has("place") then return end
	-- A refused list (it changed a moment ago) is asked again.
	if last_place ~= 0 and now() - last_place < 5 then return end
	if #wanted_list == 0 then
		if #placed_keys > 0 then try(peds.clear) placed_keys = {} end
		last_place = now()
		return
	end
	if try(peds.place, wanted_list) then
		placed_keys, last_place = wanted_keys, now()
	end
end

local function act_people()
	if not has("act") then return end
	for i, key in ipairs(placed_keys) do
		local p = by_key[key]
		local act = p and p.act or nil
		-- A guard only fights a crew. Everyone else just sees them stand.
		if act == "hostile" and not People.live then act = nil end
		local before = shown[key]
		if act == "hostile" then
			if (not before or before.act ~= "hostile" or now() - before.at > 4) and has("attack") then
				try(peds.attack, i, me().id, { weapon = CFG.guard_weapon, ammo = 200 })
				shown[key] = { act = "hostile", at = now() }
			end
		elseif act then
			if try(peds.act, i, act) then shown[key] = { act = act, at = now() } end
		elseif before then
			if try(peds.act, i, "stand") then shown[key] = nil end
		end
	end
end

local function aiming()
	if not People.place then return end
	local on = type(ped) == "table" and try(ped.aiming) == true
	local i = on and has("aimed") and try(peds.aimed) or nil
	local key = i and placed_keys[i] or nil
	if on ~= aim.on or key ~= aim.key or (on and now() - aim.sent > 3) then
		aim.on, aim.key, aim.sent = on, key, now()
		net.emit("heist:aim", on, People.place, key)
	end
	if key and People.live and now() - last_hit > 0.3 and type(ped) == "table" and try(ped.shooting) then
		last_hit = now()
		net.emit("heist:hit", key)
	end
end

-- Scouting: look at something from close by for a moment. With the phone's
-- camera out it goes faster, and what the player saw becomes the photo.
local function scout(pos)
	if People.live or not People.place or type(camera) ~= "table" then return end
	local list = People.finds[People.place]
	local cam = list and #list > 0 and try(camera.get)
	if not cam then return end
	local known = People.known[People.place] or {}
	local best, best_off = nil, 14
	for _, find in ipairs(list) do
		if not known[find.id] and Geo.dist(pos, find) <= 11 then
			local off = Geo.off(cam, cam.heading, find)
			if off < best_off then best, best_off = find, off end
		end
	end
	if not best then look.id = nil return end
	if look.id ~= best.id then look.id, look.since = best.id, now() end
	local _, name = nil, nil
	if type(phone) == "table" then _, name = try(phone.state) end
	if now() - look.since >= (name == "camera" and 0.5 or 1.2) then
		look.id, look.since = nil, now()
		net.emit("heist:spotted", People.place, best.id)
	end
end

net.on("heist:found", function(place, find, new)
	People.known[place] = People.known[place] or {}
	People.known[place][find] = true
	if new and type(phone) == "table" and try(phone.photo, 480) then photo = { place = place, find = find, till = now() + 8 } end
end)

local function photo_poll()
	if not photo then return end
	local png, why = try(phone.photo_poll)
	if png then
		pcall(SendNUIMessage, { action = "photo", place = photo.place, find = photo.find, png = png })
		photo = nil
	elseif why or now() > photo.till then
		photo = nil
	end
end

set_interval(200, function()
	local m = me()
	local p = m and player(m.id)
	if p and p.pos then scout(p.pos) end
	photo_poll()
end)

on("tick", function()
	place_people()
	act_people()
	aiming()
end)

on("resource_stopping", function() if has("clear") then try(peds.clear) end end)
