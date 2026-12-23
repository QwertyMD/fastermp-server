-- Crews: who is in, what they know, the plan and the prep jobs.
-- A job starts as a plan ("live" is nil) and ends in server_job.luau.

local CFG, PLAN = HEIST_CONFIG, HEIST_PLAN

Jobs = {
	by_place = {}, -- place id -> job
	of = {}, -- player -> job
	viewers = {}, -- player -> place id, while their board is open
}

function Jobs.at(place) return Jobs.by_place[place.id] end

function Jobs.say(id, text, tone) net.emit(id, "heist:feed", { text = text, tone = tone or "info" }) end
function Jobs.crew_say(job, text, tone)
	for id in pairs(job.crew) do Jobs.say(id, text, tone) end
end
function Jobs.news(title, text, tone)
	for _, p in ipairs(players()) do
		if p.zone ~= 1 then net.emit(p.id, "heist:news", { title = title, text = text, tone = tone or "news" }) end
	end
end

function Jobs.size(job)
	local n = 0
	for _ in pairs(job.crew) do n = n + 1 end
	return n
end

-- Members in the order they joined, so lists don't jump around.
function Jobs.members(job)
	local out = {}
	for id, m in pairs(job.crew) do table.insert(out, { id = id, m = m }) end
	table.sort(out, function(a, b) return a.m.order < b.m.order end)
	return out
end

function Jobs.has_role(job, role, id)
	if id then return job.crew[id] ~= nil and job.crew[id].role == role end
	for _, m in pairs(job.crew) do
		if m.role == role then return true end
	end
	return false
end

local function pick(list, id)
	for _, item in ipairs(list) do
		if item.id == id then return item end
	end
	return nil
end
Jobs.pick = pick

-- What scouting found ------------------------------------------------------------

local function intel_key(id)
	local p = player(id)
	return p and p.key and ("intel:" .. p.key) or nil
end

function Jobs.known(place, ids)
	local out = {}
	for _, id in ipairs(ids) do
		local key = intel_key(id)
		local mine = key and store.get(key)
		for find in pairs(mine and mine[place.id] or {}) do out[find] = true end
	end
	return out
end

function Jobs.crew_known(job)
	local ids = {}
	for id in pairs(job.crew) do table.insert(ids, id) end
	return Jobs.known(job.place, ids)
end

function Jobs.spot(id, place, find)
	local key = intel_key(id)
	local info = pick(HEIST_FINDS, find)
	if not key or not info or place.kind ~= "bank" then return false end
	local pos = player(id).pos
	local close = false
	for _, at in ipairs(Places.spots(place, find)) do
		if Geo.dist(pos, at) <= 14 then close = true end
	end
	if not close then return false end
	local all = store.get(key) or {}
	local mine = all[place.id] or {}
	if mine[find] then return false end
	mine[find] = true
	all[place.id] = mine
	store.set(key, all)
	Jobs.say(id, "Found: " .. string.lower(info.name) .. ". It is on your board.", "good")
	Jobs.refresh(place)
	return true
end

