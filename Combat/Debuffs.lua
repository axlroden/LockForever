-- Lock Forever - boss debuffs: Curse of the Elements, Curse of Recklessness and
-- Faerie Fire as icons while you target a boss. A debuff that's up is a dim icon
-- with a green edge; one that's missing is a bright icon with a red edge. No text
-- under the icons: side by side it ran into the next one. Anyone's counts, not only yours.
--
-- In combat the game hides the target's auras from addon code, but its own aura
-- container still reacts to them. One container per debuff watches the target,
-- narrowed to that debuff's spell ids: it's 1 px wide without the debuff and SPAN
-- wide with it, starting just left of the screen. The "up" look sits in a window
-- over the container and the "missing" look in a window to the right of it, so
-- the debuff itself makes one window cover the screen and pushes the other off it
-- (the trick from Pytte Totem Range, after EllesmereUI's "While Missing").
--
-- "Running out" (bright, orange edge, seconds left) is a third look on the debuff's
-- own aura button. The button carries an invisible text the game writes from the
-- time left: a wide fill with "warn" seconds or less to go, nothing before that.
-- The look sits in a window as wide as that text (the trick from ForeverAuras).
-- A debuff that also shows while it's up gets its dim look and time left there too.
local _, ns = ...
local UI = ns.UI
local M = ns.Module("debuffs")

local SPAN = 8192   -- wider than any screen

-- Every rank and Forever version (SpellName, build 1.60.1.71346).
local DEBUFFS = {
	{ key = "coe", label = "CoE", name = "Curse of the Elements", icon = 136130,
		ids = { 11723, 11724, 402792, 440892, 1311676, 1311677, 1311680 } },
	{ key = "cor", label = "CoR", name = "Curse of Recklessness", icon = 136225,
		ids = { 704, 7658, 7659, 11717, 16231, 1225841 } },
	{ key = "ff", label = "FF", name = "Faerie Fire", icon = 136033, timed = true,
		ids = { 770, 778, 784, 1070, 6950, 9749, 9907, 13424, 13752, 16498, 20656, 21670, 1286041, 1288561, 1289452 } },
	-- A hunter's tallstrider lowers armor as much as Faerie Fire. Few raids have one,
	-- so it's an extra: there while it's up, never asked for.
	{ key = "dust", label = "Dust", name = "Dust Cloud", icon = 136090, extra = true,
		ids = { 1265899, 1265901, 1265902, 1265903, 1265904 } },
}
M.DEBUFFS = DEBUFFS
ns.DEBUFF_DEFS = DEBUFFS

local holder        -- movable, holds a cell per debuff
local live          -- only frames under this template may anchor to an aura container
local sensors       -- invisible parent of the containers
local cells, looks, windows = {}, {}, {}
local warners = {}  -- [key] = { c = container, sig = what it was built for }
local engine        -- nil = not built yet, true = containers, false = scan only (out of combat)
local pending
local Update

local function Tracked(d) return ns.Get("debuffs.track." .. d.key) ~= false end

-- Does it also show while it's up and not about to run out?
local function ShowsUp(d)
	return d.extra or not ns.Get("debuffs.onlyMissing") or (d.timed and ns.Get("debuffs.ffTimer")) or false
end

---------------------------------------------------------------------------
-- Is the target worth watching?
---------------------------------------------------------------------------
local function Qualifies()
	if not UnitExists("target") then return false end
	local can, dead = UnitCanAttack("player", "target"), UnitIsDead("target")
	if ns.Readable(can) and not can then return false end
	if ns.Readable(dead) and dead then return false end
	local when = ns.Get("debuffs.when")
	if when == "any" then return true end
	local class, level = UnitClassification("target"), UnitLevel("target")
	local knowClass, knowLevel = ns.Readable(class), ns.Readable(level)
	if not knowClass and not knowLevel then return true end   -- can't tell: better seen than not
	local boss = (knowClass and class == "worldboss") or (knowLevel and level == -1)
	if when == "elite" then return boss or (knowClass and (class == "elite" or class == "rareelite")) end
	return boss
end

-- Out of combat the target's auras are readable: which tracked debuffs are up,
-- and for how many more seconds (true when that can't be told)?
local function Scan()
	local up = {}
	if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return up end
	local byId = {}
	for _, d in ipairs(DEBUFFS) do for _, id in ipairs(d.ids) do byId[id] = d.key end end
	for i = 1, 255 do
		local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HARMFUL")
		if not ok or not aura then break end
		local id = aura.spellId
		if ns.Readable(id) and byId[id] then
			local exp = aura.expirationTime
			up[byId[id]] = ns.Readable(exp) and exp > 0 and exp - GetTime() or true
		end
	end
	return up
end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
local function Size() return ns.Get("debuffs.size") or 36 end

local function NewLook(parent, d, missing)
	local f = CreateFrame("Frame", nil, parent)
	f:SetFrameStrata("MEDIUM")
	f.icon = f:CreateTexture(nil, "ARTWORK")
	f.icon:SetAllPoints()
	f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	local icon = ns.SpellIcon(d.ids[#d.ids])
	f.icon:SetTexture(icon ~= 134400 and icon or d.icon)
	f.border = UI.Border(f, "OVERLAY")
	if missing == "soon" then
		f.border:SetColor(1, 0.6, 0.1, 1)
		f.soon = true
	elseif missing then
		f.border:SetColor(1, 0.15, 0.15, 1)
	else
		f.border:SetColor(0.2, 0.85, 0.35, 1)
		f.icon:SetDesaturated(true)
		f:SetAlpha(0.6)
	end
	f.missing = missing
	return f
end

local function NewSensor(d)
	local c = CreateFrame("AuraContainer", nil, sensors, "CustomAuraContainerTemplate")
	c:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -1, 0)
	c:SetSize(1, 1)
	local ids = {}
	for _, id in ipairs(d.ids) do ids[id] = true end
	c:AddAuraGroup("debuff", "HARMFUL", {
		maxFrameCount = 1,
		candidateFilters = { includeSpellIDs = ids },
		layout = { elementWidth = SPAN, elementHeight = 1 },
		initializeFrame = function(button) pcall(button.EnableMouse, button, false) end,
	})
	c:SetUnit("target")
	c:UpdateAllAuras()
	return c
end

-- The invisible text's fill: wider than the icon whatever the font, and nothing
-- outside the window. FILL is its font size, MARGIN the room around the icon.
local FILL, MARGIN = 64, 4
local gateBinding, invisible

local function GateOptions(size, seconds)
	local f = C_StringUtil.CreateNumericRuleFormatter()
	f:SetBreakpoints({
		{ threshold = 0, format = string.rep("W", math.ceil((size + 2 * MARGIN) / (FILL / 2)) + 1) },
		{ threshold = seconds + 0.001, format = "" },
	})
	if not gateBinding then
		gateBinding = C_DurationUtil.CreateDurationTextBinding()
		gateBinding:SetUpdateInterval(0)       -- right away, also when the button moves to another target
		gateBinding:SetZeroDurationText("")
		invisible = C_CurveUtil.CreateColorCurve()
		invisible:SetType(Enum.LuaCurveType.Step)
		invisible:AddPoint(0, CreateColor(0, 0, 0, 0))
	end
	local left = Enum.DurationTextBindingProperty.RemainingDuration
	return { binding = gateBinding, textFormat = { formatString = "{}", components = { { property = left, formatter = f } } },
		textColor = { curve = invisible, property = left } }
end

-- Runs in the button's creation window, the only moment our code may touch it. Once the
-- game has the cooldown it can't get another parent, so that comes last.
local function InitWarner(button, d, size, seconds, up)
	button:SetSize(size, size)
	button:EnableMouse(false)
	local over = button   -- the look the seconds go on
	if up then
		over = NewLook(button, d, false)
		over:SetAllPoints(button)
		over.border.Fit()
	end
	if seconds > 0 then
		local text = button:CreateFontString(nil, "BACKGROUND")
		text:SetFont(STANDARD_TEXT_FONT, FILL, "")
		text:SetWordWrap(false)
		text:SetWidth(0)
		text:SetJustifyH("LEFT")
		text:SetTextColor(0, 0, 0, 0)
		text:SetPoint("LEFT", button, "LEFT", -MARGIN - 2, 0)
		button:SetDurationText(text, GateOptions(size, seconds))
		local clip = CreateFrame("Frame", nil, button, "DisableUntrustedLayoutScriptsTemplate")
		clip:SetClipsChildren(true)
		clip:SetPoint("LEFT", text, "LEFT")
		clip:SetPoint("RIGHT", text, "RIGHT")
		clip:SetPoint("TOP", button, "TOP", 0, MARGIN)
		clip:SetPoint("BOTTOM", button, "BOTTOM", 0, -MARGIN)
		local look = NewLook(clip, d, "soon")
		look:SetAllPoints(button)
		look.border.Fit()
		-- without the dim look the seconds belong to this one, so they hide with it
		if not up then over = look end
	end
	local cd = CreateFrame("Cooldown", nil, up and button or over, "CooldownFrameTemplate")
	cd:SetAllPoints(button)
	cd:SetFrameLevel(over:GetFrameLevel() + 10)
	cd:SetDrawSwipe(false)
	cd:SetDrawEdge(false)
	cd:SetDrawBling(false)
	cd:SetHideCountdownNumbers(false)
	button:SetDurationCooldown(cd)
end

-- The "running out" icon of a debuff at its cell. When several copies are on the
-- target the one that lasts longest counts.
local function NewWarner(d, size, seconds, up)
	local c = CreateFrame("AuraContainer", nil, live, "CustomAuraContainerTemplate")
	c:SetFrameLevel(live:GetFrameLevel() + 20)   -- over the other two looks
	c:SetPoint("TOPLEFT", cells[d.key], "TOPLEFT")
	c:SetSize(1, 1)
	local ids, err = {}, nil
	for _, id in ipairs(d.ids) do ids[id] = true end
	local method, direction = rawget(_G, "AuraContainerSortMethod"), rawget(_G, "AuraContainerSortDirection")
	c:AddAuraGroup("debuff", "HARMFUL", {
		maxFrameCount = 1,
		candidateFilters = { includeSpellIDs = ids },
		sortMethod = method and method.ExpirationOnly or 5,
		sortDirection = direction and direction.Reverse or 1,
		layout = { elementWidth = size, elementHeight = size },
		initializeFrame = function(button)
			local ok, e = pcall(InitWarner, button, d, size, seconds, up)
			if not ok then err = err or e; pcall(button.SetAlpha, button, 0) end
		end,
	})
	c:SetUnit("target")
	c:UpdateAllAuras()
	if err then c:Hide(); error(err, 0) end
	return c
end

-- (Re)builds the running-out icons for the size and seconds set. Out of combat only.
local warnFailed
local function BuildWarners()
	if not engine or warnFailed then return end
	local size = Size()
	for _, d in ipairs(DEBUFFS) do
		local seconds = tonumber(ns.Get("debuffs.warn." .. d.key)) or 0
		local up = ShowsUp(d) and true or false
		local sig = Tracked(d) and (up or seconds > 0) and size .. "|" .. seconds .. "|" .. tostring(up) or ""
		local w = warners[d.key]
		if (w and w.sig or "") ~= sig then
			if InCombatLockdown() then pending = true; return end
			if w and w.c then w.c:Hide(); pcall(w.c.SetUnit, w.c, nil) end
			w = { sig = sig, up = up }
			warners[d.key] = w
			if sig ~= "" then
				local ok, c = pcall(NewWarner, d, size, seconds, up)
				if ok then
					w.c = c
				else
					warnFailed = true
					ns.Print("boss debuffs: can't show a debuff's time left on this client (" .. tostring(c) .. ").")
					return
				end
			end
		end
	end
end

local function NewWindows(c)
	local inside = CreateFrame("Frame", nil, live)
	inside:SetClipsChildren(true)
	inside:SetPoint("TOPLEFT", c, "TOPLEFT")
	inside:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", 0, 1 - SPAN)
	local outside = CreateFrame("Frame", nil, live)
	outside:SetClipsChildren(true)
	outside:SetPoint("TOPLEFT", c, "TOPRIGHT")
	outside:SetPoint("BOTTOMLEFT", c, "BOTTOMRIGHT", 0, 1 - SPAN)
	outside:SetWidth(SPAN)
	return inside, outside
end

local function Build()
	if engine ~= nil then return end
	if InCombatLockdown() then pending = true; return end
	if C_AddOns and not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer") end
	engine = true
	local err
	for _, d in ipairs(DEBUFFS) do
		local ok, c = pcall(NewSensor, d)
		local inside, outside
		if ok then ok, inside, outside = pcall(NewWindows, c) end
		if ok then
			windows[d.key] = { sensor = c, up = inside, missing = outside }
		else
			err = err or inside or c
			engine = false
		end
	end
	if not engine then
		-- no container on this client: both looks sit on "live", picked by a scan (out of combat only)
		for _, d in ipairs(DEBUFFS) do windows[d.key] = { up = live, missing = live } end
		ns.Print("boss debuffs: can't follow the target's debuffs in combat on this client (" .. tostring(err) .. ").")
	end
	for _, d in ipairs(DEBUFFS) do
		local w = windows[d.key]
		looks[d.key] = { up = NewLook(w.up, d, false), missing = NewLook(w.missing, d, true) }
	end
	M:Apply()
end

-- Positions the cells of the tracked debuffs in a row and sizes everything.
local function Layout()
	local size, gap, n = Size(), ns.Get("debuffs.gap"), 0
	for _, d in ipairs(DEBUFFS) do
		local cell, on = cells[d.key], Tracked(d)
		cell:SetSize(size, size)
		cell:ClearAllPoints()
		if on then
			cell:SetPoint("TOPLEFT", holder, "TOPLEFT", n * (size + gap), 0)
			n = n + 1
		end
		cell:SetShown(on)
		for _, look in pairs(looks[d.key] or {}) do
			look:ClearAllPoints()
			look:SetAllPoints(cell)
			look.border.Fit()
		end
	end
	holder:SetSize(math.max(1, n * (size + gap) - gap), size)
end

---------------------------------------------------------------------------
-- What shows
---------------------------------------------------------------------------
-- Has every container look at the target afresh.
local function Refresh()
	for _, w in pairs(windows) do if w.sensor then pcall(w.sensor.UpdateAllAuras, w.sensor) end end
	for _, w in pairs(warners) do if w.c then pcall(w.c.UpdateAllAuras, w.c) end end
end

function Update()
	if not holder or engine == nil then return end
	local enabled = ns.Get("debuffs.enabled")
	local active = enabled and Qualifies()
	live:SetShown(active and true or false)
	if not active then return end
	local up = (not engine and not InCombatLockdown()) and Scan() or nil
	for _, d in ipairs(DEBUFFS) do
		local L, on = looks[d.key], Tracked(d)
		if engine then
			-- the containers choose; we only switch what may be seen
			local w = warners[d.key]
			L.up:SetShown(on and ShowsUp(d) and not (w and w.c and w.up))   -- else the one with the time left shows it
			L.missing:SetShown(on and not d.extra)
		elseif up then
			L.up:SetShown(on and up[d.key] and ShowsUp(d) or false)
			L.missing:SetShown(on and not up[d.key] and not d.extra or false)
		end   -- scan-only in combat: keep what was shown when the fight started
	end
	if engine then Refresh() end
end
M.Update = Update

function M:Init()
	holder = CreateFrame("Frame", nil, UIParent)
	holder:SetFrameStrata("MEDIUM")
	holder:SetSize(116, 36)
	UI.Movable(holder, function() return ns.Get("debuffs.pos") end, function(p) ns.db.profile.debuffs.pos = p end,
		function(f) f:SetPoint("CENTER", UIParent, "CENTER", 0, -140) end,
		function() return ns.Get("unlocked") end)
	holder:EnableMouse(false)
	UI.Mover(holder, "Boss debuffs", function() return ns.Get("debuffs.enabled") end)
	-- dim icons to see where the row goes while the frames can be moved
	for _, d in ipairs(DEBUFFS) do
		local cell = CreateFrame("Frame", nil, holder)
		cell.dim = cell:CreateTexture(nil, "ARTWORK")
		cell.dim:SetAllPoints()
		cell.dim:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		cell.dim:SetTexture(d.icon)
		cell.dim:SetAlpha(0.5)
		cell.dim:Hide()
		cells[d.key] = cell
	end

	live = CreateFrame("Frame", nil, UIParent, "DisableUntrustedLayoutScriptsTemplate")
	live:SetAllPoints()
	live:SetFrameStrata("MEDIUM")
	live:Hide()
	sensors = CreateFrame("Frame", nil, UIParent)
	sensors:SetAllPoints()
	sensors:SetAlpha(0)
end

function M:Enable() Build() end

function M:Apply()
	if not holder then return end
	holder:SetScale(ns.Get("scale"))
	live:SetScale(ns.Get("scale"))
	holder:Place()
	if engine == nil then Build(); return end   -- Build applies again once it's done
	Layout()
	BuildWarners()
	for _, d in ipairs(DEBUFFS) do cells[d.key].dim:SetShown(ns.Get("unlocked") and ns.Get("debuffs.enabled") and true or false) end
	Update()
end

-- /plock debuffs: what the tracker sees right now.
function ns.DebuffReport()
	if not UnitExists("target") then ns.Print("boss debuffs: no target.") return end
	local parts = {}
	if InCombatLockdown() then
		parts[1] = "in combat, the target's debuffs are hidden from addons; the icons follow them anyway"
	else
		local up = Scan()
		for _, d in ipairs(DEBUFFS) do
			local left = up[d.key]
			parts[#parts + 1] = d.name .. ": " .. (left and "|cff40d860up|r" .. (left ~= true and " (" .. ns.FormatTime(math.ceil(left)) .. " left)" or "") or (d.extra and "not up" or "|cffff4040missing|r"))
		end
	end
	ns.Print("boss debuffs" .. (Qualifies() and "" or " (this target doesn't count, see the When setting)") .. ": " .. table.concat(parts, ", "))
end

-- Another target. "target" is still the same unit to a container, so pointing it at
-- "target" again does nothing: it has to be told to look afresh. A moment later once
-- more, for debuffs the client only learns about after you target someone.
local again
local function Retarget()
	if engine == nil then Build() end
	Update()
	if again then return end
	again = true
	C_Timer.After(0.25, function() again = nil; Update() end)
end

ns.On("PLAYER_TARGET_CHANGED", Retarget)
ns.OnUnit("UNIT_AURA", function(unit) if unit == "target" and engine == false then Update() end end, "target")
ns.OnUnit("UNIT_FLAGS", function(unit) if unit == "target" then Update() end end, "target")
ns.OnUnit("UNIT_HEALTH", function(unit) if unit == "target" and ns.Readable(UnitIsDead("target")) and UnitIsDead("target") then Update() end end, "target")
ns.On("PLAYER_REGEN_ENABLED", function()
	if pending then pending = false; Build(); M:Apply() end
	Update()
end)
