-- Places to rob, the people in them and what today looks like there.

local CFG = HEIST_CONFIG
local WALK, RUN = 1.4, 4.0 -- metres a second, for where the server thinks they are

Places = {
	list = store.get("places") or {},
	city = store.get("city") or { jobs = {}, drops = {} },
	scenes = {}, -- place id -> { roll, people, watchers, dirty }
}

-- Banks marked for the first version keep their entrance and vault.
if #Places.list == 0 then
	for _, bank in ipairs(store.get("banks") or {}) do
		table.insert(Places.list, { id = bank.id, name = bank.name, kind = "bank", ready_at = 0,
			points = { entrance = bank.entrance, vault = bank.vault } })
	end
end

function Places.save()
	local ok, err = pcall(function()
		store.set("places", Places.list)
		store.set("city", Places.city)
	end)
	if not ok then print("heist: could not save the places: " .. tostring(err)) end
end

function Places.find(id)
	for i, place in ipairs(Places.list) do
		if place.id == id then return place, i end
	end
	return nil
end

function Places.ready_in(place)
	return math.max(0, (place.ready_at or 0) - os.time())
end

-- One spot or a list of them, always as a list. JSON turns {} into an object.
function Places.spots(place, id)
	local at = place.points[id]
	if type(at) ~= "table" then return {} end
	if at.x then return { at } end
	return at
end

-- Everything that is still needed before a place can be used.
function Places.missing(place)
	local out = {}
	for _, point in ipairs(HEIST_POINTS[place.kind]) do
		if point.needed and #Places.spots(place, point.id) == 0 then table.insert(out, point.name) end
	end
	return out
end

function Places.usable(place)
	return place.points.entrance ~= nil and place.points.vault ~= nil
end

-- How far the place reaches: every marked spot inside, and a bit more.
function Places.radius(place)
	local far = 15
	for _, id in ipairs({ "vault", "alarm", "back", "staff", "guards" }) do
		for _, at in ipairs(Places.spots(place, id)) do
			far = math.max(far, Geo.dist(at, place.points.entrance))
		end
	end
	return far + 10
end

function Places.near(place, pos)
	return pos ~= nil and place.points.entrance ~= nil and Geo.dist(pos, place.points.entrance) <= Places.radius(place)
end

function Places.night()
	local w = world.get()
	local hour = w and w.hour or 12
	return hour >= 20 or hour < 6
end

