-- Pytte Lock - soulstones: announce and whisper when you stone someone, keep a
-- 30 minute timer (saved per character, survives /reload) and notice when the
-- stoned player dies (the stone is spent then: they take it or lose it).
local _, ns = ...
local M = ns.Module("soulstone")
local format = string.format

local DURATION = 30 * 60
local SOULSTONE_SPELLS = { 20707, 20762, 20763, 20764, 20765 }   -- Soulstone Resurrection ranks
local pending = {}   -- castGUID -> target name

local function IsSoulstoneSpell(spellID)
	if not ns.Readable(spellID) then return false end
	for _, id in ipairs(SOULSTONE_SPELLS) do if id == spellID then return true end end
	local name = ns.SpellName(spellID)
	return name ~= nil and name == ns.SpellName(SOULSTONE_SPELLS[1])
end

local function State() return ns.db.char.soulstone end

-- Seconds left on the soulstone you placed, or nil.
function ns.SoulstoneLeft()
	local s = State()
	if s and s.expires and s.expires > time() then return s.expires - time(), s.target end
end

function ns.SoulstoneStatusText()
	local left, target = ns.SoulstoneLeft()
	if left then return format("|cff4dd17a%s|r |cff9ba7c8%s|r", target, ns.FormatTime(left)) end
	local cd, s = ns.SoulstoneItemCooldown(), State()
	if cd and cd > 0 and s and s.died then
		return format("|cfff87171%s died|r |cff9ba7c8%s|r", s.target, ns.FormatTime(cd))
	end
	if cd == nil then return "|cfff87171none in bags|r" end
	if cd > 0 then return "|cff9ba7c8cooldown " .. ns.FormatTime(cd) .. "|r" end
	return "|cfffacc14ready - not placed|r"
end

-- Death watch: the stoned player's group unit (the roster, so raid/party/player).
-- UnitIsDeadOrGhost can be secret in combat; then we look again when it ends.
local Watch
local function CheckDeath(unit)
	local s = State()
	if not s or not s.target or not ns.SoulstoneLeft() then return Watch() end
	local their = ns.UnitFor(s.target)
	if not their or (unit and unit ~= their) then return end
	local ok, dead = pcall(UnitIsDeadOrGhost, their)
	if not ok or not ns.Readable(dead) or not dead then return end
	s.expires, s.died = nil, time()
	Watch()
	if ns.Get("soulstone.enabled") and ns.Get("soulstone.died") then
		ns.Print(format("|cfff87171%s died|r - your soulstone is spent.", s.target))
	end
end

-- UNIT_HEALTH and UNIT_FLAGS fire for every unit in a raid many times a
-- second, and only the stoned player's matter: the game is asked for that one
-- unit's alone, and only while a stone is up. Re-aimed when the group changes.
local WATCH_EVENTS = { "UNIT_HEALTH", "UNIT_FLAGS" }
local watcher, watched
function Watch()
	local s = State()
	local unit = s and s.target and ns.SoulstoneLeft() and ns.UnitFor(s.target) or nil
	if unit == watched then return end
	watched = unit
	if not watcher then
		watcher = CreateFrame("Frame")
		watcher:SetScript("OnEvent", function(_, _, u) CheckDeath(u) end)
	end
	watcher:UnregisterAllEvents()
	if not unit then return end
	for _, e in ipairs(WATCH_EVENTS) do
		if watcher.RegisterUnitEvent then watcher:RegisterUnitEvent(e, unit) else watcher:RegisterEvent(e) end
	end
end

ns.OnPlayer("UNIT_SPELLCAST_SENT", function(unit, target, castGUID, spellID)
	if unit ~= "player" or not ns.Readable(castGUID) or not IsSoulstoneSpell(spellID) then return end
	pending[castGUID] = ns.Readable(target) and target ~= "" and target or nil
end)

ns.OnPlayer("UNIT_SPELLCAST_SUCCEEDED", function(unit, castGUID, spellID)
	if unit ~= "player" or not IsSoulstoneSpell(spellID) then return end
	local target = ns.Readable(castGUID) and pending[castGUID]
	if not target then
		target = ns.UnitFullName("target")
	end
	target = target and (ns.FullName(target) or target)
	if ns.Readable(castGUID) then pending[castGUID] = nil end
	if not target then return end
	ns.db.char.soulstone = { target = ns.DisplayName(target), expires = time() + DURATION }
	Watch()
	if ns.Get("soulstone.enabled") then
		ns.Announce(ns.Expand(ns.Get("soulstone.msg"), { t = ns.DisplayName(target) }))
		ns.Whisper(target, ns.Expand(ns.Get("soulstone.whisper"), { t = ns.DisplayName(target) }))
	end
end)

ns.On("PLAYER_ENTERING_WORLD", function() Watch() end)
ns.On("PLAYER_REGEN_ENABLED", function() CheckDeath() end)
ns.OnRoster(function() CheckDeath(); Watch() end)

function M:Init()
	ns.db.char.soulstone = ns.db.char.soulstone or nil
end
