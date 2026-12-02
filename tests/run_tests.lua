-- FishFinder tests. Run from the repo root: luajit tests/run_tests.lua
package.path = "./tests/?.lua;" .. package.path
local mock = require("wowmock")
local S = mock.state

local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	-- Errors inside event handlers are caught by the addon; surface them here.
	if ok and #mock.state.errors > 0 then
		ok, err = false, "handler error: " .. table.concat(mock.state.errors, "\n")
		mock.state.errors = {}
	end
	if ok then
		passed = passed + 1
	else
		failed = failed + 1
		print(("FAIL  %s\n      %s"):format(name, tostring(err)))
	end
end

local function eq(actual, expected, what)
	if actual ~= expected then
		error(("%s: expected %s, got %s"):format(what or "value", tostring(expected), tostring(actual)), 2)
	end
end

local function truthy(value, what)
	if not value then error((what or "value") .. " should be set", 2) end
end

local ns = mock.LoadAddon("FishFinder.toc")
local Util, A = ns.Util, ns.Advisor

---------------------------------------------------------------------------
-- Util
---------------------------------------------------------------------------
test("Util.Key normalizes names", function()
	eq(Util.Key("Raw Redgill"), "redgill")
	eq(Util.Key("  Raw Plated Armorfish "), "plated armorfish")
	eq(Util.Key("Plated Armorfish"), "plated armorfish")
	eq(Util.Key("Oily Blackmouth"), "oily blackmouth")
end)

test("Util.Percentile interpolates", function()
	local s = { 1, 2, 3, 4, 5 }
	eq(Util.Percentile(s, 0), 1)
	eq(Util.Percentile(s, 0.5), 3)
	eq(Util.Percentile(s, 1), 5)
	eq(Util.Percentile({ 10, 20 }, 0.5), 15)
	eq(Util.Percentile({}, 0.5), nil)
end)

