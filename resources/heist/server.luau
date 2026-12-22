-- heist: rob a bank with friends. No money, just the job.
-- Press E at a bank -> crack the vault -> grab the loot -> escape.
-- The server decides everything; the game only draws and sends "E" presses.

local CFG = HEIST_CONFIG

local banks = store.get("banks") or {}
local heist = nil -- one heist at a time
local story_since = {}
local last_tick = now()

local function save_banks()
	local ok, err = pcall(store.set, "banks", banks)
	if not ok then print("heist: could not save banks: " .. tostring(err)) end
end

local function slug(name)
	return (string.gsub(string.lower(name), "[^%w]+", "-"))
end

local function dist(a, b)
	if not a or not b then return math.huge end
	local dx, dy, dz = a.x - b.x, a.y - b.y, (a.z or 0) - (b.z or 0)
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function pos_of(id)
	local p = player(id)
	return p and p.pos or nil
end

local function find_bank(name)
	local id = slug(name)
	for i, bank in ipairs(banks) do
		if bank.id == id then return bank, i end
	end
	return nil
end

local function bank_at(pos)
	for _, bank in ipairs(banks) do
		if dist(pos, bank.entrance) <= CFG.entrance_radius + 2 then return bank end
	end
	return nil
end

local function cooldown_left(bank)
	return math.max(0, (bank.cooldown_until or 0) - os.time())
end

local function send_banks(id)
	local list = {}
	for _, bank in ipairs(banks) do
		table.insert(list, {
			id = bank.id,
			name = bank.name,
			entrance = bank.entrance,
			vault = bank.vault,
			cooldown_left = cooldown_left(bank),
		})
	end
	net.emit(id or -1, "heist:banks", list)
end

local function say(id, text)
	if id == 0 then print(text) else notice(id, text) end
end

local function say_all(text)
	for _, p in ipairs(players()) do notice(p.id, text) end
end

local function crew_say(text)
	for id in pairs(heist.crew) do say(id, text) end
end

local function crew_count()
	local n = 0
	for _ in pairs(heist.crew) do n = n + 1 end
	return n
end

local function set_wanted()
	for id in pairs(heist.crew) do pcall(wanted.set, id, CFG.wanted_level) end
end

local function push_hud()
	local names = {}
	for _, name in pairs(heist.crew) do table.insert(names, name) end
	table.sort(names)
	local hud = { visible = true, title = heist.bank.name, crew = table.concat(names, ", ") }
	if heist.phase == "crack" then
		hud.objective = "Crack the vault"
		hud.detail = "Stay at the vault. Leaving pauses it."
		hud.timer = math.ceil(CFG.crack_seconds - heist.progress)
	elseif heist.phase == "loot" then
		hud.objective = "Grab the loot"
		hud.detail = "Stay at the vault until the bags are full."
		hud.timer = math.ceil(CFG.loot_seconds - heist.progress)
	elseif heist.progress > 0 then
		hud.objective = "Lie low"
		hud.detail = "Stay away from the bank."
		hud.timer = math.ceil(CFG.hide_seconds - heist.progress)
	else
		hud.objective = "Escape"
		hud.detail = "Everyone: get " .. CFG.escape_radius .. " m from the bank."
		hud.timer = math.ceil(heist.ends_at - now())
	end
	for id in pairs(heist.crew) do net.emit(id, "heist:hud", hud) end
end

local function leave_heist(id)
	heist.crew[id] = nil
	pcall(wanted.clear, id)
	net.emit(id, "heist:hud", { visible = false })
end

local function end_heist(why_failed)
	local bank = heist.bank
	if why_failed then
		crew_say("Heist failed: " .. why_failed .. ".")
		say_all("The robbery at " .. bank.name .. " failed.")
	else
		crew_say("Heist complete. You got away!")
		say_all("The crew got away from " .. bank.name .. ".")
	end
	for id in pairs(heist.crew) do leave_heist(id) end
	heist = nil
	bank.cooldown_until = os.time() + CFG.cooldown_seconds
	save_banks()
	send_banks()
end

-- Died, busted, left: out of this heist for good.
local function knock_out(id, reason)
	if not heist or not heist.crew[id] then return end
	crew_say(heist.crew[id] .. " is out: " .. reason .. ".")
	leave_heist(id)
	heist.out[id] = true
	if crew_count() == 0 then end_heist("nobody is left") end
end

local function start_heist(id, bank)
	local left = cooldown_left(bank)
	if left > 0 then
		return say(id, bank.name .. " was just robbed. Try again in " .. math.ceil(left / 60) .. " min.")
	end
	heist = {
		bank = bank,
		phase = "crack",
		progress = 0,
		ends_at = now() + CFG.vault_timeout_seconds,
		crew = { [id] = player(id).name },
		out = {},
	}
	set_wanted()
	say_all("Robbery at " .. bank.name .. "! Press E at the entrance to join in.")
	push_hud()
end

local function join_heist(id)
	if heist.out[id] then return say(id, "You are out of this heist.") end
	if heist.phase == "escape" then return say(id, "Too late, the crew is already escaping.") end
	if crew_count() >= CFG.max_crew then return say(id, "The crew is full.") end
	heist.crew[id] = player(id).name
	pcall(wanted.set, id, CFG.wanted_level)
	crew_say(heist.crew[id] .. " joined the heist.")
	push_hud()
end

