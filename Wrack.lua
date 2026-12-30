-- Lock Forever - Wrack bar: a bar shown while you channel Wrack that
-- answers one question: can I stop channeling now without losing a DoT tick?
--
-- Wrack (Forever, 1316697): a 6 sec channel, a tick every 1 sec. While it
-- channels, your Corruption, Bane of Agony and Siphon Life on the target tick
-- twice as often: an extra (bonus) tick halfway between their usual ticks,
-- and none past the DoT's end. Stop the channel and the bonus ticks stop too.
--
-- The game hides target auras from addons in combat, so each DoT is timed
-- from your own cast of it (UNIT_SPELLCAST_SUCCEEDED, readable for the
-- player). When an aura can be read (out of combat) its real start and
-- length replace the guess, and a DoT that's gone is dropped. In combat a
-- resisted or dispelled DoT can't be seen, so its ticks still show. Enemies
-- are told apart in combat by their nameplate, so each keeps its own DoTs when
-- you switch between them.
--
-- The bar drains from right to left like the cast bar under it: a purple fill
-- with the seconds left on it, white lines for Wrack's own ticks, a red line
-- for now, and green blocks where stopping is safe. While it is safe the whole
-- bar is green. Safe = no bonus tick lands within the time your next cast
-- takes ("wrack.gap", 1.5 sec = a global cooldown), so you can cast it and
-- Wrack again without missing one; after the last bonus tick that's the rest
-- of the channel.
--
-- It takes the place of your cast bar while you channel Wrack: drawn over the bar
-- itself, as big as it, on EllesmereUI's (Resource Bars cast bar, or its unit
-- frames' player cast bar) or Blizzard's, whichever is in use when Wrack starts.
-- The cast bar's own icon and frame stay. Or it's a bar of its own somewhere else.
local _, ns = ...
local UI = ns.UI
local M = ns.Module("Wrack")

local WRACK = 1316697
local GCD = 1.5
local floor, max, min, format = math.floor, math.max, math.min, string.format

-- DoTs Wrack speeds up. period = seconds between usual ticks; dur = length
-- by rank (ForeverDB 1.60.1), first entry the fallback for unknown ranks.
local DOTS = {
	{ key = "corruption", id = 172, period = 3,
		dur = { [172] = 12, [6222] = 15 }, default = 18 },
	{ key = "agony", id = 980, period = 2,
		dur = {}, default = 24 },
	{ key = "siphon", id = 18265, period = 3,
		dur = {}, default = 30 },
}
M.DOTS = DOTS
local byName = {}            -- localized name -> DOTS entry (filled on SPELLS_CHANGED)

local function MapNames()
	wipe(byName)
	for _, d in ipairs(DOTS) do
		d.name = ns.SpellName(d.id)
		if d.name then byName[d.name] = d end
	end
end

--==========================================================================
--  DOT TIMING
--==========================================================================

-- [enemy key] = { [dot key] = { t0 = applied, dur = length, period = tick } }
-- One enemy's set stands under every key we know it by: its GUID (readable out of
-- combat), its nameplate ("nameplate7", readable in combat too, the enemy's for as
-- long as its nameplate is up) and "target" while it is your target. An enemy
-- without a nameplate is forgotten in combat once you target another.
local tracked = {}
local casting = {}   -- [spell id] = the set of the enemy that cast is on its way to

local function GuidOf(unit)
	local ok, guid = pcall(UnitGUID, unit)
	if ok and ns.Readable(guid) then return guid end
end

local function TargetPlate()
	if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
	local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, "target")
	if not ok or not ns.Readable(plate) then return nil end
	local unit = plate.namePlateUnitToken or plate.unitToken
	if ns.Readable(unit) then return unit end
end

-- Your target's set, put under all its keys. create = make one if there is none.
local function TargetSet(create)
	if not UnitExists("target") then return nil end
	local guid, plate = GuidOf("target"), TargetPlate()
	local set = guid and tracked[guid] or plate and tracked[plate] or tracked.target or create and {} or nil
	if set then
		tracked.target = set
		if guid then tracked[guid] = set end
		if plate then tracked[plate] = set end
	end
	return set
end

-- The aura's real timing when it can be read. Returns false when it's
-- readable and not there (out of combat), nil when unknown.
local function ReadAura(d)
	if not (d.name and C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return nil end
	local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "target", d.name, "HARMFUL|PLAYER")
	if not ok then return nil end
	if aura == nil then
		if not InCombatLockdown() then return false end
		return nil
	end
	local exp, dur = aura.expirationTime, aura.duration
	if ns.Readable(exp, dur) and dur > 0 and exp > 0 then return exp - dur, dur end
	return nil
end