function Places.roll_pick(list)
	return list[math.random(1, #list)]
end

local function chance(p) return math.random() < p end

-- What today looks like. This is why no two jobs are the same.
function Places.roll(place)
	local range = place.kind == "store" and CFG.store_cash or CFG.bank_cash
	local roll = {
		cash = math.floor(math.random(range[1], range[2]) / 100) * 100,
		guards = 0, patrol = false, silent = false, time_lock = false, manager = false,
		brave = chance(0.3), delivery = false,
		guard_temper = Places.roll_pick({ "calm", "calm", "nervous", "brave" }),
	}
	if place.kind == "store" then return roll end
	local posts = #Places.spots(place, "guards")
	if posts > 0 then
		roll.guards = math.min(posts, Places.roll_pick({ 0, 1, 1, 1, 2, 2, 3 }))
		roll.patrol = posts > 1 and chance(0.5)
	end
	roll.silent = chance(0.4)
	roll.time_lock = chance(0.35)
	roll.manager = #Places.spots(place, "staff") >= 2 and chance(0.5)
	return roll
end

-- A tip: more cash today, and one more guard on edge.
function Places.make_delivery(roll, posts)
	if roll.delivery then return end
	roll.delivery = true
	roll.cash = math.floor(roll.cash * CFG.delivery_bonus / 100) * 100
	roll.guards = math.min(posts, roll.guards + 1)
	roll.guard_temper = "brave"
end

local function person(key, role, at, temper, i)
	local models = CFG.models[role]
	return {
		key = key, role = role, model = models[(i - 1) % #models + 1],
		home = { x = at.x, y = at.y, z = at.z, h = at.h or 0 }, h = at.h or 0,
		temper = temper, state = "idle", hits = 0,
	}
end

function Places.people(place, roll, night)
	local out = {}
	local staff, posts = Places.spots(place, "staff"), Places.spots(place, "guards")
	if place.kind == "store" then
		for i, at in ipairs(staff) do table.insert(out, person("staff" .. i, "clerk", at, roll.brave and "brave" or "calm", i)) end
	elseif not night then
		for i, at in ipairs(staff) do
			local role = roll.manager and i == #staff and "manager" or "teller"
			table.insert(out, person("staff" .. i, role, at, roll.brave and i == 1 and "brave" or "calm", i))
		end
	end
	if not night then
		for i, at in ipairs(Places.spots(place, "customers")) do
			table.insert(out, person("customer" .. i, "customer", at, "nervous", i))
		end
	end
	-- At night one guard always walks a round.
	local guards = roll.guards
	if night and #posts > 0 then guards = math.max(1, guards - 1) end
	for i = 1, math.min(guards, #posts) do
		local g = person("guard" .. i, "guard", posts[i], roll.guard_temper, i)
		g.patrol = #posts > 1 and (roll.patrol or night) and i == 1
		g.post = i
		table.insert(out, g)
	end
	return out
end

-- Scenes ----------------------------------------------------------------------

function Places.scene(place)
	local scene = Places.scenes[place.id]
	if not scene then
		scene = { roll = Places.roll(place), watchers = {}, dirty = true, night = Places.night(), rolled = now() }
		scene.people = Places.people(place, scene.roll, scene.night)
		Places.scenes[place.id] = scene
	end
	return scene
end

function Places.refill(place, scene)
	scene.night = Places.night()
	scene.people = Places.people(place, scene.roll, scene.night)
	scene.dirty = true
end

-- Everyone who watches is told it changed, then a fresh day starts there.
function Places.new_day(place)
	local old = Places.scenes[place.id]
	Places.scenes[place.id] = nil
	local scene = Places.scene(place)
	if old then scene.watchers = old.watchers end
	return scene
end

function Places.person(scene, key)
	for _, p in ipairs(scene.people) do
		if p.key == key then return p end
	end
	return nil
end

function Places.pos_of(p)
	local walk = p.walk
	if not walk then return p.home end
	local part = math.min(1, (now() - walk.t0) / walk.takes)
	return {
		x = walk.from.x + (walk.to.x - walk.from.x) * part,
		y = walk.from.y + (walk.to.y - walk.from.y) * part,
		z = walk.from.z + (walk.to.z - walk.from.z) * part,
	}, part >= 1
end

function Places.walk(scene, p, to, run)
	local from = Places.pos_of(p)
	local far = Geo.dist(from, to)
	if far < 0.5 then return end
	p.walk = { from = { x = from.x, y = from.y, z = from.z }, to = { x = to.x, y = to.y, z = to.z },
		t0 = now(), takes = math.max(0.5, far / (run and RUN or WALK)), run = run == true }
	p.h = Geo.heading(from, to)
	scene.dirty = true
end

function Places.stop(scene, p)
	if not p.walk then return end
	local at = Places.pos_of(p)
	p.walk = { from = at, to = at, t0 = now() - 1, takes = 0.5, run = false }
	scene.dirty = true
end

function Places.set_state(scene, p, state)
	if p.state == state then return end
	p.state = state
	p.since = now()
	p.watched_at = now()
	if state ~= "checking" and state ~= "fleeing" and state ~= "idle" then Places.stop(scene, p) end
	scene.dirty = true
end

local ACTS = { hands_up = "hands_up", tied = "cower", down = "cower", cower = "cower", hostile = "hostile" }

local function scene_view(place, scene)
	local people = {}
	for _, p in ipairs(scene.people) do
		local walk = p.walk and { x = p.walk.to.x, y = p.walk.to.y, z = p.walk.to.z, speed = p.walk.run and 2 or 1 } or nil
		table.insert(people, {
			key = p.key, role = p.role, model = p.model, x = p.home.x, y = p.home.y, z = p.home.z, h = p.h,
			scenario = not walk and (p.state == "calling" and CFG.scenarios.calling or p.state == "idle" and CFG.scenarios[p.role]) or nil,
			act = ACTS[p.state], walk = walk, gone = p.state == "gone",
		})
	end
	return { place = place.id, kind = place.kind, people = people }
end

function Places.send_scene(place, scene, id)
	local view = scene_view(place, scene)
	if id then return net.emit(id, "heist:scene", view) end
	for watcher in pairs(scene.watchers) do net.emit(watcher, "heist:scene", view) end
end

local function patrol(place, scene)
	local posts = Places.spots(place, "guards")
	for _, p in ipairs(scene.people) do
		if p.patrol and p.state == "idle" and not p.chatting then
			local _, there = Places.pos_of(p)
			if not p.walk or there then
				p.wait_until = p.wait_until or now() + 6
				if now() >= p.wait_until then
					p.wait_until = nil
					p.post = p.post % #posts + 1
					Places.walk(scene, p, posts[p.post])
				end
			end
		end
	end
end

local watching = {} -- player -> place id

-- Who is near which place. Only they are told about the people there.
function Places.tick()
	for _, p in ipairs(players()) do
		local best, best_far = nil, 95
		if p.pos and p.zone ~= 1 then
			for _, place in ipairs(Places.list) do
				local far = place.points.entrance and Geo.dist(p.pos, place.points.entrance) or math.huge
				if far < best_far then best, best_far = place, far end
			end
		end
		local id = best and best.id or nil
		if watching[p.id] ~= id then
			local old = watching[p.id] and Places.scenes[watching[p.id]]
			if old then old.watchers[p.id] = nil end
			watching[p.id] = id
			if best then
				local scene = Places.scenes[best.id]
				-- Nobody was here for a while and no crew plans on it: another day.
				if scene and not next(scene.watchers) and not Jobs.at(best) and now() - scene.rolled > 900 then
					scene = Places.new_day(best)
				end
				scene = scene or Places.scene(best)
				scene.watchers[p.id] = true
				Places.send_scene(best, scene, p.id)
			else
				net.emit(p.id, "heist:scene", { people = {} })
			end
		end
	end
	for id, scene in pairs(Places.scenes) do
		local place = Places.find(id)
		if place and next(scene.watchers) then
			local job = Jobs.at(place)
			if not (job and job.live) and scene.night ~= Places.night() then Places.refill(place, scene) end
			patrol(place, scene)
			if scene.dirty then
				scene.dirty = false
				Places.send_scene(place, scene)
			end
		end
	end
end

function Places.forget(id)
	local scene = watching[id] and Places.scenes[watching[id]]
	if scene then scene.watchers[id] = nil end
	watching[id] = nil
end

function Places.lock(place, on)
	for _, id in ipairs({ "back", "entrance" }) do
		local at = place.points[id]
		if at and at.door and (id == "back" or on ~= true or Places.night()) then
			pcall(SixM.SetDoorLocked, at.door, on)
		end
	end
end
function Places.unlock(place, id)
	local at = place.points[id]
	if at and at.door then pcall(SixM.SetDoorLocked, at.door, false) end
end
-- The game's own door rules back, as if nobody had touched them.
function Places.release(place)
	for _, id in ipairs({ "back", "entrance" }) do
		local at = place.points[id]
		if at and at.door then pcall(SixM.SetDoorLocked, at.door, nil) end
	end
end
