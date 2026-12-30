-- Lock Forever - summon menu: click the panel to list your group; left-click
-- a name to cast Ritual of Summoning on them, right-click to target them.
-- Names are secure buttons, so the menu only opens, closes, refills or moves out
-- of combat. Drag it by its background; it then opens where you left it.
local _, ns = ...
local UI = ns.UI
local M = ns.Module("summonMenu")
local floor, max, ceil = math.floor, math.max, math.ceil

-- The look of the panel's big numbers: solid dark, flat tiles, small gaps.
local MAX_MEMBERS, BTN_W, BTN_H, GAP = 40, 150, 32, 3
local HEAD, FOOT, PAD, MIN_W = 26, 20, 5, 200
local TILE = { r = 0.09, g = 0.105, b = 0.125 }
local TILE_HOVER = { r = 0.16, g = 0.18, b = 0.21 }
local ASKED = { r = 0.98, g = 0.80, b = 0.08 }
local ICON = 698   -- Ritual of Summoning
local menu, buttons, ticker

local function ClassColor(unit)
	local ok, _, class = pcall(UnitClass, unit)
	if ok and ns.Readable(class) then
		local c = C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(class)
			or RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
		if c then return c end
	end
	return UI.Theme().fg
end

-- Group members except you: people waiting in the queue first, then by name.
local function Members()
	local list, me = {}, ns.UnitFullName("player")
	local prefix, n = IsInRaid() and "raid" or "party", IsInRaid() and 40 or 4
	for i = 1, n do
		local unit = prefix .. i
		if UnitExists(unit) then
			local full = ns.UnitFullName(unit)
			if full and full ~= me then
				list[#list + 1] = { unit = unit, name = full, sender = full, asked = ns.SummonQueueHas(full) }
			end
		end
	end
	table.sort(list, function(a, b)
		if a.asked ~= b.asked then return a.asked end
		return a.name < b.name
	end)
	return list
end
M.Members = Members

-- Distance and zone under each name. Only text, so it also follows in combat.
local function ShowWhere()
	for _, b in ipairs(buttons) do
		if b.member and b:IsShown() then
			local where, near = ns.Where(b.member.name)
			b.where:SetText(where)
			UI.SetRGB(b.where, near and UI.GOOD or UI.Theme().muted)
		end
	end
end

local function Populate()
	if not menu or InCombatLockdown() then return end
	local list = Members()
	local cols = #list <= 10 and 1 or #list <= 20 and 2 or 4
	local rows = ceil(#list / cols)
	local w = max(MIN_W, PAD * 2 + cols * BTN_W + (cols - 1) * GAP)
	local each = (w - PAD * 2 - (cols - 1) * GAP) / cols
	for i, b in ipairs(buttons) do
		local m = list[i]
		b:SetShown(m ~= nil)
		if m then
			local col, row = floor((i - 1) / rows), (i - 1) % rows   -- fill down, then across
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", PAD + col * (each + GAP), -HEAD - row * (BTN_H + GAP))
			b:SetSize(each, BTN_H)
			ns.BindSummon(b, "1", m.unit)
			b:SetAttribute("type2", "target"); b:SetAttribute("unit2", m.unit)
			b.member = m
			b.label:SetText(m.name)
			local c = ClassColor(m.unit)
			UI.SetRGB(b.label, c)
			b.bar:SetColorTexture(c.r, c.g, c.b, 1)
			b.tag:SetText(m.asked and "asked" or "")
		end
	end
	ShowWhere()
	menu.hint:SetShown(#list > 0)
	menu.empty:SetShown(#list == 0)
	menu:SetSize(w, HEAD + (#list > 0 and rows * (BTN_H + GAP) - GAP + FOOT or BTN_H + PAD))
end
M.Populate = Populate

-- Opens where you dragged it, else below or above the anchor (the panel),
-- whichever has room.
local function Place(anchor)
	menu:ClearAllPoints()
	local pos = ns.db.profile.summon.menuPos
	if type(pos) == "table" and pos[1] then
		return menu:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
	end
	local x = anchor and anchor.GetCenter and anchor:GetCenter()
	if x and UI.InTopHalf(anchor) then
		menu:SetPoint("TOP", anchor, "BOTTOM", 0, -6)
	elseif x then
		menu:SetPoint("BOTTOM", anchor, "TOP", 0, 6)
	else
		menu:SetPoint("CENTER")
	end
end

function ns.ToggleSummonMenu(anchor)
	if not menu then return end
	if InCombatLockdown() then return ns.Print("the summon menu can't be opened or closed in combat.") end
	if menu:IsShown() then return menu:Hide() end
	Populate()
	Place(anchor or ns.StatsFrame)
	menu:Show()
end

ns.OnRoster(function() if menu and menu:IsShown() then Populate() end end)

function M:Init()
	menu = UI.Box(UIParent, true)
	menu:SetFrameStrata("HIGH")
	menu:EnableMouse(true)
	menu.secureKids = true
	UI.Movable(menu, function() end, function(p) ns.db.profile.summon.menuPos = p end,
		function() end, function() return true end)
	menu:Hide()
	local icon = menu:CreateTexture(nil, "ARTWORK")
	icon:SetSize(16, 16)
	icon:SetPoint("TOPLEFT", PAD, -PAD)
	icon:SetTexture(ns.SpellIcon(ICON))
	icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	local title = UI.Text(menu, 12, "fg", true, "LEFT")
	title:SetPoint("LEFT", icon, "RIGHT", 6, 0)
	title:SetText("Summon")
	-- A plain x, no box around it.
	local close = CreateFrame("Button", nil, menu)
	close:SetSize(HEAD, HEAD)
	close:SetPoint("TOPRIGHT")
	local x = UI.Text(close, 13, "muted", true, "CENTER")
	x:SetPoint("CENTER")
	x:SetText("x")
	close:SetScript("OnEnter", function() UI.SetRGB(x, UI.Theme().fg) end)
	close:SetScript("OnLeave", function() UI.SetRGB(x, UI.Theme().muted) end)
	close:SetScript("OnClick", function() if not InCombatLockdown() then menu:Hide() end end)
	menu.empty = UI.Text(menu, 12, "muted", false, "CENTER")
	menu.empty:SetPoint("CENTER", menu, "BOTTOM", 0, PAD + BTN_H / 2)
	menu.empty:SetText("You're not in a group")
	menu.hint = UI.Text(menu, 10, "muted", false, "CENTER")
	menu.hint:SetPoint("CENTER", menu, "BOTTOM", 0, FOOT / 2)
	menu.hint:SetText("Left-click: summon     Right-click: target")

	menu:SetScript("OnShow", function()
		if not ticker then ticker = C_Timer.NewTicker(1, ShowWhere) end
	end)
	menu:SetScript("OnHide", function() if ticker then ticker:Cancel(); ticker = nil end end)

	buttons = {}
	for i = 1, MAX_MEMBERS do
		local b = CreateFrame("Button", nil, menu, "SecureActionButtonTemplate")
		b:RegisterForClicks("AnyUp", "AnyDown")
		b.bg = b:CreateTexture(nil, "BACKGROUND")
		b.bg:SetAllPoints()
		local function Rest() b.bg:SetColorTexture(TILE.r, TILE.g, TILE.b, 1) end
		Rest()
		b:HookScript("OnEnter", function() b.bg:SetColorTexture(TILE_HOVER.r, TILE_HOVER.g, TILE_HOVER.b, 1) end)
		b:HookScript("OnLeave", Rest)
		b.bar = b:CreateTexture(nil, "ARTWORK")   -- in the class color
		b.bar:SetPoint("TOPLEFT")
		b.bar:SetPoint("BOTTOMLEFT")
		b.bar:SetWidth(2)
		b.label = UI.Text(b, 12, nil, true, "LEFT")
		b.label:SetPoint("TOPLEFT", 9, -4)
		b.label:SetPoint("TOPRIGHT", -40, -4)
		b.label:SetWordWrap(false)
		b.where = UI.Text(b, 10, "muted", false, "LEFT")
		b.where:SetPoint("BOTTOMLEFT", 9, 4)
		b.where:SetPoint("BOTTOMRIGHT", -5, 4)
		b.where:SetWordWrap(false)
		b.tag = UI.Text(b, 10, nil, false, "RIGHT")
		b.tag:SetPoint("TOPRIGHT", -7, -4)
		UI.SetRGB(b.tag, ASKED)
		b:HookScript("PostClick", function(self, button, down)
			if down or not self.member then return end
			if button == "LeftButton" then
				ns.SummonClicked(self.member.name, self.member.sender)
				if not InCombatLockdown() then menu:Hide() end
			end
		end)
		b:Hide()
		buttons[i] = b
	end
end

function M:Apply()
	if menu and not InCombatLockdown() then menu:SetScale(ns.Get("scale")) end
end