local function kick_story_players(t)
	for _, p in ipairs(players()) do
		if p.zone == 1 then
			story_since[p.id] = story_since[p.id] or t
			if t - story_since[p.id] > 10 then
				story_since[p.id] = nil
				kick(p.id, "Free roam only: rejoin in Free Roam, not Story Mode.")
			end
		else
			story_since[p.id] = nil
		end
	end
end

local function next_phase(phase, seconds)
	heist.phase = phase
	heist.progress = 0
	if seconds then heist.ends_at = now() + seconds end
	set_wanted()
end

set_interval(500, function()
	local t = now()
	local dt = math.min(2, math.max(0, t - last_tick))
	last_tick = t
	kick_story_players(t)
	if not heist then return end
	if t > heist.ends_at then return end_heist("too slow") end

	if heist.phase == "escape" then
		local away = true
		for id in pairs(heist.crew) do
			-- A position not known right now is not an escape.
			local pos = pos_of(id)
			if not pos or dist(pos, heist.bank.entrance) <= CFG.escape_radius then away = false end
		end
		heist.progress = away and heist.progress + dt or 0
		if heist.progress >= CFG.hide_seconds then return end_heist() end
	else
		for id in pairs(heist.crew) do
			if dist(pos_of(id), heist.bank.vault) <= CFG.vault_radius then
				heist.progress = heist.progress + dt
				break
			end
		end
		if heist.phase == "crack" and heist.progress >= CFG.crack_seconds then
			next_phase("loot")
			crew_say("The vault is open. Grab the loot.")
		elseif heist.phase == "loot" and heist.progress >= CFG.loot_seconds then
			next_phase("escape", CFG.escape_timeout_seconds)
			crew_say("Bags are full. Get out of here!")
		end
	end
	push_hud()
end)

net.limit("heist:interact", 4, 2000)
net.on("heist:interact", function(source)
	local bank = bank_at(pos_of(source))
	if not bank then return end
	if not heist then return start_heist(source, bank) end
	if heist.crew[source] then return end
	if heist.bank ~= bank then return say(source, "Another heist is running at " .. heist.bank.name .. ".") end
	join_heist(source)
end)

register_command("heist", function(source, args)
	if args[1] == "leave" then
		if not heist or not heist.crew[source] then return say(source, "You are not in a heist.") end
		return knock_out(source, "left the heist")
	end
	say(source, "Go to a bank on the map and press E at the entrance. Friends press E there to join. /heist leave to quit.")
	if #banks == 0 then say(source, "No banks yet. Admin: stand at a bank door and type /heistbank create <name>") end
	for _, bank in ipairs(banks) do
		local left = cooldown_left(bank)
		local state = heist and heist.bank == bank and "being robbed"
			or left > 0 and ("ready in " .. math.ceil(left / 60) .. " min")
			or "ready"
		say(source, bank.name .. ": " .. state)
	end
end, { help = "How to rob a bank, and which are ready", usage = "/heist [leave]" })

local BANK_USAGE = "/heistbank create <name> | entrance <name> | vault <name> | reset <name> | delete <name>"

register_command("heistbank", function(source, args)
	local verb = args[1] and string.lower(args[1])
	local name = table.concat(args, " ", 2)
	if name == "" then return say(source, BANK_USAGE) end
	local bank, index = find_bank(name)

	if verb == "create" then
		local pos = pos_of(source)
		if not pos then return say(source, "Do this in game, standing at the bank entrance.") end
		if bank then return say(source, "That bank already exists.") end
		if #name > 24 or not string.find(name, "%w") then return say(source, "Use a name of 1-24 letters or digits.") end
		table.insert(banks, {
			id = slug(name),
			name = name,
			entrance = { x = pos.x, y = pos.y, z = pos.z },
			vault = { x = pos.x, y = pos.y, z = pos.z },
		})
		say(source, name .. " created. Now stand at the vault or counter: /heistbank vault " .. name)
	elseif not bank then
		return say(source, "No bank called that. /heist lists them.")
	elseif verb == "entrance" or verb == "vault" then
		local pos = pos_of(source)
		if not pos then return say(source, "Do this in game, standing at the spot.") end
		bank[verb] = { x = pos.x, y = pos.y, z = pos.z }
		say(source, bank.name .. ": " .. verb .. " set here.")
	elseif verb == "reset" then
		bank.cooldown_until = 0
		say(source, bank.name .. " can be robbed again.")
	elseif verb == "delete" then
		if heist and heist.bank == bank then return say(source, "That bank is being robbed.") end
		table.remove(banks, index)
		say(source, bank.name .. " deleted.")
	else
		return say(source, BANK_USAGE)
	end
	save_banks()
	send_banks()
end, { restricted = true, help = "Admin: mark banks for heists", usage = BANK_USAGE })

net.limit("heist:ask_banks", 4, 10000)
net.on("heist:ask_banks", function(source)
	send_banks(source)
end)

net.on("sixm:mode", function(source, story)
	if story then kick(source, "Free roam only: rejoin in Free Roam, not Story Mode.") end
end)

on("player_left", function(p)
	story_since[p.id] = nil
	knock_out(p.id, "disconnected")
end)
on("player_died", function(p) knock_out(p.id, "died") end)
on("player_busted", function(p) knock_out(p.id, "busted") end)

-- The crew can't hurt each other.
on("impact", function(from, hit)
	local target = hit and hit.target and hit.target.player
	if heist and target and target ~= from and heist.crew[from] and heist.crew[target] then return false end
end)

on("resource_stopping", function()
	if heist then
		for id in pairs(heist.crew) do pcall(wanted.clear, id) end
	end
end)

print("heist: loaded, " .. #banks .. " bank(s) marked.")
