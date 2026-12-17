-- Pytte Lock - stats panel (ported from the "Pytte's Warlock Stats" WeakAuras).
-- Each stat is its own row so a value the client hides (secret) can still be
-- shown through SetFormattedText; extras that need math are skipped then.
local _, ns = ...
local UI = ns.UI
local M = ns.Module("stats")
local format, floor = string.format, math.floor
local issecret = ns.issecret

local ROW_H, WIDTH, PADDING, HEADER_H = 18, 210, 8, 24
local MUTED = "|cff9ba7c8"

local function Value(fs, v, fmt, extra)
	if issecret(v) then fs:SetFormattedText(fmt, v) else fs:SetText(format(fmt, v) .. (extra or "")) end
end

local function IsEquipped(id)
	local fn = C_Item and C_Item.IsEquippedItem or IsEquippedItem
	local ok, yes = pcall(fn, id)
	return ok and ns.Readable(yes) and yes
end

-- Main-hand enchant id (old global or the C_Item table form).
local function MainHandEnchantID()
	if GetWeaponEnchantInfo then
		local has, _, _, id = GetWeaponEnchantInfo()
		return ns.Readable(has) and has and id or nil
	end
	local ok, list = pcall(C_Item.GetWeaponEnchantInfo, Enum.WeaponSlot and Enum.WeaponSlot.MainHand or 0)
	if ok and type(list) == "table" then
		for _, e in ipairs(list) do if e.hasEnchant then return e.enchantID end end
	end
end

