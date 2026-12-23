-- The job itself: what staff and guards notice, who calls the police, the
-- vault, the bags and the way out. The server decides all of it. The game
-- only says where the player is, what they aim at and which key they hold.

local CFG = HEIST_CONFIG
local HARMLESS = { ["5595784f"] = true, eba4bbde = true, ["9b1c613c"] = true, ccca787d = true } -- hands, flashlight, binoculars, rod
local AWARE = { idle = true, checking = true }

local function money(n)
	local s = tostring(math.floor(n + 0.5))
	while true do
		local out, k = string.gsub(s, "^(%d+)(%d%d%d)", "%1,%2")
		s = out
		if k == 0 then return "$" .. s end
	end
end
Jobs.money = money

local function scene_of(job) return Places.scene(job.place) end
local function at_vault(job) return job.place.points.vault end

local function stars(id)
	local ok, level = pcall(wanted.get, id)
	return ok and tonumber(level) or 0
end

-- Text that is the same for the same table: nothing is sent twice.
local function sign(v)
	if type(v) ~= "table" then return tostring(v) end
	local keys = {}
	for k in pairs(v) do table.insert(keys, k) end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	local out = {}
	for _, k in ipairs(keys) do table.insert(out, tostring(k) .. "=" .. sign(v[k])) end
	return "{" .. table.concat(out, ";") .. "}"
end

-- Starting ------------------------------------------------------------------------

function Jobs.enter_live(job, id)
	-- The game's own police stay out of it until somebody calls them.
	if not job.dispatched then net.emit(id, "heist:heat", { hold = true }) end
	if job.plan.approach == "disguise" then net.emit(id, "heist:uniform", { on = true, models = CFG.models.uniform }) end
	net.emit(id, "heist:goal", nil)
end

