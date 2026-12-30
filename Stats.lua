-- Lock Forever - panel (ported from the "Pytte's Warlock Stats" WeakAuras).
-- Each stat is its own row so a value the client hides (secret) can still be
-- shown through SetFormattedText; extras that need math are skipped then.
local _, ns = ...
local UI = ns.UI
local M = ns.Module("stats")
local format, floor = string.format, math.floor
local issecret = ns.issecret

-- Slim strip: one line with the stone icons, the pet button, then an icon and a number per stat.
local HEIGHT, EDGE, ICON, ICON_GAP, CELL_GAP, FONT = 32, 3, 18, 5, 13, 15
-- Big numbers: a tile each for shadow and fire, small tiles below, the icons and gold at the bottom.
local BIG = { w = 220, pad = 5, gap = 3, tile = 68, small = 39 }
local MUTED = "|cff9ba7c8"

local function Value(fs, v, fmt, extra)
	if issecret(v) then fs:SetFormattedText(fmt, v) else fs:SetText(format(fmt, v) .. (extra or "")) end
end

local function IsEquipped(id)
	local fn = C_Item and C_Item.IsEquippedItem or IsEquippedItem
	local ok, yes = pcall(fn, id)
	return ok and ns.Readable(yes) and yes
end

-- The main hand's enchants: { hasEnchant, timeLeft (ms), enchantID } each, or nil when
-- they can't be read. A firestone or spellstone and an oil can both be on at once.
local function MainHandEnchants()
	local ok, list = pcall(C_Item.GetWeaponEnchantInfo, Enum.WeaponSlot and Enum.WeaponSlot.MainHand or 0)
	if ok and ns.Readable(list) and type(list) == "table" then return list end
	if GetWeaponEnchantInfo then
		local has, left, _, id = GetWeaponEnchantInfo()
		return { { hasEnchant = has, timeLeft = left, enchantID = id } }
	end
end

-- Seconds left on the first of these enchants in the main hand, or nil.
-- The second value is false when the game hides it.
local function EnchantLeft(ids)
	local list = MainHandEnchants()
	if not list then return nil, false end
	for _, e in ipairs(list) do
		if issecretvalue and (issecretvalue(e.hasEnchant) or issecretvalue(e.enchantID) or issecretvalue(e.timeLeft)) then return nil, false end
		if e.hasEnchant and e.enchantID and tContains(ids, e.enchantID) then return (e.timeLeft or 0) / 1000, true end
	end
	return nil, true
end

