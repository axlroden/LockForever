-- Pytte Lock - boss debuffs: Curse of the Elements, Curse of Recklessness and
-- Faerie Fire as icons while you target a boss. A debuff that's up is a dim icon
-- with a green edge; one that's missing is a bright icon with a red edge and
-- MISSING under it. Anyone's counts, not only yours.
--
-- In combat the game hides the target's auras from addon code, but its own aura
-- container still reacts to them. One container per debuff watches the target,
-- narrowed to that debuff's spell ids: it's 1 px wide without the debuff and SPAN
-- wide with it, starting just left of the screen. The "up" look sits in a window
-- over the container and the "missing" look in a window to the right of it, so
-- the debuff itself makes one window cover the screen and pushes the other off it
-- (the trick from Pytte Totem Range, after EllesmereUI's "While Missing").
local _, ns = ...
local UI = ns.UI
local M = ns.Module("debuffs")

local SPAN = 8192   -- wider than any screen
local GAP = 4

-- Every rank and Forever version (SpellName, build 1.60.1.71346).
local DEBUFFS = {
	{ key = "coe", label = "CoE", name = "Curse of the Elements", icon = 136130,
		ids = { 11723, 11724, 402792, 440892, 1311676, 1311677, 1311680 } },
	{ key = "cor", label = "CoR", name = "Curse of Recklessness", icon = 136225,
		ids = { 704, 7658, 7659, 11717, 16231, 1225841 } },
	{ key = "ff", label = "FF", name = "Faerie Fire", icon = 136033,
		ids = { 770, 778, 784, 1070, 6950, 9749, 9907, 13424, 13752, 16498, 20656, 21670, 1286041, 1288561, 1289452 } },
}
M.DEBUFFS = DEBUFFS
ns.DEBUFF_DEFS = DEBUFFS

local holder        -- movable, holds a cell per debuff
local live          -- only frames under this template may anchor to an aura container
local sensors       -- invisible parent of the containers
local cells, looks, windows = {}, {}, {}
local engine        -- nil = not built yet, true = containers, false = scan only (out of combat)
local pending

local function Tracked(d) return ns.Get("debuffs.track." .. d.key) ~= false end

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

-- Out of combat the target's auras are readable: which tracked debuffs are up?
local function Scan()
	local up = {}
	if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return up end
	local byId = {}
	for _, d in ipairs(DEBUFFS) do for _, id in ipairs(d.ids) do byId[id] = d.key end end
	for i = 1, 255 do
		local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HARMFUL")
		if not ok or not aura then break end
		local id = aura.spellId
		if ns.Readable(id) and byId[id] then up[byId[id]] = true end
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
	f.label = UI.Text(f, 11, nil, true, "CENTER")
	f.label:SetPoint("TOP", f, "BOTTOM", 0, -2)
	if missing then
		f.border:SetColor(1, 0.15, 0.15, 1)
		f.label:SetTextColor(1, 0.25, 0.25, 1)
		f.label:SetText(d.label .. " MISSING")
	else
		f.border:SetColor(0.2, 0.85, 0.35, 1)
		f.label:SetTextColor(0.6, 0.9, 0.65, 1)
		f.label:SetText(d.label)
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
	local size, n = Size(), 0
	for _, d in ipairs(DEBUFFS) do
		local cell, on = cells[d.key], Tracked(d)
		cell:SetSize(size, size)
		cell:ClearAllPoints()
		if on then
			cell:SetPoint("TOPLEFT", holder, "TOPLEFT", n * (size + GAP), 0)
			n = n + 1
		end
		cell:SetShown(on)
		for _, look in pairs(looks[d.key] or {}) do
			look:ClearAllPoints()
			look:SetAllPoints(cell)
			look.border.Fit()
		end
	end
	holder:SetSize(math.max(1, n * (size + GAP) - GAP), size)
end

---------------------------------------------------------------------------
-- What shows
---------------------------------------------------------------------------
local function Update()
	if not holder or engine == nil then return end
	local enabled = ns.Get("debuffs.enabled")
	local unlocked = ns.Get("unlocked")
	local active = enabled and Qualifies()
	holder.handle:SetShown(enabled and unlocked and not active)
	live:SetShown(active and true or false)
	if not active then return end
	local hideUp = ns.Get("debuffs.onlyMissing")
	local up = (not engine and not InCombatLockdown()) and Scan() or nil
	for _, d in ipairs(DEBUFFS) do
		local L, on = looks[d.key], Tracked(d)
		if engine then
			-- the containers choose; we only switch what may be seen
			L.up:SetShown(on and not hideUp)
			L.missing:SetShown(on)
			pcall(windows[d.key].sensor.UpdateAllAuras, windows[d.key].sensor)
		elseif up then
			L.up:SetShown(on and up[d.key] and not hideUp or false)
			L.missing:SetShown(on and not up[d.key] or false)
		end   -- scan-only in combat: keep what was shown when the fight started
	end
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
	-- while unlocked and no boss is targeted: a box to drag, with dim icons in it
	holder.handle = CreateFrame("Frame", nil, holder)
	holder.handle:SetAllPoints()
	holder.handle:EnableMouse(true)
	UI.DragVia(holder.handle, holder)
	holder.handle.text = UI.Text(holder.handle, 11, "fg", true, "CENTER")
	holder.handle.text:SetPoint("BOTTOM", holder.handle, "TOP", 0, 3)
	holder.handle.text:SetText("Boss debuffs")
	holder.handle:Hide()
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
	for _, d in ipairs(DEBUFFS) do cells[d.key].dim:SetShown(ns.Get("unlocked") and true or false) end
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
		for _, d in ipairs(DEBUFFS) do parts[#parts + 1] = d.name .. ": " .. (up[d.key] and "|cff40d860up|r" or "|cffff4040missing|r") end
	end
	ns.Print("boss debuffs" .. (Qualifies() and "" or " (this target doesn't count, see the When setting)") .. ": " .. table.concat(parts, ", "))
end

local function Retarget()
	if engine == nil then Build() end
	if engine then
		for _, w in pairs(windows) do
			pcall(w.sensor.SetUnit, w.sensor, "target")
		end
	end
	Update()
end

ns.On("PLAYER_TARGET_CHANGED", Retarget)
ns.On("UNIT_AURA", function(unit) if unit == "target" and engine == false then Update() end end)
ns.On("UNIT_FLAGS", function(unit) if unit == "target" then Update() end end)
ns.On("UNIT_HEALTH", function(unit) if unit == "target" and ns.Readable(UnitIsDead("target")) and UnitIsDead("target") then Update() end end)
ns.On("PLAYER_REGEN_ENABLED", function()
	if pending then pending = false; Build() end
	Update()
end)
