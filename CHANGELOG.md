# Pytte Lock

## Unreleased

- Boss debuffs: Curse of the Elements, Curse of Recklessness and Faerie Fire as icons while you
  target a boss, red with MISSING when one isn't on it. New Debuffs tab; `/plock debuffs`.
- Summon queue: a keyword anywhere in a message counts ("123 por favor", "can I get 123"), as a
  whole word, so "1234" or "summoner" don't. Tick "Whole message must be the keyword" for the old way.
- Summon announce and whisper name the player you started the Ritual on, even if you target
  the next one before the cast ends. A Ritual that fails or is interrupted puts them back to waiting.
- Stats panel: the Target (curses), Shards and Resists lines are gone.
- Removed the buff bar, its Buffs tab and `/plock buffs`, and the soulstone reminders (buff bar and
  ready check): the BuffReminders addon does this now. Soulstone announcements, the timer and the
  death notice stay.
- Channel tick marks: a thin line on the cast bar at each tick of Drain Life, Drain Soul, Drain
  Mana, Hellfire, Rain of Fire, Health Funnel and Wrack (haste spaces them closer; pushback drops
  the ones the bar no longer reaches). On Blizzard's cast bar and EllesmereUI's player frame cast
  bar; not on EllesmereUI's Resource Bars cast bar, which marks them itself, unless you tick the
  box for it. Settings on the Channels tab.
- The Wrack bar sits just above your cast bar, as wide as it (EllesmereUI's Resource Bars or unit
  frame cast bar, else Blizzard's); dragging gives it its own spot. Its text is inside the bar.
- Warlocks only: on other characters Pytte Lock builds nothing and registers no events.
- Wrack bar: while you channel Wrack, a bar of its own shows where your DoTs' bonus ticks land
  (Corruption C, Bane of Agony A, Siphon Life S, halfway between their usual ticks, none past a
  DoT's end) and answers one question: can you stop now without losing one? It turns green and
  says SAFE TO STOP when no bonus tick lands within the time your next cast takes (1.5 sec by
  default, settable), else HOLD and the seconds to the next bonus tick; on the right, how many
  are still coming. Pushback drops the ticks it no longer reaches. Untick a DoT to not hold for
  its bonus ticks.
  DoTs are timed from your own casts, since Forever hides target auras in combat. Channels tab
  in the settings, `/plock wrack` shows a sample.
- Soul shard cleanup: keeps your shards at a number you set (General tab) by deleting one extra
  per movement key press (or any key, optional), never from a soul bag unless allowed, out of
  combat unless allowed. Takes its number from Soul Shard Auto Deleter the first time and says so
  while that addon is still on.
- Pet button in the EllesmereUI action-button look: hover it and your demons fly out above it,
  Inferno and Ritual of Doom included (with reagent counts; greyed without enough mana or
  reagents, Sacrifice and Dismiss without a demon out); click one to summon it, Shift-click
  to use Fel Domination first. Click the button for your last demon, right-click for Demonic
  Sacrifice (dismiss without the talent); the flyout also has Sacrifice and Dismiss. Works in
  combat. Shift + drag to move; size and toggle on the General tab.
- Trade window: a "Give Healthstone" button under it puts your best healthstone in a free
  trade slot (you still press Trade). Toggle on the General tab.
- The stats panel and summon menu use EllesmereUI chat's background, so they match the chat.
- Proc bar above the Cooldown Manager: trinket, enchant, set and talent procs with timers.
  Drawn by the game's aura container (as EllesmereUI and ElkBuffBars do), so procs show in
  combat, where Forever hides buffs from addon code. `/plock auras` lists buff spell ids.
  Shadow and Flame now tracks its Shadow / Flame buffs by id; Grimoire of Synergy added.
- Summon menu: click the stats panel to list your group, left-click a name to summon. Drag it
  to move it; it opens there from then on.
- Shift + drag moves the stats panel any time, no unlocking needed.
- Shadow / Fire on the stats panel count Forever's damage buffs: Demonic Sacrifice (Imp ->
  Shadow +15%, Succubus -> Fire +15%; it had the Classic pairs), Master Demonologist (Imp out ->
  Fire, Succubus out -> Shadow, 2% a rank) and Soul Link (+3%). Hover the line for the breakdown.
- Hit on the stats panel uses hit rating + hit modifier, Suppression included (on Forever it's hit
  for all spells and attacks); its rank shows beside it.
- Gold line on the stats panel: gold made (green) or lost (red) since you logged in, kept over
  /reload. Hover for earned / spent / profit / total; shift-click or `/plock gold reset` starts over.
- Soulstone notices when the stoned player dies (the stone is spent) and tells you; the stats
  panel shows "<name> died" with the stone's cooldown.
- Settings moved to Pytte Lock's own window with tabs; gear button on the stats panel.
- Shorter default summon and soulstone messages.
- Checked against Forever's game data: Felguard left the pet flyout (not
  on Forever), and the undead bonus uses Forever's numbers (Rune of the Dawn +46, Undead
  Cleansing gloves +18; the robe and bracers aren't in the game).
- Inferno and Ritual of Doom in the pet flyout no longer grey out without a soul shard; they
  only need their own reagent.
- Target line: Curse of the Elements and Curse of Recklessness as icons, greyed when missing
  (Forever's curse ids; CoE covers all schools now). No debuff count (Forever has no 16 cap);
  Curse of Shadow and Winter's Chill dropped (removed / caster-only on Forever).

## 0.1.0

- First version: stats panel (from Pytte's Warlock Stats), summon queue with click-to-target
  and click-to-summon, soulstone announce and timer, buff tracker, settings pages and profiles.
