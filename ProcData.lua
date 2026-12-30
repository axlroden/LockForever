-- Lock Forever - the procs the proc bar knows. Buff spell ids are the aura the
-- player gets (not the item's trigger spell), checked against the WoW Forever
-- 1.60.1 client data (ForeverDB; build 71619 swept end to end on 2026-12-29: every item
-- a warlock can wear or use, set bonuses, enchants, the warlock talent tree, racials). Forever reworked some items: Draconic Infused
-- Emblem is a proc now (10 s, +35 spell damage), Eye of the Beast an on-use +7% hit.
--
-- Not here: buffs on your pet (The Black Book), healing, tank and melee gear.
--
-- key, label, kind, ids = buff spell ids, names = extra buff names, item = item(s)
-- to wear for the preview, enchant = main-hand enchant id, spell = talent to know,
-- dur = seconds (timer fallback when aura times are hidden), default = on unless unticked.
-- target = true: your own debuff on your target instead of a buff on you.
-- The live bar matches buffs by these ids only (the game's aura container), so every
-- entry needs its buff ids.
local _, ns = ...

ns.PROC_DATA = {
	-- Enchants
	{ key = "revelation", label = "Revelation (weapon enchant)", kind = "enchant", enchant = 8217, dur = 15, default = true,
		ids = { 1248808, 1323377, 1323392, 1323400, 1323410, 1323418, 1323419 }, names = { "Revelation" } },
	{ key = "insight", label = "Insight (weapon enchant)", kind = "enchant", enchant = 8216, dur = 10, default = true,
		ids = { 1299796 }, names = { "Insight" } },
	{ key = "grandArcanist", label = "Grand Arcanist (2H enchant, +140 spell power)", kind = "enchant", enchant = 7941, dur = 20, default = true, ids = { 1231138 } },
	{ key = "grandSorcerer", label = "Grand Sorcerer (enchant, +70 spell power)", kind = "enchant", enchant = 7942, dur = 20, default = true, ids = { 1231162 } },

	-- Trinkets: procs
	{ key = "draconicEmblem", label = "Draconic Infused Emblem", kind = "trinket", item = 22268, dur = 10, default = true,
		ids = { 1318930 } },
	{ key = "blueDragon", label = "Darkmoon Card: Blue Dragon", kind = "trinket", item = 19288, dur = 15, default = true,
		ids = { 23684 } },
	-- Trinkets: on use
	{ key = "toep", label = "Talisman of Ephemeral Power", kind = "trinket", item = 18820, dur = 15, default = true, ids = { 23271 } },
	{ key = "zhc", label = "Zandalarian Hero Charm", kind = "trinket", item = 19950, dur = 20, default = true, ids = { 24658 } },
	{ key = "hazzarah", label = "Hazza'rah's Charm of Destruction", kind = "trinket", item = 19957, dur = 20, default = true, ids = { 24543 } },
	{ key = "moam", label = "Eye of Moam", kind = "trinket", item = 21473, dur = 30, default = true, ids = { 26166 } },
	{ key = "sapphiron", label = "Restrained Essence of Sapphiron", kind = "trinket", item = 23046, dur = 20, default = true, ids = { 28779 } },
	{ key = "ascendance", label = "Talisman of Ascendance", kind = "trinket", item = 22678, dur = 20, default = true, ids = { 28204, 28200 } },
	{ key = "weakness", label = "Weakness Analyzer", kind = "trinket", item = 272438, dur = 20, default = true, ids = { 1291101 } },
	{ key = "frozenHeart", label = "Frozen Heart of the Mountain", kind = "trinket", item = 249469, dur = 15, default = true, ids = { 1249110 } },
	{ key = "primeval", label = "Heart of the Primeval", kind = "trinket", item = 274615, dur = 30, default = true, ids = { 1295233 } },
	{ key = "eyeBeast", label = "Eye of the Beast", kind = "trinket", item = 13968, dur = 20, default = true, ids = { 1287840 } },
	{ key = "mindtap", label = "Mindtap Talisman", kind = "trinket", item = 18371, dur = 10, default = true, ids = { 1302205 } },
	{ key = "burstKnowledge", label = "Burst of Knowledge", kind = "trinket", item = 11832, dur = 10, default = true, ids = { 15646 } },
	{ key = "secondWind", label = "Second Wind", kind = "trinket", item = 11819, dur = 10, default = true, ids = { 15604 } },
	{ key = "serenity", label = "Serenity Field", kind = "trinket", item = 272439, dur = 15, default = true, ids = { 1291103 } },
	{ key = "banana", label = "Golden Banana", kind = "trinket", item = 270226, dur = 15, default = true, ids = { 1287571 } },
	{ key = "earthenSigil", label = "Earthen Sigil", kind = "trinket", item = 20525, dur = 10, default = true, ids = { 24884 } },
	{ key = "diminution", label = "Eye of Diminution (threat)", kind = "trinket", item = 23001, dur = 20, default = true, ids = { 28862 } },
	{ key = "sandReaver", label = "Fetish of the Sand Reaver (threat)", kind = "trinket", item = 21647, dur = 20, default = true, ids = { 26400 } },
	{ key = "markChosen", label = "Mark of the Chosen (all stats)", kind = "trinket", item = 17774, dur = 60, default = true, ids = { 21970 } },

	-- Weapons, rings, armor and sets
	{ key = "cenarius", label = "Wrath of Cenarius", kind = "weapon", item = 21190, dur = 10, default = true, ids = { 25907 } },
	{ key = "whiteObsidian", label = "White Obsidian Wand", kind = "weapon", item = 274425, dur = 10, default = true, ids = { 1294058 } },
	{ key = "robesInsight", label = "Robes of Insight (-200 mana per spell)", kind = "weapon", item = 940, dur = 12, default = true, ids = { 18820 } },
	{ key = "circleFlame", label = "Circle of Flame (health to mana)", kind = "weapon", item = 11808, dur = 10, default = true, ids = { 17447 } },
	{ key = "eluvitor", label = "Eluvi'tor (Spirit)", kind = "weapon", item = 284042, dur = 20, default = true, ids = { 1321504 } },
	{ key = "debtCollector", label = "Debt Collector (after a resist)", kind = "weapon", item = 273827, dur = 15, default = true, ids = { 1292598 } },
	{ key = "gatheringFlame", label = "Legwraps of Gathering Flame (standing still)", kind = "weapon", item = 278970, default = false, ids = { 1309243 } },
	{ key = "rotmender", label = "Rotmender's Raiment (4): mana", kind = "set", dur = 10, default = true, ids = { 1321558 } },
	{ key = "violet", label = "Violet Sorcerer's Vestments (4)", kind = "set", dur = 15, default = true, ids = { 1324315 } },

	-- Talents
	{ key = "nightfall", label = "Nightfall (Shadow Trance)", kind = "talent", spell = 18094, dur = 10, default = true, ids = { 17941 } },
	{ key = "decimation", label = "Decimation", kind = "talent", spell = 440870, dur = 10, default = true, ids = { 440873 } },
	{ key = "soulHarvest", label = "Soul Harvest", kind = "talent", spell = 437032, dur = 10, default = true, ids = { 1242853 } },
	{ key = "amplify", label = "Amplify Curse", kind = "talent", spell = 18288, dur = 30, default = false, ids = { 18288 } },
	{ key = "shadowFlame", label = "Shadow and Flame (Shadow / Flame)", kind = "talent", spell = 426316, dur = 20, default = true,
		ids = { 1293816, 426311 } },
	{ key = "synergy", label = "Grimoire of Synergy", kind = "talent", spell = 426301, dur = 15, default = true, ids = { 426303 } },
	-- Shadow Vulnerability: on Forever it only raises your own Shadow damage.
	{ key = "shadowVulnerability", label = "Improved Shadow Bolt debuff (on target)", kind = "talent", spell = 17793, dur = 12, default = true,
		target = true, ids = { 17794 } },
	{ key = "felDomination", label = "Fel Domination", kind = "talent", spell = 18708, dur = 15, default = false, ids = { 18708 } },

	-- Racials (warlocks: Human, Orc, Undead, Gnome, Troll)
	{ key = "bloodFury", label = "Blood Fury (orc, +10% spell power)", kind = "racial", spell = 20572, dur = 15, default = true, ids = { 20572 } },
	{ key = "berserking", label = "Berserking (troll, +10% casting speed)", kind = "racial", spell = 20554, dur = 15, default = true, ids = { 20554 } },
	{ key = "eureka", label = "Eureka! (gnome, +10% damage)", kind = "racial", spell = 1259821, dur = 8, default = true, ids = { 1259821 } },

	-- Potions
	{ key = "spellblasting", label = "Spellblasting Potion (all ranks)", kind = "consumable", dur = 30, default = true,
		ids = { 1251919, 1251922, 1251923, 1251924, 1251931, 1251932 } },
	{ key = "invulnerability", label = "Limited Invulnerability Potion", kind = "consumable", dur = 6, default = true, ids = { 3169 } },
	{ key = "freeAction", label = "Free Action and Living Action Potion", kind = "consumable", dur = 30, default = false, ids = { 6615, 24364 } },
	{ key = "protectionPotion", label = "Protection potions (all schools)", kind = "consumable", dur = 120, default = false,
		ids = { 7233, 7239, 7242, 7245, 7254, 17543, 17544, 17545, 17546, 17548, 17549 } },

	-- Defensive: shields, reflects and resistance
	{ key = "burrower", label = "The Burrower's Shell", kind = "defense", item = 23558, dur = 20, default = true, ids = { 29506 } },
	{ key = "scarab", label = "Petrified Scarab", kind = "defense", item = 21685, dur = 60, default = true, ids = { 26463 } },
	{ key = "loatheb", label = "Loatheb's Reflection", kind = "defense", item = 23042, dur = 20, default = true, ids = { 28778 } },
	{ key = "combatAssistant", label = "Adaptive Combat Assistant", kind = "defense", item = 272437, dur = 15, default = true, ids = { 1291097 } },
	{ key = "arenaMaster", label = "Arena Grand Master", kind = "defense", item = 19024, dur = 20, default = true, ids = { 23506 } },
	{ key = "arathorTalisman", label = "Talisman of Arathor / Defiler's Talisman", kind = "defense",
		item = { 20071, 20072, 21115, 21116, 21117, 21118, 21119, 21120 }, dur = 15, default = true, ids = { 23991, 25746, 25747, 25750 } },
	{ key = "eidolon", label = "Eidolon Talisman", kind = "defense", item = 18340, dur = 30, default = true, ids = { 1302362 } },
	{ key = "forceOfWill", label = "Force of Will", kind = "defense", item = 11810, dur = 10, default = true, ids = { 15595 } },
	{ key = "resolution", label = "Mark of Resolution", kind = "defense", item = 17759, dur = 10, default = true, ids = { 21956 } },
	{ key = "uther", label = "Uther's Strength", kind = "defense", item = 11302, dur = 15, default = true, ids = { 10368 } },
	{ key = "prismcharm", label = "Prismcharm", kind = "defense", item = 15867, dur = 30, default = true, ids = { 19638 } },
	{ key = "redFlight", label = "Mark of the Red Flight", kind = "defense", item = 282778, dur = 10, default = true, ids = { 1314412 } },
	{ key = "blazingEmblem", label = "Blazing Emblem", kind = "defense", item = 2802, dur = 15, default = true, ids = { 13744 } },
	{ key = "reflectors", label = "Shadow, Fire and Frost Reflector", kind = "defense", item = { 18639, 18638, 18634 }, dur = 5, default = true,
		ids = { 23132, 23097, 23131 } },
	{ key = "postmaster", label = "The Postmaster (4): spell reflect", kind = "defense", dur = 6, default = true, ids = { 1302378 } },
	{ key = "violetFade", label = "Violet Sorcerer's Robes (threat)", kind = "defense", item = 273044, dur = 10, default = true, ids = { 12685 } },
	{ key = "shatterCurse", label = "Shatter Curse (orc)", kind = "defense", spell = 1299026, dur = 8, default = true, ids = { 1299026 } },
	{ key = "sacrifice", label = "Sacrifice (Voidwalker shield)", kind = "defense", dur = 30, default = false,
		ids = { 7812, 19438, 19440, 19441, 19442, 19443 } },
	{ key = "shadowWard", label = "Shadow Ward", kind = "defense", spell = 6229, dur = 30, default = false, ids = { 6229, 11739, 11740, 28610 } },

	-- From others, or from Forever items not tied to a slot yet
	{ key = "powerInfusion", label = "Power Infusion", kind = "external", dur = 15, default = true, ids = { 10060 } },
	{ key = "innervate", label = "Innervate", kind = "external", dur = 20, default = false, ids = { 29166 } },
	{ key = "darkInspiration", label = "Dark Inspiration (shadow priest, +15% Spirit)", kind = "external", dur = 10, default = false, ids = { 1326168 } },
	{ key = "royalMandate", label = "Royal Mandate (+92 spell damage)", kind = "external", dur = 20, default = true, ids = { 1288020 } },
	{ key = "overdrive", label = "Overdrive (+10% haste)", kind = "external", dur = 10, default = true, ids = { 1308733 } },
}
