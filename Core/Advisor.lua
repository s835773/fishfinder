-- Fishing math and recommendations. Pure logic over the data tables, so it
-- can be unit tested outside the game.
local _, ns = ...
local Util = ns.Util

local A = {}
ns.Advisor = A

-- Fish start biting this many skill points below a water's "noEscape" value.
A.BITE_RANGE = 95

-- Lowest skill that gets any bites in a water.
function A.MinSkill(noEscape)
	if not noEscape then return nil end
	return math.max(1, noEscape - A.BITE_RANGE)
end

-- Chance (0-100) that a bite is landed rather than getting away.
-- Classic rule the Forever guides use: skill - (noEscape - 95) + 5, capped at 100.
function A.CatchChance(skill, noEscape)
	if not skill or not noEscape then return nil end
	local base = noEscape - A.BITE_RANGE
	if skill < base then return 0 end
	return math.min(100, skill - base + 5)
end

function A.ResolveZone(zone)
	if not zone then return nil, nil end
	if ns.Zones[zone] then return zone, ns.Zones[zone] end
	local alias = ns.ZoneAliases[zone]
	if alias and ns.Zones[alias] then return alias, ns.Zones[alias] end
	return zone, nil
end

-- The data for where you're standing: zone table, the matching water (if
-- your subzone has its own entry) and the skill needed there.
function A.Lookup(zone, subzone)
	local _, z = A.ResolveZone(zone)
	if not z then return nil, nil, nil end
	local water
	if subzone and subzone ~= "" then
		for _, w in ipairs(z.waters) do
			if w.sub == subzone then
				water = w
				break
			end
		end
	end
	return z, water, (water and water.noEscape) or z.noEscape
end

-- Picks the lure for a skill gap. Prefers a lure in your bags that closes the
-- gap, then the cheapest one that would, then the strongest you can use.
-- Returns lure, closesGap, inBags.
function A.PickLure(gap, rank, owned)
	if not gap or gap <= 0 then return nil end
	rank = rank or 0
	owned = owned or {}
	local ownedFit, buyFit, strongest
	for _, lure in ipairs(ns.Lures) do
		if rank >= lure.minSkill then
			local have = (owned[lure.name] or 0) > 0
			if lure.bonus >= gap then
				if have and not ownedFit then ownedFit = lure end
				if not buyFit and not lure.unconfirmed then buyFit = lure end
			end
			if (have or not lure.unconfirmed) and (not strongest or lure.bonus > strongest.bonus
				or (lure.bonus == strongest.bonus and have)) then
				strongest = lure
			end
		end
	end
	if ownedFit then return ownedFit, true, true end
	if buyFit then return buyFit, true, (owned[buyFit.name] or 0) > 0 end
	if strongest then return strongest, false, (owned[strongest.name] or 0) > 0 end
	return nil
end

