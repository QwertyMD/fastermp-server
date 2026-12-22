-- Runs in every player's game: the welcome line and the character page.
-- Never put secrets in client scripts: every player receives a copy.

local PAGE_WAIT = 30 -- seconds for the page to be ready before giving up on it

local open = false
local ask_until = nil -- while set, the page opens as soon as it can

local function close()
	open = false
	SendNUIMessage({ action = "close" })
	SetNuiFocus(false, false)
end

local function become(number)
	local character = CHARACTERS[number]
	if not character then return false end
	skin.set(character.model)
	net.emit("qwerty-core:chosen")
	return true
end

local function hint()
	ui.notify("Choose a character any time: /character, or /character 1-" .. #CHARACTERS, 6000)
end

local function in_world()
	local m = me()
	local p = m and player(m.id)
	return p ~= nil and p.pos ~= nil and not teleport.busy()
end

local function try_open()
	if not ask_until or open or not in_world() then return end
	if IsNuiReady() and SetNuiFocus(true, true) then
		ask_until = nil
		open = true
		local list = {}
		for _, c in ipairs(CHARACTERS) do table.insert(list, { name = c.name, kind = c.kind }) end
		SendNUIMessage({ action = "open", player = me().name, characters = list })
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

net.on("qwerty-core:welcome", function(text, choose)
	ui.notify(text, 5000)
	if choose then ask() end
end)

RegisterNUICallback("choose", function(data, reply)
	local ok = open and type(data) == "table" and become(data.number)
	reply({ ok = ok == true })
	if ok then close() end
end)

RegisterNUICallback("close", function(_, reply)
	reply({ ok = true })
	close()
	hint()
end)

register_command("character", function(_, args)
	if not args[1] then return ask() end
	if not become(tonumber(args[1])) then
		for i, c in ipairs(CHARACTERS) do print(i .. ". " .. c.name .. " (" .. c.kind .. ")") end
		hint()
	end
end, { help = "choose your character", usage = "/character [number]" })

-- The player took the mouse back by force (Ctrl+Shift+F8): put the page away.
on("tick", function()
	if open and not IsNuiFocused() then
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
