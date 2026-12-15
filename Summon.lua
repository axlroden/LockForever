-- Pytte Lock - summon queue. People type a keyword ("123") in chat; each row
-- is a secure button: left-click targets them, right-click casts Ritual of
-- Summoning on them, middle-click (or x) removes them. Secure buttons can't be
-- re-pointed or shown/hidden in combat, so the list is rebuilt after combat.
local _, ns = ...
local UI = ns.UI
local M = ns.Module("summon")
local format, floor, max = string.format, math.floor, math.max

local RITUAL_ID = 698
local MAX_ROWS, ROW_H, WIDTH = 10, 26, 310
local INNER = WIDTH - UI.PAD * 2

local queue = {}          -- { key, name, sender, since, status, summonedAt }
local frame, rows, nextBtn, ticker
local dirty = false       -- queue changed in combat; rebind rows afterwards
local lastClicked         -- entry right-clicked most recently (summon target)

local function RitualName() return ns.SpellName(RITUAL_ID) or "Ritual of Summoning" end

local function Find(key)
	for i, e in ipairs(queue) do if e.key == key then return e, i end end
end

-- Every chat line is checked against the keywords, so the list is split once
-- per keyword setting, not per line. Callers only read it.
local keywordSource, keywords
local function Keywords()
	local text = ns.Get("summon.keywords")
	if text ~= keywordSource then
		keywordSource, keywords = text, {}
		for word in text:gmatch("[^,]+") do
			word = ns.Trim(word):lower()
			if word ~= "" then keywords[#keywords + 1] = word end
		end
	end
	return keywords
end

-- "join", "leave" or nil for a chat line.
local function Classify(text)
	local msg = ns.Trim(text):lower()
	local exact = ns.Get("summon.exact")
	for _, kw in ipairs(Keywords()) do
		if msg == "-" .. kw then return "leave" end
		if msg == kw or (not exact and msg:find(kw, 1, true)) then return "join" end
	end
end
M.Classify = Classify

local function Refresh()
	if not frame then return end
	if not InCombatLockdown() then dirty = false end
	local now, waiting = GetTime(), 0
	for _, e in ipairs(queue) do if e.status == "waiting" then waiting = waiting + 1 end end
	local T = UI.Theme()
	for i, row in ipairs(rows) do
		local e = queue[i]
		if not InCombatLockdown() then
			row:SetShown(e ~= nil)
			if e then
				local unit = ns.UnitFor(e.sender)
				if unit then
					row:SetAttribute("type1", "target"); row:SetAttribute("unit1", unit)
					row:SetAttribute("type2", "spell"); row:SetAttribute("spell2", RitualName()); row:SetAttribute("unit2", unit)
				else
					row:SetAttribute("type1", "macro"); row:SetAttribute("macrotext1", "/target " .. e.name)
					row:SetAttribute("type2", "macro")
					row:SetAttribute("macrotext2", "/target " .. e.name .. "\n/cast " .. RitualName())
				end
				row.entry = e
			end
		end
		e = row.entry
		if e and row:IsShown() then
			row.label:SetText(e.name)
			local c, text = T.muted, "waiting " .. ns.FormatTime(now - e.since)
			if e.status == "summoning" then
				c, text = T.accent, "summoning..."
			elseif e.status == "summoned" then
				local unit = ns.UnitFor(e.sender)
				local ok, s = pcall(C_IncomingSummon and C_IncomingSummon.IncomingSummonStatus or function() return 0 end, unit or "none")
				s = ok and ns.Readable(s) and s or 0
				if s == 1 then c, text = UI.WARN, "pending"
				elseif s == 2 then c, text = UI.GOOD, "accepted"
				elseif s == 3 then c, text = UI.BAD, "declined"
				else c, text = UI.GOOD, "summoned" end
			end
			UI.SetRGB(row.status, c)
			row.status:SetText(text)
		end
	end
	local hidden = #queue - math.min(#queue, MAX_ROWS)
	frame.subtitle:SetText(format("%d waiting%s%s", waiting, hidden > 0 and format("   ·   %d more", hidden) or "",
		dirty and "   ·   updates after combat" or ""))
	frame.empty:SetShown(#queue == 0)
	-- "Summon next" follows the first waiting entry.
	if not InCombatLockdown() then
		local first
		for _, e in ipairs(queue) do if e.status == "waiting" then first = e break end end
		local unit = first and ns.UnitFor(first.sender)
		nextBtn:SetAttribute("type", unit and "spell" or nil)
		nextBtn:SetAttribute("spell", RitualName())
		nextBtn:SetAttribute("unit", unit)
		nextBtn.entry = first
		nextBtn:SetText(first and ("Summon " .. first.name) or "Summon next")
		nextBtn:SetDisabled(not unit)
	end
end
M.Refresh = Refresh

local function Changed()
	if InCombatLockdown() then dirty = true end
	Refresh()
end

function M.Add(sender)
	local name = ns.FullName(sender) or ns.DisplayName(sender)
	local key = ns.NameKey(name)
	if Find(key) then return end
	queue[#queue + 1] = { key = key, name = name, sender = sender, since = GetTime(), status = "waiting" }
	ns.Print(format("%s wants a summon (%d in queue).", name, #queue))
	if ns.Get("summon.autoOpen") and frame and not frame:IsShown() and not InCombatLockdown() then frame:Show() end
	Changed()
end

function M.Remove(key)
	local _, i = Find(key)
	if i then table.remove(queue, i); Changed() end
end

function M.Clear() wipe(queue); Changed() end
M.queue = queue

local function OnChat(channel)
	return function(text, sender)
		if not ns.Get("summon.enabled") or not ns.Get("summon.listen")[channel] then return end
		if not ns.Readable(text, sender) then return end
		local kind = Classify(text)
		if not kind then return end
		if ns.Get("summon.groupOnly") and not ns.UnitFor(sender) then return end
		if kind == "join" then M.Add(sender) else M.Remove(ns.NameKey(ns.FullName(sender) or sender)) end
	end
end

local CHAT_EVENTS = {
	CHAT_MSG_SAY = "SAY", CHAT_MSG_YELL = "YELL", CHAT_MSG_PARTY = "PARTY", CHAT_MSG_PARTY_LEADER = "PARTY",
	CHAT_MSG_RAID = "RAID", CHAT_MSG_RAID_LEADER = "RAID", CHAT_MSG_WHISPER = "WHISPER", CHAT_MSG_GUILD = "GUILD",
}
for event, channel in pairs(CHAT_EVENTS) do ns.On(event, OnChat(channel)) end

-- Ritual of Summoning started: mark the target, announce and whisper.
ns.OnPlayer("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
	if unit ~= "player" or not ns.Readable(spellID) then return end
	if spellID ~= RITUAL_ID and ns.SpellName(spellID) ~= RitualName() then return end
	local e = lastClicked
	if not e then
		local name = ns.UnitFullName("target")
		e = name and Find(ns.NameKey(name)) or nil
	end
	local target = e and e.name or ns.UnitFullName("target")
	if e and not e.transient then e.status, e.summonedAt = "summoned", GetTime() end
	lastClicked = nil
	if ns.Readable(target) then
		ns.Announce(ns.Expand(ns.Get("summon.msg"), { t = target, z = GetRealZoneText() }))
		ns.Whisper(target, ns.Expand(ns.Get("summon.whisper"), { t = target, z = GetRealZoneText() }))
	end
	Refresh()
end)

ns.On("PLAYER_REGEN_ENABLED", function() if dirty then Refresh() end end)
ns.OnRoster(function() if frame and frame:IsShown() then Changed() end end)

-- Drops summoned entries after the configured time.
local function Tick()
	local now, keep = GetTime(), ns.Get("summon.doneAfter")
	if not InCombatLockdown() then
		for i = #queue, 1, -1 do
			local e = queue[i]
			if e.status == "summoned" and now - e.summonedAt >= keep then table.remove(queue, i) end
		end
	end
	Refresh()
end

-- A summon started outside the queue rows (the summon menu): remember who, so
-- the announce and whisper name the right player. Queue entries get marked.
function ns.SummonClicked(name, sender)
	local full = ns.FullName(sender or name) or ns.DisplayName(name)
	local e = Find(ns.NameKey(full))
	if e then
		e.status = "summoning"
	else
		e = { transient = true, name = full, sender = sender or name }
	end
	lastClicked = e
	Refresh()
end
ns.SummonQueueHas = function(name) return Find(ns.NameKey(ns.FullName(name) or name)) ~= nil end

function ns.ToggleQueue()
	if not frame then return end
	if InCombatLockdown() then return ns.Print("the summon queue can't be opened or closed in combat.") end
	if frame:IsShown() then frame:Hide() else frame:Show() end
end

function M.AnnounceQueue()
	local names = {}
	for _, e in ipairs(queue) do if e.status == "waiting" then names[#names + 1] = e.name end end
	local kw = Keywords()[1] or "123"
	if #names == 0 then
		ns.Announce(format("Summons available - type %s to get in the queue.", kw), true)
	else
		ns.Announce(format("Summon queue (%d): %s. Type %s to join.", #names, table.concat(names, ", "), kw), true)
	end
end

function M:Init()
	frame = UI.Window("PytteLockSummon", WIDTH, UI.HEADER + UI.PAD + MAX_ROWS * (ROW_H + 2) + 34 + 34 + UI.FOOTER + 6, {
		title = { "Summon", "Queue" }, icon = "Interface\\Icons\\Spell_Shadow_Twilight",
		getPos = function() return ns.Get("summon.pos") end, setPos = function(p) ns.db.profile.summon.pos = p end,
		place = function(f) f:SetPoint("LEFT", UIParent, "LEFT", 220, 60) end,
		unlocked = function() return true end, combatLocked = true,
		onCog = function() ns.OpenOptions("Summons") end,
	})
	frame.footLeft:SetText("Left: target   Right: summon   Middle: remove")
	frame.empty = UI.Text(frame, 12, "muted", false, "CENTER")
	frame.empty:SetPoint("TOP", 0, -UI.HEADER - 40)
	frame.empty:SetText("Nobody in the queue.\nPeople type 123 (or a keyword) in chat.")

	rows = {}
	for i = 1, MAX_ROWS do
		local row = UI.Button(frame, "", INNER, ROW_H, nil, false, nil, "SecureActionButtonTemplate")
		row:SetPoint("TOPLEFT", UI.PAD, -UI.HEADER - UI.PAD - (i - 1) * (ROW_H + 2))
		row:RegisterForClicks("AnyUp", "AnyDown")
		row.label:ClearAllPoints()
		row.label:SetPoint("LEFT", 10, 0)
		row.label:SetJustifyH("LEFT")
		row.status = UI.Text(row, 11, "muted", false, "RIGHT")
		row.status:SetPoint("RIGHT", -30, 0)
		row.del = UI.Button(row, "x", 20, 18, function() if row.entry then M.Remove(row.entry.key) end end, false, "Remove from the queue")
		row.del:SetPoint("RIGHT", -4, 0)
		row:HookScript("PostClick", function(self, button, down)
			if down or not self.entry then return end
			if button == "MiddleButton" then M.Remove(self.entry.key)
			elseif button == "RightButton" then lastClicked = self.entry; self.entry.status = "summoning"; Refresh() end
		end)
		row:Hide()
		rows[i] = row
	end

	local y = -UI.HEADER - UI.PAD - MAX_ROWS * (ROW_H + 2) - 6
	nextBtn = UI.Button(frame, "Summon next", INNER, 28, nil, true, "Cast Ritual of Summoning on the first person waiting.", "SecureActionButtonTemplate")
	nextBtn:SetPoint("TOPLEFT", UI.PAD, y)
	nextBtn:RegisterForClicks("AnyUp", "AnyDown")
	nextBtn:HookScript("PostClick", function(self, _, down)
		if not down and self.entry and not self.disabled then lastClicked = self.entry; self.entry.status = "summoning"; Refresh() end
	end)
	local clearBtn
	_, clearBtn = UI.ButtonRow(frame, UI.PAD, y - 34, INNER, 24, {
		{ "Announce queue", function() M.AnnounceQueue() end, false, "Post who is waiting and how to join." },
		{ "Clear", function(btn) UI.Arm(btn, "Sure?", "Clear", M.Clear) end, false, "Empty the queue (click twice)." },
	})
	frame:SetScript("OnShow", function()
		UI.RepaintAll()
		if not ticker then ticker = C_Timer.NewTicker(1, Tick) end
		Refresh()
	end)
	frame:SetScript("OnHide", function() if ticker then ticker:Cancel(); ticker = nil end end)
end

function M:Apply()
	if not frame then return end
	if not InCombatLockdown() then
		frame:SetScale(ns.Get("scale"))
		frame:Place()
	end
	Refresh()
end