-- Advice for fishing a water.
-- p = { rank = base fishing rank, skill = effective skill right now (pole,
--       gear and active lure included), lureActive = bool,
--       lureBonus = active lure's bonus if known, owned = { [lureName] = count } }
-- status: "ok" nothing escapes, "lure" a lure would help (see .lure),
--         "short" nothing more to add, "unknown" no data for this water.
function A.Advise(p, noEscape)
	local r = { noEscape = noEscape, minSkill = A.MinSkill(noEscape), skill = p.skill }
	if not noEscape or not p.skill then
		r.status = "unknown"
		return r
	end
	r.chance = A.CatchChance(p.skill, noEscape)
	r.gap = noEscape - p.skill
	if r.gap <= 0 then
		r.status = "ok"
		return r
	end
	-- A new lure replaces the active one, so size it against skill without it.
	local bare = p.skill
	if p.lureActive then
		if not p.lureBonus then
			r.status = "short"
			return r
		end
		bare = p.skill - p.lureBonus
	end
	local lure, closes, inBags = A.PickLure(noEscape - bare, p.rank or bare, p.owned)
	if lure and (not p.lureActive or lure.bonus > p.lureBonus) then
		r.lure, r.closes, r.inBags = lure, closes, inBags
		r.chanceWithLure = A.CatchChance(bare + lure.bonus, noEscape)
		r.status = "lure"
	else
		r.status = "short"
	end
	return r
end

local fishIndex

-- Every catch in the data, keyed by Util.Key(name):
-- { key, name, places = { {zone, water, sub, noEscape, pct, flag} }, schools = {...} }
function A.FishIndex()
	if fishIndex then return fishIndex end
	fishIndex = {}
	local function entry(name)
		local key = Util.Key(name)
		local e = fishIndex[key]
		if not e then
			e = { key = key, name = name, places = {}, schools = {} }
			fishIndex[key] = e
		end
		return e
	end
	for zoneName, z in pairs(ns.Zones) do
		for _, w in ipairs(z.waters) do
			for _, f in ipairs(w.fish) do
				table.insert(entry(f[1]).places, {
					zone = zoneName, water = w.label, sub = w.sub,
					noEscape = w.noEscape or z.noEscape, pct = f[2], flag = f[3],
				})
			end
		end
	end
	for _, school in ipairs(ns.Schools) do
		if school.fish then
			table.insert(entry(school.fish).schools, school)
		end
	end
	for _, e in pairs(fishIndex) do
		table.sort(e.places, function(a, b)
			if (a.pct or 0) ~= (b.pct or 0) then return (a.pct or 0) > (b.pct or 0) end
			if (a.noEscape or 999) ~= (b.noEscape or 999) then return (a.noEscape or 999) < (b.noEscape or 999) end
			return a.zone < b.zone
		end)
	end
	return fishIndex
end

-- Orders a fish's places by how often you'd land it per cast there, counting
-- the best lure you could use. Returns { {place, advice, rate} } (rate in %).
function A.RankPlaces(entry, p)
	local out = {}
	for _, place in ipairs(entry.places) do
		local advice = A.Advise(p, place.noEscape)
		local chance = (advice.status == "lure" and advice.chanceWithLure) or advice.chance or 0
		out[#out + 1] = { place = place, advice = advice, rate = (place.pct or 5) * chance / 100 }
	end
	table.sort(out, function(a, b)
		if a.rate ~= b.rate then return a.rate > b.rate end
		if (a.place.noEscape or 999) ~= (b.place.noEscape or 999) then
			return (a.place.noEscape or 999) < (b.place.noEscape or 999)
		end
		return a.place.zone < b.place.zone
	end)
	return out
end

-- Your usual bite timing, from seconds-between-cast-and-click samples.
-- Returns early (10th percentile), typical (median), late (90th), count.
function A.BiteWindow(samples, minSamples)
	minSamples = minSamples or 5
	if not samples or #samples < minSamples then return nil end
	local sorted = {}
	for i = 1, #samples do
		sorted[i] = samples[i]
	end
	table.sort(sorted)
	return Util.Percentile(sorted, 0.1), Util.Percentile(sorted, 0.5), Util.Percentile(sorted, 0.9), #sorted
end

-- One-line advice, at most about 60 characters, e.g.
-- "Use Bright Baubles (+75): lands 100% of bites, now 45%".
-- "Use" = it's in your bags, "Get" = buy or make it.
function A.AdviceText(r)
	local C = Util.Color
	if r.status == "unknown" then
		return C(Util.GREY, "No guide data for this water yet")
	elseif r.status == "ok" then
		return C(Util.GREEN, "Nothing gets away here")
	elseif r.status == "lure" then
		local text = ("%s %s (+%d): lands %d%% of bites, now %d%%"):format(
			r.inBags and "Use" or "Get", r.lure.name, r.lure.bonus, r.chanceWithLure, r.chance)
		return C(r.inBags and Util.YELLOW or Util.ORANGE, text)
	end
	return C(Util.ORANGE, ("Need %d more skill (lands %d%% of bites)"):format(r.gap, r.chance or 0))
end

-- Where to get a lure, for tooltips: "Bright Baubles: fishing supply vendors".
function A.LureSourceText(lure)
	return ("%s: %s"):format(lure.name, (lure.source or "source unknown"):lower())
end
