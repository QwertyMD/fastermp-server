-- Heists: what comes from the players' games, and the clock that runs it all.
-- The parts: server_places (places and people), server_crew (plans and prep
-- jobs), server_job (the job itself), server_admin (marking places).

local CFG = HEIST_CONFIG
local story_since = {}
local STORY = "Free roam only: rejoin in Free Roam, not Story Mode."

local function find_list(place)
	local out = {}
	if place.kind ~= "bank" then return out end
	for _, find in ipairs(HEIST_FINDS) do
		for _, at in ipairs(Places.spots(place, find.id)) do table.insert(out, { id = find.id, x = at.x, y = at.y, z = at.z }) end
	end
	return out
end

function Heist.send_places(id)
	local list = {}
	for _, place in ipairs(Places.list) do
		local door = place.points.entrance
		if door and Places.usable(place) then
			table.insert(list, { id = place.id, name = place.name, kind = place.kind, x = door.x, y = door.y, z = door.z, finds = find_list(place) })
		end
	end
	local known = {}
	for _, p in ipairs(id and { player(id) } or players()) do
		for _, place in ipairs(Places.list) do known[place.id] = Jobs.known(place, { p.id }) end
		net.emit(p.id, "heist:places", { list = list, known = known, safehouse = Places.city.safehouse })
		known = {}
	end
end

-- From the games ---------------------------------------------------------------

net.limit("heist:ready", 4, 10000)
net.on("heist:ready", function(source)
	Heist.send_places(source)
	-- They left the server in a uniform: their own look back.
	local p = player(source)
	local look = p and p.key and store.get("look:" .. p.key)
	if look and not Jobs.of[source] then net.emit(source, "heist:uniform", { on = false, look = look }) end
	-- The script started again: what they saw before is gone.
	local job = Jobs.of[source]
	if job then job.crew[source].hud, job.crew[source].prompts, job.crew[source].goal = nil, nil, nil end
end)

net.on("heist:look", function(source, look)
	local p = player(source)
	if not p or not p.key then return end
	if type(look) == "table" and type(look.model) == "string" and #look.model <= 20 then
		store.set("look:" .. p.key, { model = look.model, preset = type(look.preset) == "string" and string.sub(look.preset, 1, 12) or nil })
	else
		store.set("look:" .. p.key, nil)
	end
end)

net.limit("heist:open", 12, 10000)
net.on("heist:open", function(source, id)
	local place = Places.find(id)
	if not place and Jobs.of[source] then place = Jobs.of[source].place end
	if not place or not Places.usable(place) then
		local pos, far = (player(source) or {}).pos, math.huge
		place = nil
		for _, other in ipairs(Places.list) do
			local d = Places.usable(other) and Geo.dist(pos, other.points.entrance) or math.huge
			if d < far or (not place and Places.usable(other)) then place, far = other, d end
		end
	end
	if not place then return net.emit(source, "heist:board", { list = {}, empty = true, admin = is_admin(source) or nil }) end
	Jobs.viewers[source] = place.id
	net.emit(source, "heist:board", Jobs.view(source, place))
end)
net.on("heist:closed", function(source) Jobs.viewers[source] = nil end)

local DO = {}
function DO.plan(id, value)
	local place = Places.find(value)
	if not place then return "No such place." end
	if place.kind == "store" then return "Stores need no plan. Walk in and aim at the clerk." end
	local job, why = Jobs.open(id, place)
	if job then Jobs.refresh(place) end
	return why
end
function DO.join(id, value)
	local place = Places.find(value)
	local job = place and Jobs.at(place)
	if not job then return "That crew is gone." end
	local ok, why = Jobs.join(id, job)
	return not ok and why or nil
end
function DO.leave(id)
	if not Jobs.leave(id, "left the crew") then return "You are not in a crew." end
end
function DO.approach(id, value) return Jobs.choose(id, "approach", value) end
function DO.entry(id, value) return Jobs.choose(id, "entry", value) end
function DO.time(id, value) return Jobs.choose(id, "time", value) end
function DO.drop(id, value) return Jobs.choose(id, "drop", tonumber(value)) end
function DO.role(id, value) return Jobs.set_role(id, value ~= "" and value or nil) end
function DO.prep(id, value) return Jobs.toggle_prep(id, value) end
function DO.go(id)
	local why = Jobs.go(id)
	if not why then
		for member in pairs(Jobs.of[id].crew) do
			Jobs.viewers[member] = nil
			net.emit(member, "heist:close_board")
		end
	end
	return why
end

net.limit("heist:do", 20, 5000)
net.on("heist:do", function(source, op, value)
	if type(op) ~= "string" or not DO[op] or not player(source) then return end
	local why = DO[op](source, value)
	if why then Jobs.say(source, why, "bad") end
end)

net.on("heist:hold", function(source, key, down)
	if key == "act" or key == "other" then Jobs.hold(source, key, down == true) end
end)

net.limit("heist:spotted", 10, 10000)
net.on("heist:spotted", function(source, id, find)
	local place = Places.find(id)
	if place and player(source) then net.emit(source, "heist:found", id, find, Jobs.spot(source, place, find)) end
end)

