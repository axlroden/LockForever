-- Lock Forever - pets: one button in the EllesmereUI action-button look. Hover it
-- and your demons fly out above it; click one to summon it. Left-click the
-- button itself resummons your last demon, right-click sacrifices it (Demonic
-- Sacrifice) or dismisses it. The flyout opens and closes through the secure
-- handler, so it works in combat too. It sits in the panel after the stones
-- (pets.docked), or on a spot of its own.
local _, ns = ...
local M = ns.Module("pets")
local UI = ns.UI

-- Summons in flyout order, bottom (next to the button) to top. needs: a reagent
-- item id instead of a soul shard (from a vendor, so not with the Legacy perk below);
-- free: no reagent at all. Forever has no Felguard.
local DEMONS = {
	{ id = 688,   free = true },               -- Summon Imp
	{ id = 697 },                              -- Summon Voidwalker
	{ id = 712 },                              -- Summon Succubus
	{ id = 713 },                              -- Summon Incubus
	{ id = 691 },                              -- Summon Felhunter
	{ id = 1122,  needs = 5565, big = true },  -- Inferno (Infernal Stone)
	{ id = 18540, needs = 16583, big = true }, -- Ritual of Doom (Demonic Figurine)
}
local SACRIFICE, FEL_DOMINATION, DISMISS_ICON = 18788, 18708, 136095
local REAGENT_ECONOMY = 1225503   -- Legacy perk: class spells need no reagents sold by vendors
local FIRST_GAP, GROUP_GAP = 2, 6   -- from the button to the list; extra before Sacrifice and Dismiss
-- EllesmereUI action buttons: square, icon zoomed 5.5 %, thin black edge,
-- warm gold on hover.
local ZOOM = 0.055
local HOVER = { r = 0.973, g = 0.839, b = 0.604 }

local frame, main, flyout
local slots = {}      -- flyout buttons, reused
local pending         -- a rebuild waits for combat to end

local Known = ns.KnowsSpell

local function Docked() return ns.Get("pets.docked") and ns.Get("stats.enabled") and ns.StatsFrame ~= nil end

-- The button for the panel to place, or nil when it isn't in there.
function ns.DockedPet() return frame and frame.docked and frame:IsShown() and frame or nil end

local function Look(b)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints()
	b.icon:SetTexCoord(ZOOM, 1 - ZOOM, ZOOM, 1 - ZOOM)
	b.border = UI.Border(b, "OVERLAY")
	b.count = UI.Text(b, 11, "fg", true, "RIGHT")
	b.count:SetPoint("BOTTOMRIGHT", -2, 2)
	local function Rest() b.border:SetColor(0, 0, 0, 1) end
	b:HookScript("OnEnter", function(self)
		self.border:SetColor(HOVER.r, HOVER.g, HOVER.b, 1)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if self.spell then GameTooltip:SetSpellByID(self.spell) else GameTooltip:SetText(self.title or "", 1, 1, 1) end
		for _, line in ipairs(self.hints or {}) do GameTooltip:AddLine(line, 0.3, 0.85, 0.45) end
		GameTooltip:Show()
	end)
	b:HookScript("OnLeave", function() Rest(); GameTooltip:Hide() end)
	UI.Paint(function() Rest(); b.border.Fit() end)
end

local function Slot(i)
	local b = slots[i]
	if b then return b end
	b = CreateFrame("Button", nil, flyout, "SecureActionButtonTemplate")
	b:RegisterForClicks("AnyUp", "AnyDown")
	Look(b)
	slots[i] = b
	return b
end

-- Spell attributes on a secure button; nil clears them.
local function SetSpell(b, spell, shiftMacro)
	b:SetAttribute("type", spell and "spell" or nil)
	b:SetAttribute("spell", spell)
	b:SetAttribute("macrotext", nil)
	b:SetAttribute("shift-type1", shiftMacro and "macro" or nil)
	b:SetAttribute("shift-macrotext1", shiftMacro)
end

local function SetMacro(b, text)
	b:SetAttribute("type", "macro")
	b:SetAttribute("spell", nil)
	b:SetAttribute("macrotext", text)
	b:SetAttribute("shift-type1", nil)
	b:SetAttribute("shift-macrotext1", nil)
end

-- Reagent counts and greyed icons; texture writes are fine in combat.
-- False when the game says the spell can't be cast right now: not enough mana,
-- no demon to sacrifice. Unknown (or secret) counts as castable.
local function Castable(id)
	local fn = C_Spell and C_Spell.IsSpellUsable or IsUsableSpell
	if not fn then return true end
	local ok, usable = pcall(fn, id)
	if not ok or not ns.Readable(usable) then return true end
	return usable and true or false
