-- Every player carries one pistol. It comes back after a death or a change of
-- character, and gets a new box of rounds when it runs dry.

local PISTOL = "362c337e" -- FasterMP's tested pistol
local ROUNDS = 60

local pending = false

local function step(key, way)
	pending = weapon_step(key, way) == "waiting"
	if not pending then pcall(ammo.fill, ROUNDS, PISTOL) end
end

set_interval(2000, function()
	if pending then return end
	local carried = weapon.carried()
	if not carried then return end -- not in the world yet
	for _, hash in ipairs(carried) do
		if hash == PISTOL then
			if ammo.count(PISTOL) == 0 then pcall(ammo.fill, ROUNDS, PISTOL) end
			return
		end
	end
	step(PISTOL, "give") -- refused while dead or in a car: tried again
end)

on("tick", function()
	if pending then step(nil) end
end)
