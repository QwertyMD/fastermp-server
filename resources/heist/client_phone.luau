-- "Crew": an app in the game's own phone. It borrows the Settings screen:
-- a title, one row for the board and a list of the banks and the crew.
-- Builds without the phone API just don't get the app; F3 does the same.

local SETTINGS = "a4feb6f7"
local TITLE, LINE, BOARD_ROW, LIST_ROW = "0C7108C0", "8C61189D", "BF03BCA5", "26806143"

Phone = { places = {}, status = "No job yet", open_board = nil, leave = nil }

local app, ready, rows = nil, false, {}

local function texts()
	if not app then return end
	pcall(phone.screen_texts, "crew", { [TITLE] = "Crew", [LINE] = Phone.status, [BOARD_ROW] = "Planning board", [LIST_ROW] = "Banks and crew" })
	rows = {}
	for _, place in ipairs(Phone.places) do
		if place.kind == "bank" and #rows < 9 then table.insert(rows, { place.name, function() Phone.open_board(place.id) end }) end
	end
	if #rows == 0 then table.insert(rows, { "No banks yet", function() end }) end
	table.insert(rows, { "Leave the crew", function() Phone.leave() end })
	local words = {}
	for i, row in ipairs(rows) do words[i] = row[1] end
	pcall(phone.screen_list, "crew", words)
end

function Phone.update(status)
	if status == Phone.status then return end
	Phone.status = status or Phone.status
	texts()
end
Phone.refresh = texts

local function start()
	if ready then return end
	if type(phone) ~= "table" or type(phone.available) ~= "function" then ready = true return end
	local ok, there = pcall(phone.available)
	if not ok or not there then return end
	ready = true
	local made, id = pcall(phone.app_add, "crew", "Crew", SETTINGS, SETTINGS)
	if not made or not id then return end
	app = id
	pcall(phone.capture, app)
	texts()
end

set_interval(300, function()
	start()
	if not app then return end
	local ok, events = pcall(phone.events)
	for _, e in ipairs(ok and events or {}) do
		if e.kind == "select" and e.app == app then
			if e.list then
				local row = rows[(e.index or 0) + 1]
				if row then row[2]() end
			elseif e.index == 0 then
				Phone.open_board()
			end
		end
	end
end)
