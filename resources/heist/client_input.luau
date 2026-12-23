-- Keyboard and controller, the same two actions on both. On a controller they
-- are D-pad right and left: held alone, because LB and RB with the D-pad are
-- FasterMP's own shortcuts (LB + left opens the board, LB + right the chat).

Input = { pad = false } -- pad: the player's last input came from a controller

local KEYS = HEIST_CONFIG.keys
local PAD = HEIST_CONFIG.pad
local MOVES = { "w", "a", "s", "d", "space", "shift", "mouse1", "mouse2" }
local hidden = {}

local function pad()
	if type(input.pad) ~= "function" then return nil end
	local ok, state = pcall(input.pad)
	return ok and type(state) == "table" and state.connected and state or nil
end

function Input.down(action)
	if input.down(KEYS[action]) then return true end
	local p = pad()
	return p ~= nil and p[PAD[action]] == true and not p.lb and not p.rb
end

function Input.pressed(action)
	if input.pressed(KEYS[action]) then return true end
	if type(input.pad_pressed) ~= "function" then return false end
	local p = pad()
	return p ~= nil and not p.lb and not p.rb and input.pad_pressed(PAD[action]) == true
end

-- While a prompt shows, its D-pad button is ours and not the game's.
function Input.claim(actions)
	if type(input.hide_pad) ~= "function" then return end
	for action, button in pairs(PAD) do
		local on = actions[action] == true
		if (hidden[action] or false) ~= on then
			hidden[action] = on
			pcall(input.hide_pad, button, on)
		end
	end
end

-- Which one is in use, for the symbols on screen. True when it changed.
function Input.watch()
	local before, p = Input.pad, pad()
	if p then
		for _, name in ipairs({ "a", "b", "x", "y", "lb", "rb", "up", "down", "left", "right" }) do
			if p[name] then Input.pad = true end
		end
		for _, name in ipairs({ "lx", "ly", "rx", "ry", "lt", "rt" }) do
			if math.abs(p[name] or 0) > 0.5 then Input.pad = true end
		end
	elseif not input.overlay_busy() then
		Input.pad = false
	end
	for _, key in ipairs(MOVES) do
		local ok, down = pcall(input.down, key)
		if ok and down then Input.pad = false end
	end
	return Input.pad ~= before
end
