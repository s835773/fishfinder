-- Where fish are, by zone and body of water.
--
-- Source: early WoW Forever fishing guides (wowhandbook.com, forevermastery.com,
-- wowforever.be, December 2026). Most of their tables come from Classic-era
-- data and Forever may differ. Some entries are inferred rather than taken from a
-- guide: parts of the Stranglethorn, Feralas and Un'Goro groupings, the fish with
-- no percentage, and some subzone names. FishFinder always shows your own catch
-- log next to this table; trust your log when they disagree.
--
-- noEscape: fishing skill at which no fish get away. Fish start biting about
-- 95 points lower (see Advisor.CatchChance).
-- Percentages are the chance per catch in that water (approximate).
local _, ns = ...

local STARTER, T1, T2, T3, T4, T5 = 25, 75, 150, 225, 300, 425

-- Catch tables shared by several zones. { name, percent, flag }
local F = {}
F.starterFresh = { { "Raw Brilliant Smallfish", 59 }, { "Raw Longjaw Mud Snapper", 40 } }
F.starterSea = { { "Raw Slitherskin Mackerel", 98 }, { "Battered Chest", 2 } }
F.tirisfal = {
	{ "Raw Brilliant Smallfish", 45 }, { "Raw Longjaw Mud Snapper", 30 }, { "Sickly Looking Fish", 15 },
	{ "Old Skull", 7 }, { "Old Teamster's Skull", 2 },
}
F.city = { { "Raw Longjaw Mud Snapper", 50 }, { "Raw Bristle Whisker Catfish", 30 }, { "Raw Brilliant Smallfish", 18 } }
F.undercity = {
	{ "Raw Longjaw Mud Snapper", 40 }, { "Old Skull", 15 }, { "Sickly Looking Fish", 15 },
	{ "Raw Bristle Whisker Catfish", 15 }, { "Raw Brilliant Smallfish", 13 },
}
F.sea1 = { { "Raw Rainbow Fin Albacore", 50 }, { "Raw Slitherskin Mackerel", 34 }, { "Oily Blackmouth", 15 } }
F.darkshore = {
	{ "Raw Rainbow Fin Albacore", 30 }, { "Darkshore Grouper", 30 }, { "Raw Slitherskin Mackerel", 19 },
	{ "Oily Blackmouth", 10 }, { "Gaffer Jack", 10, "quest" },
}
F.silverpineFresh = { { "Raw Brilliant Smallfish", 45 }, { "Raw Longjaw Mud Snapper", 30 } }
F.lochModan = {
	{ "Raw Loch Frenzy", 25 }, { "Raw Longjaw Mud Snapper" }, { "Raw Bristle Whisker Catfish" }, { "Raw Brilliant Smallfish" },
}
F.sludgeFen = {
	{ "Raw Longjaw Mud Snapper", 36 }, { "Raw Bristle Whisker Catfish", 15 }, { "Old Wagonwheel", 10 },
	{ "Acidic Slime", 10 }, { "Rusted Engineering Parts", 10 }, { "Oil Covered Fish", 10 },
}
F.wailing = { { "Deviate Fish", 30 }, { "Raw Longjaw Mud Snapper" }, { "Raw Bristle Whisker Catfish" } }
F.fresh2 = {
	{ "Raw Bristle Whisker Catfish", 63 }, { "Raw Longjaw Mud Snapper", 35 }, { "Healing Potion", 0.5 }, { "Mana Potion", 0.5 },
}
F.sea2 = { { "Raw Rainbow Fin Albacore", 59 }, { "Oily Blackmouth", 25 }, { "Firefin Snapper", 15 } }
F.fresh3 = {
	{ "Raw Mithril Head Trout", 58 }, { "Raw Bristle Whisker Catfish", 40 }, { "Mana Potion", 0.7 }, { "Greater Healing Potion", 0.3 },
}
F.sea3 = {
	{ "Raw Rockscale Cod", 55 }, { "Raw Spotted Yellowtail", 20 }, { "Oily Blackmouth", 12 }, { "Firefin Snapper", 12 },
}
F.fresh4 = {
	{ "Raw Redgill", 35 }, { "Raw Nightfin Snapper", 18 }, { "Raw Sunscale Salmon", 18 },
	{ "Oily Blackmouth", 10 }, { "Raw Mithril Head Trout", 10 },
}
F.azshara = {
	{ "Raw Redgill", 35 }, { "Raw Nightfin Snapper", 18 }, { "Raw Sunscale Salmon", 18 }, { "Oily Blackmouth", 10 },
	{ "Raw Mithril Head Trout", 10 }, { "Lightning Eel", 7 }, { "Raw Winter Squid", 10, "season" }, { "Raw Summer Bass", 10, "season" },
}
F.sea4 = {
	{ "Raw Spotted Yellowtail", 25 }, { "Stonescale Eel", 15 }, { "Raw Glossy Mightfish", 15 }, { "Raw Summer Bass", 15, "season" },
	{ "Firefin Snapper", 10 }, { "Raw Rockscale Cod", 10 }, { "Big-mouth Clam", 8 }, { "Raw Winter Squid", nil, "season" },
}
F.feralasFresh = {
	{ "Raw Mithril Head Trout", 58 }, { "Raw Bristle Whisker Catfish", 40 }, { "Greater Healing Potion", 0.5 }, { "Mana Potion", 0.5 },
}
F.firePlume = { { "Old Skull", 80 }, { "Coal", 20 } }
F.t5 = {
	{ "Raw Whitescale Salmon", 31 }, { "Raw Nightfin Snapper", 17 }, { "Raw Sunscale Salmon", 17 },
	{ "Raw Plated Armorfish", 17 }, { "Lightning Eel", 12 }, { "Raw Redgill", 5 }, { "Major Healing Potion", 0.4 },
}
F.azsharaDeep = {
	{ "Darkclaw Lobster", 40 }, { "Raw Summer Bass", 20, "season" }, { "Stonescale Eel", 18 }, { "Big-mouth Clam", 10 },
	{ "Raw Spotted Yellowtail", 5 }, { "Large Raw Mightfish", 5 },
}

