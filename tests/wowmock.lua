-- A small fake of the WoW API, enough to load FishFinder outside the game and
-- drive it with events. Run the tests with: luajit tests/run_tests.lua
local M = {}

M.state = {
	now = 1000,            -- GetTime()
	combat = false,
	cvars = {},            -- saved values
	tempCVars = {},        -- overlays
	bindings = {},         -- binding command -> { keys }
	overrides = {},        -- key -> command
	loot = nil,            -- { items = { {name, quantity, quality, id} } }
	channel = nil,         -- { name, startMs, endMs, spellID }
	skill = nil,           -- { rank, modifier, maxRank }
	mainHand = nil,        -- item ID
	enchant = nil,         -- { timeLeft = ms }
	bags = {},             -- [bag] = { [slot] = { itemName, itemID, stackCount } }
	zone = "Elwynn Forest", sub = "",
	map = { id = 1, x = 0.5, y = 0.5 },
	chat = {},
	waypoint = nil,
	timers = {},
}
local S = M.state

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
M.frames = {}
local Region = {}
local function noop() end
local regionMeta = {
	__index = function(_, key)
		local method = Region[key]
		if method then return method end
		-- Other widget methods (CamelCase) are no-ops; unset fields stay nil.
		if type(key) == "string" and key:match("^%u") then return noop end
		return nil
	end,
}

local function NewRegion(kind, name, parent)
	local r = setmetatable({
		_kind = kind, _name = name, _parent = parent, _shown = true, _scripts = {}, _attrs = {},
		_events = {}, _points = {},
	}, regionMeta)
	if name then _G[name] = r end
	return r
end
M.NewRegion = NewRegion

function Region:IsShown() return self._shown end
function Region:IsVisible() return self._shown end
function Region:Show()
	local was = self._shown
	self._shown = true
	if not was and self._scripts.OnShow then self._scripts.OnShow(self) end
end
function Region:Hide() self._shown = false end
function Region:SetShown(shown) if shown then self:Show() else self:Hide() end end
function Region:SetScript(name, fn) self._scripts[name] = fn end
function Region:GetScript(name) return self._scripts[name] end
function Region:HookScript(name, fn)
	local old = self._scripts[name]
	self._scripts[name] = function(...)
		if old then old(...) end
		fn(...)
	end
end
function Region:SetAttribute(k, v)
	if S.combat and self._secure then error("SetAttribute on a secure frame in combat") end
	self._attrs[k] = v
