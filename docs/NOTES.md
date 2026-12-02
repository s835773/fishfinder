# Development notes

Background for anyone working on FishFinder: what WoW Forever is, which game APIs the addon relies on, and why it's built the way it is.

## WoW Forever in one paragraph

World of Warcraft: Forever ("Classic+") launched on November 4, 2026. It keeps the original level-60 world and adds new zones and systems. The client lives in `World of Warcraft/_forever_/`, the product code is `wowf`, and patch 1.60.1 uses TOC interface **16001**. Under the hood it runs the retail ("Mainline") UI code with its own game type, "Camelot", and it inherits the Midnight-era addon restrictions: secret values, protected actions in combat, and secure CVars that addons can't change.

## Where the API facts come from

Forever is newer than most references, so the global functions, events, settings and templates FishFinder uses were checked against Blizzard's own UI source for the Forever branch (build 1.60.1.71139):

- [Gethe/wow-ui-source, `forever` branch](https://github.com/Gethe/wow-ui-source/tree/forever): FrameXML, templates and the generated API docs (`Blizzard_APIDocumentationGenerated`).
- [Ketho/BlizzardInterfaceResources, `forever` branch](https://github.com/Ketho/BlizzardInterfaceResources/tree/forever): lists of C functions, events, CVars (with their "secure" flag) and global strings.
- [Warcraft Wiki: Patch 1.60.1 API changes](https://warcraft.wiki.gg/wiki/Patch_1.60.1/API_changes).

## Facts the code depends on

| Need | Forever API | Notes |
| --- | --- | --- |
| Fishing skill | `C_SkillInfo.GetSkillLineInfoByID(356)` | Classic-style skill line: `rank`, `modifier` (pole, gear and lure), `maxRank`. `GetProfessions` is a fallback. |
| Pole | `GetInventoryItemID("player", 16)` + `C_Item.GetItemInfoInstant` | Weapon class 2, subclass 20 (`Enum.ItemWeaponSubclass.Fishingpole`). The character sheet has no profession tool slot. |
| Lure | `C_Item.GetWeaponEnchantInfo(Enum.WeaponSlot.MainHand)` | Returns a list of `{hasEnchant, timeLeft (ms), ...}`. The old global `GetWeaponEnchantInfo` is gone. |
| Apply lure | `SecureActionButtonTemplate` with `type=item`, `item=<name>`, `target-slot=16` | One hardware click per lure. |
| Cast | Secure button `type=spell`, `spell=Fishing` | Clicked by the `CLICK FishFinderCastButton:LeftButton` binding. |
| Reel in | `SetOverrideBinding(owner, true, key, "INTERACTTARGET")` while the bobber is out | Needs the game's **Enable Interact Key** option (`SoftTargetInteract` = 2 or 3). |
| Casts | `UNIT_SPELLCAST_CHANNEL_START/STOP` + `UnitChannelInfo` | Matched by spell name ("Fishing"), since there are several ranks. |
| Catches | `LOOT_READY` / `LOOT_OPENED` + `IsFishingLoot`, `GetLootSlotInfo`, `GetLootSlotLink` | Handled once per loot window. |
| Escapes, early clicks | `UI_ERROR_MESSAGE` with `ERR_FISH_ESCAPED` / `ERR_FISH_NOT_HOOKED` | |
| Skill-ups | `CHAT_MSG_SKILL` matched against `ERR_SKILL_UP_SI` | |
| Sound boost, bobber marker | `C_CVar.SetTempCVar` / `RemoveTempCVar` | Session-only overlays, the same mechanism Blizzard's gamepad mode uses (`Blizzard_Gamepad/Core.lua`). Only for non-secure CVars. |
| Map pins | `C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(...))` + `C_SuperTrack` | |

## Limits we design around

- **No bite event.** Nothing in the API says when a fish bites. The likely reason is to stop fishing bots. So the HUD learns your usual bite window, the fishing mode makes the splash loud, and the bobber gets a marker. FishFinder never automates a click.
- **Secure CVars.** `C_CVar.SetCVar` has `RequiresNonSecureCVar`, so addons can't change `SoftTargetInteract` or `SoftTargetInteractRange`. FishFinder only reads `SoftTargetInteract` and tells the player to tick **Enable Interact Key**.
- **Combat lockdown.** The HUD holds secure buttons, so showing, hiding, moving, scaling it, setting its attributes and override bindings all wait for combat to end (`ns:AfterCombat`).
- **Every action needs a key press or click.** One key press casts, the next reels in, and one click applies a lure. Nothing is triggered automatically. The security review judged the risk low for that reason; Blizzard's addon policy itself wasn't checked.

## Design decisions

- **Fishing mode** starts with your first cast and ends `lingerSeconds` (default 30) after the last one, or when combat starts.
  - Sound and marker changes are temporary CVar overlays. FishFinder only overlays a value it needs to change, so an overlay Blizzard's gamepad mode set beforehand is left alone. Switching to a gamepad in the middle of fishing isn't covered.
  - The overlays FishFinder made are listed in `FishFinderDB.tempCVars` and cleared again after a `/reload`.
  - Overlays aren't written to the settings file, so a crash shouldn't leave them on. This is inferred from how Blizzard uses them, not yet tested by crashing the client.
  - On clients without temp CVars, values are set normally and the originals are kept in `FishFinderDB.savedCVars` until restored.
  - The Interact arc is overlaid to `1` (your front arc, the gamepad value), not `2`, so a reel-in press is less likely to pick something other than the bobber. Something in front of you could still be picked.
- **Stuck casts recover** (tested in the simulated game only). If the channel-stop event goes missing (loading screen, death), a check shortly after the cast's end time, plus checks on `PLAYER_ENTERING_WORLD` and `PLAYER_DEAD`, end it. Otherwise the key stays on Interact and fishing mode never ends. After a `/reload` mid-cast, the live channel is picked back up without being counted twice.
- **Errors are isolated.** Every event handler, message listener and after-combat job runs through `xpcall` with the game's error handler. A bug in one shows the normal Lua error but doesn't stop the rest.
- **Bite window**: the time from cast to your reel-in click (catches and escapes) is kept for the last 200 casts. The HUD shows the 10th to 90th percentile once there are 5 samples.
- **Catch chance** uses the Classic rule from the Forever guides: `skill - (noEscape - 95) + 5`, capped at 100.
- **Lure choice** prefers a lure in your bags that closes the gap, then the cheapest that would, then the strongest you can use. It sizes the gap against your skill without the active lure, because a new lure replaces the old one.
- **Active lure bonus** is the current skill modifier minus the modifier without a lure; the no-lure modifier is relearned whenever you change poles.
  - If the client doesn't count lures in the modifier, FishFinder uses the lure that left your bags within 10 seconds of a lure starting on the pole, so a lure you sold or banked doesn't count (unless you did that within 10 seconds of putting another lure on).
  - When it can't tell (for example, you logged in with a lure already on), the bonus is reported as unknown rather than guessed.
- **The lure button uses item IDs** (`item:6532`) so it works on any client language. The six Classic lure IDs were checked on forevermastery.com and classicdb.ch, and Camper's Lure (291005) on Wowhead's Forever pages.
- **Names are normalized** (`Util.Key`: lowercase, "Raw " removed) because guides disagree on names like "Raw Plated Armorfish" vs "Plated Armorfish".
- **Guide data vs your data.** Guide tables (Data/Zones.lua) come from early Forever guides that mostly reuse Classic numbers, plus some inferred groupings and subzone names (see the comment at the top of the file). Your own log is shown beside them everywhere.

## Testing

`tests/wowmock.lua` is a small fake WoW API: frames, events, timers, CVars with temp overlays and secure flags, bindings, loot, bags, skills and maps. `tests/run_tests.lua` loads the real addon files in TOC order and plays through a session: login, casting, catches, escapes, early clicks, skill-ups, lures expiring, combat, `/reload` cleanup, every window page and the slash commands. The fake API throws an error if the addon touches a secure CVar or changes protected things in combat.

```
luacheck .
luajit tests/run_tests.lua
```

CI runs both on every push.

## Data sources

- [wowhandbook.com fishing guide](https://wowhandbook.com/professions/fishing/)
- [forevermastery.com fishing guide](https://forevermastery.com/en/professions/fishing)
- [wowforever.be fishing guide](https://wowforever.be/tradeskills/forever/fishing/)
