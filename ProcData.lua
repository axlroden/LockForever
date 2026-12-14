-- Pytte Lock - the procs the proc bar knows. Buff spell ids are the aura the
-- player gets (not the item's trigger spell), checked against the WoW Forever
-- 1.60.1 client data (ForeverDB). Forever reworked some items: Draconic Infused
-- Emblem is a proc now (10 s, +35 spell damage), Eye of the Beast an on-use +7% hit.
--
-- key, label, kind, ids = buff spell ids, names = extra buff names, item = item(s)
-- to wear for the preview, enchant = main-hand enchant id, spell = talent to know,
-- dur = seconds (timer fallback when aura times are hidden), default = on unless unticked.
-- The live bar matches buffs by these ids only (the game's aura container), so every
-- entry needs its buff ids.
local _, ns = ...

ns.PROC_DATA = {
	-- Enchants
	{ key = "revelation", label = "Revelation (weapon enchant)", kind = "enchant", enchant = 8217, dur = 15, default = true,
		ids = { 1248808, 1323377, 1323392, 1323400, 1323410, 1323418, 1323419 }, names = { "Revelation" } },
	{ key = "insight", label = "Insight (weapon enchant)", kind = "enchant", dur = 10, default = true,
		ids = { 1299796 }, names = { "Insight" } },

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

	-- Weapons, rings and sets
	{ key = "cenarius", label = "Wrath of Cenarius", kind = "weapon", item = 21190, dur = 10, default = true, ids = { 25907 } },
	{ key = "whiteObsidian", label = "White Obsidian Wand", kind = "weapon", item = 274425, dur = 10, default = true, ids = { 1294058 } },
	{ key = "violet", label = "Violet Sorcerer's Vestments (4)", kind = "set", dur = 15, default = true, ids = { 1324315 } },

	-- Talents
	{ key = "nightfall", label = "Nightfall (Shadow Trance)", kind = "talent", spell = 18094, dur = 10, default = true, ids = { 17941 } },
	{ key = "decimation", label = "Decimation", kind = "talent", spell = 440870, dur = 10, default = true, ids = { 440873 } },
	{ key = "soulHarvest", label = "Soul Harvest", kind = "talent", spell = 437032, dur = 10, default = true, ids = { 1242853 } },
	{ key = "amplify", label = "Amplify Curse", kind = "talent", spell = 18288, dur = 30, default = false, ids = { 18288 } },
	{ key = "shadowFlame", label = "Shadow and Flame (Shadow / Flame)", kind = "talent", spell = 426316, dur = 20, default = true,
		ids = { 1293816, 426311 } },
	{ key = "synergy", label = "Grimoire of Synergy", kind = "talent", spell = 426301, dur = 15, default = true, ids = { 426303 } },

	-- From others, or from Forever items not tied to a slot yet
	{ key = "powerInfusion", label = "Power Infusion", kind = "external", dur = 15, default = true, ids = { 10060 } },
	{ key = "innervate", label = "Innervate", kind = "external", dur = 20, default = false, ids = { 29166 } },
	{ key = "royalMandate", label = "Royal Mandate (+92 spell damage)", kind = "external", dur = 20, default = true, ids = { 1288020 } },
	{ key = "eluneLight", label = "Elune's Light (+10% crit)", kind = "external", dur = 15, default = true, ids = { 1259799 } },
	{ key = "overdrive", label = "Overdrive (+10% haste)", kind = "external", dur = 10, default = true, ids = { 1308733 } },
}