-- W(label, fish, sub, noEscape): one body of water. "sub" ties it to an in-game
-- subzone name; "noEscape" overrides the zone's value there.
local function W(label, fish, sub, noEscape)
	return { label = label, fish = fish, sub = sub, noEscape = noEscape }
end

local function Z(noEscape, waters, note)
	return { noEscape = noEscape, waters = waters or {}, note = note }
end

local NEW = "New in Forever: no guide data yet. Your own catches fill this in."

ns.Zones = {
	-- Starting zones: nothing gets away from 25 skill.
	["Dun Morogh"] = Z(STARTER, { W("Lakes and rivers", F.starterFresh) }),
	["Elwynn Forest"] = Z(STARTER, { W("Lakes and rivers", F.starterFresh) }),
	["Mulgore"] = Z(STARTER, { W("Lakes and rivers", F.starterFresh) }),
	["Teldrassil"] = Z(STARTER, { W("Lakes and rivers", F.starterFresh), W("Coast", F.starterSea) }),
	["Durotar"] = Z(STARTER, { W("Coast and rivers", F.starterSea) }),
	["Tirisfal Glades"] = Z(STARTER, { W("Lakes and rivers", F.tirisfal) }),
	["Zephras Isle"] = Z(STARTER, nil, NEW),

	-- 75
	["Darkshore"] = Z(T1, { W("Coast", F.darkshore) }),
	["The Barrens"] = Z(T1, {
		W("Coast", F.sea1),
		W("The Sludge Fen", F.sludgeFen, "The Sludge Fen"),
	}),
	["Westfall"] = Z(T1, { W("Coast", F.sea1), W("Rivers", F.city) }),
	["Silverpine Forest"] = Z(T1, { W("Lakes and rivers", F.silverpineFresh), W("Coast (The Great Sea)", F.sea1) }),
	["Loch Modan"] = Z(T1, { W("The loch and rivers", F.lochModan) }),
	["Stormwind City"] = Z(T1, { W("City canals", F.city) }),
	["Ironforge"] = Z(T1, { W("City waters", F.city) }),
	["Darnassus"] = Z(T1, { W("City waters", F.city) }),
	["Orgrimmar"] = Z(T1, { W("City waters", F.city) }),
	["Thunder Bluff"] = Z(T1, { W("Pools", F.city) }),
	["Undercity"] = Z(T1, { W("Canals", F.undercity) }),
	["Wailing Caverns"] = Z(T1, { W("Cave pools", F.wailing) }),
	["Blackfathom Deeps"] = Z(T1),
	["The Deadmines"] = Z(T1),

	-- 150
	["Ashenvale"] = Z(T2, {
		W("Lakes and rivers", F.fresh2),
		W("The Zoram Strand", F.sea2, "The Zoram Strand"),
	}),
	["Duskwood"] = Z(T2, { W("Lakes and rivers", F.fresh2) }),
	["Redridge Mountains"] = Z(T2, { W("Lakes and rivers", F.fresh2) }),
	["Stonetalon Mountains"] = Z(T2, { W("Lakes and rivers", F.fresh2) }),
	["Hillsbrad Foothills"] = Z(T2, { W("Lakes and rivers", F.fresh2), W("Coast", F.sea2) }),
	["Wetlands"] = Z(T2, { W("Lakes and rivers", F.fresh2), W("Coast", F.sea2) }),

	-- 225
	["Alterac Mountains"] = Z(T3, { W("Lakes and rivers", F.fresh3) }),
	["Arathi Highlands"] = Z(T3, {
		W("Lakes and rivers", F.fresh3),
		W("Faldir's Cove", F.sea3, "Faldir's Cove"),
		W("The Drowned Reef", F.sea3, "The Drowned Reef"),
	}),
	["Desolace"] = Z(T3, {
		W("Lakes and rivers", F.fresh3),
		W("Sar'theris Strand (Artisan quest)", { { "Sar'theris Striker", 20, "quest" } }, "Sar'theris Strand"),
	}),
	["Dustwallow Marsh"] = Z(T3, {
		W("Inland water", F.fresh3),
		W("Theramore Isle", F.sea3, "Theramore Isle"),
		W("Alcaz Island", F.sea3, "Alcaz Island"),
	}),
	["Stranglethorn Vale"] = Z(T3, {
		W("Rivers", F.fresh3),
		W("Coast", F.sea3),
		W("Jaguero Isle", F.sea4, "Jaguero Isle", T4),
		W("The Savage Coast (Artisan quest)", { { "Savage Coast Blue Sailfin", 20, "quest" } }, "The Savage Coast"),
	}),
	["Swamp of Sorrows"] = Z(T3, {
		W("Lakes and rivers", F.fresh3),
		W("Misty Reed Strand (Artisan quest)", { { "Misty Reed Mahi Mahi", 20, "quest" } }, "Misty Reed Strand"),
	}),
	["Thousand Needles"] = Z(T3, { W("Lakes and rivers", F.fresh3) }),
	["Scarlet Monastery"] = Z(T3),

	-- 300
	["Azshara"] = Z(T4, {
		W("Inland and coast", F.azshara),
		W("Bay of Storms", F.azsharaDeep, "Bay of Storms", T5),
		W("Hetaera's Clutch", F.azsharaDeep, "Hetaera's Clutch", T5),
		W("Scalebeard's Cave", F.azsharaDeep, "Scalebeard's Cave", T5),
	}),
	["Felwood"] = Z(T4, { W("Lakes and rivers", F.fresh4) }),
	["Moonglade"] = Z(T4, { W("Lake Elune'ara", F.fresh4) }),
	["The Hinterlands"] = Z(T4, { W("Lakes and rivers", F.fresh4) }),
	["Western Plaguelands"] = Z(T4, { W("Lakes and rivers", F.fresh4) }),
	["Maraudon"] = Z(T4, { W("Underground water", F.fresh4) }),
	["Feralas"] = Z(T4, {
		W("Lakes and rivers", F.feralasFresh),
		W("Coast", F.sea4),
		W("Verdantis River (Artisan quest)", { { "Feralas Ahi", 20, "quest" } }, "Verdantis River"),
		W("Jademir Lake", F.t5, "Jademir Lake", T5),
	}),
	["Tanaris"] = Z(T4, { W("Coast", F.sea4) }),
	["Un'Goro Crater"] = Z(T4, {
		W("Lakes and rivers", F.fresh4),
		W("Fire Plume Ridge (lava)", F.firePlume, "Fire Plume Ridge"),
	}),
	["The Temple of Atal'Hakkar"] = Z(T4),

	-- 425: needs 330+ to get bites; pole and lure bonuses on top of 300.
	["Burning Steppes"] = Z(T5, { W("Lakes and rivers", F.t5) }),
	["Eastern Plaguelands"] = Z(T5, { W("Lakes and rivers", F.t5) }),
	["Silithus"] = Z(T5, { W("Water", F.t5) }),
	["Winterspring"] = Z(T5, { W("Lakes and hot springs", F.t5) }),
	["Scholomance"] = Z(T5, { W("Water", F.t5) }),
	["Stratholme"] = Z(T5, { W("Water", F.t5) }),
	["Deadwind Pass"] = Z(T5, { W("Water", { { "Lightning Eel", 7 } }) }),
	["Zul'Gurub"] = Z(T5),

	-- Other new Forever zones (no data yet).
	["Mount Hyjal"] = Z(nil, nil, NEW),
	["The Riverglades"] = Z(nil, nil, NEW),
	["Shen'dralas"] = Z(nil, nil, NEW),
}

