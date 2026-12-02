-- Saved data: settings, the catch log and per-fish / per-zone statistics.
-- Shared by all characters on the account (SavedVariables: FishFinderDB).
local _, ns = ...
local Util = ns.Util

local DB = {}
ns.DB = DB

DB.MAX_LOG = 300
DB.MAX_BITES = 200

DB.DEFAULTS = {
	version = 1,
	welcomed = false,
	settings = {
		hudMode = "pole",         -- "always", "pole" (fishing pole equipped), "fishing", "hidden"
		hudLocked = true,         -- locked = click-through; /ff hud unlock to move it
		hudScale = 1,
		soundBoost = true,        -- louder splash while fishing
		muteMusic = true,
		muteAmbience = true,
		soundInBackground = false, -- hear the splash with the game in the background
		oneKey = true,            -- your cast key reels in while the bobber is out
		bobberIcon = true,        -- marker over the bobber
		lureReminder = true,
		catchPopups = true,
		lingerSeconds = 30,       -- fishing mode ends this long after your last cast
		showOtherCatches = false, -- junk, chests and potions in the Fish Guide
	},
	totals = { casts = 0, catches = 0, escapes = 0, early = 0 },
	fish = {},
	zones = {},
	bites = {},
	log = {},
	savedCVars = {}, -- secure CVars FishFinder changed and must put back
	tempCVars = {},  -- temporary CVar overlays to clear after a reload
}

function DB.Init()
	if type(FishFinderDB) ~= "table" then
		FishFinderDB = {}
	end
	Util.MergeDefaults(FishFinderDB, DB.DEFAULTS)
	ns.db = FishFinderDB
	return ns.db
end

local function newCounts()
	return { casts = 0, catches = 0, escapes = 0, fish = {} }
end

local function zoneRecord(zone, sub)
	local zones = ns.db.zones
	zone = zone or "Unknown"
	local z = zones[zone]
	if not z then
		z = newCounts()
		z.subs = {}
		zones[zone] = z
	end
	local s
	if sub and sub ~= "" and sub ~= zone then
		s = z.subs[sub]
		if not s then
			s = newCounts()
			z.subs[sub] = s
		end
	end
	return z, s
end

local function bump(field, zone, sub)
	local z, s = zoneRecord(zone, sub)
	ns.db.totals[field] = ns.db.totals[field] + 1
	z[field] = z[field] + 1
	if s then
		s[field] = s[field] + 1
	end
end

function DB.RecordCast(zone, sub)
	bump("casts", zone, sub)
end

function DB.RecordEscape(zone, sub)
	bump("escapes", zone, sub)
end

function DB.RecordEarly()
	ns.db.totals.early = ns.db.totals.early + 1
end

-- Seconds from cast to your click; feeds the HUD's bite window.
function DB.AddBite(seconds)
	if not seconds or seconds <= 0 or seconds > 60 then return end
	local bites = ns.db.bites
	bites[#bites + 1] = math.floor(seconds * 10 + 0.5) / 10
	while #bites > DB.MAX_BITES do
		table.remove(bites, 1)
	end
end

-- items: { { name, id, icon, quality, count } }
-- ctx:   { zone, sub, mapID, x, y (0-1), hour (server, 0-23), time }
function DB.RecordCatch(items, ctx)
	local db = ns.db
	local zoneName = ctx.zone or "Unknown"
	local z, s = zoneRecord(zoneName, ctx.sub)
	bump("catches", zoneName, ctx.sub)
	for _, item in ipairs(items) do
		local key = Util.Key(item.name)
		local count = item.count or 1
		local f = db.fish[key]
		if not f then
			f = { name = item.name, count = 0, catches = 0, zones = {}, subs = {}, spots = {}, hours = {}, first = ctx.time }
			db.fish[key] = f
		end
		f.name = item.name -- keep the client's spelling
		f.id = item.id or f.id
		f.icon = item.icon or f.icon
		f.quality = item.quality or f.quality
		f.count = f.count + count
		f.catches = f.catches + 1
		f.last = ctx.time
		f.zones[zoneName] = (f.zones[zoneName] or 0) + count
		if s then
			f.subs[zoneName] = f.subs[zoneName] or {}
			f.subs[zoneName][ctx.sub] = (f.subs[zoneName][ctx.sub] or 0) + count
		end
		if ctx.hour then
			f.hours[ctx.hour] = (f.hours[ctx.hour] or 0) + count
		end
		if ctx.mapID and ctx.x and ctx.y then
			local spots = f.spots[ctx.mapID]
			if not spots then
				spots = {}
				f.spots[ctx.mapID] = spots
			end
			local cell = ("%d,%d"):format(math.floor(ctx.x * 100 + 0.5), math.floor(ctx.y * 100 + 0.5))
			spots[cell] = (spots[cell] or 0) + count
		end
		z.fish[key] = (z.fish[key] or 0) + count
		if s then
			s.fish[key] = (s.fish[key] or 0) + count
		end
		db.log[#db.log + 1] = { t = ctx.time, key = key, n = count, zone = ctx.zone, sub = ctx.sub }
	end
	while #db.log > DB.MAX_LOG do
		table.remove(db.log, 1)
	end
end

-- Your best spots for a fish: { {mapID, x, y, count} } sorted by count.
function DB.TopSpots(key, limit)
	local f = ns.db.fish[key]
	local out = {}
	if not f then return out end
	for mapID, cells in pairs(f.spots) do
		for cell, count in pairs(cells) do
			local x, y = cell:match("^(%d+),(%d+)$")
			if x then
				out[#out + 1] = { mapID = mapID, x = tonumber(x), y = tonumber(y), count = count }
			end
		end
	end
	table.sort(out, function(a, b)
		if a.count ~= b.count then return a.count > b.count end
		if a.mapID ~= b.mapID then return a.mapID < b.mapID end
		return a.x * 1000 + a.y < b.x * 1000 + b.y
	end)
	while limit and #out > limit do
		table.remove(out)
	end
	return out
end

-- Share of catches in each part of the day (server time).
function DB.TimeOfDay(key)
	local f = ns.db.fish[key]
	if not f then return nil end
	local day, night = 0, 0
	for hour, count in pairs(f.hours) do
		if hour >= 6 and hour < 18 then
			day = day + count
		else
			night = night + count
		end
	end
	if day + night == 0 then return nil end
	return day, night
end

function DB.ResetStats()
	local db = ns.db
	db.totals = { casts = 0, catches = 0, escapes = 0, early = 0 }
	db.fish, db.zones, db.bites, db.log = {}, {}, {}, {}
end
