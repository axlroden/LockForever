-- Lock Forever - bars next to the panel: Naowh Forever's top bar and the game's micro
-- menu can get the panel's look and hang on to one of its sides, so they move as one.
-- Everything is off by default, and a bar whose options were never on isn't touched.
-- Both hold secure buttons, so all of this waits for the end of combat.
local _, ns = ...
local UI = ns.UI
local M = ns.Module("bars")
local abs, max = math.abs, math.max

local HEIGHT, ICON, FONT, BADGE = 32, 18, 15, 12   -- the slim strip's, in the panel's scale
local MICRO_PAD = 2

local panel        -- the panel's frame
local pending, queued, busy
local Arrange

local function Side(which)
	return ns.Get("stats.enabled") and ns.Get("bars." .. which) or "off"
end

-- A size on the panel, in frame f's own scale.
local function Rel(n, f) return n * panel:GetEffectiveScale() / max(f:GetEffectiveScale(), 0.01) end

-- What you see of a bar (its frame can be wider), with the panel's box in it.
local function NewHull(parent)
	local hull = CreateFrame("Frame", nil, parent)
	hull.box = UI.Box(hull, true)
	hull.box:SetAllPoints()
	return hull
end

local function DressHull(hull, level, look)
	hull:SetFrameLevel(max(0, level))
	hull.box:SetFrameLevel(max(0, level))
	hull.box:SetShown(look)
end

local function Points(f)
	local list = {}
	for i = 1, f:GetNumPoints() do list[i] = { f:GetPoint(i) } end
	return list
end

-- Hangs f on a side of target so that its hull touches it (gap 0: they share the edge line).
local function Attach(f, hull, side, target, clear, set)
	local k, hk = f:GetEffectiveScale(), hull:GetEffectiveScale()
	local fl, hl = f:GetLeft(), hull:GetLeft()
	if not (fl and hl) then return false end
	-- How far the hull is inside the frame, per side.
	local l, r = hl * hk / k - fl, f:GetRight() - hull:GetRight() * hk / k
	local t, b = f:GetTop() - hull:GetTop() * hk / k, hull:GetBottom() * hk / k - f:GetBottom()
	local dx, dy = (r - l) / 2, (t - b) / 2   -- puts the hull's middle on the target's
	local gap = ns.Get("bars.gap")
	local g = gap > 0 and Rel(gap, f) or -UI.Px(f)
	local top = target == panel and ns.Get("stats.style") == "big"   -- beside the tall panel: at its top
	local point, to, x, y
	if side == "right" then
		point, to, x, y = top and "TOPLEFT" or "LEFT", top and "TOPRIGHT" or "RIGHT", g - l, top and t or dy
	elseif side == "left" then
		point, to, x, y = top and "TOPRIGHT" or "RIGHT", top and "TOPLEFT" or "LEFT", r - g, top and t or dy
	elseif side == "below" then
		point, to, x, y = "TOP", "BOTTOM", dx, t - g
	else
		point, to, x, y = "BOTTOM", "TOP", dx, g - b
	end
	local before = Points(f)
	clear(f)
	local ok, err = pcall(set, f, point, target, to, x, y)
	if ok then return true end
	-- The game said no: back where it was, not off the screen.
	clear(f)
	for _, p in ipairs(before) do set(f, unpack(p, 1, 5)) end
	geterrorhandler()(err)
	return false
end

--==========================================================================
--  NAOWH FOREVER'S TOP BAR
--  It draws through one table (TopBar.Look), so the look goes on right after it
--  did, and turning it off is having it draw itself again.
--==========================================================================

local naowh = {}

local function NaowhBar()
	local N = _G.NaowhForever
	local TB = type(N) == "table" and N.TopBar
	if type(TB) == "table" and type(TB.Look) == "table" and type(N.RefreshTopBar) == "function" then return N, TB, _G.NaowhForeverTopBar end
end
ns.HasNaowhBar = function() return NaowhBar() ~= nil end

local function NaowhLook() return ns.Get("bars.naowhLook") and panel ~= nil end

local function OurFont(fs, bar, size, flags)
	size = Rel(size, bar)
	if fs:SetFont(UI.FontPath(true), size, flags) == false then fs:SetFont(STANDARD_TEXT_FONT, size, flags) end
	fs:SetShadowColor(0, 0, 0, flags == "" and 1 or 0)
	fs:SetShadowOffset(1, -1)
end

