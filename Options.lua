-- Lock Forever - settings in its own popup window (not Blizzard's Options), laid
-- out like NaowhForever's: a side menu with groups and a search box, and per page
-- a title with the page's own button over fold-out sections. A section's header
-- carries its on/off switch and a short summary, so a page reads at a glance.
-- Open it with the gear buttons, the minimap icon or /plock.
local _, ns = ...
local UI = ns.UI
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

local WIN_W, WIN_H = 900, 650
local SIDE_W, MARGIN, TOP_H = 194, 18, 82
local PAGE_W = WIN_W - SIDE_W - MARGIN * 2 - 8        -- width of a section
local LABEL_W, COL_W, ROW, TOGGLE_ROW = 210, floor((PAGE_W - UI.CARD_PAD * 2) / 2), 34, 24
local HEAD_H, GAP = 38, 8
local MAX_RESULTS = 15

-- The side menu: group title (or false), then its pages { name, icon }; the icon
-- is a file name, or a spell id to use that spell's own.
local MENU = {
	{ false, { "General", "INV_Misc_Gear_01" } },
	{ "COMBAT", { "Procs", "Spell_Shadow_Twilight" }, { "Wrack & Channels", 1316697 },
		{ "Boss Debuffs", "Spell_Shadow_ChillTouch" } },
	{ "ON SCREEN", { "Panel", "Spell_Shadow_ShadowBolt" }, { "Pet Button", "Spell_Shadow_SummonImp" } },
	{ "RAID SERVICE", { "Summons", "Spell_Shadow_Teleport" }, { "Soulstone", "Spell_Shadow_SoulGem" },
		{ "Healthstones", "INV_Stone_04" }, { "Soul Shards", "INV_Misc_Gem_Amethyst_02" } },
	{ "SETUP", { "Profiles", "INV_Misc_Book_09" } },
}

local function IconTexture(icon)
	return type(icon) == "number" and ns.SpellIcon(icon) or "Interface\\Icons\\" .. icon
end

local win, side, current, results, searchBox
local pages, menuRows, controls, index = {}, {}, {}, {}

local function Get(path) return function() return ns.Get(path) end end
local function Put(path) return function(v) ns.Set(path, v) end end

-- Every control refreshes with the settings; with a label it's searchable too.
local function Track(c, body, label)
	controls[#controls + 1] = c
	if body and label then
		index[#index + 1] = { label = label, page = body.page, section = body.section, control = c, y = body.y }
	end
	return c
end

function ns.RefreshOptions()
	if not win then return end
	for _, c in ipairs(controls) do c:Refresh() end
	win.footRight:SetText("Profile: " .. ns.db:GetCurrentProfile())
end

--==========================================================================
--  PAGES AND FOLD-OUT SECTIONS
--==========================================================================

local function Opened() ns.db.global.optionsOpen = ns.db.global.optionsOpen or {}; return ns.db.global.optionsOpen end

local function ScrollTo(page, y)
	local maxY = max(0, page.content:GetHeight() - page.scroll:GetHeight())
	y = min(maxY, max(0, y))
	page.bar.setting = true   -- our own changes to the bar aren't a drag
	page.bar:SetShown(maxY > 1)
	page.bar:SetMinMaxValues(0, max(1, maxY))
	page.bar:SetValue(y)
	page.bar.setting = nil
	page.scroll:SetVerticalScroll(y)
end

local function ScrollArea(name)
	local scroll = CreateFrame("ScrollFrame", nil, win)
	scroll:SetPoint("TOPLEFT", SIDE_W + MARGIN, -TOP_H)
	scroll:SetPoint("BOTTOMRIGHT", -MARGIN - 8, 12)
	scroll:SetHeight(WIN_H - TOP_H - 12)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(PAGE_W, 10)
	scroll:SetScrollChild(content)
	local bar = CreateFrame("Slider", nil, scroll)
	bar:SetOrientation("VERTICAL")
	bar:SetWidth(6)
	bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 6, 0)
	bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 6, 0)
	local thumb = bar:CreateTexture(nil, "ARTWORK")
	thumb:SetSize(6, 60)
	bar:SetThumbTexture(thumb)
	UI.Paint(function(T) thumb:SetColorTexture(T.selectedEdge.r, T.selectedEdge.g, T.selectedEdge.b, 0.8) end)
	local page = { name = name, scroll = scroll, content = content, bar = bar, sections = {} }
	bar:SetScript("OnValueChanged", function(self, v) if not self.setting then scroll:SetVerticalScroll(v) end end)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta) ScrollTo(page, self:GetVerticalScroll() - delta * 46) end)
	scroll:Hide()
	return page
end

-- Stacks the sections and sizes the page; keeps the scroll where it was.
local function Flow(page)
	local y = 0
	for _, s in ipairs(page.sections) do
		local open = s:IsOpen()
		local h = HEAD_H + (open and s.body.height or 0)
		s:ClearAllPoints()
		s:SetPoint("TOPLEFT", 0, -y)
		s:SetSize(PAGE_W, h)
		s.top = y
		s.body:SetShown(open)
		s.chevron:SetRotation(open and s.turn.open or s.turn.folded)
		s.rule:SetShown(open)
		y = y + h + GAP
	end
	page.content:SetHeight(max(1, y))
	ScrollTo(page, page.scroll:GetVerticalScroll() or 0)
end

