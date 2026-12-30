-- Lock Forever - summon queue. People type a keyword ("123") in chat; each row
-- is a secure button: left-click targets them, right-click casts Ritual of
-- Summoning on them, middle-click (or x) removes them. Secure buttons can't be
-- re-pointed or shown/hidden in combat, so the list is rebuilt after combat.
local _, ns = ...
local UI = ns.UI
local M = ns.Module("summon")
local format, floor, max = string.format, math.floor, math.max

local RITUAL_ID = 698
local MAX_ROWS, ROW_H, WIDTH = 10, 32, 310
local INNER = WIDTH - UI.PAD * 2

local queue = {}          -- { key, name, sender, since, status, summonedAt }
local frame, rows, nextBtn, ticker
local dirty = false       -- queue changed in combat; rebind rows afterwards
local lastClicked         -- entry right-clicked most recently (summon target)
local clickedAt = 0       -- GetTime() of that click: a click only names the cast that follows it
local CLICK_FRESH = 3     -- seconds a click stays the answer to "who is this cast for"
local casts = {}          -- castGUID -> entry: who a Ritual was for, decided when it started
local STUCK = 2           -- a click without a cast by then: whoever it was for is waiting again
local lastCast            -- the entry of the Ritual started last (when castGUIDs are hidden)

local function RitualName() return ns.SpellName(RITUAL_ID) or "Ritual of Summoning" end

-- Makes a secure button's click (suffix "2" = right button, "" = any) summon
-- someone. The Ritual has no unit of its own: the game summons whoever you have
-- targeted and ignores a unit given to the cast. So the click targets them, then
-- casts. The target is cleared first: if they can't be targeted, nobody is summoned
-- instead of whoever you had targeted.
function ns.BindSummon(button, suffix, unit, name)
	button:SetAttribute("type" .. suffix, "macro")
	button:SetAttribute("macrotext" .. suffix, "/cleartarget\n/target " .. (unit and "[@" .. unit .. "]" or name)
		.. "\n/cast " .. RitualName())
end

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

-- Whether kw stands in msg as whole words: "123 por favor" and "can i get 123"
-- have "123", "1234" and "summoner" don't have "123" or "summon". Letters,
-- digits and accented letters (UTF-8 bytes) count as word characters.
local function HasWord(msg, kw)
	local init = 1
	while true do
		local from, to = msg:find(kw, init, true)
		if not from then return false end
		local before, after = msg:sub(from - 1, from - 1), msg:sub(to + 1, to + 1)
		if not before:find("[%w\128-\255]") and not after:find("[%w\128-\255]") then return true end
		init = from + 1
	end
end
M.HasWord = HasWord

-- "join", "leave" or nil for a chat line.
local function Classify(text)
	local msg = ns.Trim(text):lower()
	local exact = ns.Get("summon.exact")
	for _, kw in ipairs(Keywords()) do
		if msg == "-" .. kw then return "leave" end
		if msg == kw or (not exact and HasWord(msg, kw)) then return "join" end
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
				else
					row:SetAttribute("type1", "macro"); row:SetAttribute("macrotext1", "/target " .. e.name)
				end
				ns.BindSummon(row, "2", unit, e.name)
				row.entry = e
			end
		end
		e = row.entry
		if e and row:IsShown() then
			row.label:SetText(e.name)
			local where, near = ns.Where(e.sender)
			row.where:SetText(where)
			UI.SetRGB(row.where, near and UI.GOOD or T.muted)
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
		if unit then ns.BindSummon(nextBtn, "", unit) else nextBtn:SetAttribute("type", nil) end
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
	local e = Find(key)
	if e then
		-- Asked again after a summon (declined, missed it): back in line.
		if e.status == "summoned" then e.status, e.since = "waiting", GetTime(); Changed() end
		return
	end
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
		-- Not you (nobody summons themself), and not a queue announcement of any
		-- warlock with Lock Forever: those name the keyword too.
		local who = ns.FullName(sender)
		if who and who == ns.UnitFullName("player") then return end
		if text:find("^Summons available %- type ") or text:find("^Summon queue %(%d+%): ") then return end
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

local function IsRitual(spellID)
	return ns.Readable(spellID) and (spellID == RITUAL_ID or ns.SpellName(spellID) == RitualName())
end

-- Who a Ritual is for, decided the moment it starts: the cast's own target
-- (what the game says it is casting on, else your target right then), else a
-- row or menu click just before it. Your target when the cast ends doesn't
-- count: by then you may be on the next one.
local function WhoFor(sentTarget)
	local name = ns.Readable(sentTarget) and sentTarget ~= "" and sentTarget or nil
	if not name and lastClicked and GetTime() - clickedAt <= CLICK_FRESH then return lastClicked end
	name = name or ns.UnitFullName("target")
	if not name then return nil end
	local full = ns.FullName(name) or name
	return Find(ns.NameKey(full)) or { transient = true, name = full, sender = full }
end

