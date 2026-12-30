-- Lock Forever - core: saved settings with profiles, one event dispatcher for all
-- modules, settings plumbing, announcements, group roster and slash commands.
local ADDON, ns = ...
local PL = LibStub("AceAddon-3.0"):NewAddon(ADDON, "AceConsole-3.0", "AceEvent-3.0")
local LDB     = LibStub("LibDataBroker-1.1", true)
local LDBIcon = LibStub("LibDBIcon-1.0", true)
ns.PL, ns.ADDON = PL, ADDON

local format, floor, max = string.format, math.floor, math.max
-- Values the client hides from addons (combat, encounters) are "secret";
-- comparing or doing math on them errors, so every reader checks first.
local issecret = issecretvalue or function() return false end
ns.issecret = issecret
local SendChat = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage

ns.TAG = "|cff9482c9Lock|r Forever"
-- Everything is for warlocks: on other classes nothing is built, no events are
-- registered and the slash command only says so.
ns.IS_WARLOCK = select(2, UnitClass("player")) == "WARLOCK"
function ns.Print(msg) print(ns.TAG .. ": " .. msg) end
function ns.Version() return (C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata)(ADDON, "Version") or "" end

--==========================================================================
--  SETTINGS
--==========================================================================

ns.defaults = {
	profile = {
		-- General
		announce = "AUTO",        -- AUTO (raid > party), RAID, PARTY, SAY, NONE
		whisperTarget = true,
		minimap = { hide = false },
		gameMenu = true,          -- a Lock Forever button in the game menu (Esc), right below Options
		scale = 1,
		font = "",                -- a SharedMedia font name; empty = the one Naowh Forever uses, else the game's
		unlocked = false,         -- show handles and let the HUD frames be dragged
		clickSound = true,
		loginMessage = true,
		-- Panel
		stats = {
			enabled = true, pos = nil,
			show = { shadow = true, fire = true, crit = true, hit = true, mp5 = true,
				healthstone = true, soulstone = true, weaponstone = true, shards = true, gold = true },
			undead = true,        -- add Naxx undead spell damage (oil, Undead Cleansing gloves, Dawn, Champion)
			clickMenu = true,     -- clicking the panel opens the summon menu
			style = "strip",      -- "strip": all on one line; "big": tiles with big numbers
			lastStone = "firestone",   -- the weapon stone you used last: the one on the button
			iconGap = 0,          -- pixels between the icons (stones, shards, pet button)
		},
		-- Bars next to the panel (Bars.lua): "off", "right", "left", "below" or "above" of it
		bars = {
			naowh = "off", naowhLook = false,   -- Naowh Forever's top bar
			micro = "off", microLook = false,   -- the game's micro menu
			gap = 0,
		},
		-- Summon queue
		summon = {
			enabled = true, pos = nil,
			keywords = "123, summon, summ, sum",
			exact = false,        -- message must be just the keyword (otherwise: the keyword as a whole word anywhere)
			listen = { PARTY = true, RAID = true, SAY = true, YELL = false, WHISPER = true, GUILD = false },
			groupOnly = true,
			autoOpen = true,
			msg = "Summoning %t",
			whisper = "",         -- empty = no whisper
			doneAfter = 60,       -- seconds to keep a summoned entry before removing it
		},
		-- Soulstone
		soulstone = {
			enabled = true,
			msg = "Soulstone on %t",
			whisper = "",         -- empty = no whisper
			died = true,          -- print when the stoned player dies
		},
		-- Proc bar
		procs = {
			enabled = true, pos = nil,
			attach = true,        -- sit just above the Cooldown Manager
			x = 0, y = 0,         -- offset from the Cooldown Manager
			size = 40, gap = 4,
			tracked = {},         -- key -> true/false; unset = the entry's default
			custom = "",          -- extra buff names or spell ids, comma separated
		},
		-- Pet button
		pets = {
			docked = true,        -- in the panel, after the stones (its own spot while that is off)
			gap = 2,              -- between the demons in its list
			enabled = true, pos = nil,
			size = 36,
			last = nil,           -- spell id of the demon summoned last (left-click resummons it)
		},
		-- Trade window
		trade = {
			healthstone = true,   -- "Give Healthstone" button under the trade window
		},
		-- Channel tick marks on the cast bar (Ticks.lua)
		ticks = {
			enabled = true,
			onEllesmere = false,  -- also on EllesmereUI's Resource Bars cast bar (it marks them itself)
			color = { 1, 1, 1, 0.75 },
		},
		-- Wrack bar (Wrack.lua)
		wrack = {
			enabled = true, pos = nil,
			inBar = true,         -- in place of the cast bar's fill (EllesmereUI's or Blizzard's)
			width = 260, height = 14,   -- on its own spot
			gap = 1.5,            -- a gap is at least this long (seconds): what you want to fit in
			gapDots = { corruption = true, agony = true, siphon = true },   -- bonus ticks that break a gap
		},
		-- Boss debuffs (Debuffs.lua): CoE, CoR and Faerie Fire on your target
		debuffs = {
			enabled = true, pos = nil,
			size = 36, gap = 4,
			when = "boss",        -- boss (level ??), elite (also elites), any (any enemy)
			onlyMissing = false,  -- hide the ones that are up
			ffTimer = true,       -- ... but Faerie Fire always shows, with its time left
			track = { coe = true, cor = true, ff = true, dust = true },
			warn = { coe = 30, cor = 30, ff = 30 },   -- pops up again with this many seconds left (0 = only when gone)
		},
		-- Soul shard cleanup (Shards.lua)
		shards = {
			enabled = false,      -- it deletes items, so you switch it on yourself
			keep = 20,            -- shards to keep (taken from Soul Shard Auto Deleter the first time)
			keepSoulBag = true,   -- never delete from a soul bag
			anyKey = false,       -- any key instead of movement keys only
			inCombat = false,     -- also delete in combat
			imported = false,
		},
	},
}

