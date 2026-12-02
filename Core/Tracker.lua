-- Watches your casts, catches, escapes and skill-ups, and records them.
-- Fires: CAST_START(start, finish), CAST_STOP, CATCH(items, ctx), ESCAPED,
--        TOO_EARLY, SKILL_UP(rank)
local _, ns = ...
local Util = ns.Util

local T = { casting = false }
ns.Tracker = T

local fishingSpells = {}

-- Fishing has several ranks with different spell IDs; match on the name.
function T.IsFishingSpell(spellID)
	if not spellID or ns.IsSecret(spellID) then return false end
	local known = fishingSpells[spellID]
	if known == nil then
		local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
		if not name then return false end -- not loaded yet; ask again next time
		known = name == ns.FISHING
		fishingSpells[spellID] = known
	end
	return known
end

-- A session is your catches since login or since a 20 minute break.
local SESSION_GAP = 20 * 60

function T:Session()
	local now = time()
	local s = self.session
	if not s or now - s.last > SESSION_GAP then
		s = { start = now, last = now, casts = 0, catches = 0, escapes = 0, early = 0, fish = {} }
		self.session = s
	end
	s.last = now
	return s
end

function T:ResetSession()
	self.session = nil
	ns:Fire("SESSION_RESET")
end

local function StopCast()
	if not T.casting then return end
	T.casting = false
	T.lastStop = GetTime()
	ns:Fire("CAST_STOP")
end

-- The stop event can go missing (loading screen, death). If the channel is
-- gone but we still think it's running, end it so the key goes back to
-- casting and fishing mode can time out.
local function CheckStillCasting(castID)
	if T.casting and (castID == nil or castID == T.castID) and not UnitChannelInfo("player") then
		StopCast()
	end
end

-- Checks again shortly after the cast should have ended.
function T:WatchCastEnd()
	local castID = T.castID
	local duration = T.castEnd and (T.castEnd - GetTime()) or 30
	C_Timer.After(math.max(1, duration) + 2, function() CheckStillCasting(castID) end)
end

ns:On("UNIT_SPELLCAST_CHANNEL_START", function(_, _, spellID)
	if not T.IsFishingSpell(spellID) then return end
	T.casting = true
	T.castID = (T.castID or 0) + 1
	T.castStart, T.castEnd = GetTime(), nil
	local _, _, _, startMs, endMs = UnitChannelInfo("player")
	if startMs and endMs and not ns.IsSecret(startMs) then
		T.castStart, T.castEnd = startMs / 1000, endMs / 1000
	end
	T:WatchCastEnd()

	local P = ns.Player
	P:RefreshZone()
	ns.DB.RecordCast(P.zone, P.sub)
	local s = T:Session()
	s.casts = s.casts + 1
	ns:Fire("CAST_START", T.castStart, T.castEnd)
end, "player")

ns:On("UNIT_SPELLCAST_CHANNEL_STOP", function(_, _, spellID)
	if not T.casting then return end
	if spellID and not ns.IsSecret(spellID) and not T.IsFishingSpell(spellID) then return end
	StopCast()
end, "player")

-- After a /reload in the middle of a cast, pick the cast back up (it was
-- already counted before the reload).
local function ResumeCast()
	if T.casting then return end
	local _, _, _, startMs, endMs, _, _, spellID = UnitChannelInfo("player")
	if not startMs or ns.IsSecret(startMs) or not T.IsFishingSpell(spellID) then return end
	T.casting = true
	T.castID = (T.castID or 0) + 1
	T.castStart, T.castEnd = startMs / 1000, endMs / 1000
	T:WatchCastEnd()
	ns:Fire("CAST_START", T.castStart, T.castEnd)
end

ns:On("PLAYER_ENTERING_WORLD", function()
	CheckStillCasting()
	ResumeCast()
end)
ns:On("PLAYER_DEAD", function() CheckStillCasting() end)

-- Seconds since the cast began, used to learn your bite timing.
local function TakeBiteDelay()
	local start = T.castStart
	T.castStart = nil
	if not start then return nil end
	local delay = GetTime() - start
	if delay > 0 and delay < 60 then
		return delay
	end
end

local lootHandled = false

local function HandleLoot()
	if lootHandled or not IsFishingLoot() then return end
	lootHandled = true
	local items = {}
	for slot = 1, GetNumLootItems() do
		local icon, name, quantity, currencyID, quality, _, _, _, _, isCoin = GetLootSlotInfo(slot)
		if name and name ~= "" and not isCoin and not currencyID then
			items[#items + 1] = {
				name = name,
				id = Util.ItemIDFromLink(GetLootSlotLink(slot)),
				icon = icon,
				quality = quality,
				count = (quantity and quantity > 0) and quantity or 1,
			}
		end
	end
	if #items == 0 then return end

	local delay = TakeBiteDelay()
	ns.DB.AddBite(delay)
	local P = ns.Player
	P:RefreshZone()
	local mapID, x, y = P:Position()
	local ctx = { zone = P.zone, sub = P.sub, mapID = mapID, x = x, y = y, hour = (GetGameTime()), time = time(), delay = delay }
	ns.DB.RecordCatch(items, ctx)

	local s = T:Session()
	s.catches = s.catches + 1
	for _, item in ipairs(items) do
		local key = Util.Key(item.name)
		s.fish[key] = (s.fish[key] or 0) + item.count
	end
	ns:Fire("CATCH", items, ctx)
end

ns:On("LOOT_READY", HandleLoot)
ns:On("LOOT_OPENED", HandleLoot)
ns:On("LOOT_CLOSED", function() lootHandled = false end)

ns:On("UI_ERROR_MESSAGE", function(_, message)
	if message == ERR_FISH_ESCAPED then
		ns.DB.AddBite(TakeBiteDelay())
		local P = ns.Player
		P:RefreshZone()
		ns.DB.RecordEscape(P.zone, P.sub)
		local s = T:Session()
		s.escapes = s.escapes + 1
		ns:Fire("ESCAPED")
	elseif message == ERR_FISH_NOT_HOOKED then
		ns.DB.RecordEarly()
		local s = T:Session()
		s.early = s.early + 1
		ns:Fire("TOO_EARLY")
	end
end)

local skillUpPattern
ns:On("CHAT_MSG_SKILL", function(message)
	if not ERR_SKILL_UP_SI or type(message) ~= "string" or ns.IsSecret(message) then return end
	skillUpPattern = skillUpPattern or Util.FormatToPattern(ERR_SKILL_UP_SI)
	local skill, rank = message:match(skillUpPattern)
	if skill == ns.FISHING and rank then
		ns:Fire("SKILL_UP", tonumber(rank))
	end
end)
