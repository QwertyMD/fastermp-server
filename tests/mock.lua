-- A stand-in for the FasterMP API, just enough to play the scripts offline.
-- Works in Lua 5.4 (lupa) and in Luau.

math.atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

Mock = { clock = 0, hour = 12, players = {}, stars = {}, kicks = {}, npcs = {}, cars = {}, doors = {}, ran = {} }

function check(cond, message)
	if not cond then error("FAIL: " .. message, 2) end
	print("ok - " .. message)
end

function now() return Mock.clock end
os.time = function() return 1000000 + math.floor(Mock.clock) end

-- Rolls: the tests say what comes out. Without a word: the middle.
Mock.random = nil
math.random = function(a, b)
	if Mock.random then
		local v = Mock.random(a, b)
		if v ~= nil then return v end
	end
	if not a then return 0.5 end
	return math.floor((a + b) / 2)
end

-- Loads one side of a resource with nothing registered yet.
function Mock.vm()
	local v = { commands = {}, events = {}, net_events = {}, intervals = {}, timers = {}, sent = {}, stored = {}, nui = {}, page = {}, provided = {} }
	register_command = function(name, fn, opts) v.commands[name] = { fn = fn, opts = opts or {} } end
	on = function(name, fn)
		v.events[name] = v.events[name] or {}
		table.insert(v.events[name], fn)
	end
	set_interval = function(ms, fn) table.insert(v.intervals, { every = ms / 1000, at = Mock.clock, fn = fn }) end
	set_timeout = function(ms, fn) table.insert(v.timers, { at = Mock.clock + ms / 1000, fn = fn }) end
	net = {
		on = function(name, fn) v.net_events[name] = fn end,
		limit = function() end,
		emit = function(...) table.insert(v.sent, { n = select("#", ...), ... }) end,
	}
	store = { get = function(key) return v.stored[key] end, set = function(key, value) v.stored[key] = value end }
	provide = function(name, fn) v.provided[name] = fn end
	call = function() return nil end
	RegisterNUICallback = function(name, fn) v.nui[name] = fn end
	SendNUIMessage = function(m) table.insert(v.page, m) return true end
	execute = function(line) table.insert(Mock.ran, line) end

	function v.fire(name, ...)
		local result = nil
		for _, fn in ipairs(v.events[name] or {}) do
			local r = fn(...)
			if r ~= nil then result = r end
		end
		return result
	end
	function v.step(dt)
		Mock.clock = Mock.clock + dt
		for i = #v.timers, 1, -1 do
			if Mock.clock >= v.timers[i].at then table.remove(v.timers, i).fn() end
		end
		for _, i in ipairs(v.intervals) do
			if Mock.clock - i.at >= i.every - 0.001 then i.at = Mock.clock i.fn() end
		end
		v.fire("tick")
	end
	function v.run(seconds) for _ = 1, seconds * 4 do v.step(0.25) end end
	-- The last message of a kind, to a player on a server or to the page.
	function v.last(id, name)
		for i = #v.sent, 1, -1 do
			if v.sent[i][1] == id and v.sent[i][2] == name then return v.sent[i][3], v.sent[i] end
		end
	end
	function v.said(id, name, test)
		for _, m in ipairs(v.sent) do
			if m[1] == id and m[2] == name and test(m[3]) then return true end
		end
		return false
	end
	function v.paged(action)
		for i = #v.page, 1, -1 do
			if v.page[i].action == action then return v.page[i] end
		end
	end
	return v
end

local HANDS, PISTOL = "5595784f", "362c337e"

function Mock.server_api()
	function player(id) return Mock.players[id] end
	function players()
		local out = {}
		for id = 1, 8 do if Mock.players[id] then table.insert(out, Mock.players[id]) end end
		return out
	end
	function is_admin(id) return id == 1 end
	function notice() end
	function kick(id, why) Mock.kicks[id] = why end
	function object(id) return Mock.cars[id] end
	function car_lock(id, on) Mock.cars[id].locked = on return true end
	wanted = { get = function(id) return Mock.stars[id] or 0 end, set = function(id, n) Mock.stars[id] = n end, clear = function(id) Mock.stars[id] = 0 end }
	world = {
		get = function() return { hour = Mock.hour, minute = 0 } end,
		set_time = function(t) Mock.hour = tonumber(string.sub(t, 1, 2)) return true end,
	}
	npc = {
		create = function(spec) table.insert(Mock.npcs, spec) return #Mock.npcs end,
		remove = function(id) Mock.npcs[id] = false return true end,
	}
	world_car = {
		create = function(spec) local id = #Mock.cars + 1 Mock.cars[id] = { id = id, pos = { x = spec.x, y = spec.y, z = spec.z } } return id end,
		remove = function(id) Mock.cars[id].removed = true return true end,
	}
	SixM = { SetDoorLocked = function(id, on) Mock.doors[id] = on == nil and "free" or on end }
end

function Mock.join(id, name)
	Mock.players[id] = { id = id, name = name, key = "key-" .. id, zone = 0, heading = 0, weapon = HANDS, pos = { x = 0, y = 0, z = 0 } }
end
function Mock.put(id, x, y, heading)
	Mock.players[id].pos = { x = x, y = y, z = 0 }
	Mock.players[id].heading = heading or 0
end
function Mock.gun(id, on) Mock.players[id].weapon = on and PISTOL or HANDS end