local function HookNaowh(TB)
	if naowh.hooked then return end
	naowh.hooked = true
	local Look = TB.Look
	hooksecurefunc(Look, "TextFont", function(fs)
		local bar = _G.NaowhForeverTopBar
		if not (bar and NaowhLook()) then return end
		OurFont(fs, bar, FONT, "")
		UI.SetRGB(fs, UI.Theme().fg)
	end)
	hooksecurefunc(Look, "ClockFont", function(fs)
		local bar = _G.NaowhForeverTopBar
		if bar and NaowhLook() then OurFont(fs, bar, FONT, "") end
	end)
	hooksecurefunc(Look, "Row", function(group, list, n)
		local bar = _G.NaowhForeverTopBar
		if not (bar and NaowhLook()) or group:GetParent() ~= bar then return end   -- not its settings preview
		for i = 1, n do
			local b, size = list[i], Rel(ICON, bar)
			b.icon:SetSize(size, size)
			if b.badge then OurFont(b.badge, bar, BADGE, "OUTLINE") end
		end
	end)
	local function Drawn(bar) if bar == _G.NaowhForeverTopBar and not busy then Arrange() end end
	hooksecurefunc(Look, "Fit", Drawn)   -- the clock's text got wider
	hooksecurefunc(Look, "PaintPills", Drawn)
end

-- Its background is up to three pieces: left buttons, clock, right buttons.
local function NaowhEnds(bar)
	local first, last
	for _, seg in ipairs(bar.segs or {}) do
		if seg:IsShown() then first, last = first or seg, seg end
	end
	return first, last
end

local function ArrangeNaowh(last)
	local side, look = Side("naowh"), NaowhLook()
	local _, TB, bar = NaowhBar()
	if not bar or not (side ~= "off" or look or naowh.hull) then return end
	local first, final = NaowhEnds(bar)
	if not first or not TB.On() then
		if naowh.hull then naowh.hull:Hide() end
		return
	end
	local hull = naowh.hull or NewHull(bar)
	naowh.hull = hull
	hull:Show()
	DressHull(hull, bar:GetFrameLevel() - 1, look)
	-- Measured, not anchored to those pieces: they are textures, and the game lets no
	-- protected frame (the micro menu) hang on something that hangs on a texture.
	local whole = bar.segs.whole   -- its framed look: one box around all of it
	if whole and whole:IsShown() and not look then first, final = whole, whole end
	local left, right, l, r = bar:GetLeft(), bar:GetRight(), first:GetLeft(), final:GetRight()
	if not (left and l and r) then return end
	hull:ClearAllPoints()
	hull:SetPoint("LEFT", bar, "LEFT", l - left, 0)
	hull:SetPoint("RIGHT", bar, "RIGHT", r - right, 0)
	hull:SetHeight(look and max(Rel(HEIGHT, bar), TB.Settings.Get("iconSize") + 4) or max(first:GetHeight() or 0, 1))
	if look then
		naowh.dressed = true
		for _, seg in ipairs(bar.segs) do
			seg:SetAlpha(0)
			if seg.line then seg.line:SetAlpha(0) end
			if seg.box then seg.box:SetAlpha(0) end
		end
		if whole then whole:SetAlpha(0) end
	end
	if side ~= "off" then
		-- Not clamped: its frame reaches past what you see, and the panel keeps it on screen.
		bar:SetClampedToScreen(false)
		naowh.attached = true
		if Attach(bar, hull, side, last[side], bar.ClearAllPoints, bar.SetPoint) then last[side] = hull end
	end
end

-- Has Naowh Forever draw and place its bar again; our part follows through the hooks.
local function RefreshNaowh()
	local N, TB, bar = NaowhBar()
	if not N then return end
	local side, look = Side("naowh"), NaowhLook()
	if side == "off" and not look and not naowh.attached and not naowh.dressed then return end
	HookNaowh(TB)
	if bar and naowh.dressed and not look then
		naowh.dressed = nil
		for _, seg in ipairs(bar.segs) do
			seg:SetAlpha(1)
			if seg.line then seg.line:SetAlpha(1) end
		end
	end
	if bar and naowh.attached and side == "off" then
		naowh.attached = nil
		bar:SetClampedToScreen(true)
	end
	busy = true   -- Arrange runs right after this
	N.RefreshTopBar()
	busy = nil
end

--==========================================================================
--  THE MICRO MENU
--  Edit Mode owns its place. We only use the plain frame calls under Edit Mode's
--  own (SetPointBase), which leave nothing of ours in the game's code, and stay
--  out while Edit Mode is open.
--==========================================================================

local micro = { art = {} }

local function MicroFrames()
	local c, m = _G.MicroMenuContainer, _G.MicroMenu
	if c and m and c.SetPointBase and c.ClearAllPointsBase then return c, m end
