-- Pytte Lock - gold this session, like ElvUI's gold text: what you earned and
-- spent since you logged in. Kept over /reload (saved per character), started
-- over on a fresh login or with shift-click / "/plock gold reset".
local _, ns = ...
local M = ns.Module("gold")
local format, floor, abs = string.format, math.floor, math.abs

local GREEN, RED, MUTED = "|cff4dd17a", "|cfff87171", "|cff9ba7c8"

-- Like ElvUI: gold is only read once you're logged in. Early in a login or
-- /reload GetMoney() still says 0; reading it then counted your whole purse as
-- spent and then earned again on every /reload.
local function Money()
	if IsLoggedIn and not IsLoggedIn() then return end
	local ok, m = pcall(GetMoney)
	if ok and ns.Readable(m) then return m end
end

local function Session() return ns.db.char.gold end

function ns.GoldReset()
	local m = Money()
	if not m then return end
	ns.db.char.gold = { start = m, last = m, earned = 0, spent = 0, since = time(), unsure = m == 0 or nil }
end

-- Adds what changed since we last looked to earned / spent. Only the game's
-- money events (and a zone change) look, never the panel or tooltip. A 0 that
-- doesn't come from a money event is a reading too early, not a spent purse.
local function Track(fromEvent)
	local s, m = Session(), Money()
	if not m then return end
	if not s then return ns.GoldReset() end
	if m == 0 and s.last > 0 and not fromEvent then return end
	if s.unsure then   -- the session started on a 0 reading: take the first real amount as the start
		if m == 0 then return end
		s.start, s.last, s.unsure = m, m, nil
		return
	end
	local d = m - s.last
	if d > 0 then s.earned = s.earned + d elseif d < 0 then s.spent = s.spent - d end
	s.last = m
end

-- "1,234g 5s 6c". plain = letters without coin colours (for text that has its
-- own colour); short = drop copper once there is gold, silver from 100g up.
function ns.FormatMoney(copper, short, plain)
	copper = floor(abs(copper or 0))
	local g, s, c = floor(copper / 10000), floor(copper / 100) % 100, copper % 100
	local G, S, C = "|cffffd700g|r", "|cffc7c7cfs|r", "|cffeda55fc|r"
	if plain then G, S, C = "g", "s", "c" end
	local t = {}
	if g > 0 then t[#t + 1] = (BreakUpLargeNumbers and BreakUpLargeNumbers(g) or g) .. G end
	if s > 0 and not (short and g >= 100) then t[#t + 1] = s .. S end
	if c > 0 and not (short and g > 0) then t[#t + 1] = c .. C end
	if #t == 0 then return "0" .. C end
	return table.concat(t, " ")
end

-- earned, spent, current money, session start (time()) - or nil.
function ns.GoldSession()
	local s = Session()
	if s then return s.earned, s.spent, s.last, s.since end
end

-- Stats panel value: "+12g 30s" green, "-3g" red.
function ns.GoldText()
	local earned, spent = ns.GoldSession()
	if not earned then return "" end
	local net = earned - spent
	if net == 0 then return MUTED .. "+0|r" end
	return (net > 0 and GREEN .. "+" or RED .. "-") .. ns.FormatMoney(net, true, true) .. "|r"
end

function ns.GoldTooltip(tt)
	local earned, spent, now, since = ns.GoldSession()
	if not earned then return end
	local net = earned - spent
	tt:AddLine("Gold this session", 1, 1, 1)
	tt:AddDoubleLine("Earned", ns.FormatMoney(earned), 0.61, 0.65, 0.78, 1, 1, 1)
	tt:AddDoubleLine("Spent", ns.FormatMoney(spent), 0.61, 0.65, 0.78, 1, 1, 1)
	if net >= 0 then
		tt:AddDoubleLine("Profit", ns.FormatMoney(net), 0.3, 0.82, 0.48, 1, 1, 1)
	else
		tt:AddDoubleLine("Deficit", ns.FormatMoney(net), 0.97, 0.44, 0.44, 1, 1, 1)
	end
	tt:AddLine(" ")
	tt:AddDoubleLine("Total", ns.FormatMoney(now), 0.61, 0.65, 0.78, 1, 1, 1)
	tt:AddDoubleLine("Session", ns.FormatTime(time() - since), 0.61, 0.65, 0.78, 1, 1, 1)
	tt:AddLine("Shift-click: start a new session", 0.61, 0.65, 0.78)
end

function ns.GoldPrint()
	local earned, spent = ns.GoldSession()
	if not earned then return end
	local net = earned - spent
	ns.Print(format("this session: earned %s, spent %s, %s %s.", ns.FormatMoney(earned), ns.FormatMoney(spent),
		net >= 0 and GREEN .. "profit|r" or RED .. "deficit|r", ns.FormatMoney(net)))
end

ns.On("PLAYER_MONEY", function() Track(true) end)
ns.On("PLAYER_ENTERING_WORLD", function(isInitialLogin)
	if isInitialLogin == true then ns.GoldReset() else Track() end
end)