-- What a find tells about today. Unknown things stay unknown.
function Jobs.facts(place, known)
	local roll, out = Places.scene(place).roll, {}
	local function add(find, text) if known[find] then table.insert(out, { find = find, text = text }) end end
	add("vault", (roll.time_lock and "The vault has a time lock: it waits after it is cracked." or "The vault opens as soon as it is cracked.")
		.. " About $" .. math.floor(roll.cash / 10000 + 0.5) * 10 .. ",000 inside.")
	add("alarm", roll.silent and "Silent alarm: you will not hear it ring." or "The alarm rings a bell the whole street hears.")
	add("staff", (roll.manager and "The manager is in, and can open the vault. " or "No manager today. ")
		.. #Places.spots(place, "staff") .. " at the desks by day.")
	local guards = roll.guards == 0 and "No guard by day." or roll.guards .. (roll.guards == 1 and " guard by day" or " guards by day")
	if roll.guards > 0 then guards = guards .. (roll.patrol and ", one walks a round." or ", standing at their posts.") end
	add("guards", guards)
	add("cameras", "Cameras watch the staff area. The security panel turns them off.")
	add("back", "The back door leads straight to the staff area.")
	add("phoneline", "The phone line can be cut outside.")
	return out
end

-- Making and joining a crew --------------------------------------------------------

local function new_member(id, order)
	return { name = player(id).name, role = nil, bag = 0, banked = 0, seen = false, heat = false, order = order,
		hold = {}, armed = false, aiming = false, aimed = nil }
end

function Jobs.open(id, place)
	if Jobs.of[id] then return nil, "You are already in a crew." end
	if Jobs.at(place) then return nil, "Another crew is on it." end
	if not Places.usable(place) then return nil, "This place is not ready. An admin marks it with /heistadmin." end
	local left = Places.ready_in(place)
	if left > 0 then return nil, place.name .. " was just robbed. Give it " .. math.ceil(left / 60) .. " min." end
	local job = {
		place = place, leader = id, crew = {}, out = {}, order = 1, preps = {}, contacts = {}, opened = now(),
		plan = { approach = "quiet", entry = "front", time = Places.night() and "night" or "day", drop = 1 },
	}
	job.crew[id] = new_member(id, 1)
	Jobs.by_place[place.id] = job
	Jobs.of[id] = job
	Places.scene(place)
	return job
end

function Jobs.join(id, job)
	if Jobs.of[id] then return false, "You are already in a crew." end
	if job.out[id] then return false, "You are out of this job." end
	if Jobs.size(job) >= CFG.max_crew then return false, "The crew is full." end
	if job.live and job.left_at then return false, "Too late, they are already getting away." end
	job.order = job.order + 1
	job.crew[id] = new_member(id, job.order)
	Jobs.of[id] = job
	Jobs.crew_say(job, job.crew[id].name .. " is in.", "good")
	if job.live then Jobs.enter_live(job, id) end
	Jobs.refresh(job.place)
	return true
end

-- Someone goes: they left, died, were arrested or lost the connection.
function Jobs.leave(id, reason)
	local job = Jobs.of[id]
	if not job then return false end
	local m = job.crew[id]
	Jobs.crew_say(job, m.name .. " " .. reason .. ".", "bad")
	if job.live then Jobs.drop_bag(job, id) end
	job.banked_out = (job.banked_out or 0) + m.banked
	job.crew[id] = nil
	job.out[id] = job.live and true or nil
	Jobs.of[id] = nil
	Jobs.let_go(id)
	if Jobs.size(job) == 0 then
		if job.live then Jobs.finish(job, "Nobody is left") else Jobs.close(job) end
	else
		if job.leader == id then job.leader = Jobs.members(job)[1].id end
		Jobs.refresh(job.place)
	end
	return true
end

-- What one player gets back when a job ends for them.
function Jobs.let_go(id)
	net.emit(id, "heist:heat", { free = true })
	net.emit(id, "heist:uniform", { on = false })
	net.emit(id, "heist:hud", { visible = false })
	net.emit(id, "heist:prompts", {})
	net.emit(id, "heist:goal", nil)
end

-- The place is free again.
function Jobs.close(job)
	for _, npc_id in pairs(job.contacts) do pcall(npc.remove, npc_id) end
	job.contacts = {}
	for id in pairs(job.crew) do
		Jobs.of[id] = nil
		Jobs.let_go(id)
	end
	job.crew = {}
	job.closed = true
	if job.car then
		local car = job.car
		-- Time to drive it away first.
		set_timeout(300000, function() pcall(world_car.remove, car) end)
		pcall(car_lock, car, false)
	end
	Places.release(job.place)
	if Jobs.by_place[job.place.id] == job then Jobs.by_place[job.place.id] = nil end
	Jobs.refresh(job.place)
end

-- The plan ------------------------------------------------------------------------

local function done(job, prep) return job.preps[prep] ~= nil and job.preps[prep].state == "done" end
Jobs.done = done

function Jobs.drops()
	local out = {}
	if Places.city.safehouse then table.insert(out, { name = "Safehouse", at = Places.city.safehouse }) end
	for i, at in ipairs(Places.city.drops or {}) do table.insert(out, { name = "Drop-off " .. i, at = at }) end
	return out
end

-- Why a choice can't be made now, or nil when it can.
function Jobs.blocked(job, field, value)
	local info = pick(PLAN[field] or {}, value)
	if field == "drop" then return Jobs.drops()[value] == nil and "No such drop-off." or nil end
	if not info then return "No such choice." end
	if info.find then
		if not job.place.points[info.find] then return "This bank has none." end
		if not Jobs.crew_known(job)[info.find] then return "Find it first: look around the bank." end
	end
	if info.needs and not done(job, info.needs) then return "Get the " .. string.lower(pick(PLAN.preps, info.needs).name) .. " first." end
	if field == "time" and value == "night" and not CFG.skip_time and not Places.night() then return "Come back after 20:00." end
	return nil
end

function Jobs.choose(id, field, value)
	local job = Jobs.of[id]
	if not job or job.live then return "There is no plan to change." end
	if job.leader ~= id then return "The leader picks the plan." end
	if field ~= "approach" and field ~= "entry" and field ~= "time" and field ~= "drop" then return "No such choice." end
	local why = Jobs.blocked(job, field, value)
	if why then return why end
	job.plan[field] = value
	Jobs.refresh(job.place)
	return nil
end

function Jobs.set_role(id, role)
	local job = Jobs.of[id]
	if not job or job.live then return "Pick your job before you start." end
	if role ~= nil and not pick(PLAN.roles, role) then return "No such job." end
	for other, m in pairs(job.crew) do
		if other ~= id and role ~= nil and m.role == role then return m.name .. " does that already." end
	end
	job.crew[id].role = role
	Jobs.refresh(job.place)
	return nil
end

-- Prep jobs ----------------------------------------------------------------------

local function prep_spot(job, id)
	if id == "line" then return job.place.points.phoneline end
	local spots = Places.city.jobs or {}
	if #spots == 0 then return nil end
	job.spot_turn = (job.spot_turn or math.random(0, #spots - 1)) + 1
	local turn = (job.spot_turn - 1) % #spots + 1
	local at, beside = spots[turn], 0
	for _, prep in pairs(job.preps) do
		if prep.turn == turn then beside = beside + 1 end
	end
	-- Few spots marked: the next one stands a few steps to the side.
	local side = math.rad(at.h or 0)
	return { x = at.x + math.cos(side) * 4 * beside, y = at.y + math.sin(side) * 4 * beside, z = at.z, h = at.h }, turn
end

function Jobs.toggle_prep(id, prep)
	local job = Jobs.of[id]
	local info = pick(PLAN.preps, prep)
	if not job or job.live or not info then return "There is no plan to change." end
	local have = job.preps[prep]
	if have then
		if have.state == "done" then return "That is done already." end
		if job.contacts[prep] then pcall(npc.remove, job.contacts[prep]) job.contacts[prep] = nil end
		if prep == "car" and job.car then pcall(world_car.remove, job.car) job.car = nil end
		job.preps[prep] = nil
		Jobs.refresh(job.place)
		return nil
	end
	local count = 0
	for _ in pairs(job.preps) do count = count + 1 end
	if count >= CFG.max_preps then return CFG.max_preps .. " prep jobs at most. Take one off first." end
	if info.find then
		if not job.place.points[info.find] then return "This bank has none." end
		if not Jobs.crew_known(job)[info.find] then return "Find the " .. string.lower(pick(HEIST_FINDS, info.find).name) .. " first." end
	end
	local at, turn = prep_spot(job, prep)
	if not at then return "No prep job spots yet. An admin marks them with /heistadmin." end
	if prep == "car" then
		local ok, car = pcall(world_car.create, { model = CFG.getaway_car, x = at.x, y = at.y, z = at.z, heading = at.h or 0 })
		if not ok or not car then return "The car could not be placed. Try again in a moment." end
		job.car = car
	elseif prep ~= "line" then
		local role = prep == "keycard" and "guard" or "contact"
		local ok, who = pcall(npc.create, { model = Places.roll_pick(CFG.models[role]), x = at.x, y = at.y, z = at.z,
			heading = at.h or 0, scenario = CFG.scenarios.contact })
		if not ok or not who then return "Nobody is there right now. Try again in a moment." end
		job.contacts[prep] = who
	end
	job.preps[prep] = { state = "todo", at = at, turn = turn }
	Jobs.refresh(job.place)
	return nil
end

function Jobs.prep_done(job, prep, text)
	job.preps[prep].state = "done"
	if job.contacts[prep] then
		local who = job.contacts[prep]
		job.contacts[prep] = nil
		set_timeout(20000, function() pcall(npc.remove, who) end)
	end
	Jobs.crew_say(job, text, "good")
	Jobs.refresh(job.place)
end

-- Where the car has to stand: the marked parking, or the street by the door.
function Jobs.park_spot(job)
	return job.place.points.park or job.place.points.entrance, job.place.points.park and 9 or 45
end

local function drives(id, car)
	local p = player(id)
	return p and type(p.car) == "table" and p.car.object == car
end
Jobs.drives = drives

function Jobs.plan_tick(job)
	-- A forgotten plan must not keep the bank from everyone else.
	if now() - job.opened > CFG.plan_minutes * 60 then
		Jobs.crew_say(job, "The plan for " .. job.place.name .. " got old. Start a new one when you are ready.", "warn")
		return Jobs.close(job)
	end
	local car = job.preps.car
	if not car or car.state ~= "todo" or not job.car then return end
	local taken = false
	for id in pairs(job.crew) do
		if drives(id, job.car) then
			taken = true
			if not car.taken then
				car.taken = true
				Jobs.crew_say(job, "Got the car. Park it by the bank.", "good")
			end
		end
	end
	if car.taken and not taken then
		local o = object(job.car)
		local at, reach = Jobs.park_spot(job)
		if o and o.pos and Geo.dist(o.pos, at) <= reach then
			pcall(car_lock, job.car, true)
			Jobs.prep_done(job, "car", "The getaway car is parked and locked until the job starts.")
		end
	end
end

-- Where the next prep job is, for the map.
function Jobs.goal(job)
	for _, info in ipairs(PLAN.preps) do
		local prep = job.preps[info.id]
		if prep and prep.state == "todo" then
			if info.id == "car" and prep.taken then
				local at = Jobs.park_spot(job)
				return { x = at.x, y = at.y, z = at.z, label = "Park the getaway car" }
			end
			return { x = prep.at.x, y = prep.at.y, z = prep.at.z, label = info.name }
		end
	end
	return nil
end

-- The board -----------------------------------------------------------------------

-- What the crew is about to do, spot by spot. It changes with every choice,
-- so everyone sees what the choice means.
function Jobs.steps(job)
	local plan, points = job.plan, job.place.points
	local night, loud, keycard = plan.time == "night", plan.approach == "loud", done(job, "keycard")
	local out = {}
	if plan.entry == "back" then
		table.insert(out, { id = "back", name = "Back door", text = keycard and "Open it with the keycard" or "Pick the lock" })
	else
		table.insert(out, { id = "entrance", name = "Front door", text = night and "Pick the lock" or loud and "Guns out" or "Walk in" })
	end
	if points.alarm and night then
		table.insert(out, { id = "alarm", name = "Security panel", text = plan.entry == "back" and keycard and "The keycard keeps it quiet" or "Reach it in " .. CFG.night_alarm_seconds .. " seconds" })
	elseif points.alarm and not loud and not done(job, "device") then
		table.insert(out, { id = "alarm", name = "Security panel", text = "Turn it off first" })
	end
	if loud then
		table.insert(out, { id = "vault", name = "Vault", text = "Drill for " .. (done(job, "drill") and CFG.big_drill_seconds or CFG.drill_seconds) .. " seconds" })
	else
		local hack = done(job, "device") and CFG.hack_device_seconds or CFG.hack_seconds
		if Jobs.has_role(job, "hacker") then hack = math.floor(hack * 0.7) end
		table.insert(out, { id = "vault", name = "Vault", text = "Hack for " .. hack .. " seconds" })
	end
	local drop = Jobs.drops()[plan.drop]
	table.insert(out, { id = "drop", name = drop and drop.name or "Away", text = drop and "Bring the bags in" or "Get far and lie low" })
	return out
end

-- Who might be in the way, as far as the crew knows.
function Jobs.risk(job)
	local known, roll = Jobs.crew_known(job), Places.scene(job.place).roll
	if job.plan.approach == "loud" then
		return done(job, "line") and "Expect a call to the police. The cut phone line slows it down." or "Expect a call to the police within seconds."
	elseif job.plan.time == "night" then
		return #Places.spots(job.place, "guards") > 0 and "One guard walks a round at night." or "Nobody is inside at night."
	elseif not known.guards then
		return "You don't know about the guards yet."
	end
	return roll.guards == 0 and "No guard is on duty today." or roll.guards == 1 and "One guard is on duty today." or roll.guards .. " guards are on duty today."
end

local function choices(job, field)
	local out = {}
	for _, item in ipairs(PLAN[field]) do
		table.insert(out, { id = item.id, name = item.name, text = item.text, on = job.plan[field] == item.id, why = Jobs.blocked(job, field, item.id) })
	end
	return out
end

function Jobs.view(id, place)
	local mine = Jobs.of[id]
	local job = Jobs.at(place)
	local list = {}
	for _, other in ipairs(Places.list) do
		local theirs = Jobs.at(other)
		local scene = Places.scenes[other.id]
		if Places.usable(other) then
			table.insert(list, {
				id = other.id, name = other.name, kind = other.kind, ready_in = Places.ready_in(other),
				crew = theirs and theirs.crew[theirs.leader] and theirs.crew[theirs.leader].name or nil,
				live = theirs ~= nil and theirs.live == true, tip = scene ~= nil and scene.roll.delivery and scene.tip_until ~= nil or false,
			})
		end
	end
	local view = {
		list = list, place = place.id, name = place.name, kind = place.kind, me = id, ready_in = Places.ready_in(place),
		mine = job ~= nil and job == mine, busy = mine ~= nil and mine ~= job and mine.place.name or nil,
		joinable = job ~= nil and mine == nil and not job.out[id] and Jobs.size(job) < CFG.max_crew and not job.left_at,
		missing = Places.missing(place), admin = is_admin(id) or nil,
	}
	if place.kind == "store" then return view end
	local known = job and job == mine and Jobs.crew_known(job) or Jobs.known(place, { id })
	view.finds, view.map = {}, {}
	for _, find in ipairs(HEIST_FINDS) do
		local spots = Places.spots(place, find.id)
		if #spots > 0 then
			table.insert(view.finds, { id = find.id, name = find.name, known = known[find.id] == true })
			if known[find.id] then
				for _, at in ipairs(spots) do table.insert(view.map, { id = find.id, name = find.spot or find.name, x = at.x, y = at.y }) end
			end
		end
	end
	local door = place.points.entrance
	table.insert(view.map, { id = "entrance", name = "Front door", x = door.x, y = door.y })
	view.facts = Jobs.facts(place, known)
	if not job or job ~= mine then return view end
	view.live = job.live == true
	view.leader = job.leader == id
	view.approach, view.entry, view.time = choices(job, "approach"), choices(job, "entry"), choices(job, "time")
	view.drops = {}
	for i, drop in ipairs(Jobs.drops()) do table.insert(view.drops, { id = i, name = drop.name, on = job.plan.drop == i }) end
	view.crew = {}
	for _, entry in ipairs(Jobs.members(job)) do
		table.insert(view.crew, { id = entry.id, name = entry.m.name, role = entry.m.role, leader = entry.id == job.leader })
	end
	view.roles = PLAN.roles
	view.preps, view.max_preps = {}, CFG.max_preps
	for _, info in ipairs(PLAN.preps) do
		local prep = job.preps[info.id]
		local why = nil
		if info.find and not prep then
			if not place.points[info.find] then why = "This bank has none."
			elseif not known[info.find] then why = "Find the " .. string.lower(pick(HEIST_FINDS, info.find).name) .. " first." end
		end
		table.insert(view.preps, { id = info.id, name = info.name, text = info.text, how = info.how, state = prep and prep.state or nil, why = why })
	end
	view.steps, view.risk = Jobs.steps(job), Jobs.risk(job)
	return view
end

-- Every open board of this place, and the crew's map goal.
function Jobs.refresh(place)
	for id, open in pairs(Jobs.viewers) do
		local at = Places.find(open)
		if at then net.emit(id, "heist:board", Jobs.view(id, at)) else Jobs.viewers[id] = nil end
	end
	local job = Jobs.at(place)
	if job and not job.live then
		for id in pairs(job.crew) do net.emit(id, "heist:goal", Jobs.goal(job)) end
	end
end
