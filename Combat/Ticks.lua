-- Lock Forever - channel tick marks: a thin line on your cast bar at each tick of
-- Drain Life, Drain Soul, Drain Mana, Hellfire, Rain of Fire, Health Funnel
-- and Wrack, so you can see when the next one lands and stop right after it.
--
-- Drawn on the cast bar in use: Blizzard's, or EllesmereUI's player unit
-- frame cast bar. EllesmereUI's Resource Bars cast bar already marks these
-- ticks itself (its "Tick Marks" setting, on by default), so nothing is drawn
-- there unless you ask for it, and the marks never double up.
--
-- The channel bar empties from right to left, so time runs from the right
-- edge. Tick spacing is the channel's real length (UnitChannelInfo) over its
-- tick count, so haste is in it; pushback shortens the bar and
-- the ticks it no longer reaches go away.
local _, ns = ...
local UI = ns.UI
local M = ns.Module("Ticks")

-- Ticks per channel by spell id (ForeverDB 1.60.1, every rank): length over
-- tick interval. A fixed count, so haste only spaces them closer.
local TICKS = {}
local function add(n, ids) for _, id in ipairs(ids) do TICKS[id] = n end end
add(5, { 689, 699, 709, 7651, 11699, 11700 })                    -- Drain Life (5 sec / 1 sec)
add(15, { 403677, 403685, 403686, 403687, 403688, 403689 })      -- Drain Life (15 sec / 1 sec)
add(5, { 1120, 8288, 8289, 11675 })                              -- Drain Soul (15 sec / 3 sec)
add(5, { 5138, 6226, 11703, 11704 })                             -- Drain Mana (5 sec / 1 sec)
add(15, { 1949, 11683, 11684 })                                  -- Hellfire (15 sec / 1 sec)
add(4, { 5740, 6219, 11677, 11678 })                             -- Rain of Fire (8 sec / 2 sec)
add(10, { 755, 3698, 3699, 3700, 11693, 11694, 11695 })          -- Health Funnel (10 sec / 1 sec)
add(6, { 1316697 })                                              -- Wrack (6 sec / 1 sec)
M.TICKS = TICKS

local overlay, marks = nil, {}
local chan          -- { cs, ce, period, n, bar }

-- The cast bar to draw on, or nil (none, or EllesmereUI's Resource Bars one
-- while it marks the ticks itself).
local function Bar()
	local erb = _G.ERB_CastBarFrame
	if erb and erb.IsVisible and erb:IsVisible() and (erb:GetWidth() or 0) > 1 then
		if not ns.Get("ticks.onEllesmere") then return nil end
		return _G.ERB_CastBar or erb
	end
	local uf = _G.EllesmereUIUnitFrames_Player
	local cb = uf and uf.Castbar
	if cb and cb.IsVisible and cb:IsVisible() and (cb:GetWidth() or 0) > 1 then return cb end
	local bz = _G.PlayerCastingBarFrame or _G.CastingBarFrame
	if bz and bz.IsVisible and bz:IsVisible() and (bz:GetWidth() or 0) > 1 then return bz end
end
M.Bar = Bar

local function Clear()
	for _, t in ipairs(marks) do t:Hide() end
	if overlay then overlay:Hide() end
end

local function Draw()
	Clear()
	if not chan then return end
	local bar = Bar()
	if not bar then return end
	overlay:SetParent(bar)
	overlay:ClearAllPoints()
	overlay:SetAllPoints(bar)
	overlay:SetFrameLevel((bar:GetFrameLevel() or 1) + 5)
	overlay:Show()
	local w, h = bar:GetWidth(), bar:GetHeight()
	local len = chan.ce - chan.cs
	if len <= 0 or w <= 1 then return end
	local c = ns.Get("ticks.color") or { 1, 1, 1, 0.75 }
	local px = UI.Px(overlay)
	local i = 0
	for k = 1, chan.n - 1 do
		local t = k * chan.period             -- seconds after the start
		if t < len - 0.01 then
			i = i + 1
			local m = marks[i]
			if not m then
				m = overlay:CreateTexture(nil, "OVERLAY", nil, 7)
				marks[i] = m
			end
			m:SetColorTexture(c[1], c[2], c[3], c[4] or 0.75)
			m:ClearAllPoints()
			-- Emptying right to left: the k-th tick sits t seconds in from the right.
			m:SetPoint("TOPLEFT", overlay, "TOPLEFT", (len - t) / len * w - px, 0)
			m:SetSize(math.max(px * 2, 1), h)
			m:Show()
		end
	end
	chan.drawn = i
end
M.Draw = Draw

local function ChannelTimes()
	local _, _, _, startMs, endMs, _, _, spellID = UnitChannelInfo("player")
	if not ns.Readable(startMs, endMs, spellID) then return nil end
	return startMs / 1000, endMs / 1000, spellID
end

ns.OnPlayer("UNIT_SPELLCAST_CHANNEL_START", function(unit, _, spellID)
	if unit ~= "player" or not ns.Get("ticks.enabled") or not ns.Readable(spellID) then return end
	local n = TICKS[spellID]
	if not n then return end
	local cs, ce = ChannelTimes()
	if not cs then return end
	chan = { cs = cs, ce = ce, n = n, period = (ce - cs) / n }
	Draw()
	-- The cast bar shows on this same event: draw again once it has.
	C_Timer.After(0, function() if chan then Draw() end end)
end)

ns.OnPlayer("UNIT_SPELLCAST_CHANNEL_UPDATE", function(unit)
	if unit ~= "player" or not chan then return end
	local cs, ce = ChannelTimes()
	if ce then chan.ce = ce; Draw() end
end)

ns.OnPlayer("UNIT_SPELLCAST_CHANNEL_STOP", function(unit)
	if unit ~= "player" then return end
	chan = nil
	Clear()
end)

function M:Init()
	overlay = CreateFrame("Frame", nil, UIParent)
	overlay:EnableMouse(false)
	overlay:Hide()
end

function M:Apply()
	if not ns.Get("ticks.enabled") then chan = nil end
	if chan then Draw() else Clear() end
end
