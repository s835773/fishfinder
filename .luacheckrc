-- luacheck config: WoW uses Lua 5.1.
std = "lua51"
max_line_length = false
exclude_files = { "tests/" }

-- Globals FishFinder defines.
globals = {
	"FishFinderDB",
	"FishFinder_Toggle",
	"FishFinder_OnAddonCompartmentClick",
	"FishFinder_OnAddonCompartmentEnter",
	"FishFinder_OnAddonCompartmentLeave",
	"BINDING_HEADER_FISHFINDER",
	"BINDING_NAME_FISHFINDER_TOGGLE",
	"SLASH_FISHFINDER1",
	"SLASH_FISHFINDER2",
	"SlashCmdList",
	"StaticPopupDialogs",
	"UISpecialFrames",
	"_G",
}

-- Game API used by FishFinder (all checked against the WoW Forever 1.60.1 UI source).
read_globals = {
	"C_AddOns", "C_Container", "C_CVar", "C_Item", "C_Map", "C_SkillInfo", "C_Spell", "C_SuperTrack", "C_Timer",
	"ClearOverrideBindings", "CreateDataProvider", "CreateFrame", "CreateScrollBoxListLinearView",
	"DEFAULT_CHAT_FRAME", "Enum", "GameTooltip", "GameTooltip_Hide",
	"GetBindingKey", "GetBindingText", "GetGameTime", "GetInventoryItemID", "GetLootSlotInfo", "GetLootSlotLink",
	"GetNumLootItems", "GetProfessionInfo", "GetProfessions", "GetRealZoneText", "GetSubZoneText", "GetTime",
	"GetWeaponEnchantInfo", "GetZoneText", "geterrorhandler", "HideUIPanel", "InCombatLockdown", "IsFishingLoot", "issecretvalue",
	"ITEM_QUALITY_COLORS", "INVSLOT_MAINHAND", "NUM_BAG_SLOTS", "NUM_TOTAL_EQUIPPED_BAG_SLOTS",
	"ScrollBoxConstants", "ScrollUtil", "SetOverrideBinding", "Settings", "SettingsPanel", "StaticPopup_Show",
	"UiMapPoint", "UIParent", "UnitChannelInfo", "date", "time",
	-- strings
	"ERR_FISH_ESCAPED", "ERR_FISH_NOT_HOOKED", "ERR_SKILL_UP_SI", "FISHING", "PROFESSIONS_FISHING", "YES", "NO",
}

-- Methods often ignore their implicit self.
self = false
