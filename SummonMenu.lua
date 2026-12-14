-- Pytte Lock - summon menu: click the stats panel to list your group; left-click
-- a name to cast Ritual of Summoning on them, right-click to target them.
-- Names are secure buttons, so the menu only opens, closes, refills or moves out
-- of combat. Drag it by its background; it then opens where you left it.
local _, ns = ...
local UI = ns.UI
local M = ns.Module("summonMenu")
local floor, max, ceil = math.floor, math.max, math.ceil

local MAX_MEMBERS, BTN_W, BTN_H, GAP = 40, 140, 22, 4
local HEAD, PAD = 28, 8
local menu, buttons

local function RitualName() return ns.SpellName(698) or "Ritual of Summoning" end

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

local function Populate()
	if not menu or InCombatLockdown() then return end
	local list = Members()
	local cols = #list <= 10 and 1 or #list <= 20 and 2 or 4
	local rows = max(1, ceil(#list / cols))
	for i, b in ipairs(buttons) do
		local m = list[i]
		b:SetShown(m ~= nil)
		if m then
			local col, row = floor((i - 1) / rows), (i - 1) % rows   -- fill down, then across
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", PAD + col * (BTN_W + GAP), -HEAD - row * (BTN_H + GAP))
			b:SetAttribute("type1", "spell"); b:SetAttribute("spell1", RitualName()); b:SetAttribute("unit1", m.unit)
			b:SetAttribute("type2", "target"); b:SetAttribute("unit2", m.unit)
			b.member = m
			b.label:SetText(m.name)
			UI.SetRGB(b.label, ClassColor(m.unit))
			b.tag:SetText(m.asked and "asked" or "")
		end
	end
	menu.empty:SetShown(#list == 0)
	menu:SetSize(max(220, PAD * 2 + cols * BTN_W + (cols - 1) * GAP), HEAD + max(1, rows) * (BTN_H + GAP) + 20)
end
M.Populate = Populate

-- Opens where you dragged it, else beside the anchor (the stats panel) on
-- whichever side has room.
local function Place(anchor)
	menu:ClearAllPoints()
	local pos = ns.db.profile.summon.menuPos
	if type(pos) == "table" and pos[1] then
		return menu:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
	end
	local x = anchor and anchor.GetCenter and anchor:GetCenter()
	local half = UIParent:GetWidth() and UIParent:GetWidth() / 2
	if anchor and x and half and x > half then
		menu:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -6, 0)
	elseif anchor and x then
		menu:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, 0)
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

ns.On("GROUP_ROSTER_UPDATE", function() if menu and menu:IsShown() then Populate() end end)

function M:Init()
	menu = UI.Box(UIParent)
	menu:SetFrameStrata("HIGH")
	menu:EnableMouse(true)
	menu.secureKids = true
	UI.Movable(menu, function() end, function(p) ns.db.profile.summon.menuPos = p end,
		function() end, function() return true end)
	menu:Hide()
	local title = UI.Text(menu, 12, "accent", true, "LEFT")
	title:SetPoint("TOPLEFT", PAD, -8)
	title:SetText("Summon")
	local hint = UI.Text(menu, 10, "muted", false, "LEFT")
	hint:SetPoint("LEFT", title, "RIGHT", 8, 0)
	hint:SetText("left: summon   right: target   drag: move")
	local close = UI.Button(menu, "x", 18, 18, function()
		if not InCombatLockdown() then menu:Hide() end
	end)
	close:SetPoint("TOPRIGHT", -4, -4)
	menu.empty = UI.Text(menu, 12, "muted", false, "CENTER")
	menu.empty:SetPoint("TOP", 0, -HEAD - 4)
	menu.empty:SetText("You're not in a group.")

	buttons = {}
	for i = 1, MAX_MEMBERS do
		local b = UI.Button(menu, "", BTN_W, BTN_H, nil, false, nil, "SecureActionButtonTemplate")
		b:RegisterForClicks("AnyUp", "AnyDown")
		b.label:ClearAllPoints()
		b.label:SetPoint("LEFT", 8, 0)
		b.label:SetPoint("RIGHT", -40, 0)
		b.label:SetJustifyH("LEFT")
		b.label:SetWordWrap(false)
		b.tag = UI.Text(b, 10, "accent", false, "RIGHT")
		b.tag:SetPoint("RIGHT", -6, 0)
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
