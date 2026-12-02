-- "Fishing mode" runs from your first cast until you stop fishing for a while.
-- While it's on, FishFinder can:
--   * make the splash easy to hear (sound effects up, music and ambience off),
--   * put a marker over your bobber (soft-target icon), and
--   * turn your cast key into the Interact key while the bobber is out, so one
--     key casts and reels in. This needs the game's own "Enable Interact Key"
--     option (Options > Gameplay > Controls). That setting is protected, so
--     FishFinder can only check it, not switch it on for you.
-- Everything it changes is put back when fishing mode ends, when combat
-- starts, after a /reload and at logout. Sound and marker changes are
-- temporary overlays (the same mechanism Blizzard's gamepad mode uses), which
-- aren't written to your settings file.
local _, ns = ...

local M = { active = false, armed = false }
ns.FishingMode = M

local BINDING = "CLICK FishFinderCastButton:LeftButton"

-- The binding clicks this button to cast Fishing. It has no art, so it sits
-- off screen.
local castButton = CreateFrame("Button", "FishFinderCastButton", UIParent, "SecureActionButtonTemplate")
castButton:SetSize(1, 1)
castButton:SetPoint("TOPRIGHT", UIParent, "TOPLEFT", -50, 50)
castButton:RegisterForClicks("AnyUp", "AnyDown")
ns:AfterCombat("castButton", function()
	castButton:SetAttribute("type", "spell")
	castButton:SetAttribute("spell", ns.FISHING)
end)
M.castButton = castButton

local bindingOwner = CreateFrame("Frame")

function M.BindingKeys()
	return GetBindingKey(BINDING)
end

-- True when the game's Interact key works with keyboard and mouse
-- (softTargetInteract has the Kbm flag: 2 or 3).
function M.InteractKeyOn()
	local value = C_CVar and C_CVar.GetCVar and tonumber(C_CVar.GetCVar("SoftTargetInteract"))
	if not value then return true end
	return value % 4 >= 2
end

---------------------------------------------------------------------------
-- CVars. Temporary overlays (C_CVar.SetTempCVar) are never saved to your
-- config. If a client lacks them, FishFinder sets the value normally and
-- keeps the original in FishFinderDB.savedCVars until it's restored.
-- Secure CVars (like SoftTargetInteract) are never touched: addons can't.
---------------------------------------------------------------------------
local function CVarExists(cvar)
	return C_CVar and C_CVar.GetCVar and C_CVar.GetCVar(cvar) ~= nil
end

local function SetSaved(cvar, value)
	if not CVarExists(cvar) or InCombatLockdown() then return end
	local saved = ns.db.savedCVars
	local current = C_CVar.GetCVar(cvar)
	if saved[cvar] == nil then
		saved[cvar] = current
	end
	if current ~= value then
		pcall(C_CVar.SetCVar, cvar, value)
	end
end

local function RestoreSaved()
	for cvar, original in pairs(ns.db.savedCVars) do
		pcall(C_CVar.SetCVar, cvar, original)
		ns.db.savedCVars[cvar] = nil
	end
end

local function SameValue(a, b)
	return a == b or (tonumber(a) ~= nil and tonumber(a) == tonumber(b))
end

local function SetTemp(cvar, value)
	if not CVarExists(cvar) then return end
	-- Already set (by you, or by Blizzard's gamepad mode, which uses the same
	-- overlays): leave it alone, so we don't remove an overlay that was there first.
	if SameValue(C_CVar.GetCVar(cvar), value) then return end
	if C_CVar.SetTempCVar and pcall(C_CVar.SetTempCVar, cvar, value) then
		ns.db.tempCVars[cvar] = true
	else
		SetSaved(cvar, value)
	end
end

local function ClearTemps()
	for cvar in pairs(ns.db.tempCVars) do
		if C_CVar.RemoveTempCVar then
			pcall(C_CVar.RemoveTempCVar, cvar)
		end
		ns.db.tempCVars[cvar] = nil
	end
end

---------------------------------------------------------------------------
-- One key: while the bobber is out, the cast key presses Interact instead.
---------------------------------------------------------------------------
local warnedInteract = false

function M:Arm()
	if self.armed or not ns.db.settings.oneKey or InCombatLockdown() then return end
	local keys = { M.BindingKeys() }
	if not M.InteractKeyOn() then
		-- Without the Interact key a second press would recast and lose the fish.
		if #keys > 0 and not warnedInteract then
			warnedInteract = true
			ns.Print("Your cast key can't reel in yet: turn on Options > Gameplay > Controls > Enable Interact Key. Until then, right-click the bobber.")
		end
		return
	end
	for _, key in ipairs(keys) do
		SetOverrideBinding(bindingOwner, true, key, "INTERACTTARGET")
	end
	self.armed = #keys > 0
end

function M:Disarm()
	if not self.armed then return end
	if InCombatLockdown() then
		ns:AfterCombat("disarm", function() M:Disarm() end)
		return
	end
	ClearOverrideBindings(bindingOwner)
	self.armed = false
end

---------------------------------------------------------------------------
-- Enter / leave
---------------------------------------------------------------------------
function M:Enter()
	if self.leaveTimer then
		self.leaveTimer:Cancel()
		self.leaveTimer = nil
	end
	if self.active then return end
	self.active = true
	local s = ns.db.settings
	-- If you've turned all game sound off, FishFinder leaves it off.
	if s.soundBoost then
		SetTemp("Sound_EnableSFX", "1")
		SetTemp("Sound_SFXVolume", "1")
		if s.muteMusic then SetTemp("Sound_EnableMusic", "0") end
		if s.muteAmbience then SetTemp("Sound_EnableAmbience", "0") end
		if s.soundInBackground then SetTemp("Sound_EnableSoundWhenGameIsInBG", "1") end
	end
	if s.bobberIcon then
		SetTemp("SoftTargetIconGameObject", "1")
		SetTemp("SoftTargetIconInteract", "1")
	end
	if s.oneKey then
		-- Let Interact pick up the bobber anywhere in your front arc, not only
		-- dead ahead (the value Blizzard's gamepad mode uses). Not "2", which
		-- would also reach things beside and behind you.
		SetTemp("SoftTargetInteractArc", "1")
	end
	ns:Fire("FISHING_MODE", true)
end

function M:Leave()
	if self.leaveTimer then
		self.leaveTimer:Cancel()
		self.leaveTimer = nil
	end
	if not self.active then return end
	self.active = false
	ClearTemps()
	ns:AfterCombat("restoreCVars", RestoreSaved)
	self:Disarm()
	ns:Fire("FISHING_MODE", false)
end

-- Ends fishing mode once you've gone lingerSeconds without casting.
function M:StartLeaveTimer()
	if self.leaveTimer then
		self.leaveTimer:Cancel()
	end
	self.leaveTimer = C_Timer.NewTimer(ns.db.settings.lingerSeconds or 30, function()
		M.leaveTimer = nil
		if not ns.Tracker.casting then
			M:Leave()
		end
	end)
end

-- Re-apply after a settings change.
function M:Refresh()
	if not self.active then return end
	self:Leave()
	self:Enter()
	if ns.Tracker.casting then
		self:Arm()
	else
		self:StartLeaveTimer() -- Leave cancelled the old one
	end
end

local disarmTimer

ns:Listen("CAST_START", function()
	if disarmTimer then
		disarmTimer:Cancel()
		disarmTimer = nil
	end
	M:Enter()
	M:Arm()
end)

ns:Listen("CAST_STOP", function()
	-- Give the key time to come back up before it goes back to casting, so a
	-- reel-in press doesn't also start a new cast.
	disarmTimer = C_Timer.NewTimer(0.6, function()
		disarmTimer = nil
		if not ns.Tracker.casting then
			M:Disarm()
		end
	end)
	M:StartLeaveTimer()
end)

-- Fishing mode ends when combat starts, so you hear the fight normally.
ns:On("PLAYER_REGEN_DISABLED", function()
	M:Leave()
end)

-- Clean up anything left over from a /reload mid-fishing.
ns:Listen("DB_READY", function()
	ClearTemps()
	ns:AfterCombat("restoreCVars", RestoreSaved)
end)

ns:On("PLAYER_LOGOUT", function()
	ClearTemps()
	if not InCombatLockdown() then
		RestoreSaved()
	end
end)
