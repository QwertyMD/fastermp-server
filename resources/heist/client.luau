-- heist client: bank markers, Press E prompts, objective HUD.
-- No gameplay decisions here; the server validates everything.

local CFG = HEIST_CONFIG
local banks = {}
local labels = {}

local function my_pos()
	local m = me()
	if not m then return nil end
	local p = player(m.id)
	return p and p.pos or nil
end

local function dist(a, b)
	if not a or not b then return math.huge end
	local dx, dy, dz = a.x - b.x, a.y - b.y, (a.z or 0) - (b.z or 0)
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function refresh_marks()
	if not map or not map.marks then return end
	local marks = {}
	for _, bank in ipairs(banks) do
		table.insert(marks, {
			x = bank.entrance.x,
			y = bank.entrance.y,
			z = bank.entrance.z,
			kind = "place",
			label = string.sub("Bank: " .. bank.name, 1, 32),
		})
	end
	pcall(map.marks, marks)
end

local function clear_labels()
	for id in pairs(labels) do
		pcall(label.clear, id)
		labels[id] = nil
	end
end

net.on("heist:banks", function(list)
	banks = type(list) == "table" and list or {}
	for _, bank in ipairs(banks) do bank.ready_at = now() + (bank.cooldown_left or 0) end
	refresh_marks()
end)

net.on("heist:hud", function(hud)
	if type(SendNUIMessage) == "function" then
		pcall(SendNUIMessage, { action = "hud", hud = hud })
	end
end)

on("resource_started", function()
	net.emit("heist:ask_banks")
end)

on("tick", function()
	local pos = my_pos()
	if not pos then return end
	local shown = {}
	for _, bank in ipairs(banks) do
		local entrance_id = "heist-entrance-" .. bank.id
		local vault_id = "heist-vault-" .. bank.id
		if dist(pos, bank.entrance) <= 25 then
			local text = now() < bank.ready_at and (bank.name .. " - just robbed")
				or ("Press E - Rob " .. bank.name)
			pcall(label.set, entrance_id, {
				x = bank.entrance.x, y = bank.entrance.y, z = bank.entrance.z,
				text = text, range = 25,
			})
			shown[entrance_id] = true
		end
		if dist(pos, bank.vault) <= 15 then
			pcall(label.set, vault_id, {
				x = bank.vault.x, y = bank.vault.y, z = bank.vault.z,
				text = "Vault - " .. bank.name, range = 15,
			})
			shown[vault_id] = true
		end
		if dist(pos, bank.entrance) <= CFG.entrance_radius and input.pressed("e") then
			net.emit("heist:interact")
		end
	end
	for id in pairs(labels) do
		if not shown[id] then pcall(label.clear, id) end
	end
	labels = shown
end)

on("resource_stopping", function()
	clear_labels()
	if map and map.marks then pcall(map.marks, nil) end
	if type(SendNUIMessage) == "function" then
		pcall(SendNUIMessage, { action = "hud", hud = { visible = false } })
	end
end)