test("Util.Wrap breaks at spaces", function()
	local lines = Util.Wrap("one two three four five", 9)
	eq(#lines, 3)
	eq(lines[1], "one two")
	eq(lines[2], "three")
	eq(lines[3], "four five")
end)

test("Util.FormatToPattern parses the skill-up message", function()
	local pattern = Util.FormatToPattern("Your skill in %s has increased to %d.")
	local skill, rank = ("Your skill in Fishing has increased to 151."):match(pattern)
	eq(skill, "Fishing")
	eq(rank, "151")
	eq(("Your skill in Fishing has increased to 151!"):match(pattern), nil, "no match on different text")
end)

test("Util.Clock formats durations", function()
	eq(Util.Clock(75), "1:15")
	eq(Util.Clock(3725), "1:02:05")
	eq(Util.Clock(-5), "0:00")
end)

test("Util.ItemIDFromLink", function()
	eq(Util.ItemIDFromLink("|cffffffff|Hitem:13758::::::::60:::::|h[Raw Redgill]|h|r"), 13758)
	eq(Util.ItemIDFromLink(nil), nil)
end)

---------------------------------------------------------------------------
-- Data integrity
---------------------------------------------------------------------------
test("zones use known skill tiers and well-formed waters", function()
	local tiers = { [25] = true, [75] = true, [150] = true, [225] = true, [300] = true, [425] = true }
	for name, z in pairs(ns.Zones) do
		if z.noEscape ~= nil then truthy(tiers[z.noEscape], name .. " tier") end
		local subs = {}
		for _, w in ipairs(z.waters) do
			truthy(type(w.label) == "string" and w.label ~= "", name .. " water label")
			truthy(type(w.fish) == "table", name .. " fish table")
			if w.noEscape then truthy(tiers[w.noEscape], name .. " water tier") end
			if w.sub then
				truthy(not subs[w.sub], name .. " duplicate subzone " .. w.sub)
				subs[w.sub] = true
			end
			for _, f in ipairs(w.fish) do
				truthy(type(f[1]) == "string", name .. " fish name")
				truthy(f[2] == nil or (type(f[2]) == "number" and f[2] > 0 and f[2] <= 100), name .. " pct for " .. f[1])
				truthy(f[3] == nil or f[3] == "quest" or f[3] == "season", name .. " flag")
			end
		end
	end
end)

test("school zones exist in the zone table", function()
	for _, school in ipairs(ns.Schools) do
		for _, zone in ipairs(school.zones) do
			local _, z = A.ResolveZone(zone)
			truthy(z, school.name .. " -> " .. zone)
		end
	end
end)

test("lures are sorted weakest first", function()
	for i = 2, #ns.Lures do
		truthy(ns.Lures[i].bonus >= ns.Lures[i - 1].bonus, "lure order at " .. ns.Lures[i].name)
	end
end)

---------------------------------------------------------------------------
-- Advisor
---------------------------------------------------------------------------
test("catch chance follows the Classic rule", function()
	eq(A.CatchChance(225, 225), 100)
	eq(A.CatchChance(300, 225), 100)
	eq(A.CatchChance(130, 225), 5)
	eq(A.CatchChance(129, 225), 0)
	eq(A.CatchChance(180, 225), 55)
	eq(A.CatchChance(1, 25), 76)
	eq(A.MinSkill(225), 130)
	eq(A.MinSkill(25), 1)
	eq(A.CatchChance(nil, 225), nil)
end)

test("lookup uses subzone overrides", function()
	local _, water, ne = A.Lookup("Feralas", "Jademir Lake")
	eq(ne, 425)
	eq(water.sub, "Jademir Lake")
	_, water, ne = A.Lookup("Feralas", "Camp Mojache")
	eq(ne, 300)
	eq(water, nil)
	local z
	z, _, ne = A.Lookup("Zephyr's Isle", "")
	truthy(z, "alias resolves")
	eq(ne, 25)
	z = A.Lookup("Nowhere", "")
	eq(z, nil)
end)

test("lure picking", function()
	local lure, closes, inBags = A.PickLure(20, 10, {})
	eq(lure.name, "Shiny Bauble")
	eq(closes, true)
	eq(inBags, false)
	-- Nightcrawlers needs 50 skill, so at 40 the best is a Shiny Bauble that falls short.
	lure, closes = A.PickLure(40, 40, {})
	eq(lure.name, "Shiny Bauble")
	eq(closes, false)
	-- Prefer what's in your bags.
	lure, closes, inBags = A.PickLure(40, 120, { ["Bright Baubles"] = 3 })
	eq(lure.name, "Bright Baubles")
	eq(closes, true)
	eq(inBags, true)
	lure = A.PickLure(40, 120, {})
	eq(lure.name, "Nightcrawlers", "cheapest that closes the gap")
	lure, closes = A.PickLure(130, 200, {})
	eq(lure.name, "Aquadynamic Fish Attractor")
	eq(closes, false)
	eq(A.PickLure(0, 100, {}), nil)
end)

test("advice for a water", function()
	local r = A.Advise({ rank = 150, skill = 170, owned = { ["Bright Baubles"] = 5 } }, 225)
	eq(r.status, "lure")
	eq(r.lure.name, "Bright Baubles")
	eq(r.chance, 45)
	eq(r.chanceWithLure, 100)
	r = A.Advise({ rank = 230, skill = 250, owned = {} }, 225)
	eq(r.status, "ok")
	-- A lure is already on (+50); a stronger one is worth suggesting.
	r = A.Advise({ rank = 150, skill = 220, lureActive = true, lureBonus = 50, owned = { ["Bright Baubles"] = 1 } }, 225)
	eq(r.status, "lure")
	eq(r.lure.name, "Bright Baubles")
	-- Lure on but its bonus is unknown: don't guess.
	r = A.Advise({ rank = 150, skill = 200, lureActive = true, owned = {} }, 225)
	eq(r.status, "short")
	r = A.Advise({ rank = 150, skill = 170 }, nil)
	eq(r.status, "unknown")
	truthy(A.AdviceText(A.Advise({ rank = 150, skill = 170, owned = {} }, 225)):find("Bright Baubles"), "advice text")
end)

test("fish index and ranking", function()
	local index = A.FishIndex()
	local oily = index["oily blackmouth"]
	truthy(oily, "Oily Blackmouth indexed")
	truthy(#oily.places > 3, "several places")
	truthy(#oily.schools >= 1, "has a school")
	truthy(index["plated armorfish"], "Raw prefix stripped")
	-- A beginner should be sent to the easiest water, not Azshara.
	local ranked = A.RankPlaces(oily, { rank = 60, skill = 60, owned = {} })
	truthy(ranked[1].place.noEscape <= 150, "easy water first, got " .. ranked[1].place.zone)
	for i = 2, #ranked do
		truthy(ranked[i - 1].rate >= ranked[i].rate, "sorted by rate")
	end
end)

test("bite window needs five samples", function()
	eq(A.BiteWindow({ 5, 6, 7, 8 }), nil)
	local early, typical, late, n = A.BiteWindow({ 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14 })
	eq(n, 11)
	eq(typical, 9)
	truthy(early < typical and typical < late, "ordered")
end)

---------------------------------------------------------------------------
-- A full fishing session through the event handlers
---------------------------------------------------------------------------
local function SetupPlayer()
	S.skill = { rank = 150, modifier = 20, maxRank = 225 }
	S.mainHand = 6256
	S.zone, S.sub = "Dustwallow Marsh", "Theramore Isle"
	S.map = { id = 70, x = 0.6612, y = 0.4987 }
	S.bags[0] = { [3] = { itemName = "Bright Baubles", itemID = 6532, stackCount = 5 } }
	S.bindings["CLICK FishFinderCastButton:LeftButton"] = { "`" }
	S.cvars = {
		Sound_EnableAllSound = "1", Sound_EnableSFX = "1", Sound_SFXVolume = "0.4", Sound_EnableMusic = "1",
		Sound_EnableAmbience = "1", Sound_EnableSoundWhenGameIsInBG = "0", SoftTargetIconGameObject = "0",
		SoftTargetIconInteract = "1", SoftTargetInteractArc = "0", SoftTargetInteract = "3", SoftTargetInteractRange = "10",
	}
end

test("addon loads and logs in", function()
	SetupPlayer()
	mock.Fire("ADDON_LOADED", "FishFinder")
	truthy(FishFinderDB and ns.db == FishFinderDB, "saved variables")
	mock.Fire("PLAYER_LOGIN")
	mock.Advance(0.2)
	truthy(ns.HUD.frame, "HUD built")
	eq(ns.Player.rank, 150)
	eq(ns.Player.poleEquipped, true)
	eq(ns.Player.owned["Bright Baubles"], 5)
	eq(S.settingsCategory.name, "FishFinder")
	eq(ns.FishingMode.castButton:GetAttribute("spell"), "Fishing")
end)

test("HUD shows with a pole and offers the right lure", function()
	eq(ns.HUD.frame:IsShown(), true)
	local advice = ns.Player:Advice()
	eq(advice.noEscape, 225)
	eq(advice.status, "lure")
	local b = ns.HUD.lureButton
	eq(b:GetAttribute("type"), "item")
	eq(b:GetAttribute("item"), "item:6532", "by item ID, any client language")
	eq(b:GetAttribute("target-slot"), 16)
end)

local castCount = 0
local function Cast(spellID)
	castCount = castCount + 1
	S.channel = { name = "Fishing", startMs = S.now * 1000, endMs = (S.now + 20) * 1000, spellID = spellID or 7620 }
	mock.Fire("UNIT_SPELLCAST_CHANNEL_START", "player", "cast-" .. castCount, spellID or 7620)
end

local function StopChannel()
	local id = S.channel and S.channel.spellID or 7620
	S.channel = nil
	mock.Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "cast-" .. castCount, id)
end

test("casting enters fishing mode", function()
	Cast()
	eq(ns.Tracker.casting, true)
	eq(ns.FishingMode.active, true)
	eq(C_CVar.GetCVar("Sound_EnableMusic"), "0", "music off")
	eq(C_CVar.GetCVar("Sound_SFXVolume"), "1", "sfx up")
	eq(S.cvars.Sound_SFXVolume, "0.4", "saved value untouched")
	eq(C_CVar.GetCVar("SoftTargetIconGameObject"), "1", "bobber marker")
	eq(C_CVar.GetCVar("SoftTargetInteractArc"), "1", "front interact arc")
	eq(C_CVar.GetCVar("Sound_EnableSoundWhenGameIsInBG"), "0", "background sound off by default")
	eq(next(FishFinderDB.savedCVars), nil, "no secure CVars touched")
	eq(S.overrides["`"], "INTERACTTARGET", "key reels in")
	eq(FishFinderDB.totals.casts, 1)
	eq(FishFinderDB.zones["Dustwallow Marsh"].subs["Theramore Isle"].casts, 1)
end)

test("other spells are ignored", function()
	local before = FishFinderDB.totals.casts
	mock.Fire("UNIT_SPELLCAST_CHANNEL_START", "player", "x", 12345)
	eq(FishFinderDB.totals.casts, before)
end)

test("a catch is recorded with spot, time and bite delay", function()
	local caught
	ns:Listen("CATCH", function(items) caught = items end)
	mock.Advance(7.5)
	S.loot = { items = { { name = "Raw Rockscale Cod", quantity = 1, quality = 1, id = 6362 } } }
	mock.Fire("LOOT_READY", true)
	mock.Fire("LOOT_OPENED", true) -- must not double count
	S.loot = nil
	mock.Fire("LOOT_CLOSED")
	StopChannel()
	truthy(caught, "CATCH fired")
	local f = FishFinderDB.fish["rockscale cod"]
	eq(f.count, 1)
	eq(f.id, 6362)
	eq(f.zones["Dustwallow Marsh"], 1)
	eq(f.subs["Dustwallow Marsh"]["Theramore Isle"], 1)
	eq(f.hours[21], 1)
	eq(f.spots[70]["66,50"], 1)
	eq(FishFinderDB.totals.catches, 1)
	eq(#FishFinderDB.log, 1)
	eq(FishFinderDB.bites[1], 7.5)
	eq(ns.Tracker.session.catches, 1)
	local spots = ns.DB.TopSpots("rockscale cod", 5)
	eq(spots[1].x, 66)
	eq(spots[1].y, 50)
end)

test("one key goes back to casting after the bobber is gone", function()
	mock.Advance(0.3)
	eq(S.overrides["`"], "INTERACTTARGET", "still armed right after the click")
	mock.Advance(0.5)
	eq(S.overrides["`"], nil, "disarmed")
	eq(ns.FishingMode.active, true, "fishing mode lingers")
end)

test("escapes and early clicks are counted", function()
	local escaped, early
	ns:Listen("ESCAPED", function() escaped = true end)
	ns:Listen("TOO_EARLY", function() early = true end)
	Cast()
	mock.Advance(4)
	mock.Fire("UI_ERROR_MESSAGE", 0, "Your fish got away!")
	StopChannel()
	Cast()
	mock.Fire("UI_ERROR_MESSAGE", 0, "No fish are hooked.")
	StopChannel()
	eq(escaped, true)
	eq(early, true)
	eq(FishFinderDB.totals.escapes, 1)
	eq(FishFinderDB.totals.early, 1)
	eq(FishFinderDB.zones["Dustwallow Marsh"].escapes, 1)
	eq(#FishFinderDB.bites, 2, "escape still teaches bite timing")
end)

test("skill-up message is recognized", function()
	local rank
	ns:Listen("SKILL_UP", function(r) rank = r end)
	mock.Fire("CHAT_MSG_SKILL", "Your skill in Fishing has increased to 151.")
	eq(rank, 151)
	rank = nil
	mock.Fire("CHAT_MSG_SKILL", "Your skill in Cooking has increased to 80.")
	eq(rank, nil)
end)

test("fishing mode ends and puts every setting back", function()
	mock.Advance(31)
	eq(ns.FishingMode.active, false)
	eq(C_CVar.GetCVar("Sound_EnableMusic"), "1", "music back")
	eq(C_CVar.GetCVar("Sound_SFXVolume"), "0.4", "sfx back")
	eq(C_CVar.GetCVar("SoftTargetInteractArc"), "0", "arc back")
	eq(S.cvars.SoftTargetInteract, "3", "user setting untouched")
	eq(next(FishFinderDB.savedCVars), nil, "nothing left to restore")
	eq(next(FishFinderDB.tempCVars), nil)
	eq(next(S.tempCVars), nil)
end)

test("combat ends fishing mode and defers protected work", function()
	Cast()
	eq(S.overrides["`"], "INTERACTTARGET")
	S.combat = true
	mock.Fire("PLAYER_REGEN_DISABLED")
	eq(ns.FishingMode.active, false)
	eq(C_CVar.GetCVar("Sound_EnableMusic"), "1", "sound restored in combat")
	eq(S.overrides["`"], "INTERACTTARGET", "binding waits for combat to end")
	StopChannel()
	S.combat = false
	mock.Fire("PLAYER_REGEN_ENABLED")
	eq(S.overrides["`"], nil)
end)

test("a reload mid-fishing cleans up", function()
	Cast()
	eq(S.tempCVars.Sound_EnableMusic, "0")
	-- Simulate /reload: Lua state is gone, the saved variables and temp overlays remain.
	ns:Fire("DB_READY")
	eq(next(S.tempCVars), nil)
	StopChannel()
	mock.Advance(31)
end)

test("one key stays off until the game's Interact key is on", function()
	S.cvars.SoftTargetInteract = "1" -- gamepad only (the default)
	ns.HUD:UpdateHint()
	truthy(ns.HUD.frame.hint:GetText():find("Interact Key: Gameplay > Controls"), "HUD says how to turn it on")
	local chatBefore = #S.chat
	Cast()
	eq(S.overrides["`"], nil, "key keeps casting")
	truthy(#S.chat == chatBefore + 1 and S.chat[#S.chat]:find("Enable Interact Key"), "warned once in chat")
	truthy(ns.HUD.frame.hint:GetText():find("Right%-click the bobber"), "HUD says to click the bobber")
	StopChannel()
	mock.Advance(31)
	S.cvars.SoftTargetInteract = "3"
	ns.HUD:UpdateHint()
	truthy(ns.HUD.frame.hint:GetText():find("Press ` to cast"), "normal hint")
end)

test("a missing stop event doesn't leave the key stuck on reel-in", function()
	Cast()
	eq(S.overrides["`"], "INTERACTTARGET")
	S.channel = nil -- the channel ended but no STOP event arrived (loading screen)
	mock.Fire("PLAYER_ENTERING_WORLD", false, false)
	eq(ns.Tracker.casting, false)
	mock.Advance(1)
	eq(S.overrides["`"], nil, "disarmed")
	-- Same thing with no event at all: the safety check after the cast's end time.
	Cast()
	S.channel = nil
	mock.Advance(23)
	eq(ns.Tracker.casting, false, "safety timer ended the cast")
	eq(S.overrides["`"], nil)
	mock.Advance(31)
	eq(ns.FishingMode.active, false)
end)

test("a cast in progress is picked back up after /reload", function()
	S.channel = { name = "Fishing", startMs = (S.now - 3) * 1000, endMs = (S.now + 17) * 1000, spellID = 7620 }
	local casts = FishFinderDB.totals.casts
	mock.Fire("PLAYER_ENTERING_WORLD", false, true)
	eq(ns.Tracker.casting, true, "resumed")
	eq(FishFinderDB.totals.casts, casts, "not counted twice")
	eq(S.overrides["`"], "INTERACTTARGET", "one key works again")
	StopChannel()
	mock.Advance(31)
end)

test("Blizzard's own overlays are left alone", function()
	-- Gamepad mode already overlays the bobber icon.
	S.tempCVars.SoftTargetIconGameObject = "1"
	Cast()
	StopChannel()
	mock.Advance(31)
	eq(S.tempCVars.SoftTargetIconGameObject, "1", "gamepad overlay kept")
	S.tempCVars.SoftTargetIconGameObject = nil
end)

test("one failing handler doesn't stop the others", function()
	local ran = false
	ns:Listen("TEST_MESSAGE", function() error("boom") end)
	ns:Listen("TEST_MESSAGE", function() ran = true end)
	ns:Fire("TEST_MESSAGE")
	eq(ran, true)
	eq(#S.errors, 1, "error reported")
	truthy(S.errors[1]:find("boom"), "error text")
	S.errors = {}
end)

test("changing an option while fishing mode winds down still ends it", function()
	Cast()
	StopChannel()
	mock.Advance(5)
	eq(ns.FishingMode.active, true)
	FishFinderDB.settings.muteMusic = false
	ns.FishingMode:Refresh()
	eq(C_CVar.GetCVar("Sound_EnableMusic"), "1", "music option applied")
	mock.Advance(31)
	eq(ns.FishingMode.active, false, "still ends")
	eq(next(S.tempCVars), nil, "everything put back")
	FishFinderDB.settings.muteMusic = true
end)

test("lure state and expiry", function()
	S.bags[0][3].stackCount = 4 -- one used
	mock.Fire("BAG_UPDATE_DELAYED")
	S.enchant = { timeLeft = 25 * 1000 }
	S.skill.modifier = 95 -- pole + Bright Baubles
	mock.Fire("UNIT_INVENTORY_CHANGED", "player")
	mock.Advance(0.2)
	local skill, lureBonus, active = ns.Player:Skill()
	eq(active, true)
	eq(skill, 245)
	eq(lureBonus, 75)
	eq(ns.Player.lastLure.name, "Bright Baubles")
	eq(ns.Player:Advice().status, "ok")
	ns.HUD:UpdateInfo()
	truthy(ns.HUD.frame.lure:GetText():find("Bright Baubles"), "HUD shows the lure")
	truthy(ns.HUD.flash:GetText():find("running out"), "warned before it expires")
	S.enchant = nil
	S.skill.modifier = 20
	ns.Player:RefreshSkill()
	ns.HUD:UpdateInfo()
	truthy(ns.HUD.flash:GetText():find("expired"), "told when it expires")
end)

test("lure bonus is only claimed when it can be told", function()
	-- A lure sold (not used) doesn't count as the one on the pole.
	S.bags[0][3].stackCount = 3
	mock.Fire("BAG_UPDATE_DELAYED")
	mock.Advance(15)
	eq(ns.Player.lastLure, nil)
	-- Logged in with a lure already on: the bonus can't be split out.
	S.enchant = { timeLeft = 300 * 1000 }
	S.skill.modifier = 95
	ns.Player.baseModifier = nil
	ns.Player:RefreshSkill()
	local skill, bonus, active = ns.Player:Skill()
	eq(active, true)
	eq(skill, 245, "no double counting")
	eq(bonus, nil, "unknown")
	S.enchant = nil
	S.skill.modifier = 20
	ns.Player:RefreshSkill()
	eq(ns.Player.baseModifier, 20)
end)

test("bite window appears on the HUD after five samples", function()
	for _ = 1, 4 do
		Cast()
		mock.Advance(9)
		S.loot = { items = { { name = "Raw Mithril Head Trout", quantity = 1, quality = 1, id = 8365 } } }
		mock.Fire("LOOT_READY", false)
		S.loot = nil
		mock.Fire("LOOT_CLOSED")
		StopChannel()
		mock.Advance(1)
	end
	eq(#FishFinderDB.bites, 6)
	Cast()
	truthy(ns.HUD.window, "window placed")
	mock.Advance(8)
	ns.HUD:UpdateBar()
	eq(ns.HUD.inWindow, true, "bar glows inside the window")
	StopChannel()
	mock.Advance(31)
end)

test("window, pages and slash commands render", function()
	SlashCmdList.FISHFINDER("")
	truthy(ns.Main.frame:IsShown(), "window open")
	for _, page in ipairs({ "overview", "fish", "zones", "log", "options" }) do
		ns.Main:Show(page)
		eq(ns.Main.current, page)
	end
	ns.Main.pages.fish:Select("rockscale cod")
	local rows = ns.Main.pages.fish.detail._rows
	truthy(#rows > 5, "fish detail rows")
	-- Clicking a spot sets a map pin.
	for _, row in ipairs(rows) do
		if row.onClick and row.text:find("Map70") then
			row.onClick(row, "LeftButton")
		end
	end
	truthy(S.waypoint and S.waypoint.mapID == 70, "map pin set")
	ns.Main.pages.zones:Select("Feralas")
	SlashCmdList.FISHFINDER("where cod")
	local found = false
	for _, line in ipairs(S.chat) do
		if line:find("Best places for") and line:find("Rockscale Cod") then found = true end
	end
	truthy(found, "/ff where finds the fish")
	SlashCmdList.FISHFINDER("hud preview")
	eq(ns.HUD.preview, true)
	mock.Advance(21)
	ns.HUD.bar:GetScript("OnUpdate")() -- the game runs this every frame
	eq(ns.HUD.preview, nil, "preview ends")
	SlashCmdList.FISHFINDER("help")
	FishFinder_OnAddonCompartmentClick()
	FishFinder_OnAddonCompartmentEnter(nil, UIParent)
end)

test("options change the HUD", function()
	local options = ns.Main.pages.options
	ns.Main:Show("options")
	options.modeButton:Click()
	eq(FishFinderDB.settings.hudMode, "fishing")
	ns.HUD:UpdateVisibility()
	eq(ns.HUD.frame:IsShown(), false, "hidden when not fishing")
	options.modeButton:Click()
	options.modeButton:Click()
	options.modeButton:Click()
	eq(FishFinderDB.settings.hudMode, "pole")
end)

test("HUD changes wait for combat to end", function()
	S.combat = true
	FishFinderDB.settings.hudScale = 1.5
	local scaled
	ns.HUD.frame.SetScale = function(_, s) scaled = s end
	ns.HUD:ApplySettings()
	eq(scaled, nil, "not applied in combat")
	S.combat = false
	mock.Fire("PLAYER_REGEN_ENABLED")
	eq(scaled, 1.5, "applied after combat")
end)

test("reset statistics keeps settings", function()
	FishFinderDB.settings.hudScale = 1.3
	StaticPopupDialogs.FISHFINDER_RESET.OnAccept()
	eq(FishFinderDB.totals.catches, 0)
	eq(next(FishFinderDB.fish), nil)
	eq(FishFinderDB.settings.hudScale, 1.3)
end)

test("log is capped", function()
	for i = 1, ns.DB.MAX_LOG + 25 do
		ns.DB.RecordCatch({ { name = "Raw Brilliant Smallfish", count = 1 } }, { zone = "Elwynn Forest", time = i })
	end
	eq(#FishFinderDB.log, ns.DB.MAX_LOG)
	eq(FishFinderDB.log[1].t, 26)
	eq(FishFinderDB.fish["brilliant smallfish"].count, ns.DB.MAX_LOG + 25)
end)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