-- o = { switch = path (the section's on/off), note = text or function (the
-- summary beside the title), open = unfolded until you fold it }.
-- Returns the body; the row helpers below fill it from the top (body.y).
local function Section(page, title, o)
	o = o or {}
	local s = CreateFrame("Frame", nil, page.content)
	local id = page.name .. "/" .. title
	function s:IsOpen()
		local v = Opened()[id]
		if v == nil then return o.open or false end
		return v
	end
	function s:SetOpen(on) Opened()[id] = on and true or false; Flow(page) end

	local fill, border = s:CreateTexture(nil, "BACKGROUND"), UI.Border(s)
	fill:SetAllPoints()
	local head = CreateFrame("Button", nil, s)
	head:SetPoint("TOPLEFT")
	head:SetPoint("TOPRIGHT")
	head:SetHeight(HEAD_H)
	local glow = head:CreateTexture(nil, "HIGHLIGHT")
	glow:SetAllPoints()
	glow:SetColorTexture(1, 1, 1, 0.04)
	head:SetScript("OnClick", function() UI.Click(); s:SetOpen(not s:IsOpen()) end)
	-- NaowhForever's chevron points right, the game's own arrow down.
	local naowh
	s.chevron, naowh = UI.Icon(head, "chevron", 12)
	s.chevron:SetPoint("LEFT", 12, 0)
	s.turn = naowh and { folded = 0, open = -math.pi / 2 } or { folded = math.pi / 2, open = 0 }
	local text = UI.Text(head, 14, "fg", true, "LEFT")
	text:SetPoint("LEFT", 34, 0)
	text:SetText(title)
	local after = text
	if o.switch then
		local sw = UI.Switch(head, Get(o.switch), Put(o.switch))
		sw:SetPoint("LEFT", text, "RIGHT", 12, 0)
		after = sw
		s.switch = sw
	end
	local note = UI.Text(head, 11, "muted", false, "LEFT")
	note:SetPoint("LEFT", after, "RIGHT", 12, 0)
	note:SetPoint("RIGHT", -12, 0)
	note:SetWordWrap(false)
	s.rule = s:CreateTexture(nil, "ARTWORK")
	s.rule:SetPoint("TOPLEFT", 1, -HEAD_H)
	s.rule:SetPoint("TOPRIGHT", -1, -HEAD_H)
	UI.Paint(function(T)
		fill:SetColorTexture(T.fg.r, T.fg.g, T.fg.b, 0.035)
		border:SetColor(T.line.r, T.line.g, T.line.b, 1)
		border.Fit()
		s.rule:SetColorTexture(T.line.r, T.line.g, T.line.b, 0.6)
		s.rule:SetHeight(UI.Px(s))
	end)

	local body = CreateFrame("Frame", nil, s)
	body:SetPoint("TOPLEFT", 0, -HEAD_H)
	body:SetSize(PAGE_W, 10)
	body.y, body.height = -UI.CARD_PAD, 10
	body.page, body.section = page, s
	s.body, s.title, s.head = body, title, head
	-- The header keeps up with its settings: the switch, the summary, and a
	-- dimmed body while the whole section is switched off.
	Track({ Refresh = function()
		if s.switch then s.switch:Refresh() end
		note:SetText(type(o.note) == "function" and o.note() or o.note or "")
		body:SetAlpha(o.switch and not ns.Get(o.switch) and 0.45 or 1)
	end })
	if o.switch then index[#index + 1] = { label = title .. " on / off", page = page, section = s, control = head } end
	page.sections[#page.sections + 1] = s
	return body
end

-- subtitle: what the page is for. action = { text, onClick, tip }: its button in the title row.
local function NewPage(name, subtitle, action)
	local page = ScrollArea(name)
	page.subtitle = subtitle
	if action then
		page.button = UI.Button(win, action[1], 120, 26, action[2], false, action[3])
		page.button:Hide()
	end
	function page:Section(title, o) return Section(self, title, o) end
	function page:Done()
		for _, s in ipairs(self.sections) do
			s.body.height = -s.body.y + UI.CARD_PAD - 4
			s.body:SetHeight(s.body.height)
		end
		Flow(self)
	end
	pages[name] = page
	return page
end

--==========================================================================
--  ROWS INSIDE A SECTION
--==========================================================================

-- Label on the left, control at LABEL_W.
local function Row(body, label, control)
	UI.FieldLabel(body, label, UI.CARD_PAD + 4, body.y - 6, 12, "fg")
	control:SetPoint("TOPLEFT", UI.CARD_PAD + LABEL_W, body.y)
	Track(control, body, label)
	body.y = body.y - ROW
	return control
end

local function TextRow(body, label, path, width, numeric)
	local box = UI.Field(body, width or 260, 26, function(b, text) ns.Set(path, text); b:Refresh() end, Get(path))
	if numeric then box:SetNumeric(true) end
	return Row(body, label, box)
end

local function ChoiceRow(body, label, path, list, width)
	return Row(body, label, UI.Dropdown(body, width or 220, 26, list, Get(path), Put(path)))
end

-- Tick boxes in columns: { { text, path } or { text, get, set, icon }, ... }.
local function Toggles(body, items, cols)
	cols = cols or 1
	local top = body.y
	for i, it in ipairs(items) do
		local get, set = it[2], it[3]
		if type(get) == "string" then get, set = Get(it[2]), Put(it[2]) end
		local col, line = (i - 1) % cols, floor((i - 1) / cols)
		body.y = top - line * TOGGLE_ROW
		local t = UI.Toggle(body, it[1], get, set, (cols == 1 and PAGE_W - UI.CARD_PAD * 2 or COL_W) - 10, it[4])
		t:SetPoint("TOPLEFT", UI.CARD_PAD + 4 + col * COL_W, body.y)
		Track(t, body, it[1])
	end
	body.y = top - ceil(#items / cols) * TOGGLE_ROW - 4
end

-- Grey help text; wraps, with its height worked out from its length.
local function Note(body, text)
	local fs = UI.FieldLabel(body, text, UI.CARD_PAD + 4, body.y - 2)
	local w = PAGE_W - UI.CARD_PAD * 2 - 8
	fs:SetWidth(w)
	fs:SetWordWrap(true)
	body.y = body.y - ceil(#text * 5.9 / w) * 14 - 6
end

local function Buttons(body, specs, width)
	UI.ButtonRow(body, UI.CARD_PAD + 4, body.y, width or 440, 24, specs)
	for _, s in ipairs(specs) do index[#index + 1] = { label = s[1], page = body.page, section = body.section, control = nil, y = body.y } end
	body.y = body.y - 34
end

--==========================================================================
--  THE PAGES
--==========================================================================

local ANNOUNCE = { { "AUTO", "Group (raid, else party)" }, { "RAID", "Raid (party if no raid)" }, { "PARTY", "Party" },
	{ "SAY", "Say" }, { "NONE", "Off" } }
local SCALES = { { 0.8, "80%" }, { 0.9, "90%" }, { 1, "100%" }, { 1.1, "110%" }, { 1.25, "125%" } }
local SIZES = { { 28, "28 px" }, { 32, "32 px" }, { 36, "36 px" }, { 40, "40 px" }, { 48, "48 px" } }
local SPACING = {}
for _, px in ipairs({ 0, 1, 2, 3, 4, 5, 6, 8, 10, 12, 15 }) do SPACING[#SPACING + 1] = { px, px == 0 and "None" or px .. " px" } end

local SIDES = { { "off", "Its own place" }, { "right", "Right of the panel" }, { "left", "Left of the panel" }, { "below", "Below the panel" }, { "above", "Above the panel" } }

local function NameOf(list, value)
	for _, o in ipairs(list) do if o[1] == value then return o[2] end end
	return tostring(value or "")
end

local function BuildGeneral()
	local p = NewPage("General", "Where Lock Forever talks and how its frames look.")
	local c = p:Section("Announcements", { open = true, note = function() return NameOf(ANNOUNCE, ns.Get("announce")) end })
	ChoiceRow(c, "Announce in", "announce", ANNOUNCE)
	Toggles(c, { { "Whisper the player too (with the whispers from Summons and Soulstone)", "whisperTarget" } })
	Note(c, "For soulstones and summons. Say only works from a click outside instances; otherwise it falls back to the group.")

	c = p:Section("Frames", { open = true, note = "font, size and position" })
	ChoiceRow(c, "Font", "font", UI.FontList)
	ChoiceRow(c, "Scale", "scale", SCALES, 120)
	Buttons(c, {
		{ "Reset positions", function() ns.ResetPositions() end, false, "Put the panel, proc bar, pet button and queue back." },
	}, 150)
	Note(c, "Move frames (top right) puts a box over each of them that you can drag. Shift + drag moves the panel and the pet button any time.")

	c = p:Section("Small things", { open = true, note = "minimap and game menu buttons, sounds, login message" })
	Toggles(c, {
		{ "Minimap button", function() return not ns.db.profile.minimap.hide end,
			function(v) ns.db.profile.minimap.hide = not v; ns.Apply() end },
		{ "Button in the game menu (Esc)", "gameMenu" },
		{ "Click sounds", "clickSound" },
		{ "Message in chat on login", "loginMessage" },
	}, 2)
	p:Done()
end

local OFFSETS = { { -40, "-40" }, { -20, "-20" }, { -10, "-10" }, { 0, "0" }, { 10, "+10" }, { 20, "+20" }, { 40, "+40" }, { 80, "+80" } }
local KINDS = { { "trinket", "Trinkets" }, { "enchant", "Enchants" }, { "weapon", "Weapons, rings and armor" }, { "set", "Set bonuses" },
	{ "talent", "Talents" }, { "racial", "Racials" }, { "consumable", "Potions" }, { "defense", "Defensive" },
	{ "external", "From other players and bosses" } }

local function ProcOn(def)
	local v = ns.db.profile.procs.tracked[def.key]
	if v == nil then return def.default and true or false end
	return v
end

local function BuildProcs()
	local p = NewPage("Procs", "Procs and on-use buffs as icons with a timer, just above the Cooldown Manager.",
		{ "Preview", function() ns.ToggleProcPreview() end, "Show the procs your gear can give, dimmed (also /plock procs). Click again to stop." })
	local c = p:Section("Proc bar", { switch = "procs.enabled", open = true, note = "size and place" })
	Toggles(c, { { "Sit above the Cooldown Manager (dragging it detaches)", "procs.attach" } })
	ChoiceRow(c, "Icon size", "procs.size", SIZES, 120)
	ChoiceRow(c, "Space between icons", "procs.gap", SPACING, 120)
	ChoiceRow(c, "Move up / down", "procs.y", OFFSETS, 120)
	ChoiceRow(c, "Move left / right", "procs.x", OFFSETS, 120)
	Note(c, "An icon only shows while its buff is on you. Gear procs show in the preview while you wear the item.")
	for _, k in ipairs(KINDS) do
		local defs, items = {}, {}
		for _, def in ipairs(ns.PROC_DEFS) do
			if def.kind == k[1] then
				defs[#defs + 1] = def
				items[#items + 1] = { def.label, function() return ProcOn(def) end,
					function(v) ns.db.profile.procs.tracked[def.key] = v; ns.Apply() end, ns.SpellIcon(def.ids[1]) }
			end
		end
		if #defs > 0 then
			c = p:Section(k[2], { note = function()
				local n = 0
				for _, def in ipairs(defs) do if ProcOn(def) then n = n + 1 end end
				return n .. " of " .. #defs .. " on"
			end })
			Toggles(c, items, 2)
			if #defs > 4 then
				local function All(on)
					return function()
						for _, def in ipairs(defs) do ns.db.profile.procs.tracked[def.key] = on end
						ns.Apply()
					end
				end
				c.y = c.y - 4
				Buttons(c, { { "All on", All(true) }, { "All off", All(false) } }, 180)
			end
		end
	end
	c = p:Section("Your own", { note = function()
		local t = ns.Get("procs.custom") or ""
		return t ~= "" and t or "add any buff by spell id"
	end })
	TextRow(c, "Extra buffs", "procs.custom", 340)
	Note(c, "Spell ids, comma separated, e.g. 23271. /plock auras lists your buffs with their ids. Names only work for spells you know.")
	p:Done()
end

local GAPS = { { 1.0, "1.0 sec" }, { 1.5, "1.5 sec (an instant spell)" }, { 2.0, "2.0 sec" }, { 2.5, "2.5 sec" }, { 3.0, "3.0 sec" } }
local WIDTHS = { { 200, "200 px" }, { 260, "260 px" }, { 320, "320 px" }, { 400, "400 px" } }
local HEIGHTS = { { 10, "10 px" }, { 14, "14 px" }, { 18, "18 px" }, { 24, "24 px" } }

local function BuildWrack()
	local p = NewPage("Wrack & Channels", "When to stop channeling Wrack, and tick marks on your cast bar.",
		{ "Test the bar", function() ns.WrackTest() end, "A sample Wrack with all three DoTs (also /plock wrack)." })
	local c = p:Section("Wrack bar", { switch = "wrack.enabled", open = true, note = "green = stop now, no DoT tick lost" })
	Toggles(c, { { "Show it in the cast bar (EllesmereUI's or Blizzard's)", "wrack.inBar" } })
	ChoiceRow(c, "Height on its own spot", "wrack.height", HEIGHTS, 120)
	ChoiceRow(c, "Width on its own spot", "wrack.width", WIDTHS, 120)
	Note(c, "Off: a bar of its own that you place with Move frames.")
	Note(c, "While you channel Wrack, your DoTs tick an extra time halfway between their usual ticks. Green blocks: stop there, cast, Wrack again, no extra tick lost. The whole bar is green while it's safe.")
	Note(c, "Red line: now. White lines: Wrack's own ticks. The number is the time left.")
	c = p:Section("When it's safe to stop", { note = function() return "for a cast of " .. NameOf(GAPS, ns.Get("wrack.gap")) end })
	ChoiceRow(c, "Your next cast takes", "wrack.gap", GAPS, 220)
	Toggles(c, { { "Hold for Corruption", "wrack.gapDots.corruption" },
		{ "Hold for Bane of Agony", "wrack.gapDots.agony" },
		{ "Hold for Siphon Life", "wrack.gapDots.siphon" } }, 2)
	Note(c, "Untick a DoT to go green over its extra ticks: you get to stop more often, and lose those ticks. DoTs are timed from your casts; in combat a resisted or dispelled DoT still counts.")

	c = p:Section("Tick marks on the cast bar", { switch = "ticks.enabled", note = "all your channels" })
	Toggles(c, { { "Also on EllesmereUI's Resource Bars cast bar", "ticks.onEllesmere" } })
	Note(c, "Drain Life, Drain Soul, Drain Mana, Hellfire, Rain of Fire, Health Funnel and Wrack. EllesmereUI's Resource Bars cast bar marks these itself (its Tick Marks setting), so leave that box off unless you turned its own marks off.")
	p:Done()
end

local WHEN = { { "boss", "Bosses (level ??)" }, { "elite", "Bosses and elites" }, { "any", "Any enemy" } }

local WARN = { { 0, "Only when it's gone" }, { 5, "5 sec left" }, { 10, "10 sec left" }, { 15, "15 sec left" }, { 20, "20 sec left" },
	{ 30, "30 sec left" }, { 45, "45 sec left" }, { 60, "60 sec left" } }

local function BuildDebuffs()
	local p = NewPage("Boss Debuffs", "Curses, Faerie Fire and Dust Cloud on the boss you target.",
		{ "Check target", function() ns.DebuffReport() end, "Say which of them your target has (also /plock debuffs)." })
	local c = p:Section("Boss debuffs", { switch = "debuffs.enabled", open = true, note = function() return NameOf(WHEN, ns.Get("debuffs.when")) end })
	ChoiceRow(c, "Show on", "debuffs.when", WHEN, 200)
	ChoiceRow(c, "Icon size", "debuffs.size", SIZES, 120)
	ChoiceRow(c, "Space between icons", "debuffs.gap", SPACING, 120)
	Toggles(c, { { "Only show the ones that are missing or running out", "debuffs.onlyMissing" },
		{ "But always show Faerie Fire, with its time left", "debuffs.ffTimer" } })
	Note(c, "Bright with a red edge when it's not on the target, dim and green with the time left while it is. Anyone's counts.")
	c = p:Section("Pop up again before it runs out", { open = true, note = "orange edge, with the seconds left" })
	ChoiceRow(c, "Curse of the Elements", "debuffs.warn.coe", WARN, 220)
	ChoiceRow(c, "Curse of Recklessness", "debuffs.warn.cor", WARN, 220)
	ChoiceRow(c, "Faerie Fire", "debuffs.warn.ff", WARN, 220)
	Note(c, "Faerie Fire only lasts 40 seconds, so with 30 seconds it's bright most of the time. The curses last 5 minutes (Elements) and 2 minutes (Recklessness).")
	c = p:Section("Which ones", { open = true })
	Toggles(c, { { "Curse of the Elements", "debuffs.track.coe" },
		{ "Curse of Recklessness", "debuffs.track.cor" },
		{ "Faerie Fire (druid)", "debuffs.track.ff" },
		{ "Dust Cloud (hunter's tallstrider)", "debuffs.track.dust" } }, 2)
	Note(c, "Dust Cloud lowers armor as much as Faerie Fire. It only shows while it's on the target, never as missing.")
	p:Done()
end

local function BuildStats()
	local p = NewPage("Panel", "Your stones, shards, demons and stats. Hover it for details, right-click it for these settings.")
	local c = p:Section("Panel", { switch = "stats.enabled", open = true })
	ChoiceRow(c, "Style", "stats.style", { { "strip", "Slim strip" }, { "big", "Big numbers" } })
	ChoiceRow(c, "Space between icons", "stats.iconGap", SPACING, 120)
	Toggles(c, { { "Click the panel to open the summon menu", "stats.clickMenu" },
		{ "Show spell damage against undead (oil, Undead Cleansing gloves, Rune of the Dawn)", "stats.undead" } })
	c = p:Section("Stats and stone icons", { open = true, note = function()
		local n = 0
		for _, def in ipairs(ns.STAT_DEFS) do if ns.Get("stats.show." .. def.key) then n = n + 1 end end
		return n .. " of " .. #ns.STAT_DEFS .. " shown"
	end })
	local items = {}
	for _, def in ipairs(ns.STAT_DEFS) do items[#items + 1] = { def.label, "stats.show." .. def.key, nil, "Interface\\Icons\\" .. def.icon } end
	Toggles(c, items, 2)
	Note(c, "The stones are the first icons. Click: make one, click again: use it (heal, soulstone your target, or put it on your weapon). Green edge: it's in your bags. A number: it's in use, time left.")
	Note(c, "Hit includes Suppression (all spells on Forever); its rank is in the tooltip.")
	local naowh, micro = ns.HasNaowhBar(), ns.HasMicroMenu()
	if naowh or micro then
		c = p:Section("Other bars", { open = true, note = "same look, and attached to the panel" })
		if naowh then ChoiceRow(c, "Naowh Forever's top bar", "bars.naowh", SIDES) end
		if micro then ChoiceRow(c, "Micro menu", "bars.micro", SIDES) end
		ChoiceRow(c, "Space between the bars", "bars.gap", SPACING, 120)
		local looks = {}
		if naowh then looks[#looks + 1] = { "Naowh Forever's top bar in the panel's look", "bars.naowhLook" } end
		if micro then looks[#looks + 1] = { "Micro menu in the panel's look and height", "bars.microLook" } end
		Toggles(c, looks)
		Note(c, "An attached bar moves with the panel. To move it on its own again, pick \"Its own place\".")
	end
	p:Done()
end

local function BuildPets()
	local p = NewPage("Pet Button", "One button for all your demons.")
	local c = p:Section("Pet button", { switch = "pets.enabled", open = true })
	Toggles(c, { { "In the panel, after the stones", "pets.docked" } })
	ChoiceRow(c, "Icon size", "pets.size", SIZES, 120)
	ChoiceRow(c, "Space between the demons", "pets.gap", SPACING, 120)
	Note(c, "In the panel the size and space are only for the demons you see when you hover it.")
	Note(c, "Hover it for all your demons. Click: your last demon. Shift-click a demon: Fel Domination first. Right-click: Demonic Sacrifice (or dismiss).")
	p:Done()
end

local function BuildSummons()
	local p = NewPage("Summons", "A queue filled from chat. In the queue: left-click targets, right-click summons.",
		{ "Open the queue", function() ns.ToggleQueue() end, "Show or hide the summon queue (also /plock summon)." })
	local c = p:Section("Summon queue", { switch = "summon.enabled", open = true, note = function() return ns.Get("summon.keywords") end })
	TextRow(c, "Keywords, comma separated", "summon.keywords", 300)
	TextRow(c, "Remove summoned after (sec)", "summon.doneAfter", 80, true)
	Toggles(c, { { "Open the queue when someone asks", "summon.autoOpen" },
		{ "Only people in my group", "summon.groupOnly" }, { "Whole message must be the keyword", "summon.exact" } }, 2)
	Note(c, "A keyword counts anywhere in a message, as a whole word. With a minus in front (-123) it leaves the queue.")
	local listen, names = {}, {}
	for _, ch in ipairs({ { "SAY", "Say" }, { "YELL", "Yell" }, { "PARTY", "Party" }, { "RAID", "Raid" },
		{ "WHISPER", "Whisper" }, { "GUILD", "Guild" } }) do
		listen[#listen + 1] = { ch[2], "summon.listen." .. ch[1] }
		names[#names + 1] = ch
	end
	c = p:Section("Chats it listens to", { open = true, note = function()
		local on = {}
		for _, ch in ipairs(names) do if ns.Get("summon.listen." .. ch[1]) then on[#on + 1] = ch[2] end end
		return #on > 0 and table.concat(on, ", ") or "none"
	end })
	Toggles(c, listen, 2)
	c = p:Section("Messages", { note = function() return ns.Get("summon.msg") end })
	TextRow(c, "Announce", "summon.msg", 380)
	TextRow(c, "Whisper", "summon.whisper", 380)
	Note(c, "%t = player, %z = zone. Leave the whisper empty to not whisper.")
	c = p:Section("Summon menu", { note = "your whole group, click to summon" })
	Buttons(c, { { "Open the menu", function() ns.ToggleSummonMenu() end, false, "Also: click the panel, or /plock menu." } }, 150)
	p:Done()
end

local function BuildSoulstone()
	local p = NewPage("Soulstone", "Says who you stoned, keeps the 30 minute timer and notices when they die.")
	local c = p:Section("Announce soulstones", { switch = "soulstone.enabled", open = true, note = function() return ns.Get("soulstone.msg") end })
	TextRow(c, "Announce", "soulstone.msg", 380)
	TextRow(c, "Whisper", "soulstone.whisper", 380)
	Note(c, "%t = player. Leave the whisper empty to not whisper.")
	Toggles(c, { { "Tell me when the stoned player dies (stone spent)", "soulstone.died" } })
	p:Done()
end

local function BuildHealthstones()
	local p = NewPage("Healthstones", "Hand out healthstones quicker.")
	local c = p:Section("Give Healthstone button", { switch = "trade.healthstone", open = true, note = "under the trade window" })
	Note(c, "It puts your best healthstone in a free trade slot. You still press Trade.")
	p:Done()
end

local function BuildShards()
	local p = NewPage("Soul Shards", "Deletes the extra shards as you move.")
	local c = p:Section("Delete extra Soul Shards", { switch = "shards.enabled", open = true,
		note = function() return "keeps " .. tostring(ns.Get("shards.keep")) end })
	TextRow(c, "Shards to keep", "shards.keep", 80, true)
	Toggles(c, { { "Never from a soul bag", "shards.keepSoulBag" },
		{ "On any key (not just movement keys)", "shards.anyKey" },
		{ "Also in combat", "shards.inCombat" } }, 2)
	Note(c, "The game only allows one delete per key press, so each movement key press removes one extra shard. Never while the cursor holds an item or a mailbox, bank, vendor, trade or auction window is open.")
	p:Done()
end

local otherProfile   -- picked in the "Other profile" dropdown
local function ProfileList(skipCurrent)
	return function()
		local list, cur = {}, ns.db:GetCurrentProfile()
		for _, name in ipairs(ns.db:GetProfiles()) do
			if not (skipCurrent and name == cur) then list[#list + 1] = { name, name } end
		end
		return list
	end
end

local function BuildProfiles()
	local p = NewPage("Profiles", "Whole setups to switch between, e.g. Raid, Dungeon, Solo. Settings save to the current one.")
	local c = p:Section("Current profile", { open = true, note = function() return ns.db:GetCurrentProfile() end })
	Row(c, "Use", UI.Dropdown(c, 220, 26, ProfileList(false),
		function() return ns.db:GetCurrentProfile() end, function(v) ns.db:SetProfile(v) end))
	local newName = UI.Field(c, 220, 26, function() end)
	Row(c, "New profile", newName)
	local create = UI.Button(c, "Create", 80, 26, function()
		local name = ns.Trim(newName:GetText())
		if name ~= "" then ns.db:SetProfile(name); newName:SetText(""); ns.Print("Profile created: " .. name) end
	end, true, "Creates the profile with default settings and switches to it.")
	create:SetPoint("LEFT", newName, "RIGHT", 8, 0)
	Buttons(c, { { "Reset current", function(btn)
		UI.Arm(btn, "Sure?", "Reset current", function() ns.db:ResetProfile() end)
	end, false, "Put the current profile back to defaults (click twice)." } }, 150)
	c = p:Section("Copy or delete another", {})
	Row(c, "Other profile", UI.Dropdown(c, 220, 26, ProfileList(true),
		function() return otherProfile end, function(v) otherProfile = v end))
	Buttons(c, {
		{ "Copy into current", function()
			if otherProfile then ns.db:CopyProfile(otherProfile); ns.Print("Copied " .. otherProfile .. " into " .. ns.db:GetCurrentProfile() .. ".") end
		end, false, "Overwrite the current profile with the other profile's settings." },
		{ "Delete other", function(btn)
			if otherProfile then UI.Arm(btn, "Sure?", "Delete other", function()
				ns.db:DeleteProfile(otherProfile); ns.Print("Deleted profile " .. otherProfile .. "."); otherProfile = nil; ns.RefreshOptions()
			end) end
		end, false, "Delete the profile picked above (click twice)." },
	}, 320)
	p:Done()
end

--==========================================================================
--  THE WINDOW: SIDE MENU, TITLE ROW, SEARCH
--==========================================================================

local function PaintMenu()
	for name, row in pairs(menuRows) do
		local T, on = UI.Theme(), name == current and not results.showing
		row.mark:SetShown(on)
		row.fill:SetColorTexture(T.accent.r, T.accent.g, T.accent.b, on and 0.14 or 0)
		UI.SetRGB(row.label, on and T.fg or T.muted)
		row.icon:SetAlpha(on and 1 or 0.7)
	end
end

local function Title(text, sub, icon)
	win.title:SetText(text)
	win.subtitle:SetText(sub or "")
	win.titleIcon:SetTexture(IconTexture(icon))
end

local function Select(name)
	current = pages[name] and name or "General"
	results.showing = false
	results.page.scroll:Hide()
	for n, page in pairs(pages) do
		page.scroll:SetShown(n == current)
		if page.button then page.button:SetShown(n == current) end
	end
	Title(current, pages[current].subtitle, menuRows[current].iconName)
	PaintMenu()
	UI.RepaintAll()
	ns.RefreshOptions()
	Flow(pages[current])
	ScrollTo(pages[current], 0)
end

-- Shows where a search result is: its page, unfolded, scrolled to and lit up.
local flash
local function GoTo(e)
	searchBox:SetText("")
	searchBox:ClearFocus()
	Select(e.page.name)
	if not e.section:IsOpen() then e.section:SetOpen(true) end
	ScrollTo(e.page, e.section.top + (e.y and -e.y or 0) - 40)
	flash = flash or win:CreateTexture(nil, "OVERLAY")
	local T = UI.Theme()
	flash:SetParent(e.section.body)
	flash:SetColorTexture(T.accent.r, T.accent.g, T.accent.b, 0.22)
	flash:ClearAllPoints()
	if e.y then
		flash:SetPoint("TOPLEFT", e.section.body, "TOPLEFT", 2, e.y + 3)
		flash:SetSize(PAGE_W - 4, 28)
	else
		flash:SetAllPoints(e.section.head)
	end
	flash:Show()
	local mine = {}
	flash.token = mine
	C_Timer.After(1.6, function() if flash.token == mine then flash:Hide() end end)
end

-- Entries whose label, section and page hold every word typed; label hits first.
local function Search(text)
	local words, first, rest = {}, {}, {}
	for w in text:lower():gmatch("%S+") do words[#words + 1] = w end
	if #words == 0 then return first end
	for _, e in ipairs(index) do
		local label = e.label:lower()
		local all = label .. " " .. e.section.title:lower() .. " " .. e.page.name:lower()
		local hit, inLabel = true, true
		for _, w in ipairs(words) do
			if not all:find(w, 1, true) then hit = false break end
			if not label:find(w, 1, true) then inLabel = false end
		end
		if hit then local t = inLabel and first or rest; t[#t + 1] = e end
	end
	for _, e in ipairs(rest) do first[#first + 1] = e end
	return first
end
ns.SearchOptions = Search

local function ShowResults(text)
	if ns.Trim(text) == "" then
		if results.showing then Select(current) end
		return
	end
	local found = Search(text)
	results.showing = true
	for _, page in pairs(pages) do page.scroll:Hide(); if page.button then page.button:Hide() end end
	results.page.scroll:Show()
	Title("Search", #found == 0 and "Nothing found for \"" .. text .. "\"."
		or #found > MAX_RESULTS and ("The first " .. MAX_RESULTS .. " of " .. #found .. ". Type more to narrow it down.")
		or #found .. (#found == 1 and " setting" or " settings"), "INV_Misc_Spyglass_03")
	for i, row in ipairs(results.rows) do
		local e = found[i]
		row.entry = e
		row:SetShown(e ~= nil)
		if e then
			row.label:SetText(e.label)
			row.where:SetText(e.page.name .. "  >  " .. e.section.title)
		end
	end
	results.page.content:SetHeight(max(1, min(#found, MAX_RESULTS) * 34))
	ScrollTo(results.page, 0)
	PaintMenu()
end

local function BuildResults()
	results = { rows = {}, showing = false, page = ScrollArea("Search") }
	for i = 1, MAX_RESULTS do
		local row = CreateFrame("Button", nil, results.page.content)
		row:SetSize(PAGE_W, 30)
		row:SetPoint("TOPLEFT", 0, -(i - 1) * 34)
		local fill, border = row:CreateTexture(nil, "BACKGROUND"), UI.Border(row)
		fill:SetAllPoints()
		row.label = UI.Text(row, 12, "fg", true, "LEFT")
		row.label:SetPoint("LEFT", 12, 0)
		row.where = UI.Text(row, 11, "muted", false, "RIGHT")
		row.where:SetPoint("RIGHT", -12, 0)
		row.label:SetPoint("RIGHT", row.where, "LEFT", -10, 0)
		row.label:SetWordWrap(false)
		local function Rest()
			local T = UI.Theme()
			fill:SetColorTexture(T.fg.r, T.fg.g, T.fg.b, 0.035)
			border:SetColor(T.line.r, T.line.g, T.line.b, 1)
			border.Fit()
		end
		UI.Paint(Rest)
		row:SetScript("OnEnter", function()
			local T = UI.Theme()
			fill:SetColorTexture(T.fg.r, T.fg.g, T.fg.b, 0.08)
			border:SetColor(T.accent.r, T.accent.g, T.accent.b, 1)
		end)
		row:SetScript("OnLeave", Rest)
		row:SetScript("OnClick", function(self) UI.Click(); if self.entry then GoTo(self.entry) end end)
		row:Hide()
		results.rows[i] = row
	end
end

local function BuildSide()
	side = CreateFrame("Frame", nil, win)
	side:SetPoint("TOPLEFT")
	side:SetPoint("BOTTOMLEFT")
	side:SetWidth(SIDE_W)
	local bg, edge = side:CreateTexture(nil, "BACKGROUND"), side:CreateTexture(nil, "ARTWORK")
	bg:SetAllPoints()
	edge:SetPoint("TOPRIGHT")
	edge:SetPoint("BOTTOMRIGHT")
	local logo = side:CreateTexture(nil, "ARTWORK")
	logo:SetSize(30, 30)
	logo:SetPoint("TOPLEFT", 14, -14)
	logo:SetTexture(UI.ICON)
	logo:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	local name = UI.Text(side, 19, "fg", true, "LEFT")
	name:SetPoint("LEFT", logo, "RIGHT", 10, 0)
	UI.Paint(function(T)
		bg:SetColorTexture(0, 0, 0, 0.28)
		edge:SetColorTexture(T.line.r, T.line.g, T.line.b, 1)
		edge:SetWidth(UI.Px(side))
		name:SetText("|cff9482c9Lock|r Forever")
	end)

	searchBox = UI.Field(side, SIDE_W - 24, 26, function() end)
	searchBox:SetPoint("TOPLEFT", 12, -56)
	local hint = UI.Text(searchBox, 12, "muted", false, "LEFT")
	hint:SetPoint("LEFT", 8, 0)
	hint:SetText("Search settings")
	searchBox:SetScript("OnTextChanged", function(self)
		local text = self:GetText() or ""
		hint:SetShown(text == "")
		if win:IsShown() then ShowResults(text) end
	end)
	searchBox:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
	searchBox:SetScript("OnEnterPressed", function(self)
		local row = results.rows[1]
		if results.showing and row.entry then GoTo(row.entry) else self:ClearFocus() end
	end)

	local y = -94
	for _, group in ipairs(MENU) do
		if group[1] then
			UI.FieldLabel(side, group[1], 14, y - 6, 10, "accent")
			y = y - 24
		end
		for i = 2, #group do
			local page = group[i][1]
			local row = CreateFrame("Button", nil, side)
			row:SetPoint("TOPLEFT", 0, y)
			row:SetSize(SIDE_W - 1, 28)
			row.fill = row:CreateTexture(nil, "BACKGROUND")
			row.fill:SetAllPoints()
			row.mark = row:CreateTexture(nil, "ARTWORK")
			row.mark:SetPoint("TOPLEFT")
			row.mark:SetPoint("BOTTOMLEFT")
			row.mark:SetWidth(3)
			local glow = row:CreateTexture(nil, "HIGHLIGHT")
			glow:SetAllPoints()
			glow:SetColorTexture(1, 1, 1, 0.05)
			row.iconName = group[i][2]
			row.icon = row:CreateTexture(nil, "ARTWORK")
			row.icon:SetSize(16, 16)
			row.icon:SetPoint("LEFT", 14, 0)
			row.icon:SetTexture(IconTexture(row.iconName))
			row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
			row.label = UI.Text(row, 13, nil, true, "LEFT")
			row.label:SetPoint("LEFT", row.icon, "RIGHT", 9, 0)
			row.label:SetText(page)
			row:SetScript("OnClick", function() UI.Click(); searchBox:ClearFocus(); searchBox:SetText(""); Select(page) end)
			UI.Paint(function(T) row.mark:SetColorTexture(T.accent.r, T.accent.g, T.accent.b, 1) end)
			menuRows[page] = row
			y = y - 28
		end
		y = y - 6
	end
	win.footLeft = UI.Text(side, 10, "muted", false, "LEFT")
	win.footLeft:SetPoint("BOTTOMLEFT", 14, 10)
	win.footLeft:SetText("v" .. ns.Version() .. "   /plock")
	win.footRight = UI.Text(side, 10, "muted", false, "LEFT")
	win.footRight:SetPoint("BOTTOMLEFT", 14, 24)
end

-- The title row: icon, page name, what it's for; Move frames and x on the right.
local function BuildTitle()
	win.titleIcon = win:CreateTexture(nil, "ARTWORK")
	win.titleIcon:SetSize(28, 28)
	win.titleIcon:SetPoint("TOPLEFT", SIDE_W + MARGIN, -16)
	win.titleIcon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	win.title = UI.Text(win, 20, "fg", true, "LEFT")
	win.title:SetPoint("LEFT", win.titleIcon, "RIGHT", 10, 0)
	win.subtitle = UI.Text(win, 12, "muted", false, "LEFT")
	win.subtitle:SetPoint("TOPLEFT", win.titleIcon, "BOTTOMLEFT", 0, -8)
	win.subtitle:SetPoint("RIGHT", win, "RIGHT", -MARGIN, 0)
	win.subtitle:SetWordWrap(false)
	local close = UI.Button(win, "x", 26, 26, function() win:Hide() end)
	close:SetPoint("TOPRIGHT", -MARGIN + 4, -16)
	local move = UI.Button(win, "Move frames", 110, 26, function() ns.MoveFrames(not ns.Get("unlocked")) end, false,
		"Show every frame so you can drag it into place. These settings close meanwhile and come back when you click Done (also /plock unlock and lock).")
	move:SetPoint("RIGHT", close, "LEFT", -8, 0)
	Track({ Refresh = function()
		local on = ns.Get("unlocked") and true or false
		move.primary = on
		move:SetText(on and "Lock frames" or "Move frames")
		move:GetScript("OnLeave")(move)
	end })
	for _, page in pairs(pages) do
		if page.button then page.button:SetPoint("RIGHT", move, "LEFT", -8, 0) end
	end
end

function ns.BuildOptions()
	if win then return end
	win = UI.Panel("LockForeverOptions", WIN_W, WIN_H, {
		getPos = function() return ns.db.global.optionsPos end,
		setPos = function(p) ns.db.global.optionsPos = p end,
		place = function(f) f:SetPoint("CENTER") end,
		unlocked = function() return true end, escClose = true,
	})
	win:SetFrameStrata("DIALOG")
	BuildResults()
	BuildGeneral(); BuildProcs(); BuildWrack(); BuildDebuffs(); BuildStats(); BuildPets()
	BuildSummons(); BuildSoulstone(); BuildHealthstones(); BuildShards(); BuildProfiles()
	BuildTitle()
	BuildSide()
	ns.optionControls, ns.optionPages = controls, pages
	win:SetScript("OnShow", function() Select(current or "General") end)
end

-- Move mode on or off. The settings window is in the way of the frames, so it goes
-- while you move them and comes back after.
local reopen
function ns.MoveFrames(on)
	if on and win and win:IsShown() then reopen = true; win:Hide() end
	ns.Set("unlocked", on and true or false)
	if not on and reopen then reopen = nil; ns.OpenOptions() end
end

function ns.OpenOptions(page)
	ns.BuildOptions()
	if page then current = page end
	if win:IsShown() then Select(current) else win:Show() end
end

function ns.ToggleOptions()
	ns.BuildOptions()
	if win:IsShown() then win:Hide() else win:Show() end
end

--==========================================================================
--  GAME MENU (Esc): a Lock Forever button right below Options
--==========================================================================
-- The menu lays its buttons out by layoutIndex, and addons squeeze theirs in between.
-- Ours goes halfway between Options and whatever comes next, and does so once more
-- when the other addons have placed theirs, so it ends up above them.
local gameMenu = ns.Module("gameMenu")
local menuButton

local function PlaceMenuButton(menu)
	local b = menuButton
	if not (b and b.layoutIndex and b:IsShown()) then return end
	local options, nextOne
	for _, child in ipairs({ menu:GetChildren() }) do
		if child ~= b and child.layoutIndex and child:IsShown() and child.GetText and child:GetText() == GAMEMENU_OPTIONS then options = child end
	end
	if not options then return end
	for _, child in ipairs({ menu:GetChildren() }) do
		local i = child ~= b and child:IsShown() and child.layoutIndex
		if i and i > options.layoutIndex and (not nextOne or i < nextOne.layoutIndex) then nextOne = child end
	end
	b.layoutIndex = options.layoutIndex + (nextOne and (nextOne.layoutIndex - options.layoutIndex) or 1) / 2
	b.topPadding = 20
	-- another addon's button (squeezed in, so no whole number) joins ours in one group
	if nextOne and nextOne.layoutIndex % 1 ~= 0 then nextOne.topPadding = nil end
	menu:MarkDirty()
end

function gameMenu:Enable()
	if not (GameMenuFrame and GameMenuFrame.InitButtons and MainMenuFrameMixin and MainMenuFrameMixin.AddButton) then return end
	hooksecurefunc(GameMenuFrame, "InitButtons", function(menu)
		menuButton = nil
		if not ns.Get("gameMenu") then return end
		menuButton = MainMenuFrameMixin.AddButton(menu, "|cff9482c9Lock|r Forever", function()
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
			HideUIPanel(GameMenuFrame)
			ns.OpenOptions()
		end)
		PlaceMenuButton(menu)
		C_Timer.After(0, function() PlaceMenuButton(menu) end)
	end)
end
