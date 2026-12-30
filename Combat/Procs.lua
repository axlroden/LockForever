-- Lock Forever - proc bar: trinket, enchant, set and talent procs that matter to a
-- warlock show as icons with a timer, just above the Cooldown Manager
-- (Blizzard's or EllesmereUI's), or anywhere you drag them.
--
-- WoW Forever hides auras from addon code in combat: GetPlayerAuraBySpellID returns
-- nothing there for most buffs, so a Lua scan never sees a proc when it matters.
-- The live icons therefore come from the game's own aura container (as EllesmereUI's
-- Cooldown Manager and ElkBuffBars do): a HELPFUL group narrowed to our spell ids
-- ("includeSpellIDs" on the player passes the secrecy gate). The engine shows a
-- button only while its aura is up and drives the icon, swipe, countdown and stacks
-- itself. Engine buttons may only be touched inside their initializer, so all the
-- styling happens there and the container is rebuilt when settings change.
-- Debuffs of yours on the target (Shadow Vulnerability) come from a second
-- container on that unit, with a spot of its own at the left of the row.
--
-- The dimmed preview (/plock procs, unlocked frames) uses our own icons, and so does
-- a client without the container (it falls back to scanning auras by id and name).
local _, ns = ...
local UI = ns.UI
local M = ns.Module("procs")
local max, ceil = math.max, math.ceil
local issecret = ns.issecret

M.PROCS = ns.PROC_DATA or {}
ns.PROC_DEFS = M.PROCS

local holder, icons, ticker
local live, container, targetContainer, containerSig, engine -- engine: nil = untried, false = not on this client
local pendingBuild
local seen, known = {}, {}  -- fallback timers: key -> first seen / { start, duration }
local preview = false        -- /plock procs

-- The Cooldown Manager's main bar: EllesmereUI's, else Blizzard's Essential viewer.
local function CooldownManager()
	for _, name in ipairs({ "ECME_CDMBar_cooldowns", "EssentialCooldownViewer" }) do
		local f = _G[name]
		if f and f.IsShown and f:IsShown() and (f:GetWidth() or 0) > 1 then return f end
	end
end
M.CooldownManager = CooldownManager

-- Permanent enchant on the main hand, from its item link (item:id:enchant:...).
local function MainHandEnchant()
	local ok, link = pcall(GetInventoryItemLink, "player", 16)
	if not ok or not ns.Readable(link) or type(link) ~= "string" then return nil end
	return tonumber(link:match("item:%d+:(%d*)") or "")
end

local function Knows(spell)
	if not IsPlayerSpell then return true end
	local ok, has = pcall(IsPlayerSpell, spell)
	return not ok or not ns.Readable(has) or has
end

-- Can you get this proc at all (for the preview)?
local function Wearing(def)
	if def.enchant then return MainHandEnchant() == def.enchant end
	if def.spell then return Knows(def.spell) end
	if not def.item then return def.kind == "custom" end   -- buffs from others: never in the preview
	local items = type(def.item) == "table" and def.item or { def.item }
	for _, id in ipairs(items) do
		local ok, on = pcall(C_Item.IsEquippedItem, id)
		if ok and on == true then return true end
	end
	return false
end

-- A spell id for a custom name, when the client can resolve it (spells you know).
local function SpellIDFor(name)
	if not (C_Spell and C_Spell.GetSpellInfo) then return nil end
	local ok, info = pcall(C_Spell.GetSpellInfo, name)
	local id = ok and type(info) == "table" and info.spellID
	return ns.Readable(id) and id or nil
end

-- Custom entries: spell ids, or names (turned into an id when the client knows it).
local customDefs, customSource = {}, nil
local nameCache = {}
local function CustomDefs()
	local text = ns.Get("procs.custom") or ""
	if text == customSource then return customDefs end
	customSource, customDefs = text, {}
	for part in text:gmatch("[^,]+") do
		local entry = ns.Trim(part)
		if entry ~= "" then
			local id = tonumber(entry) or SpellIDFor(entry)
			customDefs[#customDefs + 1] = { key = "custom:" .. entry, label = id and ns.SpellName(id) or entry,
				kind = "custom", ids = id and { id } or nil, names = not tonumber(entry) and { entry } or nil }
		end
	end
	wipe(nameCache)
	return customDefs
end

