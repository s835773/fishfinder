-- The pages of the FishFinder window: Overview, Fish Guide, Zones, Catch Log
-- and Options.
local _, ns = ...
local Util, UI, A = ns.Util, ns.UI, ns.Advisor
local C = Util.Color
local Main = ns.Main

local function FishIcon(key)
	local f = ns.db.fish[key]
	if f then
		return f.icon or UI.ItemIcon(f.id, UI.FISH_ICON)
	end
	return UI.FISH_ICON
end

-- Junk, chests and potions (and anything grey) count as "other catches".
local function IsOther(key)
	if ns.NotFish[key] then return true end
	local f = ns.db.fish[key]
	return f ~= nil and f.quality == 0
end

local function PctText(pct)
	if not pct then return C(Util.GREY, "?") end
	if pct < 1 then return ("%.1f%%"):format(pct) end
	return ("%d%%"):format(math.floor(pct + 0.5))
end

local function FishName(key)
	local f = ns.db.fish[key]
	local e = A.FishIndex()[key]
	return (f and f.name) or (e and e.name) or key
end

local function SchoolsIn(zoneName)
	local names = {}
	for _, school in ipairs(ns.Schools) do
		for _, z in ipairs(school.zones) do
			if z == zoneName then
				names[#names + 1] = school.name
				break
			end
		end
	end
	return names
end

-- " (quest)" / " (seasonal)" after a fish name, unless the water's label
-- already says it ("Verdantis River (Artisan quest)").
local function FishFlag(flag, label)
	if flag == "quest" and not (label and label:find("quest")) then return C(Util.GREY, " (quest)") end
	if flag == "season" then return C(Util.GREY, " (seasonal)") end
	return ""
end

-- Opens the game's key bindings at FishFinder's section.
local function OpenKeybindings()
	if InCombatLockdown() then
		ns.Print("Key bindings can't be opened in combat.")
		return
	end
	if Settings and Settings.OpenToCategory and Settings.KEYBINDINGS_CATEGORY_ID then
		if Main.frame then Main.frame:Hide() end
		-- The second argument scrolls to FishFinder's section.
		Settings.OpenToCategory(Settings.KEYBINDINGS_CATEGORY_ID, BINDING_HEADER_FISHFINDER)
	else
		ns.Print("Open Options > Keybindings > AddOns > FishFinder.")
	end
end

-- Steps still missing for one-key fishing, as list rows.
local function SetupSteps()
	local steps = {}
	if not ns.FishingMode.BindingKeys() then
		steps[#steps + 1] = { text = C(Util.YELLOW, "Bind a cast key: Keybindings > AddOns > FishFinder (click here)"), onClick = OpenKeybindings }
	end
	if ns.db.settings.oneKey and not ns.FishingMode.InteractKeyOn() then
		steps[#steps + 1] = { text = C(Util.YELLOW, "Tick Options > Gameplay > Controls > Enable Interact Key, so the same key reels in") }
	end
	return steps
end

-- One-line hover help for a lure suggestion: where to get it.
local function LureTooltip(advice)
	if advice.status ~= "lure" then return nil end
	return function(tip)
		tip:SetText(("%s (+%d fishing)"):format(advice.lure.name, advice.lure.bonus), 1, 1, 1)
		tip:AddLine(advice.inBags and "In your bags. The HUD's lure button puts it on your pole."
			or ("Get it from: " .. (advice.lure.source or "unknown")), nil, nil, nil, true)
	end
end

local function FullPageList(frame)
	local list = UI.List(frame)
	list:SetPoint("TOPLEFT", 0, 0)
	list:SetPoint("BOTTOMRIGHT", -18, 0)
	return list
end

-- Adds a zone's guide data (each water and its fish) to rows. width is the
-- wrap width in characters for the pane (about 5.5 px per character).
local function AddWaters(rows, zoneName, zoneData, currentWater, width)
	if zoneData.note then
		rows:Wrap(zoneData.note, width, { indent = 4 })
	end
	for _, water in ipairs(zoneData.waters) do
		local here = currentWater == water
		local noEscape = water.noEscape or zoneData.noEscape
		rows:Add(C(here and Util.YELLOW or Util.BLUE, water.label .. (here and "  (you are here)" or "")),
			noEscape and C(Util.GREY, ("no escapes at %d"):format(noEscape)) or nil, { indent = 4 })
		for _, fish in ipairs(water.fish) do
			local key = Util.Key(fish[1])
			local mine = ns.db.fish[key]
			rows:Add(fish[1] .. FishFlag(fish[3], water.label), (mine and C(Util.GREEN, mine.count .. " caught   ") or "") .. PctText(fish[2]), {
				icon = FishIcon(key), indent = 16,
				onClick = function() Main.pages.fish:Select(key) end,
				tooltip = function(tip)
					tip:SetText(fish[1], 1, 1, 1)
					tip:AddLine(("About %s of catches in this water. Click for the full guide."):format(PctText(fish[2])), nil, nil, nil, true)
				end,
			})
		end
	end
	local schools = SchoolsIn(zoneName)
	if #schools > 0 then
		rows:Wrap("Schools here: " .. table.concat(schools, ", "), width, { indent = 4 })
	end
end

---------------------------------------------------------------------------
-- Overview
---------------------------------------------------------------------------
local Overview = {}

function Overview:Build(frame)
	self.list = FullPageList(frame)
end

function Overview:Refresh()
	local P, db = ns.Player, ns.db
	local rows = UI.Rows()
	local steps = SetupSteps()
	if #steps > 0 or db.totals.casts == 0 then
		rows:Header("Get started")
		for i, step in ipairs(steps) do
			rows:Add(("%d. %s"):format(i, step.text), nil, { indent = 4, onClick = step.onClick })
		end
		rows:Add(("%d. Equip a fishing pole, press your key to cast, and press it again when the bobber splashes."):format(#steps + 1), nil, { indent = 4 })
		rows:Add(("%d. Watch the HUD: the bar glows when your fish usually bite. /ff hud preview shows it."):format(#steps + 2), nil, { indent = 4 })
	end

	local zone = P.zone or "Unknown"
	local where = (P.sub and P.sub ~= "" and P.sub ~= zone) and (zone .. " - " .. P.sub) or zone
	rows:Header("Right here", where)

	local advice = P:Advice()
	if not P.rank then
		rows:Add(C(Util.ORANGE, "You haven't learned Fishing yet. Any fishing trainer can teach you."))
	else
		local skill, lureBonus, lureActive = P:Skill()
		local parts = { ("rank %d/%d"):format(P.rank, P.maxRank or P.rank) }
		if (P.baseModifier or 0) > 0 then
			parts[#parts + 1] = ("+%d pole and gear"):format(P.baseModifier)
		end
		if lureActive then
			parts[#parts + 1] = lureBonus and ("+%d lure"):format(lureBonus) or "lure on"
		end
		rows:Add("Your fishing skill: " .. C(Util.WHITE, skill), table.concat(parts, ", "))
		if advice.noEscape then
			rows:Add(("This water: fish bite from %d, nothing gets away at %d"):format(advice.minSkill, advice.noEscape),
				C(Util.ChanceColor(advice.chance), advice.chance .. "% of bites landed"))
		end
		rows:Add(A.AdviceText(advice), nil, { tooltip = LureTooltip(advice) })
		if advice.status == "lure" and not advice.inBags then
			rows:Add(C(Util.GREY, "Where to get it: " .. (advice.lure.source or "unknown")), nil, { indent = 12 })
		end
		if not P.poleEquipped then
			rows:Add(C(Util.GREY, "Equip a fishing pole to fish and to see your lure."))
		end
	end

	local zoneName, zoneData = A.ResolveZone(P.zone)
	if zoneData then
		AddWaters(rows, zoneName, zoneData, advice.water, 120)
	elseif P.zone then
		rows:Add(C(Util.GREY, "No guide data for this zone. Your catches here are still recorded."))
	end

	local record = db.zones[zone]
	if record and record.casts > 0 then
		rows:Header("Your record in " .. zone, ("%d casts, %d catches, %d got away"):format(record.casts, record.catches, record.escapes))
		for i, key in ipairs(Util.SortedByCount(record.fish)) do
			if i > 8 then break end
			rows:Add(FishName(key), record.fish[key], { icon = FishIcon(key), indent = 4, onClick = function() Main.pages.fish:Select(key) end })
		end
	end

	local s = ns.Tracker.session
	rows:Header("This session", s and ("%s, %d casts"):format(Util.Clock(time() - s.start), s.casts) or C(Util.GREY, "not started"))
	if s then
		local hours = math.max((time() - s.start) / 3600, 1 / 60)
		rows:Add(("%d caught, %d got away, %d clicked too early"):format(s.catches, s.escapes, s.early),
			("%d per hour"):format(math.floor(s.catches / hours + 0.5)))
		for _, key in ipairs(Util.SortedByCount(s.fish)) do
			rows:Add(FishName(key), s.fish[key], { icon = FishIcon(key), indent = 4 })
		end
	end

	local t = db.totals
	rows:Header("All time", ("%d casts, %d catches"):format(t.casts, t.catches))
	if t.casts > 0 then
		rows:Add(("%d got away, %d clicked too early"):format(t.escapes, t.early))
	end
	local early, typical, late, n = A.BiteWindow(db.bites)
	if early then
		rows:Add(("Your bite window: %.0f-%.0f seconds after casting (typically %.0f), from %d casts"):format(early, late, typical, n))
	else
		rows:Add(C(Util.GREY, "Bite window: after a few catches FishFinder learns when your fish usually bite."))
	end
	local counts = {}
	for key, f in pairs(db.fish) do
		counts[key] = f.count
	end
	for i, key in ipairs(Util.SortedByCount(counts)) do
		if i > 10 then break end
		rows:Add(FishName(key), counts[key], { icon = FishIcon(key), indent = 4, onClick = function() Main.pages.fish:Select(key) end })
	end
	self.list:SetRows(rows, true)
end

---------------------------------------------------------------------------
-- Fish Guide
---------------------------------------------------------------------------
local Fish = {}

function Fish:Build(frame)
	local search = CreateFrame("EditBox", nil, frame, "SearchBoxTemplate")
	search:SetSize(200, 20)
	search:SetPoint("TOPLEFT", 6, -2)
	search:HookScript("OnTextChanged", function(box)
		Fish.filter = box:GetText():lower()
		Fish:Refresh()
	end)
	local other = UI.Check(frame, "Junk and other", "Also list chests, junk and potions you can fish up.",
		function() return ns.db.settings.showOtherCatches end,
		function(value)
			ns.db.settings.showOtherCatches = value
			Fish:Refresh()
		end)
	other:SetPoint("TOPLEFT", 214, 0)

	self.list = UI.List(frame)
	self.list:SetPoint("TOPLEFT", 0, -28)
	self.list:SetPoint("BOTTOMLEFT", 0, 0)
	self.list:SetWidth(300)
	self.detail = UI.List(frame)
	self.detail:SetPoint("TOPLEFT", self.list, "TOPRIGHT", 26, 0)
	self.detail:SetPoint("BOTTOMRIGHT", -18, 0)
end

function Fish:Keys()
	local keys, seen = {}, {}
	for key in pairs(A.FishIndex()) do
		seen[key] = true
		keys[#keys + 1] = key
	end
	for key in pairs(ns.db.fish) do
		if not seen[key] then
			keys[#keys + 1] = key
		end
	end
	table.sort(keys)
	return keys
end

function Fish:Select(key)
	self.selected = key
	if Main.current == "fish" and Main.frame and Main.frame:IsShown() then
		self:Refresh()
	else
		Main:Show("fish")
	end
end

function Fish:Refresh()
	local showOther, filter = ns.db.settings.showOtherCatches, self.filter
	local rows = UI.Rows()
	local first
	for _, key in ipairs(self:Keys()) do
		local name = FishName(key)
		local match = not filter or filter == "" or name:lower():find(filter, 1, true)
		if match and (showOther or not IsOther(key)) then
			first = first or key
			local mine = ns.db.fish[key]
			rows:Add(name, mine and tostring(mine.count) or C(Util.GREY, "-"), {
				icon = FishIcon(key), selected = key == self.selected,
				onClick = function() Fish:Select(key) end,
			})
		end
	end
	if #rows == 0 then
		rows:Add(C(Util.GREY, "No fish match."))
	end
	self.selected = self.selected or first
	self.list:SetRows(rows, true)
	self:RefreshDetail()
end

function Fish:RefreshDetail()
	local key = self.selected
	local rows = UI.Rows()
	if not key then
		rows:Add(C(Util.GREY, "Pick a fish on the left."))
		self.detail:SetRows(rows)
		return
	end
	local name = FishName(key)
	local entry = A.FishIndex()[key]
	local mine = ns.db.fish[key]
	local P = ns.Player

	rows:Add(name, nil, { header = true, icon = FishIcon(key) })
	local note = ns.FishNotes[name] or (entry and ns.FishNotes[entry.name])
	if note then
		rows:Wrap(note, 70, { indent = 4 })
	end
	if mine then
		rows:Add(("You've caught %d"):format(mine.count),
			mine.last and C(Util.GREY, "last " .. date("%b %d", mine.last)) or nil, { indent = 4 })
	else
		rows:Add(C(Util.GREY, "You haven't caught this yet."), nil, { indent = 4 })
	end

	if entry and #entry.places > 0 then
		rows:Header("Best places and lure for you", C(Util.GREY, "share · no escapes at"))
		local ranked = A.RankPlaces(entry, P:AdviceInput())
		for i, item in ipairs(ranked) do
			if i > 8 then
				rows:Add(C(Util.GREY, ("...and %d more"):format(#ranked - 8)), nil, { indent = 4 })
				break
			end
			local place = item.place
			rows:Add(place.zone .. C(Util.GREY, " - " .. place.water) .. FishFlag(place.flag, place.water),
				PctText(place.pct) .. (place.noEscape and C(Util.GREY, (" · %d"):format(place.noEscape)) or ""), {
					indent = 4,
					tooltip = function(tip)
						tip:SetText(place.zone .. " - " .. place.water, 1, 1, 1)
						tip:AddLine(("%s of catches in this water are %s. Nothing gets away at %s skill."):format(
							PctText(place.pct), name, place.noEscape or "?"), nil, nil, nil, true)
					end,
				})
			if P.rank and place.noEscape then
				rows:Add(A.AdviceText(item.advice), nil, { indent = 18, tooltip = LureTooltip(item.advice) })
			end
		end
	end

	if entry and #entry.schools > 0 then
		rows:Header("Schools: fish the pool itself")
		for _, school in ipairs(entry.schools) do
			rows:Add(("%s (%d%% of catches)"):format(school.name, school.pct), nil, { indent = 4 })
			rows:Wrap(table.concat(school.zones, ", "), 64, { indent = 18 })
		end
	end
	if not entry then
		rows:Add(C(Util.GREY, "Not in the guide data. Everything below comes from your own catches."), nil, { indent = 4 })
	end

	if mine then
		rows:Header("Where you've caught it")
		for _, zone in ipairs(Util.SortedByCount(mine.zones)) do
			rows:Add(zone, mine.zones[zone], { indent = 4 })
			local subs = mine.subs[zone]
			if subs then
				for _, sub in ipairs(Util.SortedByCount(subs)) do
					rows:Add(C(Util.GREY, sub), subs[sub], { indent = 18 })
				end
			end
		end
		local spots = ns.DB.TopSpots(key, 6)
		if #spots > 0 then
			rows:Header("Your best spots", C(Util.GREY, "click for a map pin"))
			for _, spot in ipairs(spots) do
				rows:Add(("%s  %d, %d"):format(UI.MapName(spot.mapID), spot.x, spot.y), spot.count, {
					indent = 4,
					onClick = function() UI.SetWaypoint(spot.mapID, spot.x, spot.y, name) end,
					tooltip = function(tip) tip:SetText("Click to set a map pin here", 1, 1, 1) end,
				})
			end
		end
		local day, night = ns.DB.TimeOfDay(key)
		if day and day + night >= 10 then
			local total = day + night
			rows:Add(("Your catches by server time: %d%% day (6:00-18:00), %d%% night"):format(
				math.floor(day / total * 100 + 0.5), math.floor(night / total * 100 + 0.5)), nil, { indent = 4 })
		end
	end
	self.detail:SetRows(rows)
end

---------------------------------------------------------------------------
-- Zones
---------------------------------------------------------------------------
local Zones = {}

function Zones:Build(frame)
	self.list = UI.List(frame)
	self.list:SetPoint("TOPLEFT", 0, 0)
	self.list:SetPoint("BOTTOMLEFT", 0, 0)
	self.list:SetWidth(300)
	self.detail = UI.List(frame)
	self.detail:SetPoint("TOPLEFT", self.list, "TOPRIGHT", 26, 0)
	self.detail:SetPoint("BOTTOMRIGHT", -18, 0)
end

function Zones:Select(name)
	self.selected = name
	self:Refresh()
end

function Zones:Refresh()
	local groups, tiers = {}, {}
	for name, z in pairs(ns.Zones) do
		local tier = z.noEscape or 0
		if not groups[tier] then
			groups[tier] = {}
			tiers[#tiers + 1] = tier
		end
		table.insert(groups[tier], name)
	end
	table.sort(tiers, function(a, b)
		if a == 0 or b == 0 then return b == 0 and a ~= 0 end
		return a < b
	end)

	self.selected = self.selected or (A.ResolveZone(ns.Player.zone))
	local input = ns.Player:AdviceInput()
	local rows = UI.Rows()
	local function AddZone(name, noEscape)
		local record = ns.db.zones[name]
		local right = (record and record.catches > 0) and C(Util.GREY, record.catches .. " caught  ") or ""
		local advice = noEscape and input.skill and A.Advise(input, noEscape)
		if advice and advice.chance then
			right = right .. C(Util.ChanceColor(advice.chance), advice.chance .. "%")
		end
		rows:Add(name, right, { indent = 4, selected = name == self.selected, onClick = function() Zones:Select(name) end })
	end
	for _, tier in ipairs(tiers) do
		if tier > 0 then
			rows:Header(("Bites from %d, no escapes at %d"):format(A.MinSkill(tier), tier))
		else
			rows:Header("New in Forever")
		end
		table.sort(groups[tier])
		for _, name in ipairs(groups[tier]) do
			AddZone(name, tier > 0 and tier or nil)
		end
	end
	local extra = {}
	for name in pairs(ns.db.zones) do
		local _, z = A.ResolveZone(name)
		if not z then extra[#extra + 1] = name end
	end
	if #extra > 0 then
		table.sort(extra)
		rows:Header("Other places you've fished")
		for _, name in ipairs(extra) do
			AddZone(name, nil)
		end
	end
	self.list:SetRows(rows, true)
	self:RefreshDetail()
end

function Zones:RefreshDetail()
	local name = self.selected
	local rows = UI.Rows()
	if not name then
		rows:Add(C(Util.GREY, "Pick a zone on the left."))
		self.detail:SetRows(rows)
		return
	end
	local zoneName, z = A.ResolveZone(name)
	rows:Add(zoneName, nil, { header = true })
	if z and z.noEscape then
		rows:Add(("Fish bite from %d skill; nothing gets away at %d."):format(A.MinSkill(z.noEscape), z.noEscape), nil, { indent = 4 })
		if ns.Player.rank then
			rows:Add(A.AdviceText(A.Advise(ns.Player:AdviceInput(), z.noEscape)), nil, { indent = 4 })
		end
	end
	if z then
		AddWaters(rows, zoneName, z, nil, 66)
	end

	local record = ns.db.zones[zoneName]
	if record and record.casts > 0 then
		rows:Header("Your record here", ("%d casts"):format(record.casts))
		rows:Add(("%d catches, %d got away"):format(record.catches, record.escapes),
			("%d%% landed"):format(math.floor(record.catches / record.casts * 100 + 0.5)), { indent = 4 })
		for i, key in ipairs(Util.SortedByCount(record.fish)) do
			if i > 10 then break end
			rows:Add(FishName(key), record.fish[key], { icon = FishIcon(key), indent = 4, onClick = function() Main.pages.fish:Select(key) end })
		end
		local subNames = {}
		for sub in pairs(record.subs or {}) do
			subNames[#subNames + 1] = sub
		end
		table.sort(subNames)
		if #subNames > 0 then
			rows:Header("Spots in this zone you've fished")
			for _, sub in ipairs(subNames) do
				local r = record.subs[sub]
				rows:Add(sub, ("%d caught, %d got away"):format(r.catches, r.escapes), { indent = 4 })
			end
		end
	elseif not z then
		rows:Add(C(Util.GREY, "No data yet."), nil, { indent = 4 })
	end
	self.detail:SetRows(rows)
end

---------------------------------------------------------------------------
-- Catch Log
---------------------------------------------------------------------------
local Log = {}

function Log:Build(frame)
	self.list = FullPageList(frame)
end

function Log:Refresh()
	local rows = UI.Rows()
	local log = ns.db.log
	if #log == 0 then
		rows:Add(C(Util.GREY, "Nothing caught yet. Go fishing!"))
	end
	for i = #log, 1, -1 do
		local e = log[i]
		local f = ns.db.fish[e.key]
		local where = e.zone or "?"
		if e.sub and e.sub ~= "" and e.sub ~= e.zone then
			where = where .. " - " .. e.sub
		end
		rows:Add(("%s%s|r%s"):format(UI.QualityPrefix(f and f.quality), f and f.name or e.key, e.n > 1 and (" x" .. e.n) or ""),
			C(Util.GREY, where .. "    " .. date("%b %d %H:%M", e.t)), {
				icon = FishIcon(e.key),
				onClick = function() Main.pages.fish:Select(e.key) end,
			})
	end
	self.list:SetRows(rows, true)
end

---------------------------------------------------------------------------
-- Options
---------------------------------------------------------------------------
local Options = {}

local HUD_MODES = { "pole", "fishing", "always", "hidden" }
local HUD_MODE_TEXT = {
	pole = "When a fishing pole is equipped",
	fishing = "Only while fishing",
	always = "Always",
	hidden = "Never",
}

StaticPopupDialogs["FISHFINDER_RESET"] = {
	text = "Delete all FishFinder statistics and the catch log? Your settings are kept.",
	button1 = YES,
	button2 = NO,
	OnAccept = function()
		ns.DB.ResetStats()
		ns.Tracker:ResetSession()
		if ns.HUD.frame then ns.HUD:ShowIdleBar() end
		Main:Refresh()
		ns.Print("Statistics reset.")
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
}

function Options:Build(frame)
	self.checks = {}
	local function Title(text, x, y)
		local fs = UI.Font(frame, "GameFontNormalLarge", "LEFT")
		fs:SetPoint("TOPLEFT", x, y)
		fs:SetText(text)
	end
	local function Check(x, y, label, tip, key, after)
		local c = UI.Check(frame, label, tip,
			function() return ns.db.settings[key] end,
			function(value)
				ns.db.settings[key] = value
				if after then after(value) end
			end)
		c:SetPoint("TOPLEFT", x, y)
		self.checks[#self.checks + 1] = c
		return c
	end
	local function RefreshMode() ns.FishingMode:Refresh() end

	-- HUD
	Title("Fishing HUD", 8, -6)
	local modeLabel = UI.Font(frame, "GameFontHighlight", "LEFT")
	modeLabel:SetPoint("TOPLEFT", 12, -38)
	modeLabel:SetText("Show it:")
	self.modeButton = UI.Button(frame, "", 240, function()
		local s = ns.db.settings
		local nextIndex = 1
		for i, mode in ipairs(HUD_MODES) do
			if mode == s.hudMode then nextIndex = i % #HUD_MODES + 1 end
		end
		s.hudMode = HUD_MODES[nextIndex]
		ns.HUD:UpdateVisibility()
		Options:Refresh()
	end)
	self.modeButton:SetPoint("LEFT", modeLabel, "RIGHT", 10, 0)
	self.modeButton:SetScript("OnEnter", function(button)
		UI.ShowTooltip(button, "When to show the HUD", "Click to switch between: when a fishing pole is equipped, only while fishing, always, never.")
	end)
	self.modeButton:SetScript("OnLeave", GameTooltip_Hide)

	Check(8, -62, "Lock in place (clicks pass through it)", "Untick, then drag the HUD to move it. Use Preview to see it.", "hudLocked",
		function() ns.HUD:ApplySettings() end)

	self.scaleText = UI.Font(frame, "GameFontHighlight", "LEFT")
	self.scaleText:SetPoint("TOPLEFT", 12, -100)
	local function Scale(delta)
		local s = ns.db.settings
		s.hudScale = math.max(0.6, math.min(2, math.floor((s.hudScale + delta) * 10 + 0.5) / 10))
		ns.HUD:ApplySettings()
		Options:Refresh()
	end
	local smaller = UI.Button(frame, "-", 30, function() Scale(-0.1) end)
	smaller:SetPoint("TOPLEFT", 110, -96)
	local bigger = UI.Button(frame, "+", 30, function() Scale(0.1) end)
	bigger:SetPoint("LEFT", smaller, "RIGHT", 4, 0)

	local preview = UI.Button(frame, "Preview", 110, function() ns.HUD:Preview() end)
	preview:SetPoint("TOPLEFT", 12, -130)
	local reset = UI.Button(frame, "Reset position", 130, function()
		ns.HUD:ResetPosition()
		ns.HUD:Preview()
	end)
	reset:SetPoint("LEFT", preview, "RIGHT", 8, 0)

	Check(8, -166, "Pop-ups for catches, fish that got away and skill-ups", nil, "catchPopups")
	Check(8, -192, "Warn me when my lure runs out", nil, "lureReminder")

	-- Fishing mode
	Title("While you fish", 400, -6)
	Check(396, -34, "Make the splash easy to hear",
		"Turns sound effects up to 100% while you fish, so you hear the splash. Everything goes back to normal when you stop. If you've turned all game sound off, it stays off.",
		"soundBoost", RefreshMode)
	Check(420, -60, "Turn off music", nil, "muteMusic", RefreshMode)
	Check(420, -86, "Turn off ambient sounds", nil, "muteAmbience", RefreshMode)
	Check(420, -112, "Keep sound on with the game in the background", nil, "soundInBackground", RefreshMode)
	Check(396, -144, "Show a marker over my bobber",
		"Uses the game's soft-target icon so the bobber is easy to spot.", "bobberIcon", RefreshMode)
	Check(396, -170, "One key casts and reels in",
		"While the bobber is out, your FishFinder cast key presses Interact, which reels in. Needs the game's \"Enable Interact Key\" option (Options > Gameplay > Controls); addons aren't allowed to turn that on for you.",
		"oneKey", RefreshMode)
	self.keyText = UI.Font(frame, "GameFontHighlightSmall", "LEFT")
	self.keyText:SetPoint("TOPLEFT", 424, -198)
	self.keyText:SetWidth(340)
	local bind = UI.Button(frame, "Set key...", 110, OpenKeybindings)
	bind:SetPoint("TOPLEFT", self.keyText, "BOTTOMLEFT", -4, -6)

	-- How long fishing mode (sound, marker) stays on after your last cast.
	self.lingerText = UI.Font(frame, "GameFontHighlight", "LEFT")
	self.lingerText:SetPoint("TOPLEFT", bind, "BOTTOMLEFT", 4, -14)
	local function Linger(delta)
		local st = ns.db.settings
		st.lingerSeconds = math.max(10, math.min(120, (st.lingerSeconds or 30) + delta))
		Options:Refresh()
	end
	local shorter = UI.Button(frame, "-", 30, function() Linger(-10) end)
	shorter:SetPoint("LEFT", self.lingerText, "RIGHT", 8, 0)
	local longer = UI.Button(frame, "+", 30, function() Linger(10) end)
	longer:SetPoint("LEFT", shorter, "RIGHT", 4, 0)

	-- Data
	Title("Data", 8, -246)
	local newSession = UI.Button(frame, "New session", 120, function()
		ns.Tracker:ResetSession()
		Main:Refresh()
	end)
	newSession:SetPoint("TOPLEFT", 12, -276)
	local wipe = UI.Button(frame, "Reset statistics...", 150, function() StaticPopup_Show("FISHFINDER_RESET") end)
	wipe:SetPoint("LEFT", newSession, "RIGHT", 8, 0)

	local about = UI.Font(frame, "GameFontDisableSmall", "LEFT")
	about:SetPoint("BOTTOMLEFT", 8, 6)
	about:SetPoint("BOTTOMRIGHT", -8, 6)
	about:SetText("About bites: WoW doesn't let addons see when a fish bites (most likely to stop bots). FishFinder learns your usual bite time, makes the splash loud, marks the bobber and gives you one key to reel in. Guide data comes from early Forever guides and Classic; your own catch log is the final word.")
	about:SetWordWrap(true)
end

function Options:Refresh()
	for _, c in ipairs(self.checks) do
		c:Refresh()
	end
	local s = ns.db.settings
	self.modeButton:SetText(HUD_MODE_TEXT[s.hudMode] or s.hudMode)
	self.scaleText:SetText(("Size: %d%%"):format(math.floor(s.hudScale * 100 + 0.5)))
	self.lingerText:SetText(("Fishing mode stays on %ds after a cast"):format(s.lingerSeconds or 30))
	local key = ns.FishingMode.BindingKeys()
	local text = key and ("Your cast key: " .. C(Util.YELLOW, GetBindingText(key))) or C(Util.ORANGE, "No cast key yet")
	if not ns.FishingMode.InteractKeyOn() then
		text = text .. "\n" .. C(Util.ORANGE, "Also turn on Enable Interact Key (Gameplay > Controls)")
	end
	self.keyText:SetText(text)
end

Main:Register("overview", "Overview", Overview)
Main:Register("fish", "Fish Guide", Fish)
Main:Register("zones", "Zones", Zones)
Main:Register("log", "Catch Log", Log)
Main:Register("options", "Options", Options)

-- An entry in the game's Options > AddOns list that opens this window.
ns:Listen("LOGIN", function()
	if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
	local panel = CreateFrame("Frame")
	local title = UI.Font(panel, "GameFontNormalLarge", "LEFT")
	title:SetPoint("TOPLEFT", 16, -16)
	title:SetText("FishFinder")
	local text = UI.Font(panel, "GameFontHighlight", "LEFT")
	text:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
	text:SetText("Settings live in the FishFinder window (/ff).")
	local open = UI.Button(panel, "Open FishFinder", 150, function()
		-- Addons can't close Blizzard panels in combat.
		if SettingsPanel and SettingsPanel:IsShown() and not InCombatLockdown() then
			HideUIPanel(SettingsPanel)
		end
		Main:Show("options")
	end)
	open:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -12)
	local category = Settings.RegisterCanvasLayoutCategory(panel, "FishFinder")
	Settings.RegisterAddOnCategory(category)
end)
