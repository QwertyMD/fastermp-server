-- Heists in the player's game: the board, the HUD, the keys and the map.
-- Nothing is decided here. The server checks every step.

local CFG = HEIST_CONFIG
local try = People.try
local places, safehouse = {}, nil
local hud, prompts, door_prompt = { visible = false }, {}, nil
local open = nil -- "board", "editor" or "result" while the page has the mouse
local held = { act = false, other = false }
local heat = nil -- { level, till } while the stars are being set
local goal_on = false

local function send(message) return pcall(SendNUIMessage, message) end

local function my_pos()
	local m = me()
	local p = m and player(m.id)
	return p and p.pos or nil
end

-- The page ------------------------------------------------------------------------

local function close()
	if not open then return end
	if open == "board" then net.emit("heist:closed") end
	open = nil
	SetNuiFocus(false, false)
	send({ action = "close" })
end

local function show(what, message)
	if not open then
		if not IsNuiReady() then
			SetNuiPersistent(true)
			ui.notify("The board is still loading. Try again in a second.", 2500)
			return false
		end
		if not SetNuiFocus(true, true) then return false end
	end
	open = what
	message.pad = Input.pad
	send(message)
	return true
end

local asked = nil
local function ask_board(place)
	asked = now()
	net.emit("heist:open", place)
end
Phone.open_board = ask_board
Phone.leave = function() net.emit("heist:do", "leave") end

net.on("heist:board", function(view)
	-- A late answer after the board was closed must not open it again.
	if open == "board" or (asked and now() - asked < 5) then
		asked = nil
		if not show("board", { action = "board", view = view }) then net.emit("heist:closed") end
	end
end)
net.on("heist:close_board", function() if open == "board" then close() end end)
net.on("heist:show", function() ask_board() end)
net.on("heist:editor", function(view) show("editor", { action = "editor", view = view }) end)
net.on("heist:result", function(result)
	if open then close() end
	show("result", { action = "result", result = result })
end)
net.on("heist:feed", function(line) send({ action = "feed", line = line }) end)
net.on("heist:news", function(line) send({ action = "news", line = line }) end)
net.on("heist:skip", function(info)
	if type(screen) == "table" then
		try(screen.fade, 1, 700)
		set_timeout(2600, function() try(screen.fade, 0, 900) end)
	end
	send({ action = "skip", text = info.text })
end)

RegisterNUICallback("do", function(data, reply)
	reply({ ok = true })
	if type(data) == "table" and type(data.op) == "string" then net.emit("heist:do", data.op, data.value) end
end)
RegisterNUICallback("open", function(data, reply)
	reply({ ok = true })
	if type(data) == "table" then ask_board(data.place) end
end)
RegisterNUICallback("close", function(_, reply)
	reply({ ok = true })
	close()
end)
RegisterNUICallback("route", function(data, reply)
	reply({ ok = true })
	for _, place in ipairs(places) do
		if type(data) == "table" and place.id == data.place and type(map) == "table" then
			try(map.waypoint, place.x, place.y, place.z)
			send({ action = "feed", line = { text = "Route set to " .. place.name .. ".", tone = "good" } })
		end
	end
	close()
end)
RegisterNUICallback("character", function(_, reply)
	reply({ ok = true })
	close()
	call("qwerty-core", "choose")
end)
RegisterNUICallback("mark", function(_, reply)
	reply({ ok = true })
	net.emit("heist:mark")
end)
RegisterNUICallback("admin", function(data, reply)
	reply({ ok = true })
	if type(data) ~= "table" then return end
	-- The door the admin stands at, so it can be locked.
	if (data.op == "create" or data.point == "entrance" or data.point == "back") and type(world) == "table" and world.doors then
		local doors = try(world.doors, 3)
		if type(doors) == "table" and doors[1] then data.door = doors[1].id end
	end
	net.emit("heist:admin", data)
end)

on("nui_ready", function()
	send({ action = "input", pad = Input.pad })
	send({ action = "hud", hud = hud })
	send({ action = "prompts", list = prompts, keys = CFG.keys })
end)

-- The map -----------------------------------------------------------------------------

local function mark(place, label, icon)
	return { x = place.x, y = place.y, z = place.z, kind = "place", label = string.sub(label, 1, 32), icon = icon, colour = icon and "yellow" or nil }
end

local function marks()
	if type(map) ~= "table" or not map.marks then return end
	for _, icons in ipairs({ true, false }) do
		local list = {}
		for _, place in ipairs(places) do
			table.insert(list, mark(place, place.name, icons and (place.kind == "bank" and "blip_ambient_atm" or "blip_store_convenience") or nil))
		end
		if safehouse then table.insert(list, mark(safehouse, "Safehouse", nil)) end
		if pcall(map.marks, list) then return end
	end
end

net.on("heist:places", function(data)
	places = type(data.list) == "table" and data.list or {}
	safehouse = data.safehouse
	People.known = type(data.known) == "table" and data.known or {}
	People.finds = {}
	for _, place in ipairs(places) do People.finds[place.id] = place.finds end
	Phone.places = places
	Phone.refresh()
	marks()
end)