local function Tracked()
	local list, on = {}, ns.Get("procs.tracked") or {}
	for _, def in ipairs(M.PROCS) do
		if on[def.key] ~= false and (on[def.key] or def.default) then list[#list + 1] = def end
	end
	for _, def in ipairs(CustomDefs()) do list[#list + 1] = def end
	return list
end
M.Tracked = Tracked

-- Every spell id we track on you (or, with onTarget, on your target), as the
-- engine's include map, plus how many and a signature.
local function IncludeMap(onTarget)
	local map, ids = {}, {}
	for _, def in ipairs(Tracked()) do
		for _, id in ipairs((def.target or false) == (onTarget or false) and def.ids or {}) do
			if not map[id] then map[id] = true; ids[#ids + 1] = id end
		end
	end
	table.sort(ids)
	return map, #ids, table.concat(ids, ",")
end
M.IncludeMap = IncludeMap

---------------------------------------------------------------------------
-- Live icons: the game's aura container
---------------------------------------------------------------------------

local durationFormatter
local function DurationFormatter()
	if durationFormatter ~= nil then return durationFormatter or nil end
	durationFormatter = false
	if C_StringUtil and C_StringUtil.CreateNumericRuleFormatter and Enum and Enum.NumericRuleFormatRounding then
		local up = Enum.NumericRuleFormatRounding.Up
		local f = C_StringUtil.CreateNumericRuleFormatter()
		local ok = pcall(f.SetBreakpoints, f, {
			{ threshold = 0, format = "%d", step = 1, rounding = up },
			{ threshold = 90, format = "%dm", step = 60, rounding = up, components = { { div = 60 } } },
		})
		if ok then durationFormatter = f end
	end
	return durationFormatter or nil
end

-- Runs once per engine button, in its creation window: the only moment our code may
-- touch it. Everything the icon needs is built and bound here.
local function InitButton(button, size, color)
	button:SetSize(size, size)
	if button.SetMouseClickEnabled then pcall(button.SetMouseClickEnabled, button, false) end
	local tex = button:CreateTexture(nil, "ARTWORK")
	tex:SetAllPoints(button)
	tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	local cd = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
	cd:SetAllPoints(button)
	cd:SetReverse(true)
	cd:SetDrawEdge(false)
	if cd.SetDrawBling then cd:SetDrawBling(false) end
	if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end
	-- Border and texts ride a carrier above the swipe (regions on a Cooldown draw under it).
	local top = CreateFrame("Frame", nil, button)
	top:SetAllPoints(button)
	top:SetFrameLevel(cd:GetFrameLevel() + 2)
	top:EnableMouse(false)
	local border = UI.Border(top, "OVERLAY")
	local c = color or UI.Theme().accent
	border:SetColor(c.r, c.g, c.b, 1)
	-- Fonts are set before the engine is handed the strings (an unfonted string errors).
	local time = top:CreateFontString(nil, "OVERLAY")
	time:SetFont(UI.FontPath(true), 13, "OUTLINE")
	time:SetPoint("TOP", button, "BOTTOM", 0, -2)
	local stacks = top:CreateFontString(nil, "OVERLAY")
	stacks:SetFont(UI.FontPath(true), 12, "OUTLINE")
	stacks:SetPoint("BOTTOMRIGHT", -2, 2)

	button:SetIcon(tex)
	button:SetDurationCooldown(cd)
	if button.SetApplicationCount then pcall(button.SetApplicationCount, button, stacks, {}) end
	if button.SetDurationText then
		local fmt = DurationFormatter()
		if not (fmt and pcall(button.SetDurationText, button, time, { textFormatter = fmt })) then
			pcall(button.SetDurationText, button, time, {})
		end
	end
end

local function Retire(c)
	c:Hide()
	pcall(c.SetUnit, c, nil)
end

-- An aura container on a unit showing only the spell ids in map; x = its middle,
-- from the middle of the row. nil when this client can't do it.
local function NewContainer(unit, filter, map, count, size, gap, x, color)
	local ok, c = pcall(CreateFrame, "AuraContainer", nil, live, "CustomAuraContainerTemplate")
	if not ok or not c or not c.AddAuraGroup then return nil end
	c:SetPoint("CENTER", live, "CENTER", x, 0)
	c:SetSize(1, 1)
	local FD, axes = AnchorUtil and AnchorUtil.FlowDirection, AnchorUtil and AnchorUtil.FlowLayoutAxis
	if c.SetFlowLayoutAxis and axes then c:SetFlowLayoutAxis(axes.Horizontal) end
	if FD then
		local grow = c.SetFlowLayoutGrowthDirection or c.SetAuraLayoutGrowthDirection
		if grow then grow(c, FD.Right, FD.Down) end
	end
	local anchor = c.SetFlowLayoutAnchorPoint or c.SetAuraLayoutAnchorPoint
	if anchor then anchor(c, "TOPLEFT") end
	local failed
	local added = pcall(c.AddAuraGroup, c, "procs", filter, {
		maxFrameCount = math.min(count, 12),   -- never more procs up at once than this
		candidateFilters = { includeSpellIDs = map },
		layout = { elementWidth = size, elementHeight = size, elementSpacing = gap, lineSpacing = gap },
		initializeFrame = function(button)
			local okInit, err = pcall(InitButton, button, size, color)
			if not okInit and not failed then failed = err end
		end,
	})
	if failed then ns.Print("Proc bar: an icon could not be set up (" .. tostring(failed) .. ").") end
	if not added then
		Retire(c)
		return nil
	end
	c:SetUnit(unit)
	if c.UpdateAllAuras then c:UpdateAllAuras() end
	return c
end

-- (Re)builds the containers for the tracked ids, icon size and spacing. Out of combat only.
local function Build()
	if not live or engine == false then return end
	local map, count, ids = IncludeMap()
	local tmap, tcount, tids = IncludeMap(true)
	local size, gap = ns.Get("procs.size"), ns.Get("procs.gap")
	local sig = ids .. "|" .. tids .. "|" .. size .. "|" .. gap .. "|" .. UI.FontPath(true)
	if sig == containerSig then return end
	if InCombatLockdown() then pendingBuild = true; return end
	pendingBuild = nil
	if container then Retire(container); container = nil end
	if targetContainer then Retire(targetContainer); targetContainer = nil end
	containerSig = sig
	if C_AddOns and C_AddOns.IsAddOnLoaded and not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
		pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer")
	end
	-- An empty include map would show every aura, so no ids = no container.
	if count > 0 then
		container = NewContainer("player", "HELPFUL", map, count, size, gap, 0)
		engine = container ~= nil
		if not engine then return end
	end
	if tcount > 0 then
		-- Left of the row, with room for five procs in between.
		targetContainer = NewContainer("target", "HARMFUL|PLAYER", tmap, tcount, size, gap, -3 * (size + gap), UI.SHADOW)
		if count == 0 then engine = targetContainer ~= nil end
	end
end
M.Build = Build

-- Drops the container so the next Build tries the engine again (offline tests).
function M.ResetEngine()
	if container then Retire(container) end
	if targetContainer then Retire(targetContainer) end
	container, targetContainer, containerSig, engine = nil, nil, nil, nil
end

---------------------------------------------------------------------------
-- Our own icons: the preview, and live icons on a client without the container
---------------------------------------------------------------------------

local function Names(def)
	local set = nameCache[def.key]
	if set then return set end
	set = {}
	for _, n in ipairs(def.names or {}) do set[n] = true end
	for _, id in ipairs(def.ids or {}) do
		local n = ns.SpellName(id)
		if n then set[n] = true end
	end
	nameCache[def.key] = set
	return set
end

-- Player buffs by name (readable auras only); nil when auras are hidden. The
-- table is reused on every call (a fallback bar redraws four times a second).
local buffsByName = {}
local function BuffsByName()
	local out = buffsByName
	wipe(out)
	for i = 1, 40 do
		local ok, aura = pcall(C_UnitAuras.GetBuffDataByIndex, "player", i)
		if not ok or issecret(aura) then return nil end
		if not aura then break end
		if issecret(aura.name) then return nil end
		out[aura.name] = aura
	end
	return out
end

-- Your own debuff on the target (readable auras only).
local function FindOnTarget(def)
	for i = 1, 255 do
		local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HARMFUL|PLAYER")
		if not ok or issecret(aura) or not aura then return nil end
		for _, id in ipairs(def.ids) do
			if ns.Readable(aura.spellId) and aura.spellId == id then return aura, id end
		end
	end
end

local function FindAura(def, byName)
	if def.target then return FindOnTarget(def) end
	for _, id in ipairs(def.ids or {}) do
		local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
		if ok and aura ~= nil then return aura, id end
	end
	if byName then
		for n in pairs(Names(def)) do
			if byName[n] then return byName[n] end
		end
	end
end

local function Icon(i)
	local b = icons[i]
	if b then return b end
	b = CreateFrame("Frame", nil, holder)
	b.tex = b:CreateTexture(nil, "ARTWORK")
	b.tex:SetAllPoints()
	b.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
	b.cd:SetAllPoints()
	b.cd:SetReverse(true)
	b.cd:SetDrawEdge(false)
	if b.cd.SetHideCountdownNumbers then b.cd:SetHideCountdownNumbers(true) end
	local top = CreateFrame("Frame", nil, b)
	top:SetAllPoints()
	top:SetFrameLevel(b.cd:GetFrameLevel() + 2)
	b.border = UI.Border(top, "OVERLAY")
	b.time = UI.Text(top, 13, "fg", true, "CENTER")
	b.time:SetPoint("TOP", b, "BOTTOM", 0, -2)
	b.count = UI.Text(top, 12, "fg", true, "RIGHT")
	b.count:SetPoint("BOTTOMRIGHT", -2, 2)
	b:EnableMouse(true)
	b:SetScript("OnEnter", function(self)
		if not self.def then return end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		if self.spellID and GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(self.spellID)
		else GameTooltip:SetText(self.def.label, 1, 1, 1) end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	icons[i] = b
	return b
end

-- Icons are placed again only when their number, size, gap or scale changed, not
-- on every redraw.
local laidN, laidSize, laidGap, laidScale
local function Layout(n)
	local size, gap, scale = ns.Get("procs.size"), ns.Get("procs.gap"), holder:GetEffectiveScale()
	if n == laidN and size == laidSize and gap == laidGap and scale == laidScale then return end
	laidN, laidSize, laidGap, laidScale = n, size, gap, scale
	local total = n * (size + gap) - gap
	for i = 1, n do
		local b = icons[i]
		b:SetSize(size, size)
		b:ClearAllPoints()
		b:SetPoint("LEFT", holder, "CENTER", -total / 2 + (i - 1) * (size + gap), 0)
		b.border.Fit()
	end
end

-- Fallback timer from the aura's times, else from when it was first seen.
local function Timer(b, def, aura, now)
	local dur, exp = aura.duration, aura.expirationTime
	if not issecret(dur) and not issecret(exp) and dur and exp and dur > 0 then
		b.cd:SetCooldown(exp - dur, dur)
		local k = known[def.key]
		if k then k[1], k[2] = exp - dur, dur else known[def.key] = { exp - dur, dur } end
		return exp - now
	end
	local k = known[def.key]
	if k and k[1] + k[2] > now then
		b.cd:SetCooldown(k[1], k[2])
		return k[1] + k[2] - now
	end
	if def.dur then
		seen[def.key] = seen[def.key] or now
		b.cd:SetCooldown(seen[def.key], def.dur)
		return def.dur - (now - seen[def.key])
	end
end

local function Update()
	if not holder then return end
	if not ns.Get("procs.enabled") then holder:Hide(); return end
	local unlocked = ns.Get("unlocked")
	local dimmed = preview or unlocked
	local own = dimmed or engine == false   -- our icons: preview, or no container on this client
	if live then live:SetShown(not dimmed and engine ~= false) end
	local n, now = 0, GetTime()
	if own then
		local byName = not dimmed and BuffsByName() or nil
		for _, def in ipairs(Tracked()) do
			local aura, id
			if not dimmed then aura, id = FindAura(def, byName) end
			if aura == nil then seen[def.key], known[def.key] = nil, nil end
			if aura ~= nil or (dimmed and Wearing(def)) then
				n = n + 1
				local b = Icon(n)
				b.def, b.spellID = def, id or (def.ids and def.ids[1])
				b.tex:SetTexture(def.icon or (b.spellID and ns.SpellIcon(b.spellID)) or 134400)
				b:SetAlpha(aura and 1 or 0.45)
				local left = aura and Timer(b, def, aura, now)
				if not aura then b.cd:Clear() end
				b.time:SetText(left and left > 0 and ns.FormatTime(ceil(left)) or "")
				local stacks = aura and aura.applications
				b.count:SetText((stacks and not issecret(stacks) and stacks > 1) and stacks or "")
				local c = aura and UI.Theme().accent or UI.Theme().line
				b.border:SetColor(c.r, c.g, c.b, 1)
				b:Show()
			end
		end
	end
	for i = n + 1, #icons do icons[i]:Hide(); icons[i].def = nil end
	Layout(n)
	local size, gap = ns.Get("procs.size"), ns.Get("procs.gap")
	holder:SetSize(max(size, n * (size + gap) - gap), size)
	holder:Show()
end
M.Update = Update

-- Above the Cooldown Manager when attached, else where it was dragged.
local function Place()
	if not holder or holder.moving then return end
	local cdm = ns.Get("procs.attach") and CooldownManager()
	holder:ClearAllPoints()
	if cdm then
		holder:SetPoint("BOTTOM", cdm, "TOP", ns.Get("procs.x") or 0, (ns.Get("procs.y") or 0) + 6)
	else
		holder:Place()
	end
end
M.Place = Place

function ns.ToggleProcPreview()
	preview = not preview
	ns.Print(preview and "Proc bar preview on - icons you can get are shown dimmed. /plock procs again to stop."
		or "Proc bar preview off.")
	Update()
end

-- /plock auras: your buffs with their spell ids (for the custom list, or a wrong id).
function ns.ListPlayerAuras()
	if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then
		return ns.Print("Buffs are hidden right now (combat or an encounter). Try again just after combat, while the buff is still up.")
	end
	local lines = {}
	for i = 1, 40 do
		local ok, aura = pcall(C_UnitAuras.GetBuffDataByIndex, "player", i)
		if not ok or issecret(aura) or not aura then break end
		if issecret(aura.name) or issecret(aura.spellId) then
			return ns.Print("Buffs are hidden right now. Try again out of combat.")
		end
		lines[#lines + 1] = aura.spellId .. " " .. aura.name
	end
	ns.Print(#lines > 0 and ("Your buffs: " .. table.concat(lines, ", ")) or "You have no buffs.")
end

local pending
local function Queue()
	if pending then return end
	pending = true
	C_Timer.After(0.05, function() pending = false; Update() end)
end

-- Our own icons need aura and gear events; the container listens by itself.
ns.OnUnit("UNIT_AURA", function(unit) if (unit == "player" or unit == "target") and (engine == false or preview or ns.Get("unlocked")) then Queue() end end, "player", "target")
ns.On("PLAYER_EQUIPMENT_CHANGED", Queue)
-- A new target: point its container at it again, so the old one's debuff goes.
ns.On("PLAYER_TARGET_CHANGED", function()
	if targetContainer then
		pcall(targetContainer.SetUnit, targetContainer, "target")
		if targetContainer.UpdateAllAuras then pcall(targetContainer.UpdateAllAuras, targetContainer) end
	elseif engine == false then
		Queue()
	end
end)
ns.On("PLAYER_ENTERING_WORLD", function()
	wipe(nameCache)
	-- The Cooldown Manager is built late (and EllesmereUI rebuilds it): place again after it.
	C_Timer.After(1, Place); C_Timer.After(5, Place)
	Queue()
end)
ns.On("PLAYER_REGEN_ENABLED", function()
	Place()
	if pendingBuild then Build(); Update() end
end)

function M:Init()
	holder = CreateFrame("Frame", "LockForeverProcs", UIParent)
	holder:SetFrameStrata("MEDIUM")
	holder:SetSize(40, 40)
	UI.Movable(holder, function() return ns.Get("procs.pos") end, function(p) ns.Set("procs.pos", p); ns.Set("procs.attach", false) end,
		function(f) f:SetPoint("CENTER", UIParent, "CENTER", 0, -120) end,
		function() return ns.Get("unlocked") end)
	holder:EnableMouse(false)   -- never block clicks above the Cooldown Manager
	UI.Mover(holder, "Procs", function() return ns.Get("procs.enabled") end)
	live = CreateFrame("Frame", nil, holder)
	live:SetAllPoints(holder)
	icons = {}
	-- A steady timer only while our own icons count down.
	ticker = C_Timer.NewTicker(0.25, function()
		if engine == false and holder:IsShown() and icons[1] and icons[1]:IsShown() then Update() end
	end)
end

function M:Apply()
	if not holder then return end
	holder:SetScale(ns.Get("scale"))
	if ns.Get("procs.enabled") then Build() end
	Place()
	Update()
end
