-- /heistadmin: walk to a spot, open the panel, press "Set here".

local function here(id)
	local p = player(id)
	if not p or not p.pos then return nil end
	return { x = p.pos.x, y = p.pos.y, z = p.pos.z, h = p.heading or 0 }
end

local function slug(name)
	return (string.gsub(string.gsub(string.lower(name), "[^%w]+", "-"), "^%-+", ""))
end

local function rows(kind, get)
	local out = {}
	for _, point in ipairs(HEIST_POINTS[kind]) do
		table.insert(out, { id = point.id, name = point.name, needed = point.needed == true, many = point.many, count = #get(point.id) })
	end
	return out
end

local function city_spots(id)
	local at = Places.city[id]
	if type(at) ~= "table" then return {} end
	if at.x then return { at } end
	return at
end

local function view(open)
	local list = {}
	for _, place in ipairs(Places.list) do
		local missing = Places.missing(place)
		table.insert(list, { id = place.id, name = place.name, kind = place.kind, missing = #missing, busy = Jobs.at(place) ~= nil,
			points = rows(place.kind, function(id) return Places.spots(place, id) end) })
	end
	return { list = list, city = rows("city", city_spots), open = open }
end

local function changed(place)
	Places.save()
	if place then
		if place.points.entrance then Places.new_day(place) end
		Jobs.refresh(place)
	end
	Heist.send_places()
end

local function set_point(points, info, at)
	if info.many then
		local list = points[info.id]
		if type(list) ~= "table" or list.x then list = {} end
		if #list >= info.many then return false end
		table.insert(list, at)
		points[info.id] = list
	else
		points[info.id] = at
	end
	return true
end

local OPS = {}

function OPS.create(id, data)
	local name = type(data.name) == "string" and string.match(data.name, "^%s*(.-)%s*$") or ""
	local key = slug(name)
	if #name < 2 or #name > 28 or key == "" then return "Use a name of 2 to 28 letters or digits." end
	if Places.find(key) then return "There is a place with that name." end
	if #Places.list >= 40 then return "40 places at most." end
	local at = here(id)
	if not at then return "Do this in the game, at the front door." end
	at.door = type(data.door) == "string" and data.door or nil
	local place = { id = key, name = name, kind = data.kind == "store" and "store" or "bank", ready_at = 0, points = { entrance = at } }
	table.insert(Places.list, place)
	changed(place)
	return nil, key
end

function OPS.set(id, data)
	local at = here(id)
	if not at then return "Do this in the game, at the spot." end
	if data.place == "city" then
		local info = Jobs.pick(HEIST_POINTS.city, data.point)
		if not info then return "No such spot." end
		if not set_point(Places.city, info, at) then return "That is all this one can have." end
		changed()
		return nil, "city"
	end
	local place = Places.find(data.place)
	local info = place and Jobs.pick(HEIST_POINTS[place.kind], data.point)
	if not info then return "No such spot." end
	if Jobs.at(place) then return "A crew is using this place right now." end
	if place.points.entrance and Geo.dist(at, place.points.entrance) > 120 and info.id ~= "entrance" then return "That is too far from the front door." end
	if (info.id == "back" or info.id == "entrance") and type(data.door) == "string" and string.find(data.door, "^%x+$") then at.door = data.door end
	Places.release(place)
	if not set_point(place.points, info, at) then return "That is all this one can have." end
	changed(place)
	return nil, place.id
end

function OPS.clear(_, data)
	if data.place == "city" then
		if not Jobs.pick(HEIST_POINTS.city, data.point) then return "No such spot." end
		Places.city[data.point] = data.point ~= "safehouse" and {} or nil
		changed()
		return nil, "city"
	end
	local place = Places.find(data.place)
	if not place or not Jobs.pick(HEIST_POINTS[place.kind], data.point) then return "No such spot." end
	if Jobs.at(place) then return "A crew is using this place right now." end
	if data.point == "entrance" then return "Set the front door somewhere else instead." end
	Places.release(place)
	place.points[data.point] = nil
	changed(place)
	return nil, place.id
end

function OPS.ready(_, data)
	local place = Places.find(data.place)
	if not place then return "No such place." end
	place.ready_at = 0
	changed(place)
	return nil, place.id
end

function OPS.delete(_, data)
	local place, i = Places.find(data.place)
	if not place then return "No such place." end
	if Jobs.at(place) then return "A crew is using this place right now." end
	Places.release(place)
	table.remove(Places.list, i)
	local scene = Places.scenes[place.id]
	Places.scenes[place.id] = nil
	for id in pairs(scene and scene.watchers or {}) do net.emit(id, "heist:scene", { people = {} }) end
	changed()
	return nil
end

net.limit("heist:admin", 20, 10000)
net.on("heist:admin", function(source, data)
	if not is_admin(source) or type(data) ~= "table" or not OPS[data.op] then return end
	local why, open = OPS[data.op](source, data)
	if why then return Jobs.say(source, why, "bad") end
	Jobs.say(source, "Saved.", "good")
	net.emit(source, "heist:editor", view(open))
end)

-- The same panel from the board, for an admin with a controller.
net.on("heist:mark", function(source)
	if is_admin(source) then net.emit(source, "heist:editor", view()) end
end)

register_command("heistadmin", function(source)
	if source == 0 then return print("Type /heistadmin in the game: it marks the spot you stand on.") end
	net.emit(source, "heist:editor", view())
end, { restricted = true, help = "Admin: mark banks, stores, prep spots and drop-offs" })
