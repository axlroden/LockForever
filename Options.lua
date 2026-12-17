-- Pytte Lock - settings in its own popup window (not Blizzard's Options), with
-- tabs for General (announcements, frames, profiles), Stats, Summons,
-- Soulstone, Procs and Channels. Open it with the gear buttons, the minimap icon or /plock.
local _, ns = ...
local UI = ns.UI

local WIN_W, WIN_H = 680, 640
local LABEL_W, COL_W, ROW, TOGGLE_ROW = 190, 290, 34, 24
local TAB_Y = -UI.HEADER - 8
local CONTENT_TOP = TAB_Y - 28 - 8
local PAGE_ORDER = { "General", "Stats", "Summons", "Soulstone", "Procs", "Channels", "Debuffs" }
local win, current
local pages, tabs, controls = {}, {}, {}

local function Get(path) return function() return ns.Get(path) end end
local function Put(path) return function(v) ns.Set(path, v) end end
local function Track(c) controls[#controls + 1] = c; return c end

function ns.RefreshOptions()
	if not win then return end
	for _, c in ipairs(controls) do c:Refresh() end
	win.footRight:SetText("Profile: " .. ns.db:GetCurrentProfile())
end

-- A scrollable page inside the window; sections are cards stacked down it.
local function NewPage(name, subtitle)
	local scroll = CreateFrame("ScrollFrame", nil, win)
	scroll:SetPoint("TOPLEFT", 0, CONTENT_TOP)
	scroll:SetPoint("BOTTOMRIGHT", 0, UI.FOOTER + 6)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(WIN_W - 4, 10)
	scroll:SetScrollChild(content)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local maxY = math.max(0, content:GetHeight() - self:GetHeight())
		self:SetVerticalScroll(math.min(maxY, math.max(0, self:GetVerticalScroll() - delta * 40)))
	end)
	scroll:Hide()
	UI.FieldLabel(content, subtitle, UI.PAD + 2, -2)

	local page = { name = name, scroll = scroll, content = content, last = -22 }
	function page:Section(title, note)
		local card = UI.Card(content, title, self.last, 40)
		card.y = -UI.CARD_TITLE
		if note then card.note:SetText(note) end
		self.last = card
		return card
	end
	function page:Done()
		local h = 22
		for _, card in ipairs({ content:GetChildren() }) do
			if card.y then card:SetHeight(-card.y + UI.CARD_PAD); h = h + card:GetHeight() + UI.CARD_GAP end
		end
		content:SetHeight(h + 16)
	end
	pages[name] = page
	return page
end

-- Rows inside a card: label on the left, control at LABEL_W.
local function Row(card, label, control, height)
	UI.FieldLabel(card, label, UI.CARD_PAD, card.y - 6, 12, "fg")
	control:SetPoint("TOPLEFT", UI.CARD_PAD + LABEL_W, card.y)
	card.y = card.y - (height or ROW)
	return Track(control)
end

local function TextRow(card, label, path, width, numeric)
	local box = UI.Field(card, width or 260, 26, function(b, text) ns.Set(path, text); b:Refresh() end, Get(path))
	if numeric then box:SetNumeric(true) end
	return Row(card, label, box)
end

local function ChoiceRow(card, label, path, list, width)
	return Row(card, label, UI.Dropdown(card, width or 220, 26, list, Get(path), Put(path)))
end

-- Toggles in columns: items = { { text, path } or { text, get, set }, ... }.
local function Toggles(card, items, cols)
	cols = cols or 1
	for i, it in ipairs(items) do
		local get, set = it[2], it[3]
		if type(get) == "string" then get, set = Get(it[2]), Put(it[2]) end
		local t = Track(UI.Toggle(card, it[1], get, set, cols == 1 and 600 or COL_W - 10))
		local col, line = (i - 1) % cols, math.floor((i - 1) / cols)
		t:SetPoint("TOPLEFT", UI.CARD_PAD + col * COL_W, card.y - line * TOGGLE_ROW)
	end
	card.y = card.y - math.ceil(#items / cols) * TOGGLE_ROW - 4
end

local function Note(card, text)
	UI.FieldLabel(card, text, UI.CARD_PAD, card.y - 2)
	card.y = card.y - 20
end

local function Buttons(card, specs, width)
	UI.ButtonRow(card, UI.CARD_PAD, card.y, width or 440, 24, specs)
	card.y = card.y - 32
end

--==========================================================================

local ANNOUNCE = { { "AUTO", "Group (raid, else party)" }, { "RAID", "Raid (party if no raid)" }, { "PARTY", "Party" },
	{ "SAY", "Say" }, { "NONE", "Off" } }
local SCALES = { { 0.8, "80%" }, { 0.9, "90%" }, { 1, "100%" }, { 1.1, "110%" }, { 1.25, "125%" } }
local SIZES = { { 28, "28 px" }, { 32, "32 px" }, { 36, "36 px" }, { 40, "40 px" }, { 48, "48 px" } }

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

local function BuildGeneral()
	local p = NewPage("General", "Settings save to the current profile. Text fields apply on Enter or when you click away.")
	local c = p:Section("Announcements")
	ChoiceRow(c, "Announce soulstones and summons in", "announce", ANNOUNCE)
	Toggles(c, { { "Whisper the player (uses the whisper messages on the Summons and Soulstone tabs)", "whisperTarget" } })
	Note(c, "Say only works from a click outside instances; otherwise it falls back to the group.")

	c = p:Section("Frames")
	ChoiceRow(c, "Scale", "scale", SCALES, 120)
	Toggles(c, {
		{ "Unlock frames: show them all to place them (Shift + drag moves them any time)", "unlocked" },
		{ "Minimap button", function() return not ns.db.profile.minimap.hide end,
			function(v) ns.db.profile.minimap.hide = not v; ns.Apply() end },
		{ "Click sounds", "clickSound" },
		{ "Message in chat on login", "loginMessage" },
	}, 2)
	Buttons(c, {
		{ "Summon queue", function() ns.ToggleQueue() end },
		{ "Summon menu", function() ns.ToggleSummonMenu() end },
		{ "Reset positions", function() ns.ResetPositions() end, false, "Put the stats panel, proc bar, pet button and queue back." },
	}, 560)

	c = p:Section("Pet button")
	Toggles(c, { { "Show the pet button", "pets.enabled" } })
	ChoiceRow(c, "Icon size", "pets.size", SIZES, 120)
	Note(c, "Hover it for all your demons. Click: your last demon. Right-click: Demonic Sacrifice (or dismiss).")

	c = p:Section("Trade")
	Toggles(c, { { "Give Healthstone button under the trade window", "trade.healthstone" } })
	Note(c, "It puts your best healthstone in a free trade slot. You still press Trade.")

	c = p:Section("Soul shards", "delete the extras as you move")
	Toggles(c, { { "Delete extra Soul Shards", "shards.enabled" },
		{ "Never from a soul bag", "shards.keepSoulBag" },
		{ "On any key (not just movement keys)", "shards.anyKey" },
		{ "Also in combat", "shards.inCombat" } }, 2)
	TextRow(c, "Shards to keep", "shards.keep", 80, true)
	Note(c, "The game only allows one delete per key press, so each movement key press removes one extra shard.")
	Note(c, "Never while the cursor holds an item or a mailbox, bank, vendor, trade or auction window is open.")

	c = p:Section("Profiles (setups)", "e.g. Raid, Dungeon, Solo")
	Row(c, "Current profile", UI.Dropdown(c, 220, 26, ProfileList(false),
		function() return ns.db:GetCurrentProfile() end, function(v) ns.db:SetProfile(v) end))
	local newName = UI.Field(c, 220, 26, function() end)
	Row(c, "New profile", newName)
	local create = UI.Button(c, "Create", 80, 26, function()
		local name = ns.Trim(newName:GetText())
		if name ~= "" then ns.db:SetProfile(name); newName:SetText(""); ns.Print("Profile created: " .. name) end
	end, true, "Creates the profile with default settings and switches to it.")
	create:SetPoint("LEFT", newName, "RIGHT", 8, 0)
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
		{ "Reset current", function(btn)
			UI.Arm(btn, "Sure?", "Reset current", function() ns.db:ResetProfile() end)
		end, false, "Put the current profile back to defaults (click twice)." },
	}, 560)
	p:Done()