end
ns.HasMicroMenu = function() return MicroFrames() ~= nil end

local function Queue()
	if queued then return end
	queued = true
	C_Timer.After(0, function() queued = nil; Arrange() end)
end

local function EditModeOpen()
	local e = _G.EditModeManagerFrame
	return e and e.IsEditModeActive and e:IsEditModeActive() or false
end

local function HookMicro(c, m)
	if micro.hooked then return end
	micro.hooked = true
	-- The game put it back (another layout, out of a vehicle): that's its own place again.
	hooksecurefunc(c, "SetPoint", function() micro.ours = nil; Queue() end)
	local function Moved()   -- into a vehicle's bar and back
		if micro.hull then micro.hull:SetShown(m:GetParent() == c) end
		Queue()
	end
	for _, fn in ipairs({ "OverrideMicroMenuPosition", "ResetMicroMenuPosition" }) do
		if m[fn] then hooksecurefunc(m, fn, Moved) end
	end
	if EventRegistry then EventRegistry:RegisterCallback("EditMode.Exit", Queue, micro) end
end

local function MicroScale(c, m, scale)
	if abs(m:GetScale() - scale) > 0.001 then m:SetScale(scale) end
	c:SetSize(m:GetWidth() * scale, m:GetHeight() * scale)
end

local function ArrangeMicro(last)
	local c, m = MicroFrames()
	if not c then return end
	local side, look = Side("micro"), ns.Get("bars.microLook") and true or false
	if side == "off" and not look and not micro.hull then return end
	if m:GetParent() ~= c or m:GetHeight() < 2 then return end   -- in a vehicle's bar, or not laid out yet
	HookMicro(c, m)
	local hull = micro.hull
	if not hull then
		hull = NewHull(c)
		hull:SetPoint("TOPLEFT", m, "TOPLEFT", -MICRO_PAD, 0)
		hull:SetPoint("BOTTOMRIGHT", m, "BOTTOMRIGHT", MICRO_PAD, 0)
		micro.hull = hull
	end
	hull:Show()
	DressHull(hull, c:GetFrameLevel(), look)

	-- As high as the panel's strip; the size from Edit Mode comes back with the look off.
	local now = m:GetScale()
	if not (micro.scale and abs(now - micro.scale) <= 0.001) then micro.ownScale = now end
	if look and m.isHorizontal ~= false then
		micro.scale = Rel(HEIGHT, c) / m:GetHeight()
		MicroScale(c, m, micro.scale)
	elseif micro.scale then
		micro.scale = nil
		MicroScale(c, m, micro.ownScale)
	end
	for _, key in ipairs({ "BackgroundArt", "BorderArt" }) do
		local art = m[key]
		if art then
			if look then
				local a = art:GetAlpha()
				if a > 0 then micro.art[key] = a; art:SetAlpha(0) end
			elseif micro.art[key] then
				art:SetAlpha(micro.art[key])
				micro.art[key] = nil
			end
		end
	end

	if side ~= "off" then
		if not micro.ours then
			micro.home = Points(c)
		end
		if Attach(c, hull, side, last[side], c.ClearAllPointsBase, c.SetPointBase) then
			micro.ours = true
			last[side] = hull
		end
	elseif micro.ours then
		micro.ours = nil
		c:ClearAllPointsBase()
		for _, p in ipairs(micro.home) do c:SetPointBase(unpack(p, 1, 5)) end
	end
end

--==========================================================================

-- From the panel outwards: on the same side the micro menu comes after Naowh's bar.
function Arrange()
	if not panel then return end
	if InCombatLockdown() then pending = true; return end
	if EditModeOpen() then return end
	local last = { right = panel, left = panel, below = panel, above = panel }
	ArrangeNaowh(last)
	ArrangeMicro(last)
end

function M:Apply()
	panel = ns.StatsFrame
	if not panel then return end
	if InCombatLockdown() then pending = true; return end
	pending = nil
	RefreshNaowh()
	Arrange()
end

local function Later() if panel then M:Apply() end end
ns.On("PLAYER_REGEN_ENABLED", function() if pending then Later() end end)
ns.On("PLAYER_ENTERING_WORLD", function()
	C_Timer.After(0, Later)
	C_Timer.After(2, Later)   -- the other addons and Edit Mode are done by then
end)
ns.On("EDIT_MODE_LAYOUTS_UPDATED", Queue)
ns.On("UI_SCALE_CHANGED", Queue)
ns.On("DISPLAY_SIZE_CHANGED", Queue)
