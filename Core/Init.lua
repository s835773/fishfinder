-- FishFinder: shared namespace, event dispatch and small helpers every module uses.
local ADDON, ns = ...

ns.ADDON = ADDON
ns.VERSION = "0.1.0"
if C_AddOns and C_AddOns.GetAddOnMetadata then
	ns.VERSION = C_AddOns.GetAddOnMetadata(ADDON, "Version") or ns.VERSION
end

-- Localized name of the Fishing skill/spell ("Fishing" on English clients).
ns.FISHING = PROFESSIONS_FISHING or FISHING or "Fishing"
ns.FISHING_SKILL_ID = 356
ns.MAINHAND_SLOT = INVSLOT_MAINHAND or 16

-- Key-binding labels (shown under Options > Keybindings > AddOns).
BINDING_HEADER_FISHFINDER = "FishFinder"
_G["BINDING_NAME_CLICK FishFinderCastButton:LeftButton"] = "Cast / reel in (one key)"
BINDING_NAME_FISHFINDER_TOGGLE = "Toggle the FishFinder window"

---------------------------------------------------------------------------
-- Internal messages: ns:Listen("CATCH", fn) / ns:Fire("CATCH", ...)
---------------------------------------------------------------------------
local listeners = {}

-- Runs fn so an error is reported (the usual Lua error pop-up) without
-- stopping the other handlers. WoW's xpcall passes extra arguments.
local function SafeCall(fn, ...)
	return xpcall(fn, geterrorhandler(), ...)
end
ns.SafeCall = SafeCall

function ns:Listen(message, fn)
	listeners[message] = listeners[message] or {}
	table.insert(listeners[message], fn)
end

function ns:Fire(message, ...)
	local list = listeners[message]
	if not list then return end
	for i = 1, #list do
		SafeCall(list[i], ...)
	end
end

---------------------------------------------------------------------------
-- Game events: ns:On("LOOT_READY", fn) or ns:On("UNIT_...", fn, "player")
---------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local handlers = {}

function ns:On(event, fn, unit)
	if not handlers[event] then
		handlers[event] = {}
		if unit then
			eventFrame:RegisterUnitEvent(event, unit)
		else
			eventFrame:RegisterEvent(event)
		end
	end
	table.insert(handlers[event], fn)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
	local list = handlers[event]
	for i = 1, #list do
		SafeCall(list[i], ...)
	end
end)

---------------------------------------------------------------------------
-- Work that touches protected things (secure buttons, override bindings,
-- moving the HUD) can't run in combat. Queue it, keyed so repeats collapse.
---------------------------------------------------------------------------
local afterCombat = {}

function ns:AfterCombat(key, fn)
	if not InCombatLockdown() then
		fn()
	else
		afterCombat[key] = fn
	end
end

ns:On("PLAYER_REGEN_ENABLED", function()
	for key, fn in pairs(afterCombat) do
		afterCombat[key] = nil
		SafeCall(fn)
	end
end)

---------------------------------------------------------------------------
-- Misc
---------------------------------------------------------------------------
function ns.Print(msg, ...)
	if select("#", ...) > 0 then
		msg = msg:format(...)
	end
	DEFAULT_CHAT_FRAME:AddMessage("|cff4fc3f7FishFinder|r " .. msg)
end

-- Midnight-era clients can hand addons "secret" values in restricted
-- situations. Treat them as unknown.
function ns.IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value) and true or false
end

ns:On("ADDON_LOADED", function(name)
	if name ~= ADDON then return end
	ns.DB.Init()
	ns:Fire("DB_READY")
end)

ns:On("PLAYER_LOGIN", function()
	ns:Fire("LOGIN")
end)