end

local function BuildStats()
	local p = NewPage("Stats", "Your Warlock Stats WeakAura as a panel. Drag it after unlocking frames on the General tab.")
	local c = p:Section("Panel")
	Toggles(c, { { "Show the stats panel", "stats.enabled" },
		{ "Click the panel to open the summon menu", "stats.clickMenu" },
		{ "Add undead spell damage (Blessed Wizard Oil, Undead Cleansing gloves, Rune of the Dawn, Mark of the Champion)", "stats.undead" } })
	c = p:Section("Lines")
	local items = {}
	for _, def in ipairs(ns.STAT_DEFS) do items[#items + 1] = { def.label, "stats.show." .. def.key } end
	Toggles(c, items, 2)
	Note(c, "Hit includes Suppression (all spells on Forever); its rank shows beside it. When the game hides stats, values show without the extras.")
	p:Done()
end

local function BuildSummons()
	local p = NewPage("Summons", "A queue filled from chat. In the queue: left-click targets, right-click summons.")
	local c = p:Section("Queue")
	Toggles(c, { { "Collect summon requests", "summon.enabled" }, { "Open the queue when someone asks", "summon.autoOpen" },
		{ "Only people in my group", "summon.groupOnly" }, { "Whole message must be the keyword", "summon.exact" } }, 2)
	TextRow(c, "Keywords (comma separated)", "summon.keywords", 300)
	Note(c, "Typing a keyword with a minus in front (-123) leaves the queue.")
	TextRow(c, "Remove summoned after (sec)", "summon.doneAfter", 80, true)
	c = p:Section("Listen in")
	local listen = {}
	for _, ch in ipairs({ { "SAY", "Say" }, { "YELL", "Yell" }, { "PARTY", "Party" }, { "RAID", "Raid" },
		{ "WHISPER", "Whisper" }, { "GUILD", "Guild" } }) do
		listen[#listen + 1] = { ch[2], "summon.listen." .. ch[1] }
	end
	Toggles(c, listen, 2)
	c = p:Section("Messages", "%t = player, %z = zone")
	TextRow(c, "Announce", "summon.msg", 340)
	TextRow(c, "Whisper", "summon.whisper", 340)
	Note(c, "Leave the whisper empty to not whisper.")
	p:Done()
end

local function BuildSoulstone()
	local p = NewPage("Soulstone", "Announces when you stone someone, keeps a 30 minute timer and notices when they die.")
	local c = p:Section("Soulstone")
	Toggles(c, { { "Announce soulstones", "soulstone.enabled" },
		{ "Tell me when the stoned player dies (stone spent)", "soulstone.died" } })
	c = p:Section("Messages", "%t = player")
	TextRow(c, "Announce", "soulstone.msg", 340)
	TextRow(c, "Whisper", "soulstone.whisper", 340)
	Note(c, "Leave the whisper empty to not whisper.")
	p:Done()
end

local OFFSETS = { { -40, "-40" }, { -20, "-20" }, { -10, "-10" }, { 0, "0" }, { 10, "+10" }, { 20, "+20" }, { 40, "+40" }, { 80, "+80" } }
local KINDS = { { "trinket", "Trinkets" }, { "enchant", "Enchants" }, { "weapon", "Weapons and rings" }, { "set", "Set bonuses" },
	{ "talent", "Talents" }, { "external", "From others and other Forever buffs" } }

local function BuildProcs()
	local p = NewPage("Procs", "Procs and on-use buffs as icons with a timer, just above the Cooldown Manager.")
	local c = p:Section("Proc bar")
	Toggles(c, { { "Show the proc bar", "procs.enabled" },
		{ "Sit above the Cooldown Manager (dragging it detaches)", "procs.attach" } })
	ChoiceRow(c, "Icon size", "procs.size", SIZES, 120)
	ChoiceRow(c, "Move up / down", "procs.y", OFFSETS, 120)
	ChoiceRow(c, "Move left / right", "procs.x", OFFSETS, 120)
	Buttons(c, { { "Preview", function() ns.ToggleProcPreview() end, false, "Show the procs your gear can give, dimmed (also /plock procs)." } }, 160)
	Note(c, "Gear procs only show in the preview while you wear that item.")
	local byKind = {}
	for _, def in ipairs(ns.PROC_DEFS) do
		byKind[def.kind] = byKind[def.kind] or {}
		local key = def.key
		tinsert(byKind[def.kind], { def.label,
			function() local v = ns.db.profile.procs.tracked[key]; if v == nil then return def.default and true or false end return v end,
			function(v) ns.db.profile.procs.tracked[key] = v; ns.Apply() end })
	end
	for _, k in ipairs(KINDS) do
		if byKind[k[1]] then c = p:Section(k[2]); Toggles(c, byKind[k[1]], 2) end
	end
	c = p:Section("Custom")
	TextRow(c, "Extra buffs", "procs.custom", 340)
	Note(c, "Spell ids, comma separated, e.g. 23271. /plock auras lists your buffs with their ids. Names only work for spells you know.")
	p:Done()
end

local GAPS = { { 1.0, "1.0 sec" }, { 1.5, "1.5 sec (an instant spell)" }, { 2.0, "2.0 sec" }, { 2.5, "2.5 sec" }, { 3.0, "3.0 sec" } }
local WIDTHS = { { 200, "200 px" }, { 260, "260 px" }, { 320, "320 px" }, { 400, "400 px" } }
local HEIGHTS = { { 10, "10 px" }, { 14, "14 px" }, { 18, "18 px" }, { 24, "24 px" } }

local function BuildWrack()
	local p = NewPage("Channels", "Tick marks on your cast bar, and the Wrack bar.")
	local c = p:Section("Channel tick marks", "Drain Life, Drain Soul, Drain Mana, Hellfire, Rain of Fire, Health Funnel, Wrack")
	Toggles(c, { { "Mark each tick on the cast bar while channeling", "ticks.enabled" },
		{ "Also on EllesmereUI's Resource Bars cast bar", "ticks.onEllesmere" } })
	Note(c, "EllesmereUI's Resource Bars cast bar marks these ticks itself (its Tick Marks setting),")
	Note(c, "so leave that box off unless you turned its own marks off. Blizzard's bar gets them always.")

	c = p:Section("Wrack bar", "can I stop channeling without losing a DoT tick?")
	Toggles(c, { { "Show the Wrack bar while channeling Wrack", "wrack.enabled" },
		{ "Sit just above the cast bar, as wide (EllesmereUI's or Blizzard's; dragging detaches)", "wrack.attach" },
		{ "Bonus ticks as lines with their letter (C, A, S)", "wrack.showTicks" },
		{ "Show how many bonus ticks are still coming", "wrack.showCount" } })
	ChoiceRow(c, "Width (on its own spot)", "wrack.width", WIDTHS, 120)
	ChoiceRow(c, "Height", "wrack.height", HEIGHTS, 120)
	Buttons(c, { { "Test", function() ns.WrackTest() end, false, "A sample channel with all three DoTs (also /plock wrack)." } }, 160)
	Note(c, "While you channel Wrack, your DoTs tick an extra time halfway between their usual ticks.")
	Note(c, "Green SAFE TO STOP: stop now, cast, Wrack again - no bonus tick lost. HOLD: one is coming.")
	c = p:Section("When is it safe to stop")
	ChoiceRow(c, "What you cast when you stop takes", "wrack.gap", GAPS, 220)
	Toggles(c, { { "Hold for Corruption's bonus ticks", "wrack.gapDots.corruption" },
		{ "Hold for Bane of Agony's bonus ticks", "wrack.gapDots.agony" },
		{ "Hold for Siphon Life's bonus ticks", "wrack.gapDots.siphon" } })
	Note(c, "Untick a DoT to say SAFE over its bonus ticks: you get to stop more often, and lose those ticks.")
	Note(c, "DoTs are timed from your casts; in combat a resisted or dispelled DoT still shows its ticks.")
	p:Done()
end

local WHEN = { { "boss", "Bosses (level ??)" }, { "elite", "Bosses and elites" }, { "any", "Any enemy" } }

local function BuildDebuffs()
	local p = NewPage("Debuffs", "Curse of the Elements, Curse of Recklessness and Faerie Fire on the boss you target.")
	local c = p:Section("Boss debuffs", "red with MISSING when it's not on the target, dim and green while it is")
	Toggles(c, { { "Show boss debuffs", "debuffs.enabled" },
		{ "Only show the missing ones", "debuffs.onlyMissing" } })
	ChoiceRow(c, "Show on", "debuffs.when", WHEN, 200)
	ChoiceRow(c, "Icon size", "debuffs.size", SIZES, 120)
	c = p:Section("Track")
	Toggles(c, { { "Curse of the Elements", "debuffs.track.coe" },
		{ "Curse of Recklessness", "debuffs.track.cor" },
		{ "Faerie Fire (druid)", "debuffs.track.ff" } })
	Buttons(c, { { "Check target", function() ns.DebuffReport() end, false, "Say which of them your target has (also /plock debuffs)." } }, 160)
	Note(c, "Anyone's curse or Faerie Fire counts. Unlock frames on the General tab to drag the icons.")
	p:Done()
end

local function Select(name)
	current = pages[name] and name or "General"
	for n, page in pairs(pages) do page.scroll:SetShown(n == current) end
	for n, tab in pairs(tabs) do tab.primary = (n == current) end
	UI.RepaintAll()
	ns.RefreshOptions()
end

function ns.BuildOptions()
	if win then return end
	win = UI.Window("PytteLockOptions", WIN_W, WIN_H, {
		title = { "Pytte", "Lock" },
		getPos = function() return ns.db.global.optionsPos end,
		setPos = function(p) ns.db.global.optionsPos = p end,
		place = function(f) f:SetPoint("CENTER") end,
		unlocked = function() return true end, escClose = true,
	})
	win:SetFrameStrata("DIALOG")
	win.subtitle:SetText("Warlock helper - settings")
	win.footLeft:SetText("v" .. ns.Version() .. "   ·   /plock")
	local tabW = math.floor((WIN_W - UI.PAD * 2 - 6 * (#PAGE_ORDER - 1)) / #PAGE_ORDER)
	for i, name in ipairs(PAGE_ORDER) do
		local tab = UI.Button(win, name, tabW, 26, function() Select(name) end)
		tab:SetPoint("TOPLEFT", UI.PAD + (i - 1) * (tabW + 6), TAB_Y)
		tabs[name] = tab
	end
	BuildGeneral(); BuildStats(); BuildSummons(); BuildSoulstone(); BuildProcs(); BuildWrack(); BuildDebuffs()
	ns.optionControls = controls
	win:SetScript("OnShow", function() Select(current or "General") end)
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