end
function Region:GetAttribute(k) return self._attrs[k] end
function Region:RegisterEvent(e) self._events[e] = true end
function Region:RegisterUnitEvent(e) self._events[e] = true end
function Region:SetPoint(...) self._points[#self._points + 1] = { ... } end
function Region:ClearAllPoints() self._points = {} end
function Region:GetPoint() local p = self._points[1] or {} return p[1], p[2], p[3], p[4], p[5] end
function Region:GetName() return self._name end
function Region:SetText(t) self._text = t end
function Region:GetText() return self._text or "" end
function Region:SetChecked(v) self._checked = v end
function Region:GetChecked() return self._checked end
function Region:SetValue(v) self._value = v end
function Region:GetValue() return self._value end
function Region:CreateTexture() return NewRegion("Texture", nil, self) end
function Region:CreateFontString() return NewRegion("FontString", nil, self) end
function Region:CreateAnimationGroup() return NewRegion("AnimationGroup", nil, self) end
function Region:CreateAnimation() return NewRegion("Animation", nil, self) end
function Region:Click(button, down)
	if self._scripts.OnClick then self._scripts.OnClick(self, button or "LeftButton", down) end
end

-- ScrollBox lists: run the row initializer for every element so the row
-- code gets exercised.
function Region:SetDataProvider(provider)
	self._rows = provider.elements
	if self._view and self._view.initializer then
		for _, element in ipairs(provider.elements) do
			self._view.initializer(NewRegion("Button"), element)
		end
	end
end

function CreateFrame(kind, name, parent, template)
	local f = NewRegion(kind, name, parent)
	template = template or ""
	if template:find("BasicFrameTemplate") then f.TitleText = NewRegion("FontString") end
	if template:find("CheckButton") then f.Text = NewRegion("FontString") end
	if template:find("SecureActionButtonTemplate") then f._secure = true end
	M.frames[#M.frames + 1] = f
	return f
end

UIParent = NewRegion("Frame", "UIParent")
GameTooltip = NewRegion("GameTooltip", "GameTooltip")
DEFAULT_CHAT_FRAME = NewRegion("Frame")
function DEFAULT_CHAT_FRAME:AddMessage(msg) S.chat[#S.chat + 1] = msg end
GameTooltip_Hide = function() end
SettingsPanel = NewRegion("Frame")
HideUIPanel = function(frame) frame:Hide() end

function CreateDataProvider(elements) return { elements = elements or {} } end
function CreateScrollBoxListLinearView()
	local view = NewRegion("View")
	function view:SetElementInitializer(_, fn) self.initializer = fn end
	return view
end
ScrollUtil = {
	InitScrollBoxListWithScrollBar = function(box, _, view) box._view = view end,
	AddManagedScrollBarVisibilityBehavior = function() end,
}
ScrollBoxConstants = { RetainScrollPosition = true, DiscardScrollPosition = false }

---------------------------------------------------------------------------
-- Events and timers
---------------------------------------------------------------------------
function M.Fire(event, ...)
	for _, f in ipairs(M.frames) do
		if f._events[event] and f._scripts.OnEvent then
			f._scripts.OnEvent(f, event, ...)
		end
	end
end

local function AddTimer(delay, fn, iterations)
	local t = { at = S.now + delay, fn = fn, delay = delay, iterations = iterations }
	function t:Cancel() self.cancelled = true end
	S.timers[#S.timers + 1] = t
	return t
end

C_Timer = {
	After = function(delay, fn) AddTimer(delay, fn, 1) end,
	NewTimer = function(delay, fn) return AddTimer(delay, fn, 1) end,
	NewTicker = function(delay, fn, iterations) return AddTimer(delay, fn, iterations or math.huge) end,
}

-- Moves the clock forward and runs any timers that come due.
function M.Advance(seconds)
	local target = S.now + seconds
	while true do
		local nextTimer
		for _, t in ipairs(S.timers) do
			if not t.cancelled and t.at <= target and (not nextTimer or t.at < nextTimer.at) then
				nextTimer = t
			end
		end
		if not nextTimer then break end
		S.now = nextTimer.at
		nextTimer.fn(nextTimer)
		nextTimer.iterations = nextTimer.iterations - 1
		if nextTimer.iterations > 0 then
			nextTimer.at = S.now + nextTimer.delay
		else
			nextTimer.cancelled = true
		end
	end
	S.now = target
end

function GetTime() return S.now end
time = os.time
date = os.date
function GetGameTime() return 21, 30 end
function InCombatLockdown() return S.combat end
issecretvalue = function() return false end
-- Errors caught by the addon's SafeCall land here; the tests fail on them.
S.errors = {}
function geterrorhandler()
	return function(err) S.errors[#S.errors + 1] = tostring(err) .. "\n" .. debug.traceback() end
end

---------------------------------------------------------------------------
-- Game data
---------------------------------------------------------------------------
Enum = {
	ItemClass = { Weapon = 2 },
	ItemWeaponSubclass = { Fishingpole = 20 },
	WeaponSlot = { MainHand = 0, OffHand = 1, Ranged = 2 },
}
INVSLOT_MAINHAND = 16
NUM_BAG_SLOTS = 4
ITEM_QUALITY_COLORS = { [0] = { hex = "|cff9d9d9d" }, [1] = { hex = "|cffffffff" }, [2] = { hex = "|cff1eff00" } }
FISHING = "Fishing"
PROFESSIONS_FISHING = "Fishing"
ERR_FISH_ESCAPED = "Your fish got away!"
ERR_FISH_NOT_HOOKED = "No fish are hooked."
ERR_SKILL_UP_SI = "Your skill in %s has increased to %d."
YES, NO = "Yes", "No"
UISpecialFrames, StaticPopupDialogs, SlashCmdList = {}, {}, {}
function StaticPopup_Show(name) S.popup = name end

C_AddOns = { GetAddOnMetadata = function() return "test" end }
C_Spell = {
	GetSpellName = function(id) return (id == 7620 or id == 18248) and "Fishing" or "Other Spell" end,
	GetSpellTexture = function() return 136245 end,
}
function UnitChannelInfo()
	local c = S.channel
	if not c then return nil end
	return c.name, c.name, 136245, c.startMs, c.endMs, true, nil, c.spellID
end

function IsFishingLoot() return S.loot ~= nil end
function GetNumLootItems() return S.loot and #S.loot.items or 0 end
function GetLootSlotInfo(slot)
	local it = S.loot.items[slot]
	return 133890, it.name, it.quantity or 1, nil, it.quality or 1, false, false, nil, true, false
end
function GetLootSlotLink(slot)
	local it = S.loot.items[slot]
	return it.id and ("|cffffffff|Hitem:%d::::::::60:::::|h[%s]|h|r"):format(it.id, it.name) or nil
end

C_SkillInfo = {
	GetSkillLineInfoByID = function(id)
		if id ~= 356 or not S.skill then return nil end
		return { skillID = 356, name = "Fishing", rank = S.skill.rank, modifier = S.skill.modifier, maxRank = S.skill.maxRank }
	end,
}
function GetInventoryItemID(_, slot) return slot == 16 and S.mainHand or nil end
C_Item = {
	GetItemInfoInstant = function(id)
		if id == 6256 then return id, "Weapon", "Fishing Poles", "INVTYPE_2HWEAPON", 132932, 2, 20 end
		return id, "Weapon", "Swords", "INVTYPE_WEAPON", 135274, 2, 7
	end,
	GetWeaponEnchantInfo = function(slot)
		if slot == 0 and S.enchant then
			return { { hasEnchant = true, enchantType = 0, timeLeft = S.enchant.timeLeft, charges = 0, enchantID = 266, enchantIconID = 0 } }
		end
		return {}
	end,
	GetItemIconByID = function() return 134335 end,
}
C_Container = {
	GetContainerNumSlots = function(bag) return S.bags[bag] and 16 or 0 end,
	GetContainerItemInfo = function(bag, slot)
		local it = S.bags[bag] and S.bags[bag][slot]
		if not it then return nil end
		return { itemName = it.itemName, itemID = it.itemID, stackCount = it.stackCount, iconFileID = 134335 }
	end,
}

function GetRealZoneText() return S.zone end
function GetZoneText() return S.zone end
function GetSubZoneText() return S.sub end
C_Map = {
	GetBestMapForUnit = function() return S.map.id end,
	GetPlayerMapPosition = function()
		return { GetXY = function() return S.map.x, S.map.y end }
	end,
	GetMapInfo = function(id) return { name = "Map" .. id } end,
	CanSetUserWaypointOnMap = function() return true end,
	SetUserWaypoint = function(point) S.waypoint = point return true end,
}
C_SuperTrack = { SetSuperTrackedUserWaypoint = function() end }
UiMapPoint = { CreateFromCoordinates = function(mapID, x, y) return { mapID = mapID, x = x, y = y } end }

-- CVars with secure ones that can't be overlaid.
local SECURE_CVARS = { SoftTargetInteract = true, SoftTargetInteractRange = true }
C_CVar = {
	GetCVar = function(name)
		if S.tempCVars[name] ~= nil then return S.tempCVars[name] end
		return S.cvars[name]
	end,
	SetCVar = function(name, value)
		-- Forever's SetCVar has RequiresNonSecureCVar: addons can't set these.
		if SECURE_CVARS[name] then error("SetCVar on a secure CVar") end
		S.cvars[name] = tostring(value)
		return true
	end,
	SetTempCVar = function(name, value)
		if SECURE_CVARS[name] then error("SetTempCVar on a secure CVar") end
		S.tempCVars[name] = tostring(value)
	end,
	RemoveTempCVar = function(name) S.tempCVars[name] = nil end,
}

function GetBindingKey(command)
	local keys = S.bindings[command]
	if keys then return unpack(keys) end
end
function GetBindingText(key) return key end
function SetOverrideBinding(_, _, key, command)
	if S.combat then error("SetOverrideBinding in combat") end
	S.overrides[key] = command
end
function ClearOverrideBindings()
	if S.combat then error("ClearOverrideBindings in combat") end
	S.overrides = {}
end

Settings = {
	RegisterCanvasLayoutCategory = function(_, name) return { name = name } end,
	RegisterAddOnCategory = function(category) S.settingsCategory = category end,
	OpenToCategory = function(id, header) S.openedSettings = { id, header } end,
	KEYBINDINGS_CATEGORY_ID = 99,
}

-- Loads the addon files listed in the TOC, sharing one namespace table.
function M.LoadAddon(tocPath)
	local ns = {}
	local base = tocPath:match("^(.*)/[^/]*$") or "."
	for line in io.lines(tocPath) do
		line = line:gsub("\r", "")
		if line ~= "" and not line:match("^#") then
			local path = base .. "/" .. line:gsub("\\", "/")
			local chunk = assert(loadfile(path))
			chunk("FishFinder", ns)
		end
	end
	return ns
end

return M