-- What they aim at: only their game knows. Aiming at somebody starts it.
net.on("heist:aim", function(source, aiming, id, key)
	local job = Jobs.of[source]
	if job and job.live then
		local m = job.crew[source]
		m.aiming = aiming == true
		m.aimed = aiming and id == job.place.id and type(key) == "string" and key or nil
		if m.aimed and m.near and m.armed and job.mood == "calm" and Places.person(Places.scene(job.place), key) then Jobs.go_loud(job, source, false) end
		return
	end
	local place = aiming and type(key) == "string" and Places.find(id)
	local p = player(source)
	if not place or not p or not Places.near(place, p.pos) or p.weapon == "5595784f" then return end
	local there = Jobs.at(place)
	if there and there.live then Jobs.join(source, there) return end
	if job then
		if job.place ~= place then return end
		if job.leader ~= source then return end
		-- The plan is off: it starts here and now, with what they have.
		job.plan.approach = "loud"
		job.plan.time = Places.night() and "night" or "day"
		local why = Jobs.go(source)
		if why then return Jobs.say(source, why, "bad") end
	elseif there then return
	else
		local started, why = Jobs.start_now(source, place)
		if not started then return Jobs.say(source, why, "bad") end
		job = started
	end
	job = Jobs.of[source]
	job.crew[source].aiming, job.crew[source].aimed, job.crew[source].armed = true, key, true
	Jobs.go_loud(job, source, false)
end)

net.limit("heist:hit", 12, 3000)
net.on("heist:hit", function(source, key) Jobs.guard_hit(source, key) end)

-- From the server ----------------------------------------------------------------

on("player_fired", function(p)
	local job = Jobs.of[p.id]
	if job and job.live then
		local m = job.crew[p.id]
		m.fired_at = now()
		if m.near then Jobs.go_loud(job, p.id, true) end
	end
end)

on("ped_killed", function(p, kill)
	local job = Jobs.of[p.id]
	if job and job.live and job.crew[p.id].near then
		job.hurt = job.hurt + 1
		Jobs.go_loud(job, p.id, true)
	end
end)

on("player_died", function(p) if Jobs.of[p.id] and Jobs.of[p.id].live then Jobs.leave(p.id, "is down") end end)
on("player_busted", function(p) if Jobs.of[p.id] and Jobs.of[p.id].live then Jobs.leave(p.id, "was arrested") end end)
on("player_left", function(p)
	story_since[p.id] = nil
	Jobs.viewers[p.id] = nil
	Places.forget(p.id)
	Jobs.leave(p.id, "lost the connection")
end)

-- The crew can't hurt each other.
on("impact", function(from, hit)
	local target = hit and hit.target and hit.target.player
	if target and target ~= from and Jobs.of[from] and Jobs.of[from] == Jobs.of[target] then return false end
end)

net.on("sixm:mode", function(source, story)
	if story then kick(source, STORY) end
end)

local function kick_story_players(t)
	for _, p in ipairs(players()) do
		if p.zone == 1 then
			story_since[p.id] = story_since[p.id] or t
			if t - story_since[p.id] > 10 then
				story_since[p.id] = nil
				kick(p.id, STORY)
			end
		else
			story_since[p.id] = nil
		end
	end
end

local last_tick, turn = now(), 0
set_interval(250, function()
	local t = now()
	local dt = math.min(1, math.max(0, t - last_tick))
	last_tick, turn = t, turn + 1
	Jobs.tick(dt)
	Places.tick()
	if turn % 4 == 0 then kick_story_players(t) end
end)

-- Now and then somebody has a tip: one bank gets a cash delivery.
function Heist.tip()
	local ready = {}
	for _, place in ipairs(Places.list) do
		if place.kind == "bank" and Places.usable(place) and Places.ready_in(place) == 0 and not Jobs.at(place) then table.insert(ready, place) end
	end
	if #ready == 0 or #players() == 0 then return end
	local place = ready[math.random(1, #ready)]
	local scene = Places.scene(place)
	if scene.roll.delivery then return end
	Places.make_delivery(scene.roll, #Places.spots(place, "guards"))
	scene.tip_until = now() + CFG.tip_minutes * 60
	Places.refill(place, scene)
	Jobs.news("A tip", "Cash delivery at " .. place.name .. " today. More money, and a nervous guard.", "tip")
	Jobs.refresh(place)
end
set_interval(CFG.tip_minutes * 60000, Heist.tip)

register_command("heist", function(source, args)
	if source == 0 then
		for _, place in ipairs(Places.list) do
			local job = Jobs.at(place)
			print(place.name .. " (" .. place.kind .. "): " .. (job and (job.live and "being robbed" or "being planned")
				or Places.ready_in(place) > 0 and "closed for " .. math.ceil(Places.ready_in(place) / 60) .. " min" or "ready"))
		end
		return
	end
	if args[1] == "leave" then
		local why = DO.leave(source)
		if why then Jobs.say(source, why, "bad") end
		return
	end
	net.emit(source, "heist:show")
end, { help = "Open the planning board", usage = "/heist [leave]" })

on("resource_stopping", function()
	for _, place in ipairs(Places.list) do pcall(Places.release, place) end
end)

print("heist: loaded, " .. #Places.list .. " place(s) marked. In the game: /heistadmin")
