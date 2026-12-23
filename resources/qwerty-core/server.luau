-- qwerty-core: edit the text below, then `restart qwerty-core` in the
-- server console. Players receive the new scripts without rejoining.

local SERVER_NAME = "Qwerty's FasterMP"
local RULES = {
	"1. Free roam only. Story mode joins are kicked.",
	"2. No cheating, exploits or god mode.",
	"3. Respect other players. Admin decision is final.",
}

-- Stock resources that only add menus and markers here. They are stopped when
-- the server starts; nothing is deleted. Take a name off this list to keep it,
-- or type `start peds` in the console to get it back until the next start.
-- peds: the F3 menu that gives anyone any car, character or weapon. Its key
-- opens the planning board instead.
local QUIET = { "peds", "anime", "crews", "events", "race", "sprint" }

set_timeout(3000, function()
	for _, name in ipairs(QUIET) do execute("stop " .. name) end
end)

-- The game asks once its scripts run: anything sent earlier would be lost.
net.limit("qwerty-core:ready", 4, 10000)
net.on("qwerty-core:ready", function(source)
	local p = player(source)
	if not p then return end
	-- Only new players are asked; the stock `save` resource brings the
	-- character of a returning player back.
	local chosen = p.key and store.get("chosen:" .. p.key)
	net.emit(source, "qwerty-core:welcome", { server = SERVER_NAME, name = p.name }, not chosen)
end)

net.limit("qwerty-core:chosen", 4, 10000)
net.on("qwerty-core:chosen", function(source)
	local p = player(source)
	if p and p.key then store.set("chosen:" .. p.key, true) end
end)

register_command("serverinfo", function(source)
	local text = SERVER_NAME .. ": free roam and heists. F3 or LB + D-pad left opens the planning board."
	if source == 0 then print(text) else notice(source, text) end
end, { help = "show server info" })

register_command("serverrules", function(source)
	for _, rule in ipairs(RULES) do
		if source == 0 then print(rule) else notice(source, rule) end
	end
end, { help = "show server rules" })