-- Spellings seen in different guides and clients.
ns.ZoneAliases = {
	["Zephyr's Isle"] = "Zephras Isle",
	["Riverglades"] = "The Riverglades",
	["Stormwind"] = "Stormwind City",
	["Sunken Temple"] = "The Temple of Atal'Hakkar",
}

-- Fishing schools (pools). Fish the pool itself for the main catch.
-- Classic data; Forever pools may move. The Find Fish ability shows pools on
-- the minimap.
ns.Schools = {
	{
		name = "Oily Blackmouth School", fish = "Oily Blackmouth", pct = 85,
		zones = { "Darkshore", "The Barrens", "Silverpine Forest", "Westfall", "Wetlands", "Tirisfal Glades", "Undercity", "Dustwallow Marsh", "Stranglethorn Vale", "Tanaris" },
	},
	{
		name = "Firefin Snapper School", fish = "Firefin Snapper", pct = 85,
		zones = { "Dun Morogh", "Elwynn Forest", "Westfall", "Wetlands", "Hillsbrad Foothills", "Stranglethorn Vale", "Tanaris", "Feralas" },
	},
	{
		name = "Sagefish School", fish = "Raw Sagefish", pct = 85,
		zones = { "Tirisfal Glades", "Silverpine Forest", "Loch Modan", "Undercity", "Ashenvale", "Hillsbrad Foothills", "Stonetalon Mountains" },
	},
	{
		name = "Greater Sagefish School", fish = "Raw Greater Sagefish", pct = 85,
		zones = { "Tirisfal Glades", "Silverpine Forest", "Westfall", "Alterac Mountains", "Stranglethorn Vale" },
	},
	{ name = "School of Deviate Fish", fish = "Deviate Fish", pct = 85, zones = { "The Barrens" } },
	{ name = "Oil Spill", fish = "Firefin Snapper", pct = 85, zones = { "Stonetalon Mountains" } },
	{
		name = "Stonescale Eel Swarm", fish = "Stonescale Eel", pct = 85,
		zones = { "Stranglethorn Vale", "Tanaris", "Feralas", "Azshara" },
	},
	{ name = "School of Tastyfish", fish = "Speckled Tastyfish", pct = 85, zones = { "Stranglethorn Vale" } },
	{ name = "Patch of Elemental Water", fish = "Elemental Water", pct = 40, zones = { "Azshara" } },
	{
		name = "Floating Wreckage", loot = "Trunks, Stranglekelp, Rumsey Rum", pct = 60,
		zones = { "Dun Morogh", "Silverpine Forest", "Stonetalon Mountains", "Wetlands", "Hillsbrad Foothills", "Stranglethorn Vale", "Feralas", "Tanaris", "Azshara" },
	},
	{
		name = "Floating Debris", loot = "Tightly Sealed Trunk, Stranglekelp, Rumsey Rum", pct = 60,
		zones = { "Darkshore", "Silverpine Forest", "Loch Modan", "The Barrens", "Westfall", "Undercity", "Felwood" },
	},
}
