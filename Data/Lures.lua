-- Fishing lures. Each one is a temporary enchant on the equipped pole that
-- adds fishing skill for a few minutes; a new lure replaces the old one.
-- Ordered weakest to strongest. "minSkill" is the fishing rank needed to use it.
-- Entries marked unconfirmed are only suggested when they're in your bags.
-- IDs: forevermastery.com and classicdb.ch; Camper's Lure from Wowhead's Forever
-- pages. Sources: forevermastery.com, which uses Classic data for them;
-- Camper's Lure from Warcraft Tavern's Forever guide.
local _, ns = ...

ns.Lures = {
	{ name = "Shiny Bauble", id = 6529, bonus = 25, minSkill = 1, source = "Fishing supply vendors" },
	{ name = "Nightcrawlers", id = 6530, bonus = 50, minSkill = 50, source = "Fishing supply vendors" },
	{ name = "Aquadynamic Fish Lens", id = 6811, bonus = 50, minSkill = 50, source = "Quest reward: Electropellers (Alliance)" },
	{ name = "Camper's Lure", id = 291005, bonus = 60, minSkill = 50, source = "Random lure from a Fishing Rack (camp object)", unconfirmed = true },
	{ name = "Bright Baubles", id = 6532, bonus = 75, minSkill = 100, source = "Fishing supply vendors" },
	{ name = "Flesh Eating Worm", id = 7307, bonus = 75, minSkill = 100, source = "Drops from Rotted Ones in Duskwood" },
	{ name = "Aquadynamic Fish Attractor", id = 6533, bonus = 100, minSkill = 100, source = "Engineering, or limited stock at some vendors" },
}

ns.LureByName, ns.LureByID = {}, {}
for _, lure in ipairs(ns.Lures) do
	ns.LureByName[lure.name] = lure
	if lure.id then
		ns.LureByID[lure.id] = lure
	end
end

-- Fishing poles, for the guide page. Bonus is permanent while equipped.
ns.Poles = {
	{ name = "Fishing Pole", bonus = 0, minSkill = 1 },
	{ name = "Blump Family Fishing Pole", bonus = 3, minSkill = 1 },
	{ name = "Strong Fishing Pole", bonus = 5, minSkill = 10, source = "Fishing supply vendors" },
	{ name = "Darkwood Fishing Pole", bonus = 15, minSkill = 50 },
	{ name = "Ravaged Fishing Pole", bonus = 15, minSkill = 50 },
	{ name = "Big Iron Fishing Pole", bonus = 20, minSkill = 100 },
	{ name = "Nat Pagle's Extreme Angler FC-5000", bonus = 25, minSkill = 100 },
	{ name = "Arcanite Fishing Pole", bonus = 35, minSkill = 300, source = "Stranglethorn Fishing Extravaganza" },
}