-- Setting values are addressed by dotted paths: "summon.keywords". Get runs in
-- OnUpdate and event handlers, so each path is split once and its keys kept
-- (gmatch would make garbage on every read).
local pathKeys = {}
function ns.Get(path)
	local keys = pathKeys[path]
	if not keys then
		keys = {}
		for k in path:gmatch("[^.]+") do keys[#keys + 1] = k end
		pathKeys[path] = keys
	end
	local t = ns.db.profile
	for i = 1, #keys do
		if type(t) ~= "table" then return nil end
		t = t[keys[i]]
	end
	return t
end

local function SetPath(path, value)
	local t, last = ns.db.profile, nil
	for k in path:gmatch("[^.]+") do
		if last then
			if type(t[last]) ~= "table" then t[last] = {} end
			t = t[last]
		end
		last = k
	end
	t[last] = value
end

local function Trim(s) return s and (tostring(s):gsub("^%s+", ""):gsub("%s+$", "")) or "" end
ns.Trim = Trim
local function NonEmpty(v) v = Trim(v); if v ~= "" then return v end end
local function Seconds(v) v = tonumber(v); if v and v >= 0 then return floor(v) end end

local VALIDATE = {
	["summon.keywords"] = NonEmpty, ["summon.msg"] = NonEmpty, ["summon.whisper"] = Trim,
	["soulstone.msg"] = NonEmpty, ["soulstone.whisper"] = Trim,
	["summon.doneAfter"] = Seconds, ["shards.keep"] = Seconds,
}

-- The one place settings change (options pages, windows, slash commands).
function ns.Set(path, value)
	if VALIDATE[path] then value = VALIDATE[path](value) end
	if value == nil then return false end
	SetPath(path, value)
	ns.Apply()
	return true
end

ns.modules = {}
function ns.Module(name)
	local m = { name = name }
	ns.modules[#ns.modules + 1] = m
	return m
end

-- Re-applies everything after a setting or profile change.
function ns.Apply()
	if LDBIcon then
		LDBIcon:Refresh(ADDON, ns.db.profile.minimap)   -- another profile has its own spot
	end
	ns.UI.RepaintAll()
	for _, m in ipairs(ns.modules) do if m.Apply then m:Apply() end end
	ns.UI.RefreshMovers(ns.Get("unlocked"))
	if ns.RefreshOptions then ns.RefreshOptions() end
end

function ns.SoundOn() return ns.db and ns.db.profile.clickSound end

--==========================================================================
--  EVENTS  (modules subscribe with ns.On; one AceEvent registration each)
--==========================================================================

local handlers = {}
function ns.On(event, fn)
	if not handlers[event] then
		handlers[event] = {}
		if PL.registered then PL:RegisterEvent(event, "Dispatch") end
	end
	tinsert(handlers[event], fn)
end

-- One module's error is reported and doesn't keep the event from the others.
local call = securecallfunction or function(fn, ...) return fn(...) end
function PL:Dispatch(event, ...)
	local list = handlers[event]
	for i = 1, #list do call(list[i], ...) end
end

-- Unit events only the player's own matter for (auras, casts, channels, pet)
-- go through a frame registered with RegisterUnitEvent: the game then calls in
-- for "player" alone, not for every raid member, target and nameplate, which
-- in a raid is hundreds of calls a second. Handlers still get (unit, ...).
local playerHandlers, playerFrame = {}, nil
local function PlayerDispatch(_, event, ...)
	local list = playerHandlers[event]
	for i = 1, #list do call(list[i], ...) end
end
local function RegisterPlayerEvent(event)
	if not playerFrame then
		playerFrame = CreateFrame("Frame")
		playerFrame:SetScript("OnEvent", PlayerDispatch)
	end
	if playerFrame.RegisterUnitEvent then playerFrame:RegisterUnitEvent(event, "player")
	else playerFrame:RegisterEvent(event) end
end
function ns.OnPlayer(event, fn)
	if not playerHandlers[event] then
		playerHandlers[event] = {}
		if PL.registered then RegisterPlayerEvent(event) end
	end
	tinsert(playerHandlers[event], fn)
end

-- The same for other units ("target", or two of them): fn gets (unit, ...).
local unitHandlers = {}
local function RegisterUnits(h)
	local f = CreateFrame("Frame")
	f:SetScript("OnEvent", function(_, _, ...) call(h.fn, ...) end)
	if f.RegisterUnitEvent then f:RegisterUnitEvent(h.event, h.unit1, h.unit2)
	else f:RegisterEvent(h.event) end
end
function ns.OnUnit(event, fn, unit1, unit2)
	local h = { event = event, fn = fn, unit1 = unit1, unit2 = unit2 }
	unitHandlers[#unitHandlers + 1] = h
	if PL.registered then RegisterUnits(h) end
end

-- Readable(...) is false when any value is nil or secret.
function ns.Readable(...)
	for i = 1, select("#", ...) do
		local v = select(i, ...)
		if issecret(v) or v == nil then return false end
	end
	return true
end

--==========================================================================
--  CHAT OUT
--==========================================================================

local function Escape(msg) return (tostring(msg):gsub("|", "||")) end

-- The game can block addons from chatting (boss fights); then nothing is said.
local function Send(msg, ...)
	local locked = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
	if locked and locked() then return false end
	SendChat(Escape(msg), ...)
	return true
end

function ns.GroupChannel()
	if IsInRaid() then return "RAID" elseif IsInGroup() then return "PARTY" end
end

-- %t target, %z zone, %n count, %l list.
function ns.Expand(template, vars)
	return (template:gsub("%%(%a)", function(k) return vars[k] and tostring(vars[k]) or ("%" .. k) end))
end

-- Say/Yell outside instances need a click; from events it falls back to the group.
function ns.Announce(msg, fromClick)
	local mode, ch = ns.db.profile.announce, nil
	if mode == "AUTO" then ch = ns.GroupChannel()
	elseif mode == "RAID" then ch = IsInRaid() and "RAID" or ns.GroupChannel()
	elseif mode == "PARTY" then ch = IsInGroup() and "PARTY" or nil
	elseif mode == "SAY" then ch = (fromClick or IsInInstance()) and "SAY" or ns.GroupChannel()
	end
	if ch and Send(msg, ch) then return ch end
end

-- An empty whisper message means no whisper.
function ns.Whisper(name, msg)
	if Trim(msg) == "" or not ns.db.profile.whisperTarget then return end
	local to = ns.FullName(name)
	if to and to ~= ns.UnitFullName("player") and to ~= UnitName("player") then
		Send(msg, "WHISPER", nil, to)
	end
end

--==========================================================================
--  NAMES AND GROUP ROSTER
--==========================================================================

-- WoW Forever names contain a space ("Pytte Soulreaper") that chat senders may
-- carry as a hyphen, and cross-realm names add "-Realm". Keys normalize both.
function ns.NameKey(name)
	return (name:gsub("%-", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""):lower())
end
function ns.DisplayName(name)
	return (name:gsub("%-", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

-- A unit's full name. On WoW Forever UnitName's second value is the surname
-- (retail: the realm); whispers and the summon list need "First Surname".
function ns.UnitFullName(unit)
	local ok, name, second = pcall(UnitName, unit)
	if not ok or not ns.Readable(name) or name == "" then return nil end
	if ns.Readable(second) and second ~= "" then
		local tail = " " .. second
		if name:sub(-#tail) ~= tail then name = name .. tail end
	end
	return name
end

local roster = {}   -- name key -> unit token
local rosterStale = false
local function AddToRoster(unit)
	if not UnitExists(unit) then return end
	local name = ns.UnitFullName(unit)
	if name then roster[ns.NameKey(name)] = unit end
end
local function BuildRoster()
	rosterStale = false
	wipe(roster)
	local prefix, n = IsInRaid() and "raid" or "party", IsInRaid() and 40 or 4
	AddToRoster("player")
	for i = 1, n do AddToRoster(prefix .. i) end
end
ns.On("PLAYER_ENTERING_WORLD", BuildRoster)

-- GROUP_ROSTER_UPDATE comes in bursts (a raid forming, people moving groups):
-- the roster is marked stale, rebuilt by its first reader or on the next
-- frame, and the modules that follow the group (ns.OnRoster) refresh once
-- then instead of once per event.
local rosterListeners, rosterQueued = {}, false
function ns.OnRoster(fn) rosterListeners[#rosterListeners + 1] = fn end
local function RosterSettled()
	rosterQueued = false
	if rosterStale then BuildRoster() end
	for i = 1, #rosterListeners do rosterListeners[i]() end
end
ns.On("GROUP_ROSTER_UPDATE", function()
	rosterStale = true
	if not rosterQueued then
		rosterQueued = true
		C_Timer.After(0, RosterSettled)
	end
end)

-- Unit token for a player name in the group (exact, then ignoring a realm).
function ns.UnitFor(name)
	if not ns.Readable(name) then return nil end
	if rosterStale then BuildRoster() end
	local key = ns.NameKey(name)
	if roster[key] then return roster[key] end
	for k, unit in pairs(roster) do
		if k:sub(1, #key + 1) == key .. " " or key:sub(1, #k + 1) == k .. " " then return unit end
	end
end
ns.BuildRoster = BuildRoster

-- "First Surname" for a name from chat, a spell target or a unit: group members
-- by their unit, others cleaned up (a "-Realm" dropped, "First-Surname" spaced).
-- Forever has no realms, so this is also the whisper target.
function ns.FullName(name)
	if not ns.Readable(name) or name == "" then return nil end
	local unit = ns.UnitFor(name)
	local full = unit and ns.UnitFullName(unit)
	if full then return full end
	if name:find(" ") then name = name:gsub("%-.*$", "") end
	return ns.DisplayName(name)
end

-- A group member's zone. The raid roster knows it for everyone in a raid; in a
-- party it's the name of the map they are on.
local function ZoneOf(unit)
	local index = tonumber(unit:match("^raid(%d+)$"))
	if index and GetRaidRosterInfo then
		local zone = select(7, GetRaidRosterInfo(index))
		if ns.Readable(zone) and zone ~= "" then return zone end
	end
	local id = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit(unit)
	local info = ns.Readable(id) and C_Map.GetMapInfo(id)
	if info and ns.Readable(info.name) and info.name ~= "" then return info.name end
end

-- Yards between you and a group member. Only known on the same continent: the
-- game gives no positions inside instances.
local function YardsTo(unit)
	if not UnitPosition then return nil end
	local x, y, _, map = UnitPosition(unit)
	local px, py, _, pmap = UnitPosition("player")
	if not ns.Readable(x, y, map, px, py, pmap) or map ~= pmap then return nil end
	return ((x - px) ^ 2 + (y - py) ^ 2) ^ 0.5
end

-- Where someone in your group is, for the summon queue and menu:
-- "450 yd · Stranglethorn Vale", and whether they're already next to you.
local NEXT_TO_YOU = 40
function ns.Where(name)
	local unit = ns.UnitFor(name)
	if not unit then return "", false end
	local online = UnitIsConnected(unit)
	if ns.Readable(online) and not online then return "offline", false end
	local zone, yards = ZoneOf(unit), YardsTo(unit)
	local far = yards and (yards >= 1000 and format("%.1fk yd", yards / 1000) or format("%d yd", floor(yards + 0.5)))
	return far and zone and far .. " · " .. zone or far or zone or "", yards ~= nil and yards <= NEXT_TO_YOU
end

--==========================================================================
--  SPELLS AND ITEMS
--==========================================================================

-- Localized spell name from an id (nil if the id doesn't exist on this client).
function ns.SpellName(id)
	local ok, name = pcall(C_Spell.GetSpellName, id)
	if ok and ns.Readable(name) then return name end
end

function ns.SpellIcon(id)
	local ok, icon = pcall(C_Spell.GetSpellTexture, id)
	if ok and ns.Readable(icon) then return icon end
	return 134400   -- question mark
end

function ns.KnowsSpell(id)
	local fns = { IsPlayerSpell or false, IsSpellKnown or false, C_SpellBook and C_SpellBook.IsSpellKnown or false }
	for _, fn in ipairs(fns) do
		local ok, has = pcall(fn, id)
		if ok and ns.Readable(has) and has then return true end
	end
	return false
end

local GetItemCount = C_Item and C_Item.GetItemCount or GetItemCount
local function CountOf(id)
	local c = GetItemCount(id)
	if ns.Readable(c) then return c end
	return 0
end

-- How many you carry of an item id, or of a list of ids together. Callers on
-- a timer pass a single id, so no table is made for it.
function ns.ItemCount(ids)
	if type(ids) ~= "table" then return CountOf(ids) end
	local n = 0
	for _, id in ipairs(ids) do n = n + CountOf(id) end
	return n
end

ns.SOUL_SHARD = 6265
ns.HEALTHSTONES = { 5512, 19004, 19005, 5511, 19006, 19007, 5509, 19008, 19009, 5510, 19010, 19011, 9421, 19012, 19013 }
ns.SOULSTONES = { 5232, 16892, 16893, 16895, 16896 }

function ns.FormatTime(s)
	s = max(0, s)
	if s >= 3600 then return format("%dh", floor(s / 3600)) end
	if s >= 60 then return format("%dm", floor(s / 60)) end
	return format("%ds", floor(s))
end

--==========================================================================
--  SLASH COMMANDS AND MINIMAP
--==========================================================================

local HELP = {
	"/plock  - open the settings",
	"/plock summon  - show/hide the summon queue",
	"/plock menu  - show/hide the summon menu (your group, click to summon)",
	"/plock stats  - show/hide the panel",
	"/plock procs  - preview the proc bar (shows the procs you can get)",
	"/plock auras  - list your buffs with their spell ids",
	"/plock wrack  - show a sample Wrack channel on the Wrack bar",
	"/plock debuffs  - say which boss debuffs your target has",
	"/plock gold [reset]  - gold earned / spent this session (reset starts over)",
	"/plock unlock | lock  - move the panel, proc bar, pet button and queue",
	"/plock profile <name>  - switch to (or create) a profile",
	"/plock resetpos  - put every frame back in its default spot",
}

function PL:SlashCmd(input)
	local cmd, rest = self:GetArgs(input, 2)
	cmd = cmd and cmd:lower() or ""
	if cmd == "" or cmd == "options" or cmd == "config" or cmd == "settings" then
		ns.OpenOptions()
	elseif cmd == "summon" or cmd == "queue" then
		ns.ToggleQueue()
	elseif cmd == "menu" then
		ns.ToggleSummonMenu()
	elseif cmd == "stats" then
		ns.Set("stats.enabled", not ns.Get("stats.enabled"))
	elseif cmd == "procs" then
		ns.ToggleProcPreview()
	elseif cmd == "auras" then
		ns.ListPlayerAuras()
	elseif cmd == "debuffs" or cmd == "curses" then
		ns.DebuffReport()
	elseif cmd == "wrack" then
		ns.WrackTest()
	elseif cmd == "gold" then
		if rest and Trim(rest):lower() == "reset" then ns.GoldReset(); ns.Print("gold session started over.") end
		ns.GoldPrint()
	elseif cmd == "unlock" or cmd == "lock" then
		ns.MoveFrames(cmd == "unlock")
		ns.Print(cmd == "unlock" and "Drag the boxes where you want them, then click Done (or /plock lock)." or "Frames locked.")
	elseif cmd == "profile" and rest and Trim(rest) ~= "" then
		ns.db:SetProfile(Trim(input:match("^%s*%S+%s+(.*)$")))   -- all of it: names can have spaces
		ns.Print("Profile: " .. ns.db:GetCurrentProfile())
	elseif cmd == "resetpos" then
		ns.ResetPositions()
	else
		ns.Print("commands:")
		for _, line in ipairs(HELP) do print("  " .. line) end
	end
end

function ns.ResetPositions()
	ns.db.profile.stats.pos, ns.db.profile.summon.pos = nil, nil
	ns.db.profile.summon.menuPos = nil
	ns.db.profile.pets.pos = nil
	ns.db.profile.debuffs.pos = nil
	ns.db.profile.wrack.pos, ns.db.profile.wrack.inBar = nil, true
	ns.db.profile.procs.pos, ns.db.profile.procs.attach = nil, true
	ns.db.profile.procs.x, ns.db.profile.procs.y = 0, 0
	ns.Apply()
	ns.Print("Frame positions reset.")
end

--==========================================================================
--  LIFECYCLE
--==========================================================================

function PL:OnInitialize()
	if not ns.IS_WARLOCK then
		self:SetEnabledState(false)
		-- The game can't load an addon for one class only, so it switches itself off for
		-- this character (never for the others): from the next login it isn't loaded here.
		local guid = UnitGUID("player")
		if C_AddOns and C_AddOns.DisableAddOn and ns.Readable(guid) then pcall(C_AddOns.DisableAddOn, ADDON, guid) end
		for _, name in ipairs({ "plock", "lockforever" }) do
			self:RegisterChatCommand(name, function() ns.Print("is a warlock addon. It does nothing on this character, and from your next login it isn't loaded here.") end)
		end
		return
	end
	ns.db = LibStub("AceDB-3.0"):New(ADDON .. "DB", ns.defaults, true)
	for _, cb in ipairs({ "OnProfileChanged", "OnProfileCopied", "OnProfileReset" }) do
		ns.db.RegisterCallback(ns, cb, function() ns.Apply() end)
	end
	for _, m in ipairs(ns.modules) do if m.Init then m:Init() end end

	if LDB and LDBIcon then
		LDBIcon:Register(ADDON, LDB:NewDataObject(ADDON, {
			type = "launcher", text = "Lock Forever", icon = ns.UI.ICON,
			OnClick = function(_, button)
				if button == "RightButton" then ns.OpenOptions()
				elseif IsShiftKeyDown() then ns.MoveFrames(not ns.Get("unlocked"))
				else ns.ToggleQueue() end
			end,
			OnTooltipShow = function(tt)
				tt:AddLine("|cff9482c9Lock|r |cffffffffForever|r  " .. ns.Version())
				tt:AddLine("|cffffffffLeft-click:|r summon queue")
				tt:AddLine("|cffffffffShift-click:|r " .. (ns.Get("unlocked") and "lock" or "unlock") .. " frames")
				tt:AddLine("|cffffffffRight-click:|r settings")
				tt:AddLine("|cff9ba7c8Profile: " .. ns.db:GetCurrentProfile() .. "|r")
			end,
		}), ns.db.profile.minimap)
	end
	for _, name in ipairs({ "plock", "lockforever" }) do self:RegisterChatCommand(name, "SlashCmd") end
	if ns.BuildOptions then ns.BuildOptions() end
end

function PL:OnEnable()
	self.registered = true
	for event in pairs(handlers) do self:RegisterEvent(event, "Dispatch") end
	for event in pairs(playerHandlers) do RegisterPlayerEvent(event) end
	for _, h in ipairs(unitHandlers) do RegisterUnits(h) end
	for _, m in ipairs(ns.modules) do if m.Enable then m:Enable() end end
	ns.Apply()
	if ns.db.profile.loginMessage then
		ns.Print("loaded. |cff59f0dc/plock|r for settings, |cff59f0dc/plock summon|r for the summon queue.")
	end
end
