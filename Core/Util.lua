-- Pure helpers (no game API calls) so they can be unit tested outside WoW.
local _, ns = ...

local Util = {}
ns.Util = Util

-- Fish names differ between sources ("Raw Plated Armorfish" vs "Plated
-- Armorfish"), so lookups use a normalized key.
function Util.Key(name)
	if not name then return nil end
	local key = name:lower():gsub("^%s+", ""):gsub("%s+$", "")
	key = key:gsub("^raw ", "")
	return key
end

function Util.ItemIDFromLink(link)
	if type(link) ~= "string" then return nil end
	local id = link:match("item:(%d+)")
	return id and tonumber(id) or nil
end

-- 75 -> "1:15", 3725 -> "1:02:05"
function Util.Clock(seconds)
	seconds = math.max(0, math.floor((seconds or 0) + 0.5))
	local h = math.floor(seconds / 3600)
	local m = math.floor((seconds % 3600) / 60)
	local s = seconds % 60
	if h > 0 then
		return ("%d:%02d:%02d"):format(h, m, s)
	end
	return ("%d:%02d"):format(m, s)
end

function Util.Color(hex, text)
	return "|cff" .. hex .. tostring(text) .. "|r"
end

Util.GREEN, Util.YELLOW, Util.ORANGE, Util.RED = "4cd964", "ffd54f", "ff9f43", "ff5c5c"
Util.GREY, Util.BLUE, Util.WHITE = "9aa5b1", "4fc3f7", "ffffff"

-- Color for a catch chance: green when nothing gets away, red when most do.
function Util.ChanceColor(chance)
	if not chance then return Util.GREY end
	if chance >= 100 then return Util.GREEN end
	if chance >= 60 then return Util.YELLOW end
	if chance > 0 then return Util.ORANGE end
	return Util.RED
end

-- Linear-interpolated percentile of an ascending array (p in 0..1).
function Util.Percentile(sorted, p)
	local n = #sorted
	if n == 0 then return nil end
	if n == 1 then return sorted[1] end
	local pos = 1 + (n - 1) * p
	local lo = math.floor(pos)
	local hi = math.min(n, lo + 1)
	return sorted[lo] + (sorted[hi] - sorted[lo]) * (pos - lo)
end

-- Copies keys from defaults that are missing in target (recursively).
function Util.MergeDefaults(target, defaults)
	for k, v in pairs(defaults) do
		if type(v) == "table" then
			if type(target[k]) ~= "table" then
				target[k] = {}
			end
			Util.MergeDefaults(target[k], v)
		elseif target[k] == nil then
			target[k] = v
		end
	end
	return target
end

-- Returns the keys of a count table sorted by count (highest first).
function Util.SortedByCount(counts)
	local keys = {}
	for k in pairs(counts) do
		keys[#keys + 1] = k
	end
	table.sort(keys, function(a, b)
		if counts[a] ~= counts[b] then
			return counts[a] > counts[b]
		end
		return tostring(a) < tostring(b)
	end)
	return keys
end

function Util.Plural(n, one, many)
	return ("%d %s"):format(n, n == 1 and one or (many or one .. "s"))
end

-- Turns a game format string ("Your skill in %s has increased to %d.") into a
-- Lua pattern that captures the values.
function Util.FormatToPattern(fmt)
	local pattern = fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
	pattern = pattern:gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)")
	return "^" .. pattern .. "$"
end

-- Splits text into lines of at most width characters, breaking at spaces.
function Util.Wrap(text, width)
	local lines, line = {}, ""
	for word in tostring(text):gmatch("%S+") do
		if line == "" then
			line = word
		elseif #line + 1 + #word <= width then
			line = line .. " " .. word
		else
			lines[#lines + 1] = line
			line = word
		end
	end
	if line ~= "" then
		lines[#lines + 1] = line
	end
	return lines
end