ns.OnPlayer("UNIT_SPELLCAST_SENT", function(unit, target, castGUID, spellID)
	if unit ~= "player" or not IsRitual(spellID) then return end
	local e = WhoFor(ns.Readable(target) and target ~= "" and target or ns.UnitFullName("target"))
	lastClicked, lastCast = nil, e
	if e and ns.Readable(castGUID) then casts[castGUID] = e end
end)

-- A Ritual that didn't go off: whoever it was for is waiting again.
local function Stopped(unit, castGUID, spellID)
	if unit ~= "player" or not IsRitual(spellID) then return end
	local e = ns.Readable(castGUID) and casts[castGUID]
	if ns.Readable(castGUID) then casts[castGUID] = nil end
	if e and not e.transient and e.status == "summoning" then e.status = "waiting"; Refresh() end
end
ns.OnPlayer("UNIT_SPELLCAST_FAILED", Stopped)
ns.OnPlayer("UNIT_SPELLCAST_INTERRUPTED", Stopped)

-- Ritual of Summoning went off: mark who it was for, announce and whisper.
ns.OnPlayer("UNIT_SPELLCAST_SUCCEEDED", function(unit, castGUID, spellID)
	if unit ~= "player" or not IsRitual(spellID) then return end
	local e = ns.Readable(castGUID) and casts[castGUID] or lastCast
	if ns.Readable(castGUID) then casts[castGUID] = nil end
	if not e then e = WhoFor(nil) end   -- no start seen (e.g. after a /reload mid-cast)
	lastClicked, lastCast = nil, nil
	local target = e and e.name
	if e and not e.transient then e.status, e.summonedAt = "summoned", GetTime() end
	if ns.Readable(target) then
		ns.Announce(ns.Expand(ns.Get("summon.msg"), { t = target, z = GetRealZoneText() }))
		ns.Whisper(target, ns.Expand(ns.Get("summon.whisper"), { t = target, z = GetRealZoneText() }))
	end
	Refresh()
end)

ns.On("PLAYER_REGEN_ENABLED", function() if dirty then Refresh() end end)
ns.OnRoster(function() if frame and frame:IsShown() then Changed() end end)

-- Whether you're casting or channeling (hidden counts as casting).
local function Casting()
	for _, fn in ipairs({ UnitCastingInfo, UnitChannelInfo }) do
		local name = fn("player")
		if type(name) ~= "nil" then return true end
	end
	return false
end

-- Drops summoned entries after the configured time.
local function Tick()
	local now, keep = GetTime(), ns.Get("summon.doneAfter")
	if now - clickedAt > STUCK and not Casting() then
		for _, e in ipairs(queue) do if e.status == "summoning" then e.status = "waiting" end end
	end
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
	lastClicked, clickedAt = e, GetTime()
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
	frame = UI.Window("LockForeverSummon", WIDTH, UI.HEADER + UI.PAD + MAX_ROWS * (ROW_H + 2) + 34 + 34 + UI.FOOTER + 6, {
		title = { "Summon", "Queue" }, icon = "Interface\\Icons\\Spell_Shadow_Twilight",
		getPos = function() return ns.Get("summon.pos") end, setPos = function(p) ns.db.profile.summon.pos = p end,
		place = function(f) f:SetPoint("LEFT", UIParent, "LEFT", 220, 60) end,
		unlocked = function() return true end, combatLocked = true,
		onCog = function() ns.OpenOptions("Summons") end,
	})
	frame.secureKids = true   -- the rows: no moving in combat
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
		row.label:SetPoint("TOPLEFT", 10, -4)
		row.label:SetJustifyH("LEFT")
		row.where = UI.Text(row, 10, "muted", false, "LEFT")   -- distance and zone
		row.where:SetPoint("BOTTOMLEFT", 10, 4)
		row.where:SetPoint("BOTTOMRIGHT", -110, 4)
		row.where:SetWordWrap(false)
		row.status = UI.Text(row, 11, "muted", false, "RIGHT")
		row.status:SetPoint("RIGHT", -30, 0)
		row.del = UI.Button(row, "x", 20, 18, function() if row.entry then M.Remove(row.entry.key) end end, false, "Remove from the queue")
		row.del:SetPoint("RIGHT", -4, 0)
		row:HookScript("PostClick", function(self, button, down)
			if down or not self.entry then return end
			if button == "MiddleButton" then M.Remove(self.entry.key)
			elseif button == "RightButton" then lastClicked, clickedAt = self.entry, GetTime(); self.entry.status = "summoning"; Refresh() end
		end)
		row:Hide()
		rows[i] = row
	end

	local y = -UI.HEADER - UI.PAD - MAX_ROWS * (ROW_H + 2) - 6
	nextBtn = UI.Button(frame, "Summon next", INNER, 28, nil, true, "Cast Ritual of Summoning on the first person waiting.", "SecureActionButtonTemplate")
	nextBtn:SetPoint("TOPLEFT", UI.PAD, y)
	nextBtn:RegisterForClicks("AnyUp", "AnyDown")
	nextBtn:HookScript("PostClick", function(self, _, down)
		if not down and self.entry and not self.disabled then lastClicked, clickedAt = self.entry, GetTime(); self.entry.status = "summoning"; Refresh() end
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
