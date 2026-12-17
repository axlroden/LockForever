# Pytte Lock

A warlock helper for **WoW Forever**: your *Pytte's Warlock Stats* WeakAura as a panel, a
click-to-summon queue, soulstone announcements and a proc bar, all with profiles.

## Features

- **Stats panel** - shadow and fire spell damage (with Demonic Sacrifice and the Naxxramas
  undead bonus), spell crit, hit, Mp5, healthstone and soulstone status, and gold made or lost this session (hover for
  earned / spent / total, shift-click to start over). Hit includes Suppression (all
  spells on Forever). Pick which lines to show. **Click the panel** for the summon menu.
- **Summon menu** - your whole group as class-coloured buttons, people who typed `123` first.
  **Left-click** a name to cast Ritual of Summoning on them, **right-click** to target.
- **Summon queue** - people type `123` (or your keywords) in say, party, raid, whisper, yell or
  guild; `-123` leaves. **Left-click** a name to target them, **right-click** to cast Ritual of
  Summoning, **middle-click** or `x` to remove. *Summon next* summons the first in line.
  Shows waiting time and pending / accepted / declined. Announces and whispers on cast.
- **Soulstone** - announces and whispers when you stone someone, keeps a 30 minute timer,
  tells you when the stoned player dies (stone spent).
- **Proc bar** - trinket, enchant, set and talent procs (and on-use trinket buffs) as icons with
  a timer, sitting just above the Cooldown Manager (Blizzard's or EllesmereUI's), or anywhere
  you drag it. Pick which procs to track, or add your own buff names / spell ids.
- **Boss debuffs** - Curse of the Elements, Curse of Recklessness and Faerie Fire while you
  target a boss: dim with a green edge while they're up, bright red with MISSING when not.
  Anyone's counts, and it keeps working in combat.
- **Profiles** - named setups (Raid, Dungeon, Solo...) with their own trackers, messages and
  positions. Create, switch, copy, reset and delete them in the settings.

**Moving things:** Shift + drag moves the stats panel, the proc bar and the pet button at any time. The
settings, the summon queue and the summon menu move with a plain drag (the menu then opens where
you left it). Frames with click buttons only move out of combat.

Settings open in Pytte Lock's own window (tabs: General, Stats, Summons, Soulstone, Procs,
Channels, Debuffs): the gear on the stats panel or the queue, right-click the minimap icon, or `/plock`.

## Commands

| Command | |
|---|---|
| `/plock` | Open the settings |
| `/plock summon` | Show / hide the summon queue |
| `/plock menu` | Show / hide the summon menu (your group) |
| `/plock procs` | Preview the proc bar |
| `/plock debuffs` | Say which boss debuffs your target has |
| `/plock auras` | List your buffs with their spell ids (for custom procs) |
| `/plock gold [reset]` | Gold earned / spent this session; `reset` starts a new session |
| `/plock stats` | Turn the stats panel on or off |
| `/plock unlock` / `/plock lock` | Show every frame (even empty bars) to place them; plain drag moves them |
| `/plock profile <name>` | Switch to (or create) a profile |
| `/plock resetpos` | Put every frame back in its default spot |

## Notes for WoW Forever

Forever runs on the modern engine, so some information can be hidden from addons during
combat or encounters. The stats panel still shows values then (without the extra math),
the proc bar is drawn by the game's own aura
container (filtered to the tracked spell ids, so it keeps working in combat), and the summon queue and menu can only be rebuilt out of
combat (secure click buttons can't change in combat; new requests appear afterwards).

## License

MIT. See [LICENSE](LICENSE).
