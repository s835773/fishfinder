-- Extra facts about specific catches, shown in the Fish Guide.
local _, ns = ...

ns.FishNotes = {
	["Raw Summer Bass"] = "Seasonal: shows up in summer.",
	["Raw Winter Squid"] = "Seasonal: shows up in winter.",
	["Feralas Ahi"] = "Artisan quest fish (Nat Pagle, Dustwallow Marsh). Only bites while you have the quest.",
	["Misty Reed Mahi Mahi"] = "Artisan quest fish (Nat Pagle, Dustwallow Marsh). Only bites while you have the quest.",
	["Sar'theris Striker"] = "Artisan quest fish (Nat Pagle, Dustwallow Marsh). Only bites while you have the quest.",
	["Savage Coast Blue Sailfin"] = "Artisan quest fish (Nat Pagle, Dustwallow Marsh). Only bites while you have the quest.",
	["Gaffer Jack"] = "Quest fish (Darkshore).",
	["Electropeller"] = "Quest fish (Darkshore).",
	["Deviate Fish"] = "Best from a School of Deviate Fish in The Barrens oases, or in Wailing Caverns.",
	["Oily Blackmouth"] = "Fish an Oily Blackmouth School for an 85% catch rate.",
	["Firefin Snapper"] = "Fish a Firefin Snapper School (or the Oil Spill in Stonetalon) for an 85% catch rate.",
	["Stonescale Eel"] = "Fish a Stonescale Eel Swarm for an 85% catch rate.",
	["Raw Sagefish"] = "Only from Sagefish Schools.",
	["Raw Greater Sagefish"] = "Only from Greater Sagefish Schools.",
	["Speckled Tastyfish"] = "Only from Schools of Tastyfish.",
	["Darkclaw Lobster"] = "Azshara's deep water (Bay of Storms, Hetaera's Clutch, Scalebeard's Cave) needs 330+ to get bites.",
}

-- Catches that aren't fish. Hidden from the Fish Guide unless you ask for them.
ns.NotFish = {}
for _, name in ipairs({
	"Battered Chest", "Old Skull", "Old Teamster's Skull", "Old Wagonwheel", "Acidic Slime", "Rusted Engineering Parts",
	"Coal", "Healing Potion", "Mana Potion", "Greater Healing Potion", "Major Healing Potion", "Minor Healing Potion",
	"Minor Mana Potion", "Greater Mana Potion", "Superior Healing Potion", "Elemental Water",
	"Tightly Sealed Trunk", "Iron Bound Trunk", "Mithril Bound Trunk", "Watertight Trunk", "Stranglekelp",
	"Rumsey Rum Light", "Rumsey Rum Dark", "Rumsey Rum Black Label", "The 1 Ring", "Sickly Looking Fish",
}) do
	ns.NotFish[ns.Util.Key(name)] = true
end
