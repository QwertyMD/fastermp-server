-- Heist settings. Loaded by both server.luau and client.luau.
-- Edit values, then `restart heist` in the server console.

HEIST_CONFIG = {
	max_crew = 4,

	-- Distances, metres
	entrance_radius = 4, -- press E this close to the entrance
	vault_radius = 7, -- stand this close to crack the vault and grab the loot
	escape_radius = 250, -- get this far from the bank

	-- Times, seconds
	crack_seconds = 30,
	loot_seconds = 20,
	vault_timeout_seconds = 300, -- the vault part must be done by then
	escape_timeout_seconds = 600,
	hide_seconds = 15, -- stay away from the bank this long to win
	cooldown_seconds = 600, -- before the same bank can be robbed again

	wanted_level = 3,
}