local function Refine(set)
	if not set then return end
	for _, d in ipairs(DOTS) do
		local e = set[d.key]
		if e then
			local t0, dur = ReadAura(d)
			if t0 == false then
				set[d.key] = nil
			elseif t0 then
				-- Haste or talents changing the length change the tick too.
				e.period = d.period * dur / e.base
				e.t0, e.dur = t0, dur
			end
		end
	end
end

local function Prune(now)
	local keep = {}
	for _, set in pairs(casting) do keep[set] = true end
	for k, set in pairs(tracked) do
		local any = keep[set] or false
		for key, e in pairs(set) do
			if now > e.t0 + e.dur then set[key] = nil else any = true end
		end
		if not any then tracked[k] = nil end
	end
end

local function Record(spellID)
	local name = ns.SpellName(spellID)
	local d = name and byName[name]
	if not d then return end
	local set = casting[spellID] or TargetSet(true)
	casting[spellID] = nil
	if not set then return end
	local base = d.dur[spellID] or d.default
	set[d.key] = { t0 = GetTime(), dur = base, base = base, period = d.period }
end

--==========================================================================
--  CHANNEL MATH
--==========================================================================

-- Bonus ticks during [cs, ce] for a set of DoTs: { t, dot } sorted by time.
local function BonusTicks(set, cs, ce)
	local ticks = {}
	if not set then return ticks end
	for _, d in ipairs(DOTS) do
		local e = set[d.key]
		if e then
			local stop = min(ce, e.t0 + e.dur)
			local k = math.ceil((cs - e.t0) / e.period + 0.5)
			if k < 1 then k = 1 end
			while true do
				local t = e.t0 + (k - 0.5) * e.period
				if t > stop then break end
				if t > cs then ticks[#ticks + 1] = { t = t, dot = d } end
				k = k + 1
			end
		end
	end
	table.sort(ticks, function(a, b) return a.t < b.t end)
	return ticks
end

-- Whether stopping at `now` loses no bonus tick: none of the DoTs that count
-- lands within `need` seconds (a cast that long, then Wrack again), counting
-- only ticks before the channel ends. Not while Wrack's own GCD runs (you
-- can't cast yet). As spans { from, to } over the channel cs..ce.
local function SafeSpans(ticks, need, counts, cs, ce)
	local spans, from = {}, cs + GCD
	local function Add(to)
		if to > from then spans[#spans + 1] = { from, to } end
	end
	for _, tk in ipairs(ticks) do
		if counts[tk.dot.key] ~= false then
			Add(min(tk.t - need, ce))
			from = max(from, tk.t)
		end
	end
	Add(ce)
	return spans
end

local function SafeAt(spans, now)
	for _, s in ipairs(spans) do
		if now >= s[1] and now <= s[2] then return true end
	end
	return false
end
M.BonusTicks, M.SafeSpans, M.SafeAt = BonusTicks, SafeSpans, SafeAt

--==========================================================================
--  THE BAR
--==========================================================================

local PURPLE = { 0.62, 0.55, 0.95 }
local GREEN, GREEN_DIM = { 0.12, 0.90, 0.28 }, { 0.06, 0.45, 0.15 }   -- the time left, the time gone
local GREY = { 0.17, 0.20, 0.24 }

local frame, bar, fill, back, nowLine, timeText
local pool, used = {}, 0
local chan               -- { cs, ce, full, set, spans, test }

local function Tex(sub, c)
	used = used + 1
	local t = pool[used]
	if not t then
		t = bar:CreateTexture(nil, "ARTWORK")
		pool[used] = t
	end
	t:SetDrawLayer("ARTWORK", sub)
	t:SetColorTexture(c[1], c[2], c[3], 1)
	t:ClearAllPoints()
	t:Show()
	return t
end

-- Where a moment is on the bar: the channel's end is the left edge.
local function X(t)
	local w = bar:GetWidth()
	return min(w, max(0, (chan.ce - t) / chan.full * w))
end

-- Lays out the green blocks and Wrack's ticks (on start and pushback).
local function Layout()
	for i = 1, used do pool[i]:Hide() end
	used = 0
	if not chan then return end
	local h = bar:GetHeight()
	for _, s in ipairs(chan.spans) do
		local t = Tex(1, GREEN)
		t:SetPoint("TOPLEFT", X(s[2]), 0)
		t:SetSize(max(1, X(s[1]) - X(s[2])), h)
	end
	-- Wrack's own ticks, every second.
	for s = 1, floor(chan.ce - chan.cs - 0.01) do
		local t = Tex(2, { 1, 1, 1 })
		t:SetPoint("TOPLEFT", X(chan.cs + s) - 1, 0)
		t:SetSize(2, h)
	end
end

local function Compute()
	chan.spans = SafeSpans(BonusTicks(chan.set, chan.cs, chan.ce), ns.Get("wrack.gap") or GCD,
		ns.Get("wrack.gapDots") or {}, chan.cs, chan.ce)
	Layout()
end

local function Colour(safe)
	local f, b = safe and GREEN or PURPLE, safe and GREEN_DIM or GREY
	fill:SetColorTexture(f[1], f[2], f[3], 1)
	back:SetColorTexture(b[1], b[2], b[3], 0.9)
end

local function OnUpdate()
	if not chan then return end
	local now = GetTime()
	if now >= chan.ce and chan.test then M.Stop() return end
	local x = X(now)
	fill:SetWidth(max(0.01, x))
	nowLine:ClearAllPoints()
	nowLine:SetPoint("CENTER", bar, "LEFT", x, 0)
	Colour(SafeAt(chan.spans, now))
	timeText:SetText(format("%.1f", max(0, chan.ce - now)))
end

-- The cast bar in use, the part that fills: EllesmereUI's Resource Bars one,
-- EllesmereUI's player unit frame one, else Blizzard's (EllesmereUI hides that one
-- by giving it a hidden parent).
local function CastBar()
	local function Set(f) return f and f.IsVisible and (f:GetWidth() or 0) > 1 end
	local erb = _G.ERB_CastBarFrame
	local fill = Set(erb) and (Set(_G.ERB_CastBar) and _G.ERB_CastBar or erb)
	if fill and erb:IsVisible() then return fill end
	local uf = _G.EllesmereUIUnitFrames_Player
	local cb = uf and uf.Castbar
	if Set(cb) and cb:IsVisible() then return cb end
	local bz = _G.PlayerCastingBarFrame or _G.CastingBarFrame
	if Set(bz) and bz:IsVisible() then return bz end
	-- Not casting right now: the one that's set up, shown or not.
	if fill then return fill end
	if Set(cb) then return cb end
	local parent = Set(bz) and bz:GetParent()
	if parent and parent:IsVisible() then return bz end
end
M.CastBar = CastBar

local function Place()
	local cb = ns.Get("wrack.inBar") and CastBar()
	local h = ns.Get("wrack.height") or 14
	frame:ClearAllPoints()
	if cb then
		local k = cb:GetEffectiveScale() / frame:GetEffectiveScale()
		h = cb:GetHeight() * k
		frame:SetFrameStrata(cb:GetFrameStrata() or "MEDIUM")
		frame:SetFrameLevel(200)   -- over the cast bar's own fill, texts and tick marks
		frame:SetSize(cb:GetWidth() * k, h)
		frame:SetAllPoints(cb)
	else
		frame:SetFrameStrata("MEDIUM")
		frame:SetSize(ns.Get("wrack.width") or 260, h)
		frame:Place()
	end
	nowLine:SetSize(3, max(1, h - 2))
	frame:EnableMouse(not ns.Get("wrack.inBar"))   -- in the cast bar there's nothing to drag
end

local function Show(on)
	if not frame then return end
	frame:SetShown(on)
	frame:SetScript("OnUpdate", on and chan and OnUpdate or nil)
end

-- Unlocked: show an empty bar so it can be placed (on its own spot only).
local function Known()
	if IsPlayerSpell then return IsPlayerSpell(WRACK) end
	if C_SpellBook and C_SpellBook.IsSpellKnown then return C_SpellBook.IsSpellKnown(WRACK) end
	return IsSpellKnown and IsSpellKnown(WRACK)
end

local function Idle()
	if chan then return end
	Show(ns.Get("wrack.enabled") and ns.Get("unlocked") and not ns.Get("wrack.inBar") and Known() and true or false)
	if frame:IsShown() then
		timeText:SetText("")
		fill:SetWidth(0.01)
		Colour(false)
		Layout()
	end
	nowLine:SetShown(false)
end

function M.Start(cs, ce, set, test)
	if not frame or not ns.Get("wrack.enabled") then return end
	chan = { cs = cs, ce = ce, full = ce - cs, set = set, test = test }
	Place()
	-- The cast bar shows on the same event: place again once it has.
	C_Timer.After(0, function() if chan then Place(); Layout() end end)
	Compute()
	nowLine:Show()
	Show(true)
	OnUpdate()
end

function M.Stop()
	chan = nil
	Layout()
	frame:SetScript("OnUpdate", nil)
	Idle()
end

-- /plock wrack: a sample channel with all three DoTs up.
function ns.WrackTest()
	if not frame then return end
	local now = GetTime()
	local set = {
		corruption = { t0 = now - 2.2, dur = 18, base = 18, period = 3 },
		agony = { t0 = now - 1.0, dur = 24, base = 24, period = 2 },
		siphon = { t0 = now - 0.4, dur = 30, base = 30, period = 3 },
	}
	M.Start(now, now + 6, set, true)
end

--==========================================================================
--  EVENTS
--==========================================================================

local function ChannelTimes()
	local _, _, _, startMs, endMs, _, _, spellID = UnitChannelInfo("player")
	if not ns.Readable(startMs, endMs, spellID) or spellID ~= WRACK then return nil end
	return startMs / 1000, endMs / 1000
end

ns.OnPlayer("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
	if unit ~= "player" or not ns.Readable(spellID) then return end
	Record(spellID)
end)

-- A DoT goes to the enemy targeted when its cast starts, not when it ends.
ns.OnPlayer("UNIT_SPELLCAST_SENT", function(unit, _, _, spellID)
	if unit ~= "player" or not ns.Readable(spellID) then return end
	local name = ns.SpellName(spellID)
	if name and byName[name] then casting[spellID] = TargetSet(true) end
end)
local function Dropped(unit, _, spellID)
	if unit == "player" and ns.Readable(spellID) then casting[spellID] = nil end
end
ns.OnPlayer("UNIT_SPELLCAST_FAILED", Dropped)
ns.OnPlayer("UNIT_SPELLCAST_INTERRUPTED", Dropped)

ns.OnPlayer("UNIT_SPELLCAST_CHANNEL_START", function(unit, _, spellID)
	if unit ~= "player" or not ns.Readable(spellID) or spellID ~= WRACK then return end
	local cs, ce = ChannelTimes()
	if not cs then cs = GetTime(); ce = cs + 6 end
	Prune(GetTime())
	local set = TargetSet()
	Refine(set)
	M.Start(cs, ce, set)
end)

ns.OnPlayer("UNIT_SPELLCAST_CHANNEL_UPDATE", function(unit)
	if unit ~= "player" or not chan or chan.test then return end
	local _, ce = ChannelTimes()
	if ce and math.abs(ce - chan.ce) > 0.01 then
		chan.ce = ce
		Compute()
	end
end)

ns.OnPlayer("UNIT_SPELLCAST_CHANNEL_STOP", function(unit)
	if unit == "player" and chan and not chan.test then M.Stop() end
end)

ns.On("PLAYER_TARGET_CHANGED", function()
	tracked.target = nil
	Prune(GetTime())
	local set = TargetSet()
	if not InCombatLockdown() then Refine(set) end
end)
-- Nameplates come and go, and the next enemy gets a used one's name.
ns.On("NAME_PLATE_UNIT_ADDED", function(unit)
	if not ns.Readable(unit) then return end
	local guid = GuidOf(unit)
	tracked[unit] = guid and tracked[guid] or nil
	if unit == TargetPlate() then TargetSet() end
end)
ns.On("NAME_PLATE_UNIT_REMOVED", function(unit) if ns.Readable(unit) then tracked[unit] = nil end end)
ns.On("PLAYER_REGEN_ENABLED", function() Refine(TargetSet()) end)
ns.On("SPELLS_CHANGED", MapNames)

--==========================================================================

function M:Init()
	frame = UI.Box(UIParent)
	frame:SetFrameStrata("MEDIUM")
	frame:Hide()
	UI.Movable(frame, function() return ns.Get("wrack.pos") end,
		function(p) ns.db.profile.wrack.pos = p; ns.db.profile.wrack.inBar = false end,
		function(f) f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 250) end,
		function() return ns.Get("unlocked") end)
	UI.Mover(frame, "Wrack bar", function() return frame:IsShown() end)

	bar = CreateFrame("Frame", nil, frame)
	bar:SetPoint("TOPLEFT", 1, -1)
	bar:SetPoint("BOTTOMRIGHT", -1, 1)
	back = bar:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	fill = bar:CreateTexture(nil, "BORDER")
	fill:SetPoint("TOPLEFT")
	fill:SetPoint("BOTTOMLEFT")
	nowLine = bar:CreateTexture(nil, "OVERLAY")
	nowLine:SetColorTexture(0.90, 0.05, 0.15, 1)
	-- The text over the lines, inside the bar.
	local top = CreateFrame("Frame", nil, frame)
	top:SetAllPoints()
	top:SetFrameLevel(bar:GetFrameLevel() + 3)
	timeText = UI.Text(top, 11, nil, true, "LEFT")
	timeText:SetTextColor(1, 1, 1, 1)
	timeText:SetPoint("LEFT", frame, "LEFT", 4, 0)
	MapNames()
end

function M:Apply()
	if not frame then return end
	frame:SetScale(ns.Get("scale"))
	Place()
	if not ns.Get("wrack.enabled") and chan then chan = nil; frame:SetScript("OnUpdate", nil) end
	if chan then Compute() else Idle() end
end