net.on("heist:goal", function(goal)
	if goal then
		if type(map) == "table" and map.waypoint then goal_on = try(map.waypoint, goal.x, goal.y, goal.z) == true end
		if type(marker) == "table" then try(marker.set, "goal", { x = goal.x, y = goal.y, z = goal.z, colour = "yellow", scale = 1 }) end
		if type(label) == "table" then try(label.set, "goal", { x = goal.x, y = goal.y, z = goal.z, text = string.sub(goal.label or "Here", 1, 64), range = 40, height = 1.2 }) end
	else
		if goal_on and type(map) == "table" and map.waypoint_release then try(map.waypoint_release) end
		goal_on = false
		if type(marker) == "table" then try(marker.clear, "goal") end
		if type(label) == "table" then try(label.clear, "goal") end
	end
end)

-- Police and clothes --------------------------------------------------------------------

net.on("heist:heat", function(order)
	if type(wanted) ~= "table" then return end
	if order.hold then
		heat = nil
		try(wanted.set_max, 0)
		try(wanted.clear)
	else
		-- nil gives the game's police back: pcall itself, try() drops a nil.
		pcall(wanted.set_max, nil)
		heat = order.level and { level = order.level, till = now() + 4, at = 0 } or nil
	end
end)

local own_look, dressed_at = nil, -99

local function wear(model, preset)
	-- The game takes a new character only every few seconds.
	set_timeout(math.floor(math.max(0, 9 - (now() - dressed_at)) * 1000), function()
		dressed_at = now()
		pcall(skin.set, model, preset)
	end)
end

net.on("heist:uniform", function(order)
	if type(skin) ~= "table" then return end
	if order.on then
		local model = try(skin.current)
		if own_look or not model then return end
		own_look = { model = model, preset = try(skin.preset) }
		net.emit("heist:look", own_look)
		local body = call("qwerty-core", "body")
		wear(order.models[body] or order.models.Man)
	else
		local back = own_look or order.look
		own_look = nil
		if back then
			wear(back.model, back.preset)
			net.emit("heist:look", nil)
		end
	end
end)

-- HUD and keys ------------------------------------------------------------------------------

net.on("heist:hud", function(new)
	hud = new
	People.live = new.visible == true
	send({ action = "hud", hud = hud })
	Phone.update(new.visible and ("At work: " .. tostring(new.name)) or "No job yet")
end)

local function send_prompts()
	local list = prompts
	if #list == 0 and door_prompt then list = { door_prompt } end
	local ours = {}
	for _, p in ipairs(list) do
		if not p.note then ours[p.key] = true end
	end
	Input.claim(ours)
	send({ action = "prompts", list = list, keys = CFG.keys })
end

net.on("heist:prompts", function(list)
	prompts = type(list) == "table" and list or {}
	send_prompts()
end)

local function has_prompt(key)
	for _, p in ipairs(prompts) do
		if p.key == key and not p.note then return true end
	end
	return false
end

local function keys()
	local busy = open ~= nil or input.overlay_busy()
	for _, key in ipairs({ "act", "other" }) do
		local down = not busy and has_prompt(key) and Input.down(key)
		if down ~= held[key] then
			held[key] = down
			net.emit("heist:hold", key, down)
			send({ action = "hold", key = key, down = down })
		end
	end
	if busy then return end
	if input.action_pressed("spawn") then return ask_board() end
	if #prompts == 0 and door_prompt and not door_prompt.note and Input.pressed("act") then ask_board(door_prompt.place) end
end

local function near_door()
	local pos, best, far = my_pos(), nil, 3.5
	if pos and not hud.visible then
		for _, place in ipairs(places) do
			local d = Geo.dist(pos, place)
			if d < far then best, far = place, d end
		end
	end
	local id = best and best.id or nil
	if (door_prompt and door_prompt.place) == id then return end
	door_prompt = best and { key = "act", place = best.id, hold = 0, note = best.kind == "store" or nil,
		label = best.kind == "store" and "Aim at the clerk to rob the till" or "Plan a job at " .. best.name } or nil
	send_prompts()
end

set_interval(300, near_door)

on("tick", function()
	if not open and Input.watch() then send({ action = "input", pad = Input.pad }) end
	keys()
	if heat then
		if now() - heat.at > 0.5 then
			heat.at = now()
			if (try(wanted.get) or 0) >= heat.level then heat = nil else try(wanted.set, heat.level) end
		end
		if heat and now() > heat.till then heat = nil end
	end
	-- The player took the mouse back by force (Ctrl+Shift+F8).
	if open and not IsNuiFocused() then close() end
end)

on("resource_started", function()
	if type(SetNuiPersistent) == "function" then SetNuiPersistent(true) end
	net.emit("heist:ready")
end)

on("resource_stopping", function()
	close()
	Input.claim({})
	if type(wanted) == "table" then pcall(wanted.set_max, nil) end
	if own_look and type(skin) == "table" then pcall(skin.set, own_look.model, own_look.preset) end
end)

-- For qwerty-core: no new character in the middle of a job.
provide("busy", function() return hud.visible == true end)
-- So its page starts with the right button symbols.
provide("pad", function() return Input.pad end)