-- Extra spell damage against undead (Naxxramas), Forever values (ForeverDB):
-- Blessed Wizard Oil 60, Gloves of Undead Cleansing 18 (Forever gave them plain
-- spell power too; the robe and bracers aren't in the game), Rune of the Dawn 46,
-- Mark of the Champion 85.
local UNDEAD_ITEMS = { [23084] = 18, [19812] = 46, [23207] = 85 }
local function UndeadBonus()
	local bonus = MainHandEnchantID() == 2685 and 60 or 0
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

-- The buffs raising this school's damage: total multiplier and { label, % } list.
local function SchoolBuffs(school)
	local mult, list = 1, {}
	for _, b in ipairs(SCHOOL_BUFFS[school] or {}) do
		local aura = PlayerAura(b[1])
		if aura then
			local pct = BuffPercent(aura, b[3])
			mult = mult * (1 + pct / 100)
			list[#list + 1] = { b[2], pct }
		end
	end
	return mult, list
end

local function SchoolTooltip(tt, school, label)
	tt:AddLine(label .. " spell damage", 1, 1, 1)
	local v = GetSpellBonusDamage(school)
	if issecret(v) then return tt:AddLine("Hidden right now.", 0.61, 0.65, 0.78) end
	local mult, list = SchoolBuffs(school)
	tt:AddDoubleLine("Spell power", format("%d", v), 0.61, 0.65, 0.78, 1, 1, 1)
	for _, b in ipairs(list) do tt:AddDoubleLine(b[1], format("+%d%%", b[2]), 0.61, 0.65, 0.78, 0.3, 0.82, 0.48) end
	if #list == 0 then tt:AddLine("No damage buffs (Demonic Sacrifice, Master Demonologist, Soul Link).", 0.61, 0.65, 0.78, true) end
	tt:AddDoubleLine("Effective", format("%d  (x%.2f)", floor(v * mult + 0.5), mult), 0.61, 0.65, 0.78, 1, 1, 1)
end

local function SpellDamage(row, school)
	local v = GetSpellBonusDamage(school)
	if issecret(v) then return Value(row.value, v, "%d") end
	local mult = SchoolBuffs(school)
	local extra = ""
	if mult > 1.0001 then extra = MUTED .. format(" x%.2f|r", mult) end
	if ns.Get("stats.undead") then
		local ud = UndeadBonus()
		if ud > 0 then extra = extra .. format(" %s+%d UD|r", MUTED, ud) end
	end
	row.value:SetText(format("%d", floor(v * mult + 0.5)) .. extra)
end

local SUPPRESSION_ID = 18174   -- Suppression: +1% hit per rank with all spells and attacks on Forever
local function Suppression() return TalentRank(ns.SpellName(SUPPRESSION_ID) or "Suppression") end

local STATS = {
	{ key = "shadow", label = "Shadow", icon = "Spell_Shadow_ShadowBolt", fn = function(r) SpellDamage(r, 6) end,
		tooltip = function(tt) SchoolTooltip(tt, 6, "Shadow") end },
	{ key = "fire", label = "Fire", icon = "Spell_Fire_FireBolt02", fn = function(r) SpellDamage(r, 3) end,
		tooltip = function(tt) SchoolTooltip(tt, 3, "Fire") end },
	{ key = "crit", label = "Crit", icon = "Spell_Fire_FlameShock", fn = function(r) Value(r.value, GetSpellCritChance(6), "%.2f%%") end },
	-- Spell hit = hit rating from gear + hit modifier (talents, effects), as the
	-- character pane and the Forever stat addons add them.
	{ key = "hit", label = "Hit", icon = "Spell_Shadow_UnsummonBuilding", fn = function(r)
		local rating = GetCombatRatingBonus and GetCombatRatingBonus(CR_HIT_SPELL or 8)
		local mod = GetSpellHitModifier()
		if not issecret(rating) then rating = rating or 0 end
		if not issecret(mod) then mod = mod or 0 end
		-- On Forever Suppression is hit for every spell, so the game's own hit
		-- modifier already has it; its rank is only shown as a note.
		local rank, max = Suppression()
		local extra = rank > 0 and format(" %sSuppression %d/%d|r", MUTED, rank, max) or ""
		if issecret(rating) or issecret(mod) then return r.value:SetFormattedText("%.2f%% + %.2f%%" .. extra, rating, mod) end
		r.value:SetText(format("%.2f%%" .. extra, rating + mod))
	end },
	{ key = "mp5", label = "Mp5", icon = "Spell_Shadow_BurningSpirit", fn = function(r)
		local base, casting = GetManaRegen()
		if issecret(base) or issecret(casting) then return r.value:SetFormattedText("%.1f/s", base) end
		r.value:SetText(format("%.0f %s/ %.0f casting|r", base * 5, MUTED, casting * 5))
	end },
	{ key = "healthstone", label = "Healthstone", icon = "INV_Stone_04", fn = function(r)
		r.value:SetText(ns.ItemCount(ns.HEALTHSTONES) > 0 and "|cff4dd17ayes|r" or "|cfff87171none|r")
	end },
	{ key = "soulstone", label = "Soulstone", icon = "Spell_Shadow_SoulGem", fn = function(r)
		r.value:SetText(ns.SoulstoneStatusText and ns.SoulstoneStatusText() or "")
	end },
	-- Gold earned (green) or lost (red) this session; hover for the breakdown.
	{ key = "gold", label = "Gold", icon = "INV_Misc_Coin_01", fn = function(r)
		r.value:SetText(ns.GoldText and ns.GoldText() or "")
	end, tooltip = function(tt) ns.GoldTooltip(tt) end, shiftClick = function() ns.GoldReset() end },
}
ns.STAT_DEFS = STATS

local frame, rows, ticker

local function Update()
	for _, row in ipairs(rows) do
		if row:IsShown() then
			local ok, err = pcall(row.def.fn, row)
			if not ok then row.value:SetText(MUTED .. "?|r"); geterrorhandler()(err) end
		end
	end
end
M.Update = Update

function M:Init()
	frame = UI.Box(UIParent)
	frame:SetSize(WIDTH, 40)
	frame:SetFrameStrata("MEDIUM")
	UI.Movable(frame, function() return ns.Get("stats.pos") end, function(p) ns.db.profile.stats.pos = p end,
		function(f) f:SetPoint("RIGHT", UIParent, "RIGHT", -260, 40) end, function() return ns.Get("unlocked") end)
	frame.handle = UI.Text(frame, 10, "accent", true, "CENTER")
	frame.handle:SetPoint("BOTTOM", frame, "TOP", 0, 2)
	frame.handle:SetText("Pytte Lock stats - drag me (Shift + drag any time)")
	ns.StatsFrame = frame

	-- Header: name and a settings button; clicking the rest opens the summon menu.
	local title = UI.Text(frame, 10, "accent", true, "LEFT")
	title:SetPoint("TOPLEFT", PADDING, -6)
	title:SetText("Pytte Lock")
	local cog = UI.HudButton(UI.Button(frame, "", 18, 18, function() ns.OpenOptions() end, false, "Pytte Lock settings"))
	cog:SetPoint("TOPRIGHT", -4, -3)
	UI.Icon(cog, "cog", 12):SetPoint("CENTER")
	frame:SetScript("OnMouseUp", function(_, button)
		if UI.JustDragged(frame) or IsShiftKeyDown() then return end   -- Shift is for moving
		if button == "LeftButton" and not ns.Get("unlocked") and ns.Get("stats.clickMenu") then ns.ToggleSummonMenu(frame) end
	end)
	frame:SetScript("OnEnter", function(self)
		if ns.Get("unlocked") or not ns.Get("stats.clickMenu") then return end
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText("Click: summon menu", 1, 1, 1)
		GameTooltip:AddLine("Shift + drag: move", 0.61, 0.65, 0.78)
		GameTooltip:Show()
	end)
	frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
	rows = {}
	for i, def in ipairs(STATS) do
		local row = CreateFrame("Frame", nil, frame)
		row:SetHeight(ROW_H)
		row.def = def
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(14, 14)
		row.icon:SetPoint("LEFT", PADDING, 0)
		row.icon:SetTexture("Interface\\Icons\\" .. def.icon)
		row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		row.label = UI.Text(row, 11, "muted", false, "LEFT")
		row.label:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
		row.label:SetText(def.label)
		row.value = UI.Text(row, 12, "fg", true, "RIGHT")
		row.value:SetPoint("RIGHT", -PADDING, 0)
		row.value:SetPoint("LEFT", row.label, "RIGHT", 6, 0)
		row.value:SetWordWrap(false)
		if def.tooltip then
			-- Hover for details; shift-click runs the row's action, other clicks
			-- still open the summon menu like the rest of the panel.
			row:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_LEFT")
				def.tooltip(GameTooltip)
				GameTooltip:Show()
			end)
			row:SetScript("OnLeave", function() GameTooltip:Hide() end)
			UI.DragVia(row, frame)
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
		end
		rows[i] = row
	end
	frame:SetScript("OnShow", function()
		if not ticker then ticker = C_Timer.NewTicker(0.5, Update) end
		Update()
	end)
	frame:SetScript("OnHide", function() if ticker then ticker:Cancel(); ticker = nil end end)
	frame:Hide()
end

function M:Apply()
	local y, show = -HEADER_H, ns.Get("stats.show")
	for _, row in ipairs(rows) do
		local on = show[row.def.key]
		row:SetShown(on)
		if row.def.tooltip then row:EnableMouse(true) end   -- its drags move the panel (UI.DragVia)
		if on then
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", 0, y)
			row:SetPoint("RIGHT")
			y = y - ROW_H
		end
	end
	frame:SetHeight(-y + PADDING / 2)
	frame:SetScale(ns.Get("scale"))
	frame:Place()
	local unlocked = ns.Get("unlocked")
	frame:EnableMouse(true)   -- drag when unlocked, otherwise click for the summon menu
	frame.handle:SetShown(unlocked)
	frame:SetShown(ns.Get("stats.enabled"))
	if frame:IsShown() then Update() end
end
