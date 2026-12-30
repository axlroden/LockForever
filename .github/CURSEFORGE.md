# CurseForge page

Project [1920445](https://www.curseforge.com/wow/addons/lock-forever). The logo is `.github/logo.png`,
the pictures are in `.github/page/` (CurseForge takes at most 850 px wide and 2 MB each).
`page/src` draws them again: it also needs the game icons (`ic/`), the Expressway font (`n.ttf`) and backgrounds.

- **Name:** Lock Forever
- **Summary:** A highly opinionated warlock addon for WoW Forever: stones, shards, demons and stats in one slim panel, plus a summon queue, proc bar, Wrack bar and boss debuffs.
- **Main category:** Warlock. **Also:** Buffs & Debuffs, HUDs
- **License:** MIT
- **Game version:** WoW Forever 1.60.1

## Description

![Lock Forever, a highly opinionated warlock addon](page/banner.gif)

**Lock Forever is highly opinionated.** I built it around how I play my warlock. What it shows, what it leaves out and how it looks are my own choices. You can switch most of it off, move it and resize it, but it isn't trying to be everything for everyone. If you want something that covers every playstyle, there are great warlock addons for that. If you like it my way, welcome.

It only loads on warlocks. On any other class it switches itself off for that character.

## One slim panel

![Making a Healthstone and a Soulstone, picking the Spellstone and sacrificing the Imp from the panel](page/panel.gif)

- **Healthstone, Soulstone and Firestone / Spellstone.** Click to make one, click again to use it. A green edge means it's in your bags. A number is the time left.
- **Soul shards** in your bags.
- **Pet button.** Click for your last demon, right-click for Demonic Sacrifice, hover for all of them.
- **Shadow and fire damage, crit, hit, mp5**, and gold made or lost this session.

Slim strip or big numbers, your pick:

![The panel as a slim strip and with big numbers](page/styles.png)

If you use Naowh Forever, its top bar can take the panel's look and attach to it. So can the game's own micro menu. Both are off by default.

## Know when to stop Wrack

![The Wrack bar turning green while it is safe to stop channeling](page/wrack.gif)

Wrack makes Corruption, Bane of Agony and Siphon Life tick more often while you channel. This bar takes the place of your cast bar and turns green while you can stop without losing one of those bonus ticks.

Your other channels get thin tick lines on Blizzard's and EllesmereUI's cast bar.

## See every proc

![Nightfall, Improved Shadow Bolt, Blood Fury and Power Infusion on the proc bar](page/procs.gif)

Trinkets, enchants, set bonuses, talents, racials and potions as icons with a timer, also in combat. Pick which ones to track, or add your own.

## Keep the boss debuffed

![Curse of the Elements, Curse of Recklessness and Faerie Fire going from missing to active](page/debuffs.gif)

Curse of the Elements, Curse of Recklessness and Faerie Fire on the boss, whoever cast them.

## Summon the raid

![People typing 123 in raid chat and landing on the summon queue](page/summon.gif)

- **Summon queue.** People type `123` in chat and land on a list. One button summons the next in line.
- **Summon menu.** Click the panel for your whole group as buttons, the ones who asked on top.
- **Distance and zone** under every name. Green means they're already next to you.

![The summon menu with everyone's distance and zone](page/menu.png)

- **Soulstone.** Announces it, keeps the timer, and tells you when the stone is spent.
- **Give Healthstone.** A button on the trade window. You still press Trade yourself.

## Good to know

- **Soul shard cleanup** can keep your shards at a number you pick by deleting the extra ones. It's off until you turn it on.
- There are no buff reminders and no DoT timers. Other addons do those well, so I left them out.
- `/plock` opens the settings, with a search box and profiles. `/plock help` lists the rest.
