-- Runs in every player's game: the welcome and choosing a character.
-- Never put secrets in client scripts: every player receives a copy.
--
-- The characters stand in a ring around the player. The camera is in the
-- middle and turns from one to the next, so nothing has to load in between.
-- Where there is no room for a ring they stand in one place, one at a time.

local PAGE_WAIT = 30 -- seconds for the page to be ready before giving up on it
local RING = 3.6 -- metres from the player

local open = false
local ask_until = nil -- while set, the page opens as soon as it can
local ring = nil -- { slots, centre, eye, single }
local current, placed, stand_at = 1, nil, 0

local function try(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, a = pcall(fn, ...)
	if ok then return a end
	return nil
end

local function my_pos()
	local m = me()
	local p = m and player(m.id)
	return p and p.pos, p and p.heading
end

local function direction(heading)
	local h = math.rad(heading)
	return -math.sin(h), math.cos(h)
end

-- Where people can stand around the player: nothing in the way, level ground.
local function find_room(pos)
	if type(peds) ~= "table" or type(camera) ~= "table" or type(world) ~= "table" or not world.ground or not world.raycast then return nil end
	local floor = try(world.ground, pos.x, pos.y, pos.z + 0.5)
	if not floor then return nil end
	local lift, eye = pos.z - floor, floor + 1.45
	local clear = {}
	for heading = 0, 350, 10 do
		local dx, dy = direction(heading)
		local x, y = pos.x + dx * RING, pos.y + dy * RING
		local wall = try(world.raycast, { x = pos.x, y = pos.y, z = eye }, { x = pos.x + dx * (RING + 0.6), y = pos.y + dy * (RING + 0.6), z = eye })
		local ground = not wall and try(world.ground, x, y, floor + 1.5)
		if ground and math.abs(ground - floor) < 0.7 then
			table.insert(clear, { x = x, y = y, z = ground + lift, floor = ground, heading = (heading + 180) % 360, dx = dx, dy = dy })
		end
	end
	if #clear == 0 then return nil end
	local step = math.floor(#clear / #CHARACTERS)
	local slots = {}
	if step >= 2 then
		for i = 1, #CHARACTERS do slots[i] = clear[(i - 1) * step + 1] end
	else
		for i = 1, #CHARACTERS do slots[i] = clear[math.ceil(#clear / 2)] end
	end
	return { slots = slots, centre = pos, eye = eye, single = step < 2 }
end

local function stand_people()
	if not ring then return end
	local list = {}
	for i, slot in ipairs(ring.slots) do
		if not ring.single or i == current then
			table.insert(list, { x = slot.x, y = slot.y, z = slot.z, heading = slot.heading, model = CHARACTERS[i].model })
		end
	end
	local want = ring.single and current or 0
	-- The game takes a new list once a second; the same one again is free.
	if placed ~= want and now() - stand_at < 1.1 then return end
	if try(peds.place, list) then
		if placed ~= want then stand_at = now() end
		placed = want
	end
end

local function look_at(i, ms)
	if not ring then return end
	local slot = ring.slots[i]
	try(camera.set, { x = ring.centre.x + slot.dx * 0.35, y = ring.centre.y + slot.dy * 0.35, z = ring.eye },
		-- Aimed low, so the person stands above the names.
		{ x = slot.x, y = slot.y, z = slot.floor + 0.72 }, 44, ms)
end

local function put_away()
	if ring then
		try(peds.clear)
		try(camera.clear, 500)
		if type(ped) == "table" then try(ped.set, { frozen = false }) end
	end
	ring, placed = nil, nil
end

local function close()
	open = false
	SendNUIMessage({ action = "close" })
	SetNuiFocus(false, false)
	put_away()
end

local function become(number)
	local character = CHARACTERS[number]
	if not character then return false end
	-- The look the player saw, not another one of the same model.
	local presets = ring and type(peds) == "table" and try(peds.presets) or {}
	local preset = presets[ring and ring.single and 1 or number] or nil
	pcall(skin.set, character.model, preset)
	net.emit("qwerty-core:chosen")
	return true
end

local function hint()
	ui.notify("Change who you are on the planning board (F3, or LB + D-pad left)", 5000)
end

local function in_world()
	return my_pos() ~= nil and not teleport.busy()
end

local function try_open()
	if not ask_until or open or not in_world() then return end
	if call("heist", "busy") then
		ask_until = nil
		return ui.notify("Finish the job first.", 3000)
	end
	if IsNuiReady() and SetNuiFocus(true, true) then
		ask_until = nil
		open = true
		current = 1
		local list = {}
		for _, c in ipairs(CHARACTERS) do table.insert(list, { name = c.name, style = c.style }) end
		ring = find_room((my_pos()))
		if ring then
			if type(ped) == "table" then try(ped.set, { frozen = true }) end
			stand_people()
			look_at(1, 0)
		end
		SendNUIMessage({ action = "open", characters = list, stage = ring ~= nil, pad = call("heist", "pad") == true })
	elseif now() > ask_until then
		ask_until = nil
		hint()
	end
end

local function ask()
	ask_until = now() + PAGE_WAIT
	try_open()
end

set_interval(1000, try_open)

net.on("qwerty-core:welcome", function(info, choose)
	SendNUIMessage({ action = "welcome", server = info.server, name = info.name })
	if choose then set_timeout(3500, ask) end
end)

RegisterNUICallback("look", function(data, reply)
	reply({ ok = true })
	local i = open and type(data) == "table" and tonumber(data.number)
	if not i or not CHARACTERS[i] then return end
	current = i
	look_at(i, 650)
	stand_people()
end)

RegisterNUICallback("choose", function(data, reply)
	local ok = open and type(data) == "table" and become(data.number)
	reply({ ok = ok == true })
	if ok then
		if type(screen) == "table" then
			try(screen.fade, 1, 250)
			set_timeout(1400, function() try(screen.fade, 0, 600) end)
		end
		set_timeout(300, close)
	end
end)

RegisterNUICallback("close", function(_, reply)
	reply({ ok = true })
	close()
	hint()
end)

register_command("character", function(_, args)
	if not args[1] then return ask() end
	if call("heist", "busy") then return ui.notify("Finish the job first.", 3000) end
	if not become(tonumber(args[1])) then
		for i, c in ipairs(CHARACTERS) do print(i .. ". " .. c.name .. " (" .. c.style .. ")") end
		hint()
	end
end, { help = "choose your character", usage = "/character [number]" })

-- The planning board has a way in here, so no command is needed.
provide("choose", ask)

-- Which uniform fits, for the heist resource.
provide("body", function()
	local model = try(skin.current)
	for _, c in ipairs(CHARACTERS) do
		if c.model == model then return c.body end
	end
	return "Man"
end)

on("tick", function()
	if not open then return end
	stand_people()
	-- The player took the mouse back by force (Ctrl+Shift+F8): put it away.
	if not IsNuiFocused() then
		close()
		hint()
	end
end)

on("resource_started", function()
	net.emit("qwerty-core:ready")
end)

on("resource_stopping", function()
	if open then close() end
end)
