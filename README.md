# Lock Forever

A highly opinionated warlock addon for **WoW Forever**: a panel with your stones, shards, demons
and stats, a click-to-summon queue, soulstone announcements, a proc bar, a Wrack bar and boss
debuffs, all with profiles. It only loads on warlocks: on any other class it switches itself off for
that character.

**Opinionated** means it's built around how I play my warlock: what it shows, what it leaves out and
how it looks are my own choices. A lot can be switched off, moved or resized, but it isn't trying to
be everything for everyone.

## Features

- **Panel** - a slim strip or big numbers: shadow and fire spell damage (with Demonic Sacrifice
  and the Naxxramas undead bonus), spell crit, hit, Mp5, and gold made or lost this session
  (shift-click to start over). Hover one for the details. Hit includes Suppression (all spells on
  Forever). Pick which ones to show. **Click the panel** for the summon menu, **right-click** for
  the settings.
  **Healthstone, Soulstone and Firestone / Spellstone icons**: click to make one, click
  again to use it (heal yourself, soulstone your target, or put it on your weapon). Green edge:
  it's in your bags. A number: it's in use, with the time left. Firestone and Spellstone share one
  button: hover it to pick the other, and it stays on the one you used last.
  Next to them, how many **soul shards** you carry.
- **Pet button** - in the panel or on its own spot: click for your last demon, right-click for
  Demonic Sacrifice, hover for all your demons, Inferno and Ritual of Doom included. Shift-click
  one to use Fel Domination first. Grey: you can't cast it now.
- **Other bars** - Naowh Forever's top bar and the game's micro menu can take the panel's look and
  hang on any side of it, so they form one strip. Off by default; on the Panel page.
- **Summon menu** - your whole group as class-coloured buttons, people who typed `123` first,
  with distance and zone under each name (green: already next to you).
  **Left-click** a name to cast Ritual of Summoning on them, **right-click** to target.
- **Summon queue** - people type `123` (or your keywords) in say, party, raid, whisper, yell or
  guild; `-123` leaves. **Left-click** a name to target them, **right-click** to cast Ritual of
  Summoning, **middle-click** or `x` to remove. *Summon next* summons the first in line.
  Shows waiting time and pending / accepted / declined. Announces and whispers on cast.
- **Soulstone** - announces and whispers when you stone someone, keeps a 30 minute timer,
  tells you when the stoned player dies (stone spent).
- **Give Healthstone** - a button under the trade window that puts your best healthstone in the
  trade. You still press Trade yourself.
- **Soul shard cleanup** - keeps your shards at a number you pick by deleting the extra ones while
  you move. Off until you turn it on.
- **Proc bar** - trinket, enchant, set, talent and racial procs, on-use buffs and potions as icons with
  a timer, sitting just above the Cooldown Manager (Blizzard's or EllesmereUI's), or anywhere
  you drag it. Pick which procs to track, or add your own buff names / spell ids.
- **Wrack bar** - takes the place of your cast bar while you channel Wrack and shows when you can
  stop without losing a bonus tick of Corruption, Bane of Agony or Siphon Life: the bar is green
  while it's safe.
- **Channel tick marks** - a thin line on the cast bar at each tick of Drain Life, Drain Soul,
  Drain Mana, Hellfire, Rain of Fire, Health Funnel and Wrack.
- **Boss debuffs** - Curse of the Elements, Curse of Recklessness and Faerie Fire while you
  target a boss: dim with a green edge and the time left while they're up, bright with a red edge when
  not, and bright with an orange edge when 30 seconds or less are left (set per debuff). A
  hunter's Dust Cloud (tallstrider) shows too while it's up.
  Anyone's counts, and it keeps working in combat.
- **Profiles** - named setups (Raid, Dungeon, Solo...) with their own trackers, messages and
  positions. Create, switch, copy, reset and delete them in the settings.

**Moving things:** *Move frames* in the settings (or `/plock unlock`) puts a named box over every
frame; drag the boxes, then click *Done*. Close to a screen edge they snap to it. Shift + drag
moves the panel and the pet button at any time. The settings, the summon queue and the summon menu
move with a plain drag (the menu then opens where you left it). Frames with click buttons only move
out of combat.

Settings open in Lock Forever's own window: pages in a side menu, a search box that jumps to any
setting, and fold-out sections with their switch in the header. Open it with a right-click on
the panel, the gear on the queue, a right-click on the minimap icon, *Lock Forever* in the game menu
(Esc), or `/plock`.

## Commands

| Command | |
|---|---|
| `/plock` | Open the settings |
| `/plock summon` | Show / hide the summon queue |
| `/plock menu` | Show / hide the summon menu (your group) |
| `/plock procs` | Preview the proc bar |
| `/plock wrack` | Show a sample channel on the Wrack bar |
| `/plock debuffs` | Say which boss debuffs your target has |
| `/plock auras` | List your buffs with their spell ids (for custom procs) |
| `/plock gold [reset]` | Gold earned / spent this session; `reset` starts a new session |
| `/plock stats` | Turn the panel on or off |
| `/plock unlock` / `/plock lock` | Put a box over every frame (even empty bars) to drag into place; lock is the same as *Done* |
| `/plock profile <name>` | Switch to (or create) a profile |
| `/plock resetpos` | Put every frame back in its default spot |

## Notes for WoW Forever

Forever runs on the modern engine, so some information can be hidden from addons during
combat or encounters. The panel still shows values then (without the extra math). The proc bar is
drawn by the game's own aura container, filtered to the tracked spell ids, so it keeps working in
combat. The summon queue and menu can only be rebuilt out of combat (secure click buttons can't
change in combat); new requests appear afterwards. The same goes for the bars attached to the panel.

## Folders

| Folder | What's in it |
|---|---|
| `Core` | Look, saved settings, events, slash commands and the settings window |
| `Panel` | The panel with stats and stones, gold, pet button, attached bars, shard cleanup |
| `Group` | Summon queue and menu, soulstone, Give Healthstone |
| `Combat` | Proc bar, channel ticks, Wrack bar, boss debuffs |
| `Media` | The icon |
| `Libs` | Ace3 and the minimap button library |

## License

MIT. See [LICENSE](LICENSE).
