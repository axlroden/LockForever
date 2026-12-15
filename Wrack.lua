-- Pytte Lock - Wrack bar: a bar of its own while you channel Wrack that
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
-- resisted or dispelled DoT can't be seen, so its ticks still show.
--
-- The bar runs left to right over the channel, each bonus tick a colored line
-- with its letter (C, A, S), Wrack's own ticks faint lines. It turns green and
-- says SAFE TO STOP while no bonus tick lands within the time your next cast
-- takes ("wrack.gap", 1.5 sec = a global cooldown), so you can cast it and
-- Wrack again without missing one; after the last bonus tick that's the rest
-- of the channel. Otherwise it says HOLD and how long until the next bonus
-- tick. On the right: how many bonus ticks are still coming.
--
-- It sits just above your cast bar, as wide as it: EllesmereUI's (Resource
-- Bars cast bar, or its unit frames' player cast bar) or Blizzard's, whichever
-- is in use when Wrack starts. EllesmereUI marks Wrack's own ticks on its cast
-- bar already; this bar adds the DoT side. Dragging it gives it its own spot.
local _, ns = ...
local UI = ns.UI
local M = ns.Module("Wrack")

local WRACK = 1316697
local GCD = 1.5
local floor, max, min, format = math.floor, math.max, math.min, string.format
local GetTime = GetTime

