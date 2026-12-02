# FishFinder

An all-in-one fishing companion for **World of Warcraft: Forever** (patch 1.60.1, interface `16001`).

> **Status:** version 0.1.0 has only been tested against a simulated game so far. See [what still needs checking in the game](docs/REVIEW.md#needs-checking-in-the-game).

- **Catch tracker**: logs every catch, every fish that got away and every too-early click. Stats are kept per fish, per zone, per spot and per session.
- **Lure advisor**: shows your skill against the water you're at, how many bites you'll land, and which lure (bait) fixes it. For every fish it shows where you'll land it most often and which lure to use there.
- **Fish finder**: a guide to where each fish lives (zones, coasts, special waters, schools), plus your own best spots with one-click map pins.
- **Fishing HUD**: a cast timer that lights up during *your* usual bite window, a lure timer, catch pop-ups, and one key to cast and reel in.

## About bite alerts

WoW does not tell addons when a fish bites (most likely to stop fishing bots), so no addon can flash at the exact moment of the bite. FishFinder gets you as close as the game allows:

| Aid | What it does |
| --- | --- |
| Bite window | FishFinder records how long after casting you reel in. After 5 catches the HUD's timer bar highlights your usual bite window and glows while you're in it: that's when to watch the bobber. |
| Loud splash | While you fish, sound effects go up to 100% and music and ambient sounds go quiet. Everything goes back to normal 30 seconds after your last cast, or as soon as combat starts. If you've turned all game sound off, it stays off. |
| Bobber marker | Turns on the game's marker icon over your bobber. |
| One key | The same key casts, then reels in while the bobber is out, using the game's Interact key. Every cast and every reel-in is your own key press. |
| Instant feedback | Pop-ups like "Raw Redgill", "Too early: wait for the splash", "Got away! Try Bright Baubles", plus lure expiry warnings. |

## Install

1. On GitHub, click **Code > Download ZIP** and unzip it. You get a folder called `fishfinder-main`.
2. Rename that folder to exactly **`FishFinder`**. The file `FishFinder.toc` must sit directly inside it.
3. Move it into your Forever AddOns folder:
   - Mac: `/Applications/World of Warcraft/_forever_/Interface/AddOns/FishFinder`
   - Windows: `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\FishFinder`
4. Start (or fully restart) the game. A brand-new addon isn't picked up by `/reload`.
5. On the character screen, click **AddOns** and make sure FishFinder is ticked. If it shows as "out of date" after a game patch, tick **Load out of date AddOns**.

Or with git, from the AddOns folder: `git clone https://github.com/s835773/fishfinder.git FishFinder`

## First time in game

Type `/ff`. The Overview page starts with a **Get started** checklist that disappears once you're set up:

1. **Bind a cast key**: Options > Keybindings > AddOns > FishFinder > **Cast / reel in (one key)**. Clicking the checklist item takes you there.
2. **Turn on the Interact key**: Options > Gameplay > Controls > tick **Enable Interact Key**. FishFinder can't switch this on for you (the game protects it), but it tells you when it's off. Until then, right-click the bobber to reel in.
3. Equip a fishing pole, press your key to cast, and press it again when the bobber splashes.

Optional: Options > Gameplay > Controls > **Auto Loot**.

The HUD appears whenever a fishing pole is equipped. It's locked and click-through by default so it never blocks the bobber. To move it, type `/ff hud unlock`, drag it, then `/ff hud lock`.

## Commands

| Command | Does |
| --- | --- |
| `/ff` (or `/fishfinder`) | Open or close the FishFinder window |
| `/ff fish`, `/ff zones`, `/ff log`, `/ff options` | Open a page |
| `/ff where <fish>` | Best places and lure for a fish, e.g. `/ff where sunscale` |
| `/ff hud preview` | Run a pretend 20-second cast so you can see the HUD |
| `/ff hud unlock` / `lock` / `reset` | Move the HUD, lock it again, or put it back in its default spot |
| `/ff session` | Start a new session |
| `/ff help` | List the commands |

FishFinder also shows up in the minimap's addon menu and in **Options > AddOns**.

## The HUD

```
 [cast]  Theramore Isle          Skill 180 (need 225) 45%   [lure]
         [===========|////bite window////|-------]  8.2s   12s left
         Use Bright Baubles (+75)                 14 caught, 2 got away
                   Splash? Press ` to reel in
```

- **Top line**: where you are, then your skill, the skill at which no fish gets away, and the share of bites you'll land. Green means nothing gets away, yellow means most bites are landed, orange means many get away, and red means you're below the skill where fish bite at all.
- **Bar**: your cast. The shaded band is your usual bite window and the bar glows inside it.
- **Lure line**: the lure on your pole and its time left, or the lure to use ("Use" = in your bags, "Get" = buy or make it).
- **Buttons**: the left button casts, the right button puts the suggested lure on your pole.

## The window

- **Overview**: the setup checklist (until you're set up), where you are, your skill against this water, the lure advice and where to get the lure, what bites here, your record in this zone, this session and all-time stats.
- **Fish Guide**: every fish, with a search box. Pick one to see:
  - the best places and lure for your skill
  - schools
  - where you've caught it
  - your best spots (click one for a map pin)
  - a day/night split once you've caught 10
- **Zones**: every zone grouped by skill tier, with how many bites you'd land there. Pick a zone to see its waters, its fish and your record there.
- **Catch Log**: your last 300 catches. Click a row to open that fish in the guide.
- **Options**:
  - when to show the HUD, plus lock, size, preview and reset position
  - pop-ups and lure warnings
  - splash sound, music and ambience while fishing, and sound with the game in the background
  - the bobber marker and one-key fishing
  - how long fishing mode lasts after your last cast
  - a new session, or resetting your statistics

## How the advice works

Each water has a skill at which nothing gets away. Fish start biting 95 points below that. The share of bites you land is `skill - (no-escape skill - 95) + 5`%, capped at 100%; that's the Classic rule the Forever guides use. Your skill includes your pole, gear and lure.

A lure adds skill for a few minutes, and a new one replaces the old. FishFinder suggests, in this order:

1. a lure already in your bags that closes the gap,
2. the cheapest lure that would,
3. if none would, the strongest you can use.

The advice reads like "Use Bright Baubles (+75): lands 100% of bites, now 45%". Hover over it to see where to get the lure.

| Lure | Bonus | Needs skill | Where to get it |
| --- | --- | --- | --- |
| Shiny Bauble | +25 | 1 | Fishing supply vendors |
| Nightcrawlers | +50 | 50 | Fishing supply vendors |
| Aquadynamic Fish Lens | +50 | 50 | Quest reward: Electropellers (Alliance) |
| Camper's Lure (new in Forever, bonus unconfirmed) | +60 | 50 | Random lure from a Fishing Rack (camp object) |
| Bright Baubles | +75 | 100 | Fishing supply vendors |
| Flesh Eating Worm | +75 | 100 | Drops from Rotted Ones in Duskwood |
| Aquadynamic Fish Attractor | +100 | 100 | Engineering, or limited stock at some vendors |

Most of the "where to get it" entries come from Classic data and may differ in Forever.

## Troubleshooting

| Problem | Fix |
| --- | --- |
| The HUD isn't showing | Equip a fishing pole, or use `/ff hud preview`. Check Options > Show it. |
| My key casts again instead of reeling in | Turn on Options > Gameplay > Controls > Enable Interact Key. |
| My key does nothing | Bind it under Keybindings > AddOns > FishFinder. |
| Music went quiet / sound is loud | That's fishing mode. It ends 30 seconds after your last cast (adjustable in Options) or when combat starts. Untick "Make the splash easy to hear" to turn it off. |
| The lure advice looks wrong | Forever's fishing data is still being mapped (see below). Your own catch log is the better guide. |
| A Lua error pops up | Type `/console scriptErrors 1`, reproduce it, and open an issue with the message. |

## Data and accuracy

Forever launched in November 2026, so its fishing data is still being mapped. The guide tables come from early Forever guides ([wowhandbook.com](https://wowhandbook.com/professions/fishing/), [forevermastery.com](https://forevermastery.com/en/professions/fishing), [wowforever.be](https://wowforever.be/tradeskills/forever/fishing/)), which mostly use Classic-era numbers. Only part of the wowhandbook.com page was read, and some zone groupings and subzone names are inferred rather than taken from a guide. Your own catch log sits beside the guide everywhere and is the better source when the two disagree. New Forever zones (Zephras Isle, Mount Hyjal, The Riverglades, Shen'dralas) have no guide data yet; your catches fill them in.

Zone and fish names are matched in English, so the guide tables only fill in on English clients. Tracking, the HUD, the lure button and one-key fishing work in any language.

Everything is saved per account in `WTF/Account/<account>/SavedVariables/FishFinder.lua`. That file holds fish, zones, map spots and times, but no character or account names.

## Development

The global functions, events, settings and UI templates the code uses were checked against Blizzard's Forever UI source (build 71139). It runs on the game's modern ("Mainline") addon API with the Midnight-era restrictions. See [docs/NOTES.md](docs/NOTES.md) for the API facts and design decisions, and [docs/REVIEW.md](docs/REVIEW.md) for the code review.

```
FishFinder.toc     load order
Bindings.xml       key bindings
Core/              events, saved data, player state, tracker, fishing mode, advisor, slash commands
Data/              zones and waters, lures and poles, fish notes
UI/                widgets, HUD, main window and pages
tests/             a fake WoW API and the test suite (not shipped in packages)
docs/              development notes and the code review
```

Run the checks (needs `luajit` and `luacheck`):

```
luacheck .
luajit tests/run_tests.lua
```

The tests load the real addon files against a fake WoW API and play through a fishing session. They cover:
- casting, catches, escapes and skill-ups
- lures, combat and `/reload` cleanup
- missing game events and gamepad overlays
- every page in the window

The fake API raises an error if the addon touches a protected setting or changes protected UI in combat. CI runs both checks on every push.
