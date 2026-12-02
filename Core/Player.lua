-- What FishFinder knows about you: fishing skill, pole, lure, lures in your
-- bags and where you're standing.
local _, ns = ...

local P = { owned = {}, lureIcons = {} }
ns.Player = P

local WEAPON = Enum and Enum.ItemClass and Enum.ItemClass.Weapon or 2
local FISHING_POLE = Enum and Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Fishingpole or 20
local MAIN_HAND = Enum and Enum.WeaponSlot and Enum.WeaponSlot.MainHand or 0

-- rank, modifier (pole, gear and lure bonuses), maxRank. nil if Fishing
-- isn't learned. Forever exposes Classic-style skill lines via C_SkillInfo.
local function ReadSkill()
	if C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID then
		local ok, info = pcall(C_SkillInfo.GetSkillLineInfoByID, ns.FISHING_SKILL_ID)
		if ok and type(info) == "table" and not ns.IsSecret(info.rank) and (info.rank or 0) > 0 then
			return info.rank, info.modifier or 0, info.maxRank
		end
	end
	if GetProfessions and GetProfessionInfo then
		local _, _, _, fishing = GetProfessions()
		if fishing then
			local _, _, rank, maxRank, _, _, _, modifier = GetProfessionInfo(fishing)
			if rank and rank > 0 then
				return rank, modifier or 0, maxRank
			end
		end
	end
	return nil
end

function P:RefreshGear()
	local id = GetInventoryItemID("player", ns.MAINHAND_SLOT)
	local pole = false
	if id then
		local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(id)
		pole = classID == WEAPON and subClassID == FISHING_POLE
	end
	local poleID = pole and id or nil
	if poleID ~= self.poleID then
		-- A different pole has a different bonus (and its own lure, if any).
		self.baseModifier, self.lastLure = nil, nil
	end
	self.poleEquipped = pole
	self.poleID = poleID
end

-- Lures are temporary enchants on the pole. Returns active, secondsLeft.
function P:LureState()
	if not self.poleEquipped then return false end
	if C_Item and C_Item.GetWeaponEnchantInfo then
		local ok, enchants = pcall(C_Item.GetWeaponEnchantInfo, MAIN_HAND)
		if ok and type(enchants) == "table" then
			for _, e in pairs(enchants) do
				if e.hasEnchant then
					return true, (e.timeLeft or 0) / 1000
				end
			end
			return false
		end
	end
	if GetWeaponEnchantInfo then
		local has, expiration = GetWeaponEnchantInfo()
		if has then
			return true, (expiration or 0) / 1000
		end
	end
	return false
end

-- Which lure is on the pole: one that left your bags within a few seconds
-- of a lure starting on the pole (or its timer jumping up when you replaced
-- one). A lure you sold or banked never matches.
local MATCH_SECONDS = 10

function P:MatchLure()
	if self.usedLure and self.lureStartTime and self:LureState()
		and math.abs(self.lureStartTime - self.usedLureTime) <= MATCH_SECONDS then
		self.lastLure = self.usedLure
		self.usedLure = nil
	end
end

function P:TrackLureStart()
	local active, left = self:LureState()
	if active and (not self.lureWasActive or (left or 0) > (self.lureLeft or 0) + 5) then
		self.lureStartTime = GetTime()
		self:MatchLure()
	elseif not active and self.lureWasActive then
		self.lastLure, self.lureStartTime = nil, nil -- it ran out
	end
	self.lureWasActive, self.lureLeft = active, left
end

function P:RefreshSkill()
	self.rank, self.modifier, self.maxRank = ReadSkill()
	self:TrackLureStart()
	if self.rank and not self:LureState() then
		self.baseModifier = self.modifier -- pole and gear only
	end
end

-- Effective skill now, the active lure's bonus (nil when it can't be worked
-- out) and whether a lure is on.
function P:Skill()
	if not self.rank then return nil end
	local active = self:LureState()
	if not active then
		return self.rank + self.modifier, nil, false
	end
	local base = self.baseModifier
	if base and self.modifier > base then
		-- The skill modifier counts the lure.
		return self.rank + self.modifier, self.modifier - base, true
	end
	if base and self.modifier == base and self.lastLure then
		-- The skill modifier doesn't count lures: add the one on the pole.
		return self.rank + self.modifier + self.lastLure.bonus, self.lastLure.bonus, true
	end
	-- Can't tell, e.g. you logged in with a lure already on.
	return self.rank + self.modifier, nil, true
end

local function LastBag()
	return NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
end

function P:RefreshBags()
	local owned, icons = {}, {}
	for bag = 0, LastBag() do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			local lure = info and (ns.LureByName[info.itemName] or ns.LureByID[info.itemID])
			if lure then
				owned[lure.name] = (owned[lure.name] or 0) + (info.stackCount or 1)
				icons[lure.name] = icons[lure.name] or info.iconFileID
			end
		end
	end
	for name, count in pairs(self.owned) do
		if (owned[name] or 0) < count then
			self.usedLure, self.usedLureTime = ns.LureByName[name], GetTime()
			self:MatchLure()
		end
	end
	self.owned, self.lureIcons = owned, icons
end

function P:RefreshZone()
	self.zone = GetRealZoneText() or GetZoneText()
	self.sub = GetSubZoneText()
end

-- mapID, x, y (0-1) for logging catch spots. x, y are nil in instances.
function P:Position()
	local mapID = C_Map.GetBestMapForUnit("player")
	if not mapID or ns.IsSecret(mapID) then return nil end
	local pos = C_Map.GetPlayerMapPosition(mapID, "player")
	if not pos then return mapID end
	local x, y = pos:GetXY()
	if ns.IsSecret(x) or not x or (x == 0 and y == 0) then return mapID end
	return mapID, x, y
end

-- Advice for the water you're at right now (see Advisor.Advise).
function P:Advice()
	local zoneData, water, noEscape = ns.Advisor.Lookup(self.zone, self.sub)
	local skill, lureBonus, lureActive = self:Skill()
	local advice = ns.Advisor.Advise({
		rank = self.rank, skill = skill, lureActive = lureActive, lureBonus = lureBonus, owned = self.owned,
	}, noEscape)
	advice.zoneData, advice.water = zoneData, water
	return advice
end

-- Inputs for Advisor.Advise / RankPlaces from your current state.
function P:AdviceInput()
	local skill, lureBonus, lureActive = self:Skill()
	return { rank = self.rank, skill = skill, lureActive = lureActive, lureBonus = lureBonus, owned = self.owned }
end

-- Coalesce bursts of events into one "PLAYER_CHANGED" message.
local pending = false
local function Changed()
	if pending then return end
	pending = true
	C_Timer.After(0.1, function()
		pending = false
		ns:Fire("PLAYER_CHANGED")
	end)
end
P.Changed = Changed

function P:RefreshAll()
	self:RefreshGear()
	self:RefreshSkill()
	self:RefreshBags()
	self:RefreshZone()
	Changed()
end

ns:Listen("LOGIN", function() P:RefreshAll() end)
ns:On("PLAYER_ENTERING_WORLD", function() P:RefreshAll() end)
ns:On("SKILL_LINES_CHANGED", function() P:RefreshSkill(); Changed() end)
ns:On("PLAYER_EQUIPMENT_CHANGED", function() P:RefreshGear(); P:RefreshSkill(); Changed() end)
ns:On("UNIT_INVENTORY_CHANGED", function() P:RefreshSkill(); Changed() end, "player")
ns:On("BAG_UPDATE_DELAYED", function() P:RefreshBags(); Changed() end)
for _, event in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do
	ns:On(event, function() P:RefreshZone(); Changed() end)
end
