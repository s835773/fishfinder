# Code review: December 2, 2026

Three separate reviews covered FishFinder 0.1.0: bugs, security and usability. Each finding was checked against the code before it was fixed. Some game-behaviour claims (for example, which Settings calls are blocked in combat) are the reviewers' own reading of Blizzard's Forever UI source (build 71139).

The review added six tests, for 40 in total. All pass and `luacheck` is clean. These fixes have no test of their own:

- dragging the HUD by its bar, and finishing a drag after combat
- keeping the HUD in place when it's resized
- the spell-name cache
- not opening key bindings, or closing the Settings panel, in combat
- leaving a muted game muted
- updating the HUD bar text less often
- most wording and layout changes

Nothing has been run in the real game yet.

**Correction, December 2, 2026:** an earlier version of this page said every fix had a test and every finding was checked against Blizzard's source. Both were wrong. The lure sources and Camper's Lure ID were also corrected.

## Bugs

| Finding | Severity | Status |
| --- | --- | --- |
| Changing a sound or marker option during the 30-second wind-down left fishing mode on until the next cast or combat. | Medium | Fixed: the wind-down timer restarts after a settings change. |
| The lure bonus could be counted twice. This happened after a login or `/reload` with a lure on, or after any lure left your bags (sold, banked), which overstated your skill by up to +100. | Medium | Fixed. A lure only counts if it leaves your bags within 10 seconds of a lure starting on the pole. The no-lure bonus is relearned on pole changes. The bonus shows as unknown when it can't be told. |
| A missed "cast stopped" event (loading screen, death) left your key stuck on Interact and fishing mode on. | Low-medium | Fixed: checks after the cast's end time, on loading screens and on death. A cast still running after `/reload` is picked back up. |
| The HUD couldn't be dragged by its timer bar, which covers most of it. | Low-medium | Fixed: the bar only takes hover; clicks and drags go to the HUD. |
| The lure button used the English item name, so it failed on other client languages. | Low | Fixed: it uses `item:<id>` (IDs checked afterwards). Guide tables are still English-only (see below). |
| The HUD jumped on screen when you changed its size. | Low | Fixed: its center stays put. |
| One failing event handler stopped the rest from running. | Low | Fixed: every handler runs through `xpcall` with the game's error handler. |
| The spell-name cache stored "not Fishing" when the name wasn't loaded yet. | Low | Fixed: a missing name isn't cached. |

## Security and safety

Nothing high-severity was found. FishFinder doesn't automate anything:
- every cast is a key press or click on a secure button;
- every reel-in is the game's own Interact binding on a key press;
- applying a lure is a click;
- the HUD's bite window comes from your past timings, never from detecting a bite.

| Finding | Severity | Status |
| --- | --- | --- |
| Opening key bindings or closing the Settings panel in combat would trigger "Interface action failed because of an AddOn". | Low-medium | Fixed: both are guarded; FishFinder prints a message instead. |
| Your cast key could stay on Interact if the stop event was missed. | Low | Fixed (see Bugs). |
| Sound kept playing with the game in the background, on by default. | Low | Fixed: now off by default. Fishing mode no longer turns all game sound back on if you'd muted it. |
| The Interact arc was widened to "anywhere", which could reach a vendor or mailbox beside you. | Low | Reduced: it uses your front arc (`1`), the same value Blizzard's gamepad mode uses. Something in front of you could still be picked. |
| Ending fishing mode could remove an overlay Blizzard's gamepad mode had set. | Low | Reduced: FishFinder leaves a setting alone if it already has the value it needs. Switching to a gamepad in the middle of fishing isn't covered. |
| Dragging the HUD when combat starts mid-drag. | Low | Fixed: the drag finishes after combat. |
| CI had default permissions, a tag-pinned action and stored credentials. | Low | Fixed: `contents: read`, checkout pinned by commit SHA, `persist-credentials: false`. |
| The local git identity includes the machine's hostname. | Info | Commits are made with the GitHub no-reply address; nothing personal is in the repo or its history. |
| The HUD bar updated its text every frame. | Info | Fixed: only when the shown value changes. |

Checked and found safe:
- **Protected settings.** No secure CVar is written; `SoftTargetInteract` is only read.
- **Combat lockdown.** Override bindings and attributes are only changed out of combat, and the HUD is only shown, hidden, moved or scaled out of combat.
- **Globals.** Only FishFinder's own globals are written, and no Blizzard functions are hooked or replaced.
- **Text from outside.**
  - Slash arguments are never used as format strings.
  - Searches use plain matching.
  - The skill-up pattern escapes all special characters.
  - Secret values are checked before use.
- **Saved data.** It is bounded: the log keeps 300 entries and bite times keep 200. It holds no names.

## Usability

| Finding | Status |
| --- | --- |
| The setup hints on the HUD were too long and got cut off at the important part. | Fixed: short hints such as "Turn on Interact Key: Gameplay > Controls". |
| With the Interact key off, pressing the key again recast and lost the fish, and nothing said why. | Fixed: one chat warning, and the HUD says "Splash? Right-click the bobber". |
| No first-run guidance. | Fixed: a one-time welcome message and a "Get started" checklist on the Overview. |
| Preview and Reset position ran behind the FishFinder window. | Fixed: the window closes first. |
| "Skill 245 / 300" read like "out of the 300 cap". | Fixed: "Skill 245 (need 300) 80%". |
| "Chance" meant two different things (share of catches vs bites landed). | Fixed: "share" vs "lands N% of bites". |
| Text was cut off in the Zones pane, and controls overlapped on the Options page. | Fixed: wrap widths per pane; the Set key button follows the text above it. |
| The Options page didn't update after you bound a key. | Fixed. |
| "Need X" vs "Get X", "lost" vs "got away", "safe at" jargon, a doubled "(quest)". | Fixed: "Use/Get", "got away", "no escapes at"; the duplicate is gone. |
| Lure advice didn't say where to get the lure. | Fixed: shown on the Overview and in tooltips. |
| "Skill too low" showed as a grey "No lure". | Fixed: an orange "Skill too low, even with a lure". |
| The HUD was unlocked by default, so it took clicks. | Fixed: it's locked (click-through) by default; `/ff hud unlock` moves it. |
| No setting for how long fishing mode lasts, and the HUD-mode button gave no hint. | Fixed: a 10-120 s setting and a tooltip. |
| The bite-window glow pulsed fast and pulled the eye off the bobber. | Fixed: a slower, gentler pulse. |
| The default HUD spot could overlap the game's cast bar. | Moved up to 260 px; confirm in game. |
| Minor fixes. | Fixed: the minimap tooltip, `/ff hud reset` feedback, "You've caught N", and the day/night split now waits for 10 catches. |

## Not done yet

- **Guide data in other languages.** The zone and fish tables are matched by English name. Everything else works on any client.
- **A separate "splash volume" setting.** Sound effects go to 100% while fishing. The tooltip says so, and the boost can be turned off.
- **Window text size.** The HUD can be scaled; the window can't yet.

## Needs checking in the game

These can't be confirmed from the source code alone:

1. Does Interact reach the bobber at normal casting distance? `SoftTargetInteractRange` defaults to 10 yards and addons can't change it. Other Forever addons report it works.
2. Does the skill modifier include the lure bonus? FishFinder handles both cases.
3. Are temporary sound settings really gone after a client crash?
4. Where should the HUD sit relative to the game's cast bar and action bars?
5. Does the layout look right in the real client: text widths, the Options page and the HUD?
