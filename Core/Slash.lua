-- Slash commands: /ff and /fishfinder
local _, ns = ...
local Util, A = ns.Util, ns.Advisor
local C = Util.Color

-- Finds a fish in the guide by full or partial name.
local function FindFish(query)
	local wanted = Util.Key(query)
	local index = A.FishIndex()
	if index[wanted] then return index[wanted] end
	local best
	for key, entry in pairs(index) do
		if key:find(wanted, 1, true) and (not best or #key < #best.key) then
			best = entry
		end
	end
	return best
end

local function Where(query)
	if query == "" then
		ns.Print("Usage: /ff where <fish name>")
		return
	end
	local entry = FindFish(query)
	if not entry then
		ns.Print("No fish matching \"%s\" in the guide.", query)
		return
	end
	ns.Print("Best places for %s:", C(Util.WHITE, entry.name))
	local ranked = A.RankPlaces(entry, ns.Player:AdviceInput())
	for i = 1, math.min(3, #ranked) do
		local item = ranked[i]
		local place = item.place
		local pct = place.pct and ("%d%%"):format(math.floor(place.pct + 0.5)) or "?"
		ns.Print("  %s - %s (%s)%s", place.zone, place.water, pct,
			ns.Player.rank and place.noEscape and (": " .. A.AdviceText(item.advice)) or "")
	end
	for _, school in ipairs(entry.schools) do
		ns.Print("  %s: %s", school.name, table.concat(school.zones, ", "))
	end
end

local HELP = {
	"/ff - open or close the FishFinder window",
	"/ff fish | zones | log | options - open a page",
	"/ff where <fish> - best places and lure for a fish",
	"/ff hud preview | lock | unlock | reset - the fishing HUD",
	"/ff session - start a new session",
	"/ff help - this list",
}

-- A one-time hello so new players know where to start.
ns:Listen("LOGIN", function()
	if ns.db.welcomed then return end
	ns.db.welcomed = true
	ns.Print("Type /ff to open FishFinder. The Overview page walks you through setting up one-key fishing.")
end)

SLASH_FISHFINDER1 = "/ff"
SLASH_FISHFINDER2 = "/fishfinder"
SlashCmdList.FISHFINDER = function(input)
	local cmd, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
	cmd = cmd:lower()
	local Main, HUD = ns.Main, ns.HUD
	if cmd == "" then
		Main:Toggle()
	elseif cmd == "fish" or cmd == "guide" then
		Main:Show("fish")
	elseif cmd == "zones" or cmd == "zone" then
		Main:Show("zones")
	elseif cmd == "log" then
		Main:Show("log")
	elseif cmd == "options" or cmd == "config" or cmd == "settings" then
		Main:Show("options")
	elseif cmd == "where" then
		Where(rest)
	elseif cmd == "session" then
		ns.Tracker:ResetSession()
		ns.Print("New session started.")
	elseif cmd == "hud" then
		rest = rest:lower()
		if rest == "lock" or rest == "unlock" then
			ns.db.settings.hudLocked = rest == "lock"
			HUD:ApplySettings()
			ns.Print("HUD %s.", rest == "lock" and "locked" or "unlocked: drag it to move")
		elseif rest == "reset" then
			HUD:ResetPosition()
			ns.Print("HUD moved back to its default spot.")
		else
			HUD:Preview()
		end
	else
		for _, line in ipairs(HELP) do
			ns.Print(line)
		end
	end
end