end

local function Grey(b, id, have)
	b.icon:SetDesaturated(have == 0 or not Castable(id))
end

local function Refresh()
	if not frame then return end
	local shards, noReagent = ns.ItemCount(ns.SOUL_SHARD), Known(REAGENT_ECONOMY)
	for _, b in ipairs(slots) do
		if b:IsShown() and b.demon then
			local d = b.demon
			local free = d.free or d.needs and noReagent
			local have = free and 1 or d.needs and ns.ItemCount(d.needs) or shards
			Grey(b, d.id, have)
			b.count:SetText(d.needs and not free and tostring(have) or "")
		elseif b:IsShown() and b.spell then
			Grey(b, b.spell)                                  -- Demonic Sacrifice
		elseif b:IsShown() then
			b.icon:SetDesaturated(not UnitExists("pet"))      -- Dismiss
		end
	end
	local last = ns.Get("pets.last") or 688
	main.icon:SetTexture(ns.SpellIcon(last))
	Grey(main, last, last == 688 and 1 or shards)   -- the Imp needs no shard
end

-- The last demon you summoned (not Inferno / Doom), else the first you know.
local function LastDemon(list)
	local last = ns.Get("pets.last")
	for _, d in ipairs(list) do if d.id == last then return d end end
	for _, d in ipairs(list) do if not d.big then return d end end
end

