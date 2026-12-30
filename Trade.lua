-- Lock Forever - trade: a "Give Healthstone" button under the trade window that
-- puts your best healthstone into the first free trade slot. You still press
-- Trade yourself.
local _, ns = ...
local M = ns.Module("trade")
local UI = ns.UI
local format = string.format
-- IS_HEALTHSTONE is built from ns.HEALTHSTONES, so this file loads after Core.lua.

local SLOTS = MAX_TRADABLE_ITEMS or 6
local LAST_BAG = NUM_BAG_SLOTS or 4
local button

-- Bag and slot of the best healthstone that isn't locked (already in a trade or
-- on the cursor). ns.HEALTHSTONES runs from the smallest rank to the biggest.
local function FindHealthstone()
	for i = #ns.HEALTHSTONES, 1, -1 do
		local id = ns.HEALTHSTONES[i]
		for bag = 0, LAST_BAG do
			for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
				if C_Container.GetContainerItemID(bag, slot) == id then
					local info = C_Container.GetContainerItemInfo(bag, slot)
					if not (info and info.isLocked) then return bag, slot end
				end
			end
		end
	end
end

local IS_HEALTHSTONE = {}
for _, id in ipairs(ns.HEALTHSTONES) do IS_HEALTHSTONE[id] = true end

-- First empty trade slot, and whether a healthstone is already offered.
local function TradeSlots()
	local free, offered
	for i = 1, SLOTS do
		local link = GetTradePlayerItemLink(i)
		if not link then
			free = free or i
		elseif ns.Readable(link) and IS_HEALTHSTONE[tonumber(link:match("item:(%d+)"))] then
			offered = true
		end
	end
	return free, offered
end

local function Refresh()
	if not (button and button:IsShown()) then return end
	local n = ns.ItemCount(ns.HEALTHSTONES)
	local _, offered = TradeSlots()
	button:SetText(offered and "Healthstone added" or format("Give Healthstone (%d)", n))
	button:SetDisabled(n == 0 or offered)
	button.tip = n == 0 and "No healthstone in your bags." or offered and "A healthstone is already in the trade."
		or "Puts your best healthstone in the trade. You still press Trade."
end

local function Give()
	local free, offered = TradeSlots()
	if offered then return end
	if not free then return ns.Print("the trade has no free slot.") end
	local bag, slot = FindHealthstone()
	if not bag then return ns.Print("no healthstone in your bags.") end
	ClearCursor()
	C_Container.PickupContainerItem(bag, slot)
	ClickTradeButton(free)
	ClearCursor()   -- if the slot refused it, don't leave it on the cursor
end

local function Build()
	if button or not TradeFrame then return end
	button = UI.Button(TradeFrame, "Give Healthstone", 170, 24, Give, true)
	button:SetPoint("TOPLEFT", TradeFrame, "BOTTOMLEFT", 0, -4)
	button:Hide()
end

local function Show()
	if not ns.Get("trade.healthstone") then return end
	Build()
	if not button then return end
	button:Show()
	Refresh()
end

function M:Init()
	ns.On("TRADE_SHOW", Show)
	ns.On("TRADE_CLOSED", function() if button then button:Hide() end end)
	ns.On("TRADE_PLAYER_ITEM_CHANGED", Refresh)
	ns.On("BAG_UPDATE_DELAYED", Refresh)
end

function M:Apply()
	if button and not ns.Get("trade.healthstone") then button:Hide() end
end