-- DoTs Wrack speeds up. period = seconds between usual ticks; dur = length
-- by rank (ForeverDB 1.60.1), first entry the fallback for unknown ranks.
local DOTS = {
	{ key = "corruption", id = 172, letter = "C", period = 3, color = { 1.00, 0.55, 0.20 },
		dur = { [172] = 12, [6222] = 15 }, default = 18 },
	{ key = "agony", id = 980, letter = "A", period = 2, color = { 0.95, 0.85, 0.30 },
		dur = {}, default = 24 },
	{ key = "siphon", id = 18265, letter = "S", period = 3, color = { 0.45, 0.90, 0.45 },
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

-- [target key] = { [dot key] = { t0 = applied, dur = length, period = tick } }
-- The key is the target's GUID while the game lets us read it, else "target"
-- (then forgotten on a target change, as we can't tell mobs apart).
local tracked = {}

local function TargetKey()
	local ok, guid = pcall(UnitGUID, "target")
	if ok and ns.Readable(guid) then return guid end
	return "target"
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
	for k, set in pairs(tracked) do
		local any = false
		for key, e in pairs(set) do
			if now > e.t0 + e.dur then set[key] = nil else any = true end
		end
		if not any then tracked[k] = nil end
	end
end

local function Record(spellID)
	local name = ns.SpellName(spellID)
	local d = name and byName[name]
	if not d or not UnitExists("target") then return end
	local base = d.dur[spellID] or d.default
	local key = TargetKey()
	tracked[key] = tracked[key] or {}
	tracked[key][d.key] = { t0 = GetTime(), dur = base, base = base, period = d.period }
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
-- can't cast yet). Returns safe, seconds to the next counted bonus tick (nil
-- when none is left), and how many bonus ticks are still coming.
local function SafeAt(ticks, now, need, counts, cs)
	local nextIn, left = nil, 0
	for _, tk in ipairs(ticks) do
		if tk.t > now then
			left = left + 1
			if not nextIn and counts[tk.dot.key] ~= false then nextIn = tk.t - now end
		end
	end
	if now < cs + GCD then return false, nextIn, left end
	return nextIn == nil or nextIn >= need, nextIn, left
end
M.BonusTicks, M.SafeAt = BonusTicks, SafeAt

--==========================================================================
--  THE BAR
--==========================================================================

local frame, bar, spark, leftText, rightText, endShade, safeTint
local pool, used = {}, 0
local chan               -- { cs, ce, full, ticks, test }

local function Tex(layer, sub)
	used = used + 1
	local t = pool[used]
	if not t then
		t = bar:CreateTexture(nil, layer, nil, sub)
		pool[used] = t
	end
	t:SetDrawLayer(layer, sub)
	-- Fade dims passed ticks; a texture from the pool starts unfaded.
	t:SetAlpha(1)
	t:ClearAllPoints()
	t:Show()
	return t
end

local labels, labelsUsed = {}, 0
local function Label()
	labelsUsed = labelsUsed + 1
	local fs = labels[labelsUsed]
	if not fs then
		fs = UI.Text(bar, 9, nil, true, "CENTER")
		labels[labelsUsed] = fs
	end
	fs:SetAlpha(1)
	fs:ClearAllPoints()
	fs:Show()
	return fs
end

local function X(t)
	return (t - chan.cs) / chan.full * bar:GetWidth()
end

-- Ticks are in time order: fades the ones passed since the last call.
local function Fade(now)
	local ticks = chan.ticks
	for i = chan.faded + 1, #ticks do
		local tk = ticks[i]
		if tk.t > now then break end
		if tk.tex then tk.tex:SetAlpha(0.35) end
		if tk.label then tk.label:SetAlpha(0.35) end
		chan.faded = i
	end
end

-- Lays out the ticks for the current channel (on start and pushback).
local function Layout()
	for i = 1, used do pool[i]:Hide() end
	for i = 1, labelsUsed do labels[i]:Hide() end
	used, labelsUsed = 0, 0
	if not chan then endShade:Hide(); return end
	chan.faded = 0   -- the ticks get unfaded lines now; Fade below fades the passed ones again
	local h = bar:GetHeight()
	-- Wrack's own ticks, every second.
	for s = 1, floor(chan.full - 0.01) do
		local t = Tex("ARTWORK", 0)
		t:SetColorTexture(1, 1, 1, 0.25)
		t:SetPoint("TOPLEFT", X(chan.cs + s) - 0.5, 0)
		t:SetSize(1, h)
	end
	if ns.Get("wrack.showTicks") then
		for _, tk in ipairs(chan.ticks) do
			local c = tk.dot.color
			local t = Tex("ARTWORK", 2)
			t:SetColorTexture(c[1], c[2], c[3], 1)
			t:SetPoint("TOPLEFT", X(tk.t) - 1, 0)
			t:SetSize(2, h)
			tk.tex = t
			local fs = Label()
			fs:SetText(tk.dot.letter)
			fs:SetTextColor(c[1], c[2], c[3], 1)
			fs:SetPoint("BOTTOM", bar, "TOPLEFT", X(tk.t), 1)
			tk.label = fs
		end
	end
	-- Now, not on the next OnUpdate, so a re-layout never shows a passed tick unfaded.
	Fade(GetTime())
	-- Past a pushed-back end: dark.
	endShade:SetShown(chan.ce < chan.cs + chan.full - 0.01)
	endShade:ClearAllPoints()
	endShade:SetPoint("TOPLEFT", X(chan.ce), 0)
	endShade:SetPoint("BOTTOMRIGHT")
end

local function Compute()
	local set = chan.set
	chan.ticks = BonusTicks(set, chan.cs, chan.ce)
	Layout()
end

-- Settings the bar uses every frame: read when a channel starts and on every
-- settings change (Apply), not per frame.
local gap, counts, showCount = GCD, {}, true
local function ReadSettings()
	gap = ns.Get("wrack.gap") or GCD
	counts = ns.Get("wrack.gapDots") or {}
	showCount = ns.Get("wrack.showCount")
end

-- The texts on the bar now; OnUpdate sets them only when they change.
local shownLeft, shownRight
local SAFE = "|cff59f0dcSAFE TO STOP|r"

local function OnUpdate()
	if not chan then return end
	local now = GetTime()
	if now >= chan.ce then
		if chan.test then M.Stop() return end
	end
	local w = bar:GetWidth()
	spark:SetPoint("CENTER", bar, "LEFT", min(w, max(0, (now - chan.cs) / chan.full * w)), 0)
	Fade(now)
	local ticks = chan.ticks
	local safe, nextIn, left = SafeAt(ticks, now, gap, counts, chan.cs)
	safeTint:SetShown(safe)
	local text
	if #ticks == 0 then
		text = "no DoTs on the target"
	elseif safe then
		text = SAFE
	elseif nextIn then
		text = format("HOLD %.1f", nextIn)
	else
		text = "HOLD"
	end
	if text ~= shownLeft then shownLeft = text; leftText:SetText(text) end
	text = showCount and #ticks > 0 and format("%d left", left) or ""
	if text ~= shownRight then shownRight = text; rightText:SetText(text) end
end

-- The cast bar in use: EllesmereUI's Resource Bars one, EllesmereUI's player
-- unit frame one, else Blizzard's (not when EllesmereUI has taken it away).
local function CastBar()
	local erb = _G.ERB_CastBarFrame
	if erb and erb.IsVisible and erb:IsVisible() and (erb:GetWidth() or 0) > 1 then return erb end
	local uf = _G.EllesmereUIUnitFrames_Player
	local cb = uf and uf.Castbar
	if cb and cb.IsVisible and cb:IsVisible() and (cb:GetWidth() or 0) > 1 then return cb end
	local bz = _G.PlayerCastingBarFrame or _G.CastingBarFrame
	if bz and bz.IsVisible and bz:IsVisible() and (bz:GetWidth() or 0) > 1 and bz:GetParent() == UIParent then return bz end
	-- Not casting right now: the one that's set up, shown or not.
	if erb and (erb:GetWidth() or 0) > 1 then return erb end
	if cb and (cb:GetWidth() or 0) > 1 then return cb end
end
M.CastBar = CastBar

local function Place()
	local cb = ns.Get("wrack.attach") and CastBar()
	frame:ClearAllPoints()
	if cb then
		local k = cb:GetEffectiveScale() / frame:GetEffectiveScale()
		frame:SetWidth(cb:GetWidth() * k)
		-- Room above the cast bar for the bonus-tick letters.
		frame:SetPoint("BOTTOM", cb, "TOP", 0, 14 / k)
	else
		frame:SetWidth(ns.Get("wrack.width") or 260)
		frame:Place()
	end
end

local function Show(on)
	if not frame then return end
	frame:SetShown(on)
	frame:SetScript("OnUpdate", on and chan and OnUpdate or nil)
end

-- Unlocked: show an empty bar so it can be placed.
local function Known()
	if IsPlayerSpell then return IsPlayerSpell(WRACK) end
	if C_SpellBook and C_SpellBook.IsSpellKnown then return C_SpellBook.IsSpellKnown(WRACK) end
	return IsSpellKnown and IsSpellKnown(WRACK)
end

local function Idle()
	if chan then return end
	Show(ns.Get("wrack.enabled") and ns.Get("unlocked") and Known() and true or false)
	if frame:IsShown() then
		shownLeft, shownRight = "Wrack bar", ""
		leftText:SetText(shownLeft)
		rightText:SetText(shownRight)
		Layout()
	end
end

function M.Start(cs, ce, set, test)
	if not frame or not ns.Get("wrack.enabled") then return end
	chan = { cs = cs, ce = ce, full = ce - cs, set = set, test = test }
	ReadSettings()
	Place()
	-- The cast bar shows on the same event: place again once it has.
	C_Timer.After(0, function() if chan then Place(); Layout() end end)
	Compute()
	Show(true)
	OnUpdate()
end

function M.Stop()
	chan = nil
	safeTint:Hide()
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

ns.OnPlayer("UNIT_SPELLCAST_CHANNEL_START", function(unit, _, spellID)
	if unit ~= "player" or not ns.Readable(spellID) or spellID ~= WRACK then return end
	local cs, ce = ChannelTimes()
	if not cs then cs = GetTime(); ce = cs + 6 end
	Prune(GetTime())
	local set = tracked[TargetKey()]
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
	if not InCombatLockdown() then Refine(tracked[TargetKey()]) end
end)
ns.On("PLAYER_REGEN_ENABLED", function() Refine(tracked[TargetKey()]) end)
ns.On("SPELLS_CHANGED", MapNames)

--==========================================================================

function M:Init()
	frame = UI.Box(UIParent)
	frame:SetFrameStrata("MEDIUM")
	frame:Hide()
	UI.Movable(frame, function() return ns.Get("wrack.pos") end,
		function(p) ns.db.profile.wrack.pos = p; ns.db.profile.wrack.attach = false end,
		function(f) f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 250) end,
		function() return ns.Get("unlocked") end)
	frame:EnableMouse(true)

	bar = CreateFrame("Frame", nil, frame)
	bar:SetPoint("TOPLEFT", 1, -1)
	bar:SetPoint("BOTTOMRIGHT", -1, 1)
	safeTint = bar:CreateTexture(nil, "BORDER", nil, 0)
	safeTint:SetAllPoints()
	safeTint:SetColorTexture(0.10, 0.75, 0.45, 0.45)
	safeTint:Hide()
	endShade = bar:CreateTexture(nil, "ARTWORK", nil, 5)
	endShade:SetColorTexture(0, 0, 0, 0.6)
	spark = bar:CreateTexture(nil, "OVERLAY", nil, 7)
	spark:SetColorTexture(1, 1, 1, 0.9)
	-- Texts inside the bar, so nothing hangs over the cast bar under it.
	local top = CreateFrame("Frame", nil, frame)
	top:SetAllPoints()
	top:SetFrameLevel(bar:GetFrameLevel() + 3)
	leftText = UI.Text(top, 10, "fg", true, "LEFT")
	leftText:SetPoint("LEFT", frame, "LEFT", 4, 0)
	rightText = UI.Text(top, 10, "fg", true, "RIGHT")
	rightText:SetPoint("RIGHT", frame, "RIGHT", -4, 0)
	MapNames()
end

function M:Apply()
	if not frame then return end
	frame:SetScale(ns.Get("scale"))
	frame:SetHeight(ns.Get("wrack.height") or 14)
	spark:SetSize(2, (ns.Get("wrack.height") or 14) + 4)
	ReadSettings()
	Place()
	if not ns.Get("wrack.enabled") and chan then chan = nil; frame:SetScript("OnUpdate", nil) end
	if chan then Compute() else Idle() end
end