local function Build()
	if not frame then return end
	if InCombatLockdown() then pending = true; return end
	pending = nil
	local size = ns.Get("pets.size")
	if not frame.docked then frame:SetSize(size, size) end   -- else the panel sizes it
	main.border.Fit()
	-- The list opens above the button, or below it high on the screen.
	local down = UI.InTopHalf(frame.docked and ns.StatsFrame or frame)
	local from, to = down and "TOP" or "BOTTOM", down and "BOTTOM" or "TOP"
	flyout:ClearAllPoints()
	flyout:SetPoint(from, main, to, 0, 0)

	local known = {}
	for _, d in ipairs(DEMONS) do
		if ns.SpellName(d.id) and Known(d.id) then known[#known + 1] = d end
	end
	local felDom = Known(FEL_DOMINATION) and ns.SpellName(FEL_DOMINATION)
	local sacName = Known(SACRIFICE) and ns.SpellName(SACRIFICE)

	-- Flyout: demons, then a gap, then Demonic Sacrifice and Dismiss.
	local n, y, gap = 0, FIRST_GAP, ns.Get("pets.gap")
	local function Place(b)
		b:SetSize(size, size)
		b:ClearAllPoints()
		b:SetPoint(from, flyout, from, 0, down and -y or y)
		b.border.Fit()
		b:Show()
		y = y + size + gap
	end
	for _, d in ipairs(known) do
		n = n + 1
		local b, name = Slot(n), ns.SpellName(d.id)
		SetSpell(b, name, felDom and not d.big and ("/cast " .. felDom .. "\n/cast " .. name) or nil)
		b.icon:SetTexture(ns.SpellIcon(d.id))
		b.demon, b.spell, b.title = d, d.id, name
		b.hints = { "Click: summon" }
		if felDom and not d.big then b.hints[2] = "Shift-click: " .. felDom .. " first (instant)" end
		Place(b)
	end
	y = y + GROUP_GAP
	if sacName then
		n = n + 1
		local b = Slot(n)
		SetSpell(b, sacName)
		b.icon:SetTexture(ns.SpellIcon(SACRIFICE))
		b.demon, b.spell, b.title, b.hints = nil, SACRIFICE, sacName, { "Click: sacrifice your demon" }
		b.count:SetText("")
		b.icon:SetDesaturated(false)
		Place(b)
	end
	n = n + 1
	local dismiss = Slot(n)
	SetMacro(dismiss, "/petdismiss")
	dismiss.icon:SetTexture(DISMISS_ICON)
	dismiss.demon, dismiss.spell, dismiss.title, dismiss.hints = nil, nil, "Dismiss demon", { "Click: send your demon away" }
	dismiss.count:SetText("")
	dismiss.icon:SetDesaturated(false)
	Place(dismiss)
	for i = n + 1, #slots do
		SetSpell(slots[i], nil)
		slots[i].demon = nil
		slots[i]:Hide()
	end
	flyout:SetSize(size, y)

	-- The button itself: left resummons, right sacrifices (or dismisses).
	local d = LastDemon(known)
	local name = d and ns.SpellName(d.id)
	main:SetAttribute("type1", name and "spell" or nil)
	main:SetAttribute("spell1", name)
	main:SetAttribute("shift-type1", "macro")   -- Shift is for dragging: cast nothing
	main:SetAttribute("shift-macrotext1", "")
	if sacName then
		main:SetAttribute("type2", "spell"); main:SetAttribute("spell2", sacName); main:SetAttribute("macrotext2", nil)
	else
		main:SetAttribute("type2", "macro"); main:SetAttribute("spell2", nil); main:SetAttribute("macrotext2", "/petdismiss")
	end
	main.spell, main.title = d and d.id, name or "Pets"
	main.hints = {}
	if name then tinsert(main.hints, "Click: " .. name) end
	tinsert(main.hints, sacName and ("Right-click: " .. sacName) or "Right-click: dismiss your demon")
	tinsert(main.hints, "Hover: all your demons")
	tinsert(main.hints, "Shift + drag: move")
	Refresh()
end
M.Build = Build
ns.BuildPets = Build

local function Show()
	if not frame then return end
	if InCombatLockdown() then pending = true; return end
	frame:SetShown(ns.Get("pets.enabled") and #slots > 0)
end

function M:Init()
	frame = CreateFrame("Frame", nil, UIParent)
	frame:SetFrameStrata("MEDIUM")
	frame.secureKids = true
	UI.Movable(frame, function() return ns.Get("pets.pos") end, function(p) ns.db.profile.pets.pos = p; Build() end,
		function(f) f:SetPoint("BOTTOM", UIParent, "BOTTOM", -260, 160) end,
		function() return ns.Get("unlocked") and not InCombatLockdown() end)
	UI.Mover(frame, "Pets", function() return frame:IsShown() and not frame.docked end)

	main = CreateFrame("Button", "LockForeverPetButton", frame, "SecureActionButtonTemplate, SecureHandlerEnterLeaveTemplate")
	main:SetAllPoints()
	main:RegisterForClicks("AnyUp", "AnyDown")
	Look(main)
	-- A drag moves the button, or the panel it sits in.
	local function Dragged() return frame.docked and ns.StatsFrame or frame end
	main:RegisterForDrag("LeftButton")
	main:SetScript("OnDragStart", function() local f = Dragged(); f:GetScript("OnDragStart")(f) end)
	main:SetScript("OnDragStop", function() local f = Dragged(); f:GetScript("OnDragStop")(f) end)

	flyout = CreateFrame("Frame", nil, main, "SecureHandlerBaseTemplate")
	flyout:SetPoint("BOTTOM", main, "TOP", 0, 0)
	flyout:SetFrameStrata("HIGH")
	flyout:Hide()
	-- Hover opens the flyout; it closes itself once the mouse has been off both
	-- the button and the flyout for a moment. All of it runs secure (combat-safe).
	main:SetFrameRef("flyout", flyout)
	main:SetAttribute("_onenter", [[
		local f = self:GetFrameRef("flyout")
		f:Show()
		f:RegisterAutoHide(0.3)
		f:AddToAutoHide(self)
	]])
	frame:Hide()
end

function M:Apply()
	if not frame then return end
	if InCombatLockdown() then pending = true; return end
	local docked = Docked()
	if docked ~= frame.docked then
		frame.docked, frame.placed = docked, nil   -- placed: the panel's note of where it put it
		frame:SetParent(docked and ns.StatsFrame or UIParent)
		frame:SetFrameStrata("MEDIUM")
	end
	frame:SetScale(docked and 1 or ns.Get("scale"))   -- in the panel it has the panel's scale
	if not docked then frame:Place() end
	Build()
	Show()
	ns.LayoutStats()
end

ns.On("SPELLS_CHANGED", function() if frame then M:Apply() end end)
ns.On("PLAYER_REGEN_ENABLED", function() if pending then M:Apply() end end)
-- These come in bursts (SPELL_UPDATE_USABLE fires on most mana changes in
-- combat): one refresh on the next frame covers a burst, and none while the
-- button is off (Apply refreshes it before it shows).
local queued = false
local function RunQueued() queued = false; Refresh() end
local function QueueRefresh()
	if queued or not (frame and frame:IsShown()) then return end
	queued = true
	C_Timer.After(0, RunQueued)
end
ns.On("BAG_UPDATE_DELAYED", QueueRefresh)
ns.On("SPELL_UPDATE_USABLE", QueueRefresh)   -- mana crossing a spell's cost, a demon appearing
ns.OnPlayer("UNIT_PET", function(unit) if unit == "player" then QueueRefresh() end end)
ns.OnPlayer("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
	if unit ~= "player" or not ns.Readable(spellID) then return end
	for _, d in ipairs(DEMONS) do
		if d.id == spellID and not d.big then
			ns.db.profile.pets.last = spellID
			Build()   -- in combat this waits; the icon updates now
			Refresh()
			return
		end
	end
end)