-- Extra spell damage against undead (Naxxramas), Forever values (ForeverDB):
-- Blessed Wizard Oil 60, Gloves of Undead Cleansing 18 (Forever gave them plain
-- spell power too; the robe and bracers aren't in the game), Rune of the Dawn 46,
-- Mark of the Champion 85.
local UNDEAD_ITEMS = { [23084] = 18, [19812] = 46, [23207] = 85 }
local function UndeadBonus()
	local bonus = EnchantLeft({ 2685 }) and 60 or 0
	for id, sp in pairs(UNDEAD_ITEMS) do if IsEquipped(id) then bonus = bonus + sp end end
	return bonus
end

-- Damage buffs per school (ForeverDB). Forever pairs the demons the other way
-- round from Classic, and Demonic Sacrifice and Master Demonologist opposite
-- each other:
--   Demonic Sacrifice (18788): Imp -> Burning Shadow (18789) Shadow +15%,
--     Succubus / Incubus -> Touch of Fire (18791) Fire +15%.
--   Master Demonologist (talent 23785, 2% a rank, demon out): Imp -> 23759 Fire,
--     Succubus / Incubus -> 23761 Shadow.
--   Soul Link (25228): all damage +3%.
-- { aura id, label, % (nil = the aura's own value, else talent rank x 2) }
local SOUL_LINK = { 25228, "Soul Link", 3 }
local SCHOOL_BUFFS = {
	[6] = { { 18789, "Demonic Sacrifice (Imp)", 15 }, { 23761, "Master Demonologist (Succubus)" }, SOUL_LINK },
	[3] = { { 18791, "Demonic Sacrifice (Succubus)", 15 }, { 23759, "Master Demonologist (Imp)" }, SOUL_LINK },
}

local function PlayerAura(id)
	local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
	if ok and aura ~= nil and not issecret(aura) then return aura end
end

-- Talent rank by name. WoW Forever keeps all three classic trees in one modern
-- talent tree (C_Traits); the classic tab API is the fallback.
local function TraitRank(name)
	if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits) then return nil end
	local ok, config = pcall(C_ClassTalents.GetActiveConfigID)
	if not ok or not ns.Readable(config) then return nil end
	local okc, info = pcall(C_Traits.GetConfigInfo, config)
	if not okc or type(info) ~= "table" or type(info.treeIDs) ~= "table" then return nil end
	for _, tree in ipairs(info.treeIDs) do
		local okt, nodes = pcall(C_Traits.GetTreeNodes, tree)
		for _, nodeID in ipairs(okt and type(nodes) == "table" and nodes or {}) do
			local okn, node = pcall(C_Traits.GetNodeInfo, config, nodeID)
			if okn and type(node) == "table" then
				local entryID = node.activeEntry and node.activeEntry.entryID or (node.entryIDs and node.entryIDs[1])
				local oke, entry = pcall(C_Traits.GetEntryInfo, config, entryID)
				local okd, def = false, nil
				if oke and type(entry) == "table" then okd, def = pcall(C_Traits.GetDefinitionInfo, entry.definitionID) end
				if okd and type(def) == "table" then
					local n = def.overrideName
					if not ns.Readable(n) or n == "" then n = def.spellID and ns.SpellName(def.spellID) end
					if n == name then
						local rank = node.ranksPurchased or node.currentRank or 0
						return ns.Readable(rank) and rank or 0, node.maxRanks or 5
					end
				end
			end
		end
	end
	return 0
end

local function ClassicTalentRank(name)
	if not (GetNumTalentTabs and GetNumTalents and GetTalentInfo) then return nil end
	for tab = 1, GetNumTalentTabs() or 0 do
		for i = 1, GetNumTalents(tab) or 0 do
			local n, _, _, _, rank, maxRank = GetTalentInfo(tab, i)
			if n == name then return rank or 0, maxRank or 5 end
		end
	end
end

-- A talent's rank and max: the modern tree first, then the classic tabs.
-- Cached (walking the tree is slow), and read again when talents change.
local rankCache = {}
local function TalentRank(name)
	local c = rankCache[name]
	if not c then
		local okT, rank, max = pcall(TraitRank, name)
		if not okT or not rank or rank == 0 then
			local okC, r2, m2 = pcall(ClassicTalentRank, name)
			if okC and r2 then rank, max = r2, m2 end
		end
		c = { rank or 0, max or 5 }
		rankCache[name] = c
	end
	return c[1], c[2]
end
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE", "CHARACTER_POINTS_CHANGED", "SPELLS_CHANGED" }) do
	ns.On(e, function() wipe(rankCache) end)
end

local function BuffPercent(aura, fixed)
	if fixed then return fixed end
	local p = type(aura.points) == "table" and aura.points[1]
	if ns.Readable(p) and type(p) == "number" and p > 0 then return p end
	local rank = TalentRank(ns.SpellName(23785) or "Master Demonologist")
	return rank > 0 and rank * 2 or 10
end

-- The buffs raising this school's damage: total multiplier, and with a list
-- given (the tooltip) their { label, % } added to it. The panel, redrawn twice
-- a second, asks for the multiplier alone.
local NONE = {}
local function SchoolBuffs(school, list)
	local mult = 1
	for _, b in ipairs(SCHOOL_BUFFS[school] or NONE) do
		local aura = PlayerAura(b[1])
		if aura then
			local pct = BuffPercent(aura, b[3])
			mult = mult * (1 + pct / 100)
			if list then list[#list + 1] = { b[2], pct } end
		end
	end
	return mult, list
end

local function SchoolTooltip(tt, school, label)
	tt:AddLine(label .. " spell damage", 1, 1, 1)
	local v = GetSpellBonusDamage(school)
	if issecret(v) then return tt:AddLine("Hidden right now.", 0.61, 0.65, 0.78) end
	local mult, list = SchoolBuffs(school, {})
	tt:AddDoubleLine("Spell power", format("%d", v), 0.61, 0.65, 0.78, 1, 1, 1)
	for _, b in ipairs(list) do tt:AddDoubleLine(b[1], format("+%d%%", b[2]), 0.61, 0.65, 0.78, 0.3, 0.82, 0.48) end
	if #list == 0 then tt:AddLine("No damage buffs (Demonic Sacrifice, Master Demonologist, Soul Link).", 0.61, 0.65, 0.78, true) end
	tt:AddDoubleLine("Effective", format("%d  (x%.2f)", floor(v * mult + 0.5), mult), 0.61, 0.65, 0.78, 1, 1, 1)
	local ud = ns.Get("stats.undead") and UndeadBonus() or 0
	if ud > 0 then tt:AddDoubleLine("Against undead", format("+%d", ud), 0.61, 0.65, 0.78, 1, 1, 1) end
end

local function SpellDamage(row, school)
	local v = GetSpellBonusDamage(school)
	if issecret(v) then row.sub:SetText(""); return Value(row.value, v, "%d") end
	local mult = SchoolBuffs(school)
	row.value:SetText(format("%d", floor(v * mult + 0.5)))
	local ud = ns.Get("stats.undead") and UndeadBonus() or 0
	row.sub:SetText(ud > 0 and format("+%d undead", ud) or mult > 1.0001 and format("x%.2f", mult) or "")
end

local SUPPRESSION_ID = 18174   -- Suppression: +1% hit per rank with all spells and attacks on Forever
local function Suppression() return TalentRank(ns.SpellName(SUPPRESSION_ID) or "Suppression") end

-- Spell hit = hit rating from gear + hit modifier (talents, effects), as the
-- character pane and the Forever stat addons add them. On Forever Suppression is hit
-- for every spell, so the game's own hit modifier already has it.
local function SpellHit()
	local rating = GetCombatRatingBonus and GetCombatRatingBonus(CR_HIT_SPELL or 8)
	local mod = GetSpellHitModifier()
	if issecret(rating) or issecret(mod) then return nil, rating, mod end
	return (rating or 0) + (mod or 0)
end

local function Line(tt, label, value) tt:AddDoubleLine(label, value, 0.61, 0.65, 0.78, 1, 1, 1) end
local function Hidden(tt) tt:AddLine("Hidden right now.", 0.61, 0.65, 0.78) end

-- Numbers that can't be worked out while the game hides them keep the last known one (r.known).
local STATS = {
	{ key = "shadow", label = "Shadow", icon = "Spell_Shadow_ShadowBolt", tile = { 0.59, 0.35, 1 }, fn = function(r) SpellDamage(r, 6) end,
		tooltip = function(tt) SchoolTooltip(tt, 6, "Shadow") end },
	{ key = "fire", label = "Fire", icon = "Spell_Fire_FireBolt02", tile = { 1, 0.47, 0.16 }, fn = function(r) SpellDamage(r, 3) end,
		tooltip = function(tt) SchoolTooltip(tt, 3, "Fire") end },
	{ key = "crit", label = "Crit", icon = "Spell_Fire_FlameShock", small = true, fn = function(r) Value(r.value, GetSpellCritChance(6), "%.1f%%") end,
		tooltip = function(tt)
			tt:AddLine("Spell crit", 1, 1, 1)
			local v = GetSpellCritChance(6)
			if issecret(v) then Hidden(tt) else Line(tt, "Chance", format("%.2f%%", v)) end
		end },
	{ key = "hit", label = "Hit", icon = "Spell_Shadow_UnsummonBuilding", small = true, fn = function(r)
		local v, rating, mod = SpellHit()
		if v then
			r.known = true
			r.value:SetText(format("%.1f%%", v))
		elseif not r.known then
			r.value:SetFormattedText("%.1f+%.1f%%", rating or 0, mod or 0)
		end
	end, tooltip = function(tt)
		tt:AddLine("Spell hit", 1, 1, 1)
		local v = SpellHit()
		if v then Line(tt, "Extra chance to hit", format("%.2f%%", v)) else Hidden(tt) end
		local rank, max = Suppression()
		if rank > 0 then Line(tt, "Suppression (included)", format("%d/%d", rank, max)) end
	end },
	{ key = "mp5", label = "Mp5", icon = "Spell_Shadow_BurningSpirit", small = true, fn = function(r)
		local base, casting = GetManaRegen()
		if not (issecret(base) or issecret(casting)) then
			r.known = true
			r.value:SetText(format("%.0f", base * 5))
		elseif not r.known then
			r.value:SetFormattedText("%.1f/s", base)
		end
	end, tooltip = function(tt)
		tt:AddLine("Mana per 5 seconds", 1, 1, 1)
		local base, casting = GetManaRegen()
		if issecret(base) or issecret(casting) then return Hidden(tt) end
		Line(tt, "Not casting", format("%.0f", base * 5))
		Line(tt, "While casting", format("%.0f", casting * 5))
	end },
	-- The stones are icons to click at the left, not numbers (STONES below).
	{ key = "healthstone", label = "Healthstone", icon = "INV_Stone_04", stone = true },
	{ key = "soulstone", label = "Soulstone", icon = "Spell_Shadow_SoulGem", stone = true },
	{ key = "weaponstone", label = "Firestone / Spellstone", icon = "INV_Misc_Gem_Bloodstone_02", stone = true },
	-- Beside them, the same size: how many soul shards you carry.
	{ key = "shards", label = "Soul Shards", icon = "INV_Misc_Gem_Amethyst_02" },
	-- Gold earned (green) or lost (red) this session; hover for the breakdown.
	{ key = "gold", label = "Gold", icon = "INV_Misc_Coin_01", fn = function(r)
		r.value:SetText(ns.GoldText and ns.GoldText() or "")
	end, tooltip = function(tt) ns.GoldTooltip(tt) end, shiftClick = function() ns.GoldReset() end },
}
ns.STAT_DEFS = STATS

local frame, rows, ticker

---------------------------------------------------------------------------
-- Stone icons: click to make one, click again to use it
---------------------------------------------------------------------------
-- What a click does is set out of combat and can't change during it:
--   a stone in your bags: use it (heal yourself, soulstone your friendly target, or
--   put it on your weapon);
--   none: make one. For the healthstone and soulstone that click also tries to use one
--   first, so a stone you make in combat works with the next click.
-- Right-click always makes one, for when the first is used up in combat.
-- What an icon shows:
--   grey: none; in color with a green edge: in your bags;
--   a number: it's in use (on someone, or on your weapon), time left. Gold edge: and
--   there's no other one in your bags;
--   a grey number and a swipe: it's on cooldown.
local STONE_SIZE = HEIGHT - 2 * EDGE
local STONES = {   -- create spells and what they make, smallest rank first
	healthstone = { spells = { 6201, 6202, 5699, 11729, 11730 }, items = ns.HEALTHSTONES, per = 3, cond = "",
		use = "Click: use it (heals you)" },   -- per: a rank has one item for each rank of Improved Healthstone
	soulstone = { spells = { 693, 20752, 20755, 20756, 20757 }, items = ns.SOULSTONES, per = 1, cond = "[@target,help,nodead] ",
		use = "Click: soulstone your target" },
	firestone = { spells = { 6366, 17951, 17952, 17953 }, items = { 1254, 13699, 13700, 13701 }, per = 1, cond = "",
		enchants = { 1803, 1823, 1824, 1825 }, use = "Click: put it on your weapon" },
	spellstone = { spells = { 2362, 17727, 17728 }, items = { 5522, 13602, 13603 }, per = 1, cond = "",
		enchants = { 8059, 8060, 8061 }, use = "Click: put it on your weapon" },
}
-- The weapon stones share one button: it is the one you used last, and hovering it
-- opens a list with both. Which one it is can't change in combat, like its click.
local WEAPON_STONES = {
	{ key = "firestone", label = "Firestone", icon = "INV_Misc_Gem_Bloodstone_02" },
	{ key = "spellstone", label = "Spellstone", icon = "INV_Misc_Gem_Sapphire_01" },
}
local LIST_GAP = 2
local stones = {}   -- [key] = button; the two in the list are in here too
local weapon, weaponList   -- the shared button and its list
local shardIcon
local pendingApply

-- The best stone in your bags, or nil.
local function BestStone(d)
	for i = #d.items, 1, -1 do
		if ns.ItemCount(d.items[i]) > 0 then return d.items[i] end
	end
end

local function BestRank(d)
	for i = #d.spells, 1, -1 do if ns.KnowsSpell(d.spells[i]) then return i end end
end

-- Makes the shared button the stone you used last (or the only one you have), and lays
-- out its list. Out of combat.
local function SettleWeapon()
	local list, last = {}, ns.Get("stats.lastStone")
	for _, def in ipairs(WEAPON_STONES) do
		local b = stones[def.key]
		local usable = BestRank(b.stone) or BestStone(b.stone)
		b:SetShown(usable and true or false)
		if usable then list[#list + 1] = b end
	end
	local pick = stones[last] or stones.firestone
	if not pick:IsShown() and list[1] then pick = list[1] end
	if weapon.stone ~= pick.stone then
		weapon.stone = pick.stone
		weapon.activeUntil, weapon.madeUntil = pick.activeUntil, pick.madeUntil
		weapon.icon:SetTexture(pick.texture)
	end
	weapon.label = pick.label
	-- Opens below the button, or above it when the panel is low on the screen.
	local down, gap = UI.InTopHalf(frame), ns.Get("stats.iconGap")
	local from, to = down and "TOP" or "BOTTOM", down and "BOTTOM" or "TOP"
	weaponList:ClearAllPoints()
	weaponList:SetPoint(from, weapon, to)
	weaponList:SetSize(STONE_SIZE, LIST_GAP + #list * (STONE_SIZE + gap))
	for i, b in ipairs(list) do
		local y = LIST_GAP + (i - 1) * (STONE_SIZE + gap)
		b:ClearAllPoints()
		b:SetPoint(from, weaponList, from, 0, down and -y or y)
	end
	weapon:SetAttribute("list", #list > 1)   -- one stone: nothing to pick
	if #list < 2 then weaponList:Hide() end
end

local function BindStones()
	if InCombatLockdown() then return end   -- bound again when it ends
	SettleWeapon()
	for _, b in pairs(stones) do
		local d = b.stone
		local rank, have = BestRank(d), BestStone(d)
		local name = rank and ns.SpellName(d.spells[rank])
		local create = name and "/cast " .. name or nil
		local left
		if have then
			left = "/use " .. d.cond .. "item:" .. have .. (d.enchants and "\n/use 16" or "")   -- 16: the main hand
		elseif create and d.enchants then
			left = create   -- no "/use 16" without a stone: that would use the weapon itself
		elseif create then
			local t = {}
			for i = rank * d.per, (rank - 1) * d.per + 1, -1 do t[#t + 1] = "/use " .. d.cond .. "item:" .. d.items[i] end
			t[#t + 1] = create
			left = table.concat(t, "\n")
		end
		b:SetAttribute("type1", left and "macro" or nil)
		b:SetAttribute("macrotext1", left)
		b:SetAttribute("type2", create and "macro" or nil)
		b:SetAttribute("macrotext2", create)
		b.canCreate = create ~= nil
	end
end

-- Seconds left on the stone in use (soulstone on someone, stone on the weapon), or nil,
-- and who has it.
local function ActiveLeft(b)
	local d = b.stone
	if d.enchants then
		local left, known = EnchantLeft(d.enchants)
		if known then b.activeUntil = left and GetTime() + left or nil end
		left = b.activeUntil and b.activeUntil - GetTime()   -- hidden: count on from what we knew
		return left and left > 0 and left or nil
	elseif b.key == "soulstone" then
		return ns.SoulstoneLeft()
	end
end

-- Tooltips open above the strip, or below it when it's high on the screen.
local function OwnTooltip(f)
	if f.beside then return GameTooltip:SetOwner(f, "ANCHOR_RIGHT") end   -- not over the stone list
	GameTooltip:SetOwner(f, UI.InTopHalf(frame) and "ANCHOR_BOTTOM" or "ANCHOR_TOP")
end

-- A number on an icon: outlined, to stay readable on the bright ones.
local function IconNumber(parent)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	fs:SetPoint("BOTTOM", 0, 2)
	UI.Paint(function(T)
		if fs:SetFont(UI.FontPath(true), 12, "OUTLINE") == false then fs:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE") end
		UI.SetRGB(fs, T.fg)
	end)
	return fs
end

local StoneTooltip

local function UpdateShards()
	if not shardIcon:IsShown() then return end
	local n = ns.ItemCount(ns.SOUL_SHARD)
	shardIcon.icon:SetDesaturated(n == 0)
	shardIcon.count:SetText(n == 0 and "|cfff870710|r" or tostring(n))
end

local function UpdateStones()
	UpdateShards()
	local now = GetTime()
	for _, b in pairs(stones) do
		if b:IsShown() then
			local item = BestStone(b.stone)
			if item then b.madeUntil = nil end
			-- Just made: show it before it reaches your bags.
			b.have = item ~= nil or (b.madeUntil ~= nil and now < b.madeUntil)
			b.left, b.holder = ActiveLeft(b)
			b.cdLeft = nil
			if item and not b.left then
				local start, dur = C_Container.GetItemCooldown(item)
				if ns.Readable(start, dur) and start > 0 and dur > 1.5 and start + dur > now then
					b.cdLeft = start + dur - now
					b.cd:SetCooldown(start, dur)
				end
			end
			if not b.cdLeft then b.cd:Clear() end
			local on = b.have or b.left ~= nil
			b.icon:SetDesaturated(not on)
			b.icon:SetVertexColor(on and 1 or 0.6, on and 1 or 0.6, on and 1 or 0.6)
			if b.have then b.border:SetColor(0.3, 0.82, 0.48, 1)
			elseif b.left then b.border:SetColor(0.98, 0.8, 0.08, 1)
			else b.border:SetColor(0, 0, 0, 1) end
			b.time:SetText(b.left and ns.FormatTime(b.left) or b.cdLeft and "|cffb4b8c4" .. ns.FormatTime(b.cdLeft) .. "|r" or "")
			if GameTooltip:IsOwned(b) then StoneTooltip(b) end
		end
	end
end

function StoneTooltip(b)
	OwnTooltip(b)
	GameTooltip:SetText(b.label, 1, 1, 1)
	if b.left then
		GameTooltip:AddLine((b.holder and "On " .. b.holder or "On your weapon") .. ", " .. ns.FormatTime(b.left) .. " left", 0.98, 0.8, 0.08)
	end
	if b.have then
		GameTooltip:AddLine(b.cdLeft and "In your bags, ready in " .. ns.FormatTime(b.cdLeft) or "In your bags", 0.3, 0.82, 0.48)
		GameTooltip:AddLine(b.stone.use, 0.61, 0.65, 0.78)
	elseif not b.canCreate then
		GameTooltip:AddLine("You can't make one yet.", 0.61, 0.65, 0.78)
	else
		GameTooltip:AddLine("None in your bags", 0.97, 0.44, 0.44)
		GameTooltip:AddLine("Click: make one", 0.61, 0.65, 0.78)
		if ns.ItemCount(ns.SOUL_SHARD) == 0 then GameTooltip:AddLine("You have no soul shard.", 0.97, 0.44, 0.44) end
	end
	if b.canCreate then GameTooltip:AddLine("Right-click: always make one", 0.61, 0.65, 0.78) end
	if b == weapon and b:GetAttribute("list") then GameTooltip:AddLine("Hover: pick the other stone", 0.61, 0.65, 0.78) end
	GameTooltip:Show()
end

local function NewStone(def, parent, template)
	local b = CreateFrame("Button", nil, parent or frame, template or "SecureActionButtonTemplate")
	b:SetSize(STONE_SIZE, STONE_SIZE)
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:SetAttribute("shift-type1", "macro")   -- Shift is for dragging: do nothing
	b:SetAttribute("shift-macrotext1", "")
	b.key, b.stone, b.label = def.key, STONES[def.key] or STONES.firestone, def.label
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints()
	b.texture = "Interface\\Icons\\" .. def.icon
	b.icon:SetTexture(b.texture)
	b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
	b.cd:SetAllPoints()
	b.cd:SetDrawEdge(false)
	b.cd:SetHideCountdownNumbers(true)   -- b.time shows it
	b.cd:EnableMouse(false)
	local top = CreateFrame("Frame", nil, b)
	top:SetAllPoints()
	top:SetFrameLevel(b.cd:GetFrameLevel() + 2)
	top:EnableMouse(false)
	b.border = UI.Border(top, "OVERLAY")
	b.time = IconNumber(top)
	b:HookScript("OnEnter", StoneTooltip)   -- hooks: opening the list is a script too
	b:HookScript("OnLeave", function() GameTooltip:Hide() end)
	UI.DragVia(b, frame)
	if def.key == "soulstone" then
		b:HookScript("PostClick", function(self, button, down)
			if down or button ~= "LeftButton" or not self.have or IsShiftKeyDown() then return end
			local ok, help = pcall(UnitCanAssist, "player", "target")
			if ok and ns.Readable(help) and not help then ns.Print("target a friendly player to soulstone them.") end
		end)
	end
	UI.Paint(function() b.border.Fit() end)
	return b
end

-- The stone you used last; the button follows, after combat if need be.
local function UseWeaponStone(key)
	if ns.Get("stats.lastStone") == key then return end
	ns.db.profile.stats.lastStone = key
	BindStones()
	UpdateStones()
end

local function NewWeaponStone(def)
	weapon = NewStone(def, frame, "SecureActionButtonTemplate, SecureHandlerEnterLeaveTemplate")
	weapon.beside = true
	weaponList = CreateFrame("Frame", nil, weapon, "SecureHandlerBaseTemplate")
	weaponList:SetFrameStrata("HIGH")
	weaponList:Hide()
	-- Opened by the game's secure code, so it works in combat too (as in Pets.lua).
	weapon:SetFrameRef("list", weaponList)
	weapon:SetAttribute("_onenter", [[
		if not self:GetAttribute("list") then return end
		local f = self:GetFrameRef("list")
		f:Show()
		f:RegisterAutoHide(0.3)
		f:AddToAutoHide(self)
	]])
	for _, d in ipairs(WEAPON_STONES) do
		local b = NewStone(d, weaponList)
		b.beside = true
		b:HookScript("PostClick", function(_, _, down)
			if not down and not IsShiftKeyDown() then UseWeaponStone(d.key) end
		end)
		stones[d.key] = b
	end
	return weapon
end

local function NewShardIcon(def)
	local f = CreateFrame("Frame", nil, frame)
	f.icon = f:CreateTexture(nil, "ARTWORK")
	f.icon:SetAllPoints()
	f.icon:SetTexture("Interface\\Icons\\" .. def.icon)
	f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	local border = UI.Border(f, "OVERLAY")
	border:SetColor(0, 0, 0, 1)
	UI.Paint(function() border.Fit() end)
	f.count = IconNumber(f)
	f:EnableMouse(true)
	f:SetScript("OnEnter", function(self)
		OwnTooltip(self)
		GameTooltip:SetText("Soul Shards", 1, 1, 1)
		Line(GameTooltip, "In your bags", tostring(ns.ItemCount(ns.SOUL_SHARD)))
		if ns.Get("shards.enabled") then Line(GameTooltip, "Extra ones are deleted above", tostring(ns.Get("shards.keep"))) end
		GameTooltip:Show()
	end)
	f:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f:SetScript("OnMouseUp", function(_, button) frame:GetScript("OnMouseUp")(frame, button) end)
	UI.DragVia(f, frame)
	return f
end

-- Everything below is placed out of combat only: the panel holds secure buttons, so it
-- can't change size in combat. A number that grows there uses the room after it; Update
-- calls Layout again when combat ends.
local function Put(f, point, x, y, w, h)
	local p = f.placed
	if p and p[1] == point and p[2] == x and p[3] == y and p[4] == w and p[5] == h then return end
	f.placed = { point, x, y, w, h }
	f:ClearAllPoints()
	f:SetPoint(point, x, y)
	f:SetSize(w, h)
end

local function TextWidth(row)
	local w = row.value:GetStringWidth()
	if ns.Readable(w) then row.w = math.ceil(w) end
	return row.w or 30
end

-- The stones, the shard count and the pet button from x on; returns where they end.
local function PlaceIcons(point, x, y)
	local gap, first = ns.Get("stats.iconGap"), true
	local function Add(f)
		if not first then x = x + gap end
		first = false
		Put(f, point, x, y, STONE_SIZE, STONE_SIZE)
		x = x + STONE_SIZE
	end
	for _, def in ipairs(STATS) do
		local b = stones[def.key]
		if b and b:IsShown() then Add(b) end
	end
	if shardIcon:IsShown() then Add(shardIcon) end
	local pet = ns.DockedPet and ns.DockedPet()
	if pet then Add(pet) end
	return x
end

local function LayoutStrip()
	local x = PlaceIcons("LEFT", EDGE, 0)
	local any, numbers = x > EDGE, false
	for _, row in ipairs(rows) do
		if row:IsShown() then
			x = x + (any and CELL_GAP or EDGE + 2)
			any, numbers = true, true
			local w = ICON + ICON_GAP + TextWidth(row)
			Put(row, "LEFT", x, 0, w, HEIGHT)
			x = x + w
		end
	end
	return math.max(x + (numbers and 10 or EDGE), HEIGHT), HEIGHT
end

local function LayoutBig()
	local tiles, small, gold = {}, {}, nil
	for _, row in ipairs(rows) do
		if row:IsShown() then
			if row.def.tile then tiles[#tiles + 1] = row elseif row.def.small then small[#small + 1] = row else gold = row end
		end
	end
	local pad, gap = BIG.pad, BIG.gap
	local y = -pad
	-- The bottom line decides the width: icons left, gold right.
	local footY = y - (#tiles > 0 and BIG.tile + gap or 0) - (#small > 0 and BIG.small + gap or 0)
	local x = PlaceIcons("TOPLEFT", pad, footY)
	local w = math.max(BIG.w, x + (gold and 8 + TextWidth(gold) + 5 or 0) + pad)
	local function Line(list, h)
		local each = (w - 2 * pad - gap * (#list - 1)) / #list
		for i, row in ipairs(list) do Put(row, "TOPLEFT", pad + (i - 1) * (each + gap), y, each, h) end
		if #list > 0 then y = y - h - gap end
	end
	Line(tiles, BIG.tile)
	Line(small, BIG.small)
	if gold then Put(gold, "TOPLEFT", x, y, w - pad - x, STONE_SIZE) end
	if gold or x > pad then y = y - STONE_SIZE - gap end
	return w, math.max(-y - gap + pad, HEIGHT)
end

local function Layout()
	if InCombatLockdown() or not frame then return end
	local w, h = (ns.Get("stats.style") == "big" and LayoutBig or LayoutStrip)()
	if frame.fitW ~= w or frame.fitH ~= h then
		frame.fitW, frame.fitH = w, h
		frame:SetSize(w, h)
	end
end
ns.LayoutStats = Layout   -- the pet button came or went

-- Shows a row the way the chosen style draws it.
local function Dress(row, big)
	row.icon:SetShown(not big)
	row.stripValue:SetShown(not big)
	row.value = big and row.bigValue or row.stripValue
	for _, r in ipairs(row.bigOnly) do r:SetShown(big) end
end

local function Update()
	UpdateStones()
	for _, row in ipairs(rows) do
		if row:IsShown() then
			local ok, err = pcall(row.def.fn, row)
			if not ok then row.value:SetText(MUTED .. "?|r"); geterrorhandler()(err) end
		end
	end
	Layout()
end
M.Update = Update

function M:Init()
	frame = UI.Box(UIParent, true)
	frame:SetSize(HEIGHT, HEIGHT)
	frame:SetFrameStrata("MEDIUM")
	UI.Movable(frame, function() return ns.Get("stats.pos") end, function(p)
			ns.db.profile.stats.pos = p
			if ns.DockedPet() then ns.BuildPets() end   -- its list opens up or down
			BindStones()                                -- and so does the stones'
		end,
		function(f) f:SetPoint("RIGHT", UIParent, "RIGHT", -260, 40) end, function() return ns.Get("unlocked") end)
	UI.Mover(frame, "Panel", function() return frame:IsShown() end)
	frame.secureKids = true   -- the stone buttons: no moving, showing or resizing in combat
	ns.StatsFrame = frame

	-- Left-click opens the summon menu, right-click the settings.
	frame:SetScript("OnMouseUp", function(_, button)
		if UI.JustDragged(frame) or IsShiftKeyDown() then return end   -- Shift is for moving
		if button == "LeftButton" and not ns.Get("unlocked") and ns.Get("stats.clickMenu") then ns.ToggleSummonMenu(frame) end
		if button == "RightButton" then ns.OpenOptions() end
	end)
	frame:SetScript("OnEnter", function(self)
		if ns.Get("unlocked") then return end
		OwnTooltip(self)
		GameTooltip:SetText("|cff9482c9Lock|r Forever", 1, 1, 1)
		if ns.Get("stats.clickMenu") then GameTooltip:AddLine("Click: summon menu", 0.61, 0.65, 0.78) end
		GameTooltip:AddLine("Right-click: settings", 0.61, 0.65, 0.78)
		GameTooltip:AddLine("Shift + drag: move", 0.61, 0.65, 0.78)
		GameTooltip:Show()
	end)
	frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
	rows = {}
	for _, def in ipairs(STATS) do
		if def.stone then stones[def.key] = (def.key == "weaponstone" and NewWeaponStone or NewStone)(def) end
		if def.key == "shards" then shardIcon = NewShardIcon(def) end
	end
	for _, def in ipairs(STATS) do if def.fn then
		local row = CreateFrame("Frame", nil, frame)
		row.def = def
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(ICON, ICON)
		row.icon:SetPoint("LEFT")
		row.icon:SetTexture("Interface\\Icons\\" .. def.icon)
		row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		row.stripValue = UI.Text(row, FONT, "fg", true, "LEFT")
		row.stripValue:SetPoint("LEFT", row.icon, "RIGHT", ICON_GAP, 0)
		row.bigValue = UI.Text(row, def.tile and 29 or def.small and 16 or 13, "fg", true, def.key == "gold" and "RIGHT" or "CENTER")
		row.sub = UI.Text(row, 10, "muted", false, "CENTER")
		row.bigOnly = { row.bigValue, row.sub }
		if def.tile or def.small then
			local bg = row:CreateTexture(nil, "BACKGROUND")
			bg:SetAllPoints()
			local label = UI.Text(row, 9, def.small and "muted" or "fg", false, "CENTER")
			label:SetText(def.label:upper())
			tinsert(row.bigOnly, bg)
			tinsert(row.bigOnly, label)
			if def.tile then
				local r, g, b = unpack(def.tile)
				bg:SetColorTexture(1, 1, 1, 1)
				bg:SetGradient("VERTICAL", CreateColor(r, g, b, 0.45), CreateColor(r, g, b, 0.1))   -- bottom, top
				local line = row:CreateTexture(nil, "ARTWORK")
				line:SetColorTexture(r, g, b, 1)
				line:SetPoint("BOTTOMLEFT")
				line:SetPoint("BOTTOMRIGHT")
				line:SetHeight(2)
				tinsert(row.bigOnly, line)
				label:SetPoint("TOP", 0, -7)
				row.bigValue:SetPoint("CENTER", 0, 0)
				row.sub:SetPoint("BOTTOM", 0, 7)
			else
				bg:SetColorTexture(0.09, 0.105, 0.125, 1)
				row.bigValue:SetPoint("TOP", 0, -5)
				label:SetPoint("BOTTOM", 0, 5)
			end
		else
			row.bigValue:SetPoint("RIGHT", -5, 0)
		end
		for _, fs in ipairs({ row.stripValue, row.bigValue, row.sub }) do fs:SetWordWrap(false) end
		Dress(row, false)
		-- Hover for details; shift-click runs its action, other clicks work as on the
		-- rest of the strip.
		row:SetScript("OnEnter", function(self)
			OwnTooltip(self)
			def.tooltip(GameTooltip)
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
		UI.DragVia(row, frame)
		row:EnableMouse(true)
		row:SetScript("OnMouseUp", function(self, button)
			if UI.JustDragged(frame) then return end
			if IsShiftKeyDown() and def.shiftClick then
				def.shiftClick(); Update()
				if GameTooltip:IsOwned(self) then self:GetScript("OnEnter")(self) end
			else
				local h = frame:GetScript("OnMouseUp")
				if h then h(frame, button) end
			end
		end)
		rows[#rows + 1] = row
	end end
	frame:SetScript("OnShow", function()
		if not ticker then ticker = C_Timer.NewTicker(0.5, Update) end
		Update()
	end)
	frame:SetScript("OnHide", function() if ticker then ticker:Cancel(); ticker = nil end end)
	frame:Hide()
end

local function BagsChanged()
	BindStones()
	if frame and frame:IsShown() then UpdateStones() end
end
ns.On("BAG_UPDATE_DELAYED", BagsChanged)
ns.On("SPELLS_CHANGED", BagsChanged)
ns.OnPlayer("UNIT_INVENTORY_CHANGED", function(unit)   -- a stone went on the weapon
	if unit == "player" and frame and frame:IsShown() then UpdateStones() end
end)
ns.OnPlayer("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
	if unit ~= "player" or not ns.Readable(spellID) or not (frame and frame:IsShown()) then return end
	local made
	for key, b in pairs(stones) do
		if tContains(b.stone.spells, spellID) then
			b.madeUntil, made = GetTime() + 2, true
			if key == "firestone" or key == "spellstone" then UseWeaponStone(key) end
		end
	end
	if made then UpdateStones() end
end)
ns.On("PLAYER_REGEN_ENABLED", function()
	if pendingApply then M:Apply() else BagsChanged() end
end)

function M:Apply()
	if InCombatLockdown() then pendingApply = true; return end
	pendingApply = nil
	local show = ns.Get("stats.show")
	BindStones()
	for _, def in ipairs(STATS) do
		if def.stone then stones[def.key]:SetShown(show[def.key] and true or false) end
	end
	shardIcon:SetShown(show.shards and true or false)
	local big = ns.Get("stats.style") == "big"
	for _, row in ipairs(rows) do
		Dress(row, big)
		row:SetShown(show[row.def.key] and true or false)
	end
	Layout()
	frame:SetScale(ns.Get("scale"))
	frame:Place()
	frame:EnableMouse(true)   -- clicks, Shift + drag to move
	frame:SetShown(ns.Get("stats.enabled"))
	if frame:IsShown() then Update() end
end