local SURPRISES = {
	function(roll, place)
		if roll.guards >= #Places.spots(place, "guards") then return nil end
		roll.guards = roll.guards + 1
		return "Something is different today: one more guard is on duty."
	end,
	function(roll)
		if not roll.manager then return nil end
		roll.manager = false
		return "Something is different today: the manager did not come in."
	end,
	function(roll)
		if roll.time_lock then return nil end
		roll.time_lock = true
		return "Something is different today: the vault got a time lock."
	end,
	function(roll, place)
		if roll.delivery then return nil end
		Places.make_delivery(roll, #Places.spots(place, "guards"))
		return "Something is different today: a cash delivery came in. More money, a nervous guard."
	end,
}

local function begin(job)
	local place, scene = job.place, scene_of(job)
	if place.kind == "bank" and not job.improvised and math.random() < CFG.surprise_chance then
		job.surprise = Places.roll_pick(SURPRISES)(scene.roll, place)
	end
	job.night = Places.night() and place.kind == "bank"
	Places.refill(place, scene)
	job.live, job.started, job.mood = true, now(), "calm"
	job.suspicion, job.floor, job.hurt, job.lost = 0, {}, 0, 0
	job.alarm_on = #Places.spots(place, "alarm") > 0
	job.cameras_on = #Places.spots(place, "cameras") > 0
	job.doors = { entrance = not job.night, back = false }
	job.total = scene.roll.cash
	job.vault = { state = "closed", progress = 0, need = 0, cash = job.total }
	if job.contacts then
		for prep, who in pairs(job.contacts) do pcall(npc.remove, who) job.contacts[prep] = nil end
	end
	if job.car then
		pcall(car_lock, job.car, false)
		if not Jobs.done(job, "car") then pcall(world_car.remove, job.car) job.car = nil end
	end
	if place.kind == "bank" then Places.lock(place, true) end
	for id in pairs(job.crew) do Jobs.enter_live(job, id) end
	if job.surprise then Jobs.crew_say(job, job.surprise, "warn") end
	Jobs.refresh(place)
end

local function another_live(job)
	for _, other in pairs(Jobs.by_place) do
		if other ~= job and other.live then return true end
	end
	return false
end

function Jobs.go(id)
	local job = Jobs.of[id]
	if not job or job.live then return "There is no plan to start." end
	if job.leader ~= id then return "The leader starts the job." end
	for _, field in ipairs({ "approach", "entry", "time" }) do
		local why = Jobs.blocked(job, field, job.plan[field])
		if why then return why end
	end
	if (job.plan.time == "night") ~= Places.night() then
		if not CFG.skip_time or another_live(job) then return "Another job is running. Wait for it, or keep today's time." end
		world.set_time(job.plan.time == "night" and "22:00" or "10:00")
		job.skipped = job.plan.time == "night"
		for member in pairs(job.crew) do net.emit(member, "heist:skip", { text = job.skipped and "Later that night" or "The next morning" }) end
	end
	begin(job)
	-- The clock of the server may take a moment to follow.
	if job.skipped ~= nil and job.night ~= job.skipped then
		job.night = job.skipped
		job.doors.entrance = not job.night
		local scene = scene_of(job)
		scene.night = job.night
		scene.people = Places.people(job.place, scene.roll, job.night)
		scene.dirty = true
	end
	return nil
end

-- No plan: somebody walks in and does it.
function Jobs.start_now(id, place)
	local job, why = Jobs.open(id, place)
	if not job then return nil, why end
	job.improvised = true
	begin(job)
	return job
end

-- Police --------------------------------------------------------------------------

local function set_heat(job, id, level)
	local m = job.crew[id]
	m.heat, m.heat_at = true, now()
	net.emit(id, "heist:heat", { level = level })
end

local REPORTS = {
	button = "Somebody pressed the alarm.", phone = "Somebody called the police.",
	passerby = "Somebody outside called the police.", panel = "Nobody turned the alarm off in time.",
	vault = "The vault sensor called the police.",
}

local function report(job, how)
	if job.report then return end
	local roll = scene_of(job).roll
	local wired = how == "button" or how == "panel" or how == "vault"
	job.report = { how = how, at = now(), bell = wired and not roll.silent, left = CFG.dispatch_seconds }
	-- The crew only knows when they hear it, see it or listen to the radio.
	local seen = job.call and job.call.seen
	job.report.known = job.report.bell or seen or Jobs.has_role(job, "driver")
	if job.report.known then Jobs.crew_say(job, REPORTS[how] .. " Police in " .. CFG.dispatch_seconds .. " seconds.", "bad")
	elseif Jobs.has_role(job, "watcher") and wired then
		job.report.known = true
		Jobs.crew_say(job, "Your lookout sees a light under the counter: silent alarm.", "bad")
	end
	job.call = nil
end

local function dispatch(job)
	job.dispatched = true
	job.step_at = now() + CFG.stars_step_seconds
	job.stars = math.min(CFG.stars_most, (job.mood == "loud" and CFG.stars_loud or CFG.stars_quiet) + ((job.shots or job.hurt > 0) and 1 or 0))
	if job.place.kind == "store" then job.stars = math.min(job.stars, 2) end
	Jobs.news("Police radio", "Robbery at " .. job.place.name .. ". All units nearby, respond.", "radio")
	for id, m in pairs(job.crew) do
		local hidden = job.car and Jobs.drives(id, job.car) and not m.near
		-- They look where the crew was last seen: who left unseen stays unknown.
		if m.near or (m.seen and not hidden) then
			set_heat(job, id, m.near and job.stars or math.max(1, job.stars - 1))
		else
			net.emit(id, "heist:heat", { free = true })
			Jobs.say(id, hidden and "Police look for people on foot. Drive normally." or "Nobody saw your face. Walk away slowly.", "good")
		end
	end
end

local CALL_TEXT = {
	button = "is reaching for the alarm", phone = "is calling the police", passerby = "Somebody outside is calling the police",
	panel = "The alarm goes off unless the panel is turned off",
}

local ROLE_NAME = { teller = "A teller", manager = "The manager", guard = "A guard", customer = "A customer", clerk = "The clerk" }

local function start_call(job, p, kind)
	if job.report or job.call then return false end
	local need = CFG.passerby_seconds
	if p then
		if job.alarm_on and p.role ~= "customer" and p.role ~= "clerk" then
			kind, need = "button", CFG.alarm_button_seconds
		else
			kind, need = "phone", Jobs.done(job, "line") and CFG.mobile_seconds or CFG.phone_seconds
		end
		Places.set_state(scene_of(job), p, "calling")
	elseif kind == "panel" then
		need = CFG.night_alarm_seconds
	end
	job.call = { key = p and p.key, kind = kind, left = need, need = need,
		text = p and (ROLE_NAME[p.role] .. " " .. CALL_TEXT[kind]) or CALL_TEXT[kind] }
	return true
end

-- What people notice ----------------------------------------------------------------

local function sees(p, pos)
	local at = Places.pos_of(p)
	local far = Geo.dist(at, pos)
	if far > (p.role == "guard" and 14 or 10) then return false end
	return far < 2.5 or Geo.off(at, p.h, pos) <= 75
end

local function watched(job, p)
	local at = Places.pos_of(p)
	for id, m in pairs(job.crew) do
		if m.aimed == p.key and m.aiming then return true end
		if m.pos and Geo.dist(m.pos, at) <= (m.role == "watcher" and 15 or 9) then return true end
	end
	return false
end

local SURRENDER = { calm = 0.8, nervous = 0.5, brave = 0.1 }

function Jobs.go_loud(job, id, shots)
	if shots then
		job.shots = true
		job.outside_at = job.outside_at or now()
	end
	if job.mood == "loud" then return end
	job.mood = "loud"
	job.call = job.call and job.call.key == nil and job.call or nil
	local scene = scene_of(job)
	local planned = job.plan.approach == "loud" and not job.improvised
	for _, p in ipairs(scene.people) do
		if AWARE[p.state] or p.state == "calling" then
			local aimed = false
			for _, m in pairs(job.crew) do aimed = aimed or m.aimed == p.key end
			if p.role == "guard" then
				local odds = SURRENDER[p.temper] + (planned and 0.3 or 0) + (aimed and 0.2 or 0)
				Places.set_state(scene, p, math.random() < odds and "hands_up" or "hostile")
			elseif p.role == "customer" and not aimed and math.random() < 0.5 then
				Places.set_state(scene, p, "fleeing")
				Places.walk(scene, p, job.place.points.entrance, true)
			elseif p.role == "customer" then
				Places.set_state(scene, p, "cower")
			else
				Places.set_state(scene, p, "hands_up")
			end
		end
	end
	Jobs.crew_say(job, job.plan.approach == "loud" and "Everybody down! The clock is running." or "The quiet part is over. The clock is running.", "warn")
end

local function hold_down(job, p)
	Places.set_state(scene_of(job), p, job.mood == "loud" and "hands_up" or "tied")
end

local function people_loud(job, scene)
	for _, p in ipairs(scene.people) do
		if p.state == "fleeing" then
			local _, there = Places.pos_of(p)
			if there then
				Places.set_state(scene, p, "gone")
				job.outside_at = job.outside_at or now()
			end
		elseif p.state == "hands_up" then
			if watched(job, p) then p.watched_at = now() end
			local alone = now() - p.watched_at > CFG.unwatched_seconds
			if p.role == "guard" then
				if alone and p.temper ~= "calm" then Places.set_state(scene, p, "hostile") end
			elseif alone or (p.temper == "brave" and not p.tried and now() - p.since > 8) then
				if start_call(job, p) then p.tried = true end
			end
		end
	end
end

local RESTRICTED = { "vault", "alarm", "back" }

local function in_staff_area(job, pos)
	for _, id in ipairs(RESTRICTED) do
		local at = job.place.points[id]
		if at and job.place.kind == "bank" and Geo.dist(pos, at) <= 4.5 then return true end
	end
	return false
end

local function people_calm(job, scene, dt)
	local worst, why, who, where = 0, nil, nil, nil
	local uniform = job.plan.approach == "disguise"
	for id, m in pairs(job.crew) do
		if m.pos and m.near then
			local staff_area = in_staff_area(job, m.pos)
			local witness = nil
			for _, p in ipairs(scene.people) do
				if AWARE[p.state] and not p.chatting and sees(p, m.pos) then
					witness = p
					if m.aiming and m.armed then return Jobs.go_loud(job, id, false) end
				end
			end
			local rate, text = 0, nil
			if witness then
				local name = ROLE_NAME[witness.role]
				if m.armed then rate, text = 40, name .. " sees your gun. Put it away."
				elseif job.vault.state == "running" and Geo.dist(m.pos, at_vault(job)) <= 5 then
					rate, text = uniform and 4 or 14, name .. " sees you at the vault."
				elseif staff_area then rate, text = uniform and 1.5 or 8, name .. " sees you in the staff area."
				elseif m.inside_for > 120 then rate, text = 1, "You have been standing around for a while."
				end
				if Jobs.has_role(job, "watcher") then rate = rate * 0.75 end
			end
			if job.cameras_on and (staff_area or m.armed) then
				m.seen = true
				if not uniform and rate < 2.5 then rate, text = 2.5, "A camera is on you." end
			end
			if witness and rate > 1 then m.seen = true end
			if rate > worst then worst, why, who, where = rate, text, witness, m.pos end
		end
	end
	for _, p in ipairs(scene.people) do
		if p.role == "guard" and AWARE[p.state] then
			for _, other in ipairs(scene.people) do
				if (other.state == "down" or other.state == "tied") and sees(p, Places.pos_of(other)) and Geo.dist(Places.pos_of(p), Places.pos_of(other)) <= 9 then
					worst, why, who, where = 200, "A guard found somebody you tied up.", p, Places.pos_of(other)
				end
			end
		end
	end
	job.why = why
	job.suspicion = math.max(0, math.min(100, job.suspicion + (worst > 0 and worst or -4) * dt))
	-- A guard comes to look first.
	if job.suspicion >= 45 and where then
		for _, p in ipairs(scene.people) do
			if p.role == "guard" and p.state == "idle" and not p.chatting then
				Places.set_state(scene, p, "checking")
				Places.walk(scene, p, where)
				Jobs.crew_say(job, "A guard is coming over to check.", "warn")
				break
			end
		end
	end
	for _, p in ipairs(scene.people) do
		if p.state == "checking" and job.suspicion < 20 then
			local _, there = Places.pos_of(p)
			if there then
				Places.set_state(scene, p, "idle")
				Places.walk(scene, p, p.home)
			end
		end
	end
	if job.suspicion >= 100 and not job.call and not job.report then
		local caller = who and who.role ~= "customer" and who or nil
		for _, p in ipairs(scene.people) do
			if not caller and AWARE[p.state] and not p.chatting then caller = p end
		end
		if caller then start_call(job, caller) end
	end
end

local function call_tick(job, scene, dt)
	local call = job.call
	if call then
		local p = call.key and Places.person(scene, call.key)
		if call.key then
			call.seen = false
			for id, m in pairs(job.crew) do
				if m.role == "watcher" and m.near then call.seen = true end
				if p and m.pos and Geo.dist(m.pos, Places.pos_of(p)) <= 15 then call.seen = true end
				if p and m.aiming and m.aimed == p.key and p.state == "calling" then
					hold_down(job, p)
					Jobs.crew_say(job, "Stopped. No call went out.", "good")
				end
			end
		else
			call.seen = call.kind == "panel" or Jobs.has_role(job, "driver")
		end
		if call.key and (not p or p.state ~= "calling") then
			job.call = nil
			job.suspicion = math.min(job.suspicion, 60)
			return
		end
		if call.kind == "panel" and not job.alarm_on then
			job.call = nil
			return
		end
		call.left = call.left - dt
		if call.left <= 0 then
			if p then Places.set_state(scene, p, job.mood == "loud" and "cower" or "idle") end
			report(job, call.kind)
		end
	elseif job.outside_at and not job.report and now() - job.outside_at > 3 then
		start_call(job, nil, "passerby")
	end
	if job.report and not job.dispatched then
		job.report.left = job.report.left - dt
		if job.report.left <= 0 then dispatch(job) end
	elseif job.dispatched and now() >= job.step_at then
		job.step_at = now() + CFG.stars_step_seconds
		local most = job.place.kind == "store" and 2 or job.mood == "loud" and CFG.stars_most or 3
		if job.stars < most then
			job.stars = job.stars + 1
			for id, m in pairs(job.crew) do
				if m.near and stars(id) < job.stars then set_heat(job, id, job.stars) end
			end
		end
	end
end

-- The vault -------------------------------------------------------------------------

local function vault_start(job, method)
	local vault = job.vault
	vault.state, vault.method, vault.progress = "running", method, 0
	if method == "hack" then vault.need = Jobs.done(job, "device") and CFG.hack_device_seconds or CFG.hack_seconds
	elseif method == "drill" then vault.need = Jobs.done(job, "drill") and CFG.big_drill_seconds or CFG.drill_seconds
	else vault.need = CFG.manager_seconds end
	if method == "drill" then
		-- Everybody hears it: inside at once, outside after a while.
		job.outside_at = job.outside_at or now() + (Jobs.done(job, "drill") and 10 or 0)
		for id in pairs(job.crew) do Jobs.go_loud(job, id, false) break end
	end
end

local function vault_tick(job, dt)
	local vault = job.vault
	if vault.state == "running" then
		local speed = 0
		for id, m in pairs(job.crew) do
			if m.pos and Geo.dist(m.pos, at_vault(job)) <= 6 then
				speed = math.max(speed, m.role == "hacker" and vault.method ~= "manager" and 1 / 0.7 or 1)
			end
		end
		vault.paused = speed == 0
		vault.progress = vault.progress + dt * speed
		if vault.progress >= vault.need then
			if vault.method == "hack" and job.alarm_on and not Jobs.done(job, "device") then report(job, "vault") end
			if scene_of(job).roll.time_lock then
				vault.state, vault.progress, vault.need, vault.paused = "waiting", 0, CFG.time_lock_seconds, false
				Jobs.crew_say(job, "Time lock. The vault opens in " .. CFG.time_lock_seconds .. " seconds.", "warn")
			else
				vault.state = "open"
			end
		end
	elseif vault.state == "waiting" then
		vault.progress = vault.progress + dt
		if vault.progress >= vault.need then vault.state = "open" end
	end
	if vault.state == "open" and not vault.told then
		vault.told = true
		if job.place.kind == "bank" then Jobs.crew_say(job, "The vault is open. " .. money(vault.cash) .. " inside.", "good") end
	end
	if job.place.kind == "store" and vault.state == "closed" then
		local held = true
		for _, p in ipairs(scene_of(job).people) do
			if p.role == "clerk" and (AWARE[p.state] or p.state == "calling") then held = false end
		end
		if held then vault.state, vault.told = "open", true end
	end
end

function Jobs.bag_cap(job) return Jobs.done(job, "bags") and CFG.big_bag_size or CFG.bag_size end

function Jobs.drop_bag(job, id)
	local m = job.crew[id]
	if m.bag > 0 and m.pos then
		table.insert(job.floor, { x = m.pos.x, y = m.pos.y, z = m.pos.z, cash = m.bag })
		Jobs.crew_say(job, "A bag with " .. money(m.bag) .. " is on the ground.", "warn")
		m.bag = 0
	end
end

-- What a player can do here -----------------------------------------------------------

local function add(list, key, id, label, hold, more)
	for _, other in ipairs(list) do
		if other.key == key then return end
	end
	local action = { key = key, id = id, label = label, hold = hold }
	for k, v in pairs(more or {}) do action[k] = v end
	table.insert(list, action)
end

local function person_actions(job, id, m, list)
	local best, best_far = nil, 2.4
	for _, p in ipairs(scene_of(job).people) do
		local far = Geo.dist(m.pos, Places.pos_of(p))
		if p.state ~= "gone" and far < best_far then best, best_far = p, far end
	end
	if not best then return end
	local p = best
	if p.state == "calling" then add(list, "act", "stop:" .. p.key, "Take the phone away", 0.5)
	elseif p.state == "hands_up" or p.state == "leading" then
		if p.role == "manager" and job.vault.state == "closed" then add(list, "other", "manager:" .. p.key, "Make the manager open the vault", 2) end
		add(list, "act", "tie:" .. p.key, "Tie them up", m.role == "muscle" and 1.5 or 3)
	elseif p.role == "guard" and AWARE[p.state] and Geo.off(Places.pos_of(p), p.h, m.pos) > 100 then
		add(list, "act", "takedown:" .. p.key, "Take the guard down quietly", 1.5)
	elseif p.state == "idle" and job.mood == "calm" and not m.armed and not p.chatting and p.role ~= "customer"
		and now() > (p.chat_again or 0) then
		add(list, "act", "chat:" .. p.key, "Keep them talking", 1)
	end
end

local function live_actions(job, id, m, list)
	local place, vault = job.place, job.vault
	if not m.pos then return end
	for i, bag in ipairs(job.floor) do
		if Geo.dist(m.pos, bag) <= 2.5 and m.bag < Jobs.bag_cap(job) then add(list, "act", "pick:" .. i, "Pick up the bag, " .. money(bag.cash), 1) end
	end
	if not m.near then return end
	-- An open vault comes first, so nobody ties up the manager by accident.
	local at_cash = vault.state == "open" and vault.cash > 0 and Geo.dist(m.pos, at_vault(job)) <= 3.5
	if at_cash and m.bag < Jobs.bag_cap(job) and not (job.call and job.call.key) then
		add(list, "act", "cash", place.kind == "store" and "Empty the till" or "Bag the cash", 0, { stream = true })
	end
	person_actions(job, id, m, list)
	if place.kind == "bank" then
		for _, door in ipairs({ "back", "entrance" }) do
			local at = place.points[door]
			if at and not job.doors[door] and Geo.dist(m.pos, at) <= 2.5 then
				local card = door == "back" and Jobs.done(job, "keycard")
				add(list, "act", "door:" .. door, card and "Use the keycard" or "Pick the lock", card and CFG.keycard_seconds or CFG.lockpick_seconds)
			end
		end
		if job.alarm_on or job.cameras_on then
			for _, at in ipairs(Places.spots(place, "alarm")) do
				if Geo.dist(m.pos, at) <= 2.5 then
					add(list, "act", "panel", "Turn off the alarm and cameras", CFG.panel_seconds * (m.role == "hacker" and 0.7 or 1))
				end
			end
		end
	end
	if Geo.dist(m.pos, at_vault(job)) <= 3.5 then
		if vault.state == "closed" and place.kind == "bank" then
			add(list, "act", "vault:hack", "Hack the vault quietly", 1.5)
			add(list, "other", "vault:drill", "Drill the vault, loud", 1.5)
		elseif at_cash then
			if m.bag < Jobs.bag_cap(job) then add(list, "act", "cash", "Bag the cash", 0, { stream = true })
			else add(list, "act", "full", "Your bag is full", 0, { note = true }) end
		end
	end
end

local function plan_actions(job, id, m, list)
	for _, info in ipairs(HEIST_PLAN.preps) do
		local prep, p = info.id, job.preps[info.id]
		if p and p.state == "todo" and prep ~= "car" and m.pos and Geo.dist(m.pos, p.at) <= 2.8 then
			if prep == "keycard" then
				if m.armed then add(list, "act", "wait", "Put your gun away first", 0, { note = true })
				elseif Geo.off(p.at, p.at.h or 0, m.pos) > 90 then add(list, "act", "prep:keycard", "Lift the keycard", 4)
				else add(list, "act", "wait", "Get behind them first", 0, { note = true }) end
			elseif prep == "line" then add(list, "act", "prep:line", "Cut the phone line", 6)
			else add(list, "act", "prep:" .. prep, "Take the " .. string.lower(info.name), 1.5) end
		end
	end
end

local do_it = {}

function do_it.stop(job, id, key)
	local p = Places.person(scene_of(job), key)
	if p and p.state == "calling" then hold_down(job, p) Jobs.crew_say(job, "Stopped. No call went out.", "good") end
end
function do_it.tie(job, id, key)
	local p = Places.person(scene_of(job), key)
	if p then Places.set_state(scene_of(job), p, "tied") end
end
function do_it.takedown(job, id, key)
	local scene = scene_of(job)
	local p = Places.person(scene, key)
	if not p then return end
	Places.set_state(scene, p, "down")
	for _, other in ipairs(scene.people) do
		if other ~= p and AWARE[other.state] and not other.chatting and sees(other, job.crew[id].pos) then
			job.suspicion = math.min(100, job.suspicion + 60)
			Jobs.crew_say(job, ROLE_NAME[other.role] .. " saw that.", "bad")
			break
		end
	end
end
function do_it.chat(job, id, key)
	local p = Places.person(scene_of(job), key)
	if not p then return end
	local time = job.crew[id].role == "watcher" and 35 or 20
	p.chatting, p.chat_again = true, now() + time + 25
	Places.stop(scene_of(job), p)
	p.chat_until, p.chat_with = now() + time, id
	Jobs.say(id, "Stay with them. They look at you for " .. time .. " seconds.", "good")
end
function do_it.manager(job, id, key)
	local p = Places.person(scene_of(job), key)
	if not p or job.vault.state ~= "closed" then return end
	Places.set_state(scene_of(job), p, "leading")
	Places.walk(scene_of(job), p, at_vault(job), true)
	vault_start(job, "manager")
	Jobs.crew_say(job, "The manager is opening the vault. Stay with them.", "good")
end
function do_it.door(job, id, door)
	job.doors[door] = true
	Places.unlock(job.place, door)
	Jobs.crew_say(job, door == "back" and "The back door is open." or "The front door is open.", "good")
	if job.night and job.alarm_on and not (door == "back" and Jobs.done(job, "keycard")) then start_call(job, nil, "panel") end
end
function do_it.panel(job)
	job.alarm_on, job.cameras_on = false, false
	if job.report and job.report.bell then job.report.bell = false end
	Jobs.crew_say(job, "Alarm and cameras are off.", "good")
end
function do_it.vault(job, id, method)
	if job.vault.state == "closed" then vault_start(job, method) end
end
function do_it.pick(job, id, i)
	local bag, m = job.floor[tonumber(i)], job.crew[id]
	if not bag then return end
	local take = math.min(bag.cash, Jobs.bag_cap(job) - m.bag)
	m.bag, bag.cash = m.bag + take, bag.cash - take
	if bag.cash <= 0 then table.remove(job.floor, tonumber(i)) end
end
local PREP_DONE = {
	keycard = "You have a keycard for the back door.", device = "You have the hacking device.", drill = "You have the heavy drill.",
	uniforms = "You have the uniforms. \"In uniform\" is open on the board.", bags = "You have the bigger bags.", line = "The phone line is cut.",
}
function do_it.prep(job, id, prep)
	if job.preps[prep] and job.preps[prep].state == "todo" then Jobs.prep_done(job, prep, PREP_DONE[prep]) end
end

function Jobs.hold(id, key, down)
	local job = Jobs.of[id]
	if not job then return end
	local hold = job.crew[id].hold
	hold[key] = down and { at = now(), time = 0 } or nil
end

local function actions_tick(job, dt)
	for id, m in pairs(job.crew) do
		local list = {}
		if m.pos then
			if job.live then live_actions(job, id, m, list) else plan_actions(job, id, m, list) end
		end
		local view = {}
		for _, action in ipairs(list) do
			local hold = m.hold[action.key]
			if hold and not action.note then
				if hold.id ~= action.id then
					-- One press does one thing: let go before the next.
					if hold.id then m.hold[action.key], hold = nil, nil else hold.id = action.id end
				end
				if hold and action.stream then
					local fast = CFG.bag_speed
					if job.place.kind == "store" then fast = CFG.till_speed elseif m.role == "muscle" then fast = fast * 1.3 end
					local take = math.min(fast * dt, job.vault.cash, Jobs.bag_cap(job) - m.bag)
					job.vault.cash, m.bag = job.vault.cash - take, m.bag + take
				elseif hold then
					hold.time = hold.time + dt
					if hold.time >= action.hold then
						m.hold[action.key] = nil
						hold = nil
						local name, rest = string.match(action.id, "^(%w+):?(.*)$")
						if do_it[name] then do_it[name](job, id, rest) end
						if job.closed then return end
					end
				end
			end
			table.insert(view, { key = action.key, label = action.label, hold = action.hold, stream = action.stream, note = action.note, on = hold ~= nil })
		end
		local signed = sign(view)
		if m.prompts ~= signed then
			m.prompts = signed
			net.emit(id, "heist:prompts", view)
		end
	end
end

-- Getting away --------------------------------------------------------------------------

local function drop_of(job) return Jobs.drops()[job.plan.drop] or Jobs.drops()[1] end

local function escape_tick(job, dt)
	local anyone_near, bags, all_quiet = false, 0, true
	for id, m in pairs(job.crew) do
		if m.near then anyone_near = true end
		if not m.pos or Geo.dist(m.pos, job.place.points.entrance) < 120 then all_quiet = false end
		if stars(id) > 0 or (m.heat_at and now() - m.heat_at < 6) then
			all_quiet = false
			m.safe_for = 0
		elseif m.bag > 0 and m.pos and not m.near then
			local drop = job.place.kind == "bank" and drop_of(job)
			local arrived = false
			if drop then
				arrived = Geo.dist(m.pos, drop.at) <= 8
			else
				local far = job.place.kind == "store" and 120 or CFG.away_metres
				m.safe_for = Geo.dist(m.pos, job.place.points.entrance) > far and (m.safe_for or 0) + dt or 0
				arrived = m.safe_for >= CFG.hide_seconds
			end
			if arrived then
				m.banked, m.bag = m.banked + m.bag, 0
				Jobs.crew_say(job, m.name .. " got " .. money(m.banked) .. " away.", "good")
			end
		end
		bags = bags + m.bag
	end
	local entered = false
	for _, m in pairs(job.crew) do entered = entered or m.entered end
	if not anyone_near and entered then
		job.left_at = job.left_at or (job.vault.cash < job.total and now() or nil)
		job.gone_for = (job.gone_for or 0) + dt
	else
		job.gone_for = 0
	end
	-- Nothing left to carry, nobody there, nobody wanted: that was it.
	if job.gone_for > 5 and bags == 0 and all_quiet then Jobs.finish(job) end
end

local function sums(job)
	local bagged, banked = 0, 0
	for _, m in pairs(job.crew) do bagged, banked = bagged + m.bag, banked + m.banked end
	return bagged + (job.banked_out or 0) + banked, banked + (job.banked_out or 0)
end

function Jobs.finish(job, failed)
	local _, taken = sums(job)
	local spent = math.floor(now() - job.started)
	local points = job.total > 0 and taken / job.total * 60 or 0
	if not job.report then points = points + 25 end
	if job.hurt == 0 and not job.shots then points = points + 10 end
	if not next(job.out) then points = points + 5 end
	local grade = taken == 0 and "D" or points >= 88 and "S" or points >= 70 and "A" or points >= 45 and "B" or "C"
	local result = {
		name = job.place.name, kind = job.place.kind, taken = math.floor(taken), left = math.floor(job.vault.cash), total = job.total,
		time = spent, grade = grade, failed = failed, reported = job.report ~= nil, loud = job.mood == "loud", hurt = job.hurt,
	}
	local ids = {}
	for id in pairs(job.crew) do table.insert(ids, id) end
	job.place.ready_at = os.time() + (job.place.kind == "store" and CFG.store_cooldown_seconds or CFG.cooldown_seconds)
	Places.save()
	Jobs.close(job)
	Places.new_day(job.place)
	for _, id in ipairs(ids) do net.emit(id, "heist:result", result) end
	if job.place.kind == "bank" or job.report then
		local text = taken == 0 and "Robbers left " .. job.place.name .. " with nothing."
			or job.report and money(taken) .. " is gone from " .. job.place.name .. ". Police are still looking for the crew."
			or money(taken) .. " is missing from " .. job.place.name .. ". Nobody saw a thing."
		Jobs.news("Leonida news", text, "news")
	end
end

-- The HUD -----------------------------------------------------------------------------------

local function objective(job, id, m)
	local vault, place, bank = job.vault, job.place, job.place.kind == "bank"
	if stars(id) > 0 and not m.near then return "Lose the police", m.bag > 0 and "Then bring the bag in." or nil end
	if m.bag > 0 and not m.near then
		local drop = bank and drop_of(job)
		if drop then return "Bring the bag to the " .. string.lower(drop.name), nil, drop.at end
		return "Lie low", "Get far away and wait."
	end
	if not m.near then
		if job.left_at then return "Get out of sight" end
		local at = place.points[job.plan.entry == "back" and "back" or "entrance"] or place.points.entrance
		return "Get to " .. place.name, job.plan.entry == "back" and "Go to the back door." or nil, at
	end
	if vault.state == "open" then
		if vault.cash <= 0 then return "Leave", "Nothing left to take." end
		if m.bag >= Jobs.bag_cap(job) then return "Leave", "Your bag is full." end
		if not bank then return "Empty the till", "Hold E at the till." end
		return "Bag the cash", "Every second in here is a risk."
	end
	if not bank then return "Make the clerk open the till", "Aim at them." end
	if vault.state == "waiting" then return "Wait for the time lock", "Keep everyone where they are." end
	if vault.state == "running" then
		if vault.paused then return "Get back to the vault", "Somebody has to stay close." end
		return vault.method == "drill" and "Hold the vault while the drill runs" or vault.method == "manager" and "Stay with the manager" or "Stay close to the vault"
	end
	if job.mood == "calm" then
		if job.night and not job.doors.entrance and not job.doors.back then return "Get in", "Pick a lock, or use the keycard at the back." end
		if job.alarm_on and not Jobs.done(job, "device") then return "Turn off the security panel", "Or the vault sensor calls the police." end
		if job.cameras_on and job.plan.approach ~= "disguise" then return "Get to the vault", "The cameras are on: be quick, or turn them off at the panel." end
		return "Get to the vault", "Don't let anyone see you work on it."
	end
	return "Open the vault", "Drill it, or find the manager."
end

local function hud_tick(job)
	local taken = sums(job)
	local crew = {}
	for _, entry in ipairs(Jobs.members(job)) do
		local m = entry.m
		table.insert(crew, { name = m.name, bag = math.floor(m.bag), cap = Jobs.bag_cap(job), banked = m.banked > 0 })
	end
	for id, m in pairs(job.crew) do
		local text, detail, goal = objective(job, id, m)
		local vault = job.vault
		local call = job.call and job.call.seen and { text = job.call.text, left = math.ceil(job.call.left), need = job.call.need,
			stop = job.call.key ~= nil } or nil
		local police = nil
		if job.report and job.report.known and not job.dispatched then police = math.ceil(job.report.left) end
		local hud = {
			visible = true, name = job.place.name, kind = job.place.kind, objective = text, detail = detail,
			taken = math.floor(taken), left = math.floor(vault.cash), total = job.total, crew = crew,
			loud = job.mood == "loud", near = m.near, suspicion = job.mood == "calm" and m.near and #scene_of(job).people > 0 and math.floor(job.suspicion) or nil,
			why = job.mood == "calm" and m.near and job.why or nil, call = call, police = police,
			bell = job.report ~= nil and job.report.bell and m.near and not job.closed,
			drill = vault.state == "running" and vault.method == "drill" and not vault.paused and m.near,
			vault = (vault.state == "running" or vault.state == "waiting") and { left = math.ceil(vault.need - vault.progress), part = math.floor(vault.progress / vault.need * 100),
				paused = vault.paused, wait = vault.state == "waiting" } or nil,
		}
		local signed = sign(hud)
		if m.hud ~= signed then
			m.hud = signed
			net.emit(id, "heist:hud", hud)
		end
		local goal_sign = goal and sign(goal) or ""
		if m.goal ~= goal_sign then
			m.goal = goal_sign
			net.emit(id, "heist:goal", goal and { x = goal.x, y = goal.y, z = goal.z, label = text } or nil)
		end
	end
end

-- One step of everything ----------------------------------------------------------------------

function Jobs.tick(dt)
	local all = {}
	for _, job in pairs(Jobs.by_place) do table.insert(all, job) end
	for _, job in ipairs(all) do
		for id, m in pairs(job.crew) do
			local p = player(id)
			m.pos = p and p.zone ~= 1 and p.pos or nil
			m.armed = p ~= nil and p.weapon ~= nil and not HARMLESS[p.weapon]
			m.near = Places.near(job.place, m.pos)
			if m.near then
				m.entered = true
				m.inside_for = (m.inside_for or 0) + dt
			end
		end
		if job.live then
			local scene = scene_of(job)
			for _, p in ipairs(scene.people) do
				if p.chatting then
					local with = job.crew[p.chat_with]
					if now() > p.chat_until or not with or not with.pos or Geo.dist(with.pos, Places.pos_of(p)) > 4 then p.chatting = nil end
				end
			end
			if job.mood == "loud" then people_loud(job, scene) else people_calm(job, scene, dt) end
			call_tick(job, scene, dt)
			vault_tick(job, dt)
			escape_tick(job, dt)
			if not job.closed and now() - job.started > CFG.live_minutes * 60 then Jobs.finish(job, "It took too long") end
		else
			Jobs.plan_tick(job)
		end
		if not job.closed then actions_tick(job, dt) end
		if not job.closed and job.live then hud_tick(job) end
	end
end

-- Shots at a guard who fights, told by the shooter's game.
function Jobs.guard_hit(id, key)
	local job = Jobs.of[id]
	if not job or not job.live then return end
	local m, scene = job.crew[id], scene_of(job)
	local p = Places.person(scene, key)
	if not p or p.role ~= "guard" or p.state == "down" or p.state == "tied" then return end
	if not m.pos or Geo.dist(m.pos, Places.pos_of(p)) > 60 or not m.armed or now() - (m.fired_at or -9) > 1.5 then return end
	p.hits = p.hits + 1
	if p.hits >= CFG.guard_hits then
		job.hurt = job.hurt + 1
		Places.set_state(scene, p, "down")
		Jobs.crew_say(job, "The guard is out of the fight.", "info")
	end
end
