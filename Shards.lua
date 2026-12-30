-- Lock Forever - shard cleanup: keeps your Soul Shards at the number you choose
-- by deleting one extra each time you press a movement key (or any key).
--
-- The game lets an addon delete an item only inside a real key press or
-- click, one item per press. A keyboard frame that passes every key on to the
-- game (SetPropagateKeyboardInput) sees each press; when it's a movement key
-- and you carry more shards than you keep, one shard is picked up and deleted.
-- Your keys still work as normal.
--
-- Never touched: shards in a soul bag (unless you allow it), a stack that's
-- locked (in a trade or mail), anything while the cursor holds an item, a
-- mailbox / bank / vendor / trade / auction window is open, or the bags are
-- still loading after a loading screen. Out of combat only, unless allowed.
local _, ns = ...
local M = ns.Module("Shards")

local SHARD = ns.SOUL_SHARD
local LOAD_WAIT, THROTTLE = 5, 0.4
-- The gem pick-up / put-down sounds, muted for the moment of a delete.
local GEM_SOUNDS = { 567568, 567574 }

local MOVEMENT = {
	MOVEFORWARD = true, MOVEBACKWARD = true, STRAFELEFT = true, STRAFERIGHT = true,
	TURNLEFT = true, TURNRIGHT = true, JUMP = true, TOGGLEAUTORUN = true,
	MOVEANDSTEER = true, ASCEND = true, DESCEND = true,
}
local BUSY = { "MailFrame", "SendMailFrame", "TradeFrame", "BankFrame", "MerchantFrame",
	"AuctionFrame", "AuctionHouseFrame", "GuildBankFrame" }

local readyAt = GetTime() + LOAD_WAIT
local lastDelete = 0
M.deleted = 0
-- A bag scan reads every slot (a new table each), and movement keys are
-- pressed all the time. Once a scan finds nothing to delete, presses skip the
-- scan until a bag event or a setting change says the bags may differ, or
-- RESCAN seconds have passed.
local RESCAN = 5
local settled, settledAt = false, 0
local function Unsettle() settled = false end

local function LastBag()
	local last = 4
	for _, n in ipairs({ NUM_TOTAL_EQUIPPED_BAG_SLOTS, NUM_BAG_SLOTS }) do
		n = tonumber(n)
		if n and n > last then last = n end
	end
	return last
end

-- Bag type: 0 = a normal bag, another number = a special bag (soul bag),
-- nil while not known yet (right after login).
local function Family(bag)
	if bag == 0 then return 0 end
	if (C_Container.GetContainerNumSlots(bag) or 0) == 0 then return 0 end
	local _, family = C_Container.GetContainerNumFreeSlots(bag)
	return family
end

-- Total shards carried, and where to take one from: a normal bag first, a
-- soul bag only when allowed. unknown = a bag's type isn't loaded yet.
local function FindShards(keepSoulBag)
	local total, pick, soulPick, unknown = 0, nil, nil, false
	for bag = 0, LastBag() do
		local family = Family(bag)
		if family == nil then unknown = true end
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and info.itemID == SHARD and not info.isLocked then
				local n = info.stackCount or 1
				total = total + n
				if family ~= 0 then
					soulPick = soulPick or { bag, slot, n }
				else
					pick = pick or { bag, slot, n }
				end
			end
		end
	end
	if not pick and not keepSoulBag then pick = soulPick end
	return total, pick, unknown
end
M.FindShards = FindShards

local function Busy()
	for _, name in ipairs(BUSY) do
		local f = _G[name]
		if f and f.IsVisible and f:IsVisible() then return true end
	end
	return false
end

local function IsMovementKey(key)
	if not key then return false end
	local mods = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "")
	local action = GetBindingAction(mods .. key, true)
	if (not action or action == "") and mods ~= "" then action = GetBindingAction(key, true) end
	return action and MOVEMENT[action] or false
end

local function DeleteOne()
	local cfg = ns.db.profile.shards
	if not cfg.enabled then return end
	local now = GetTime()
	if now < readyAt or now - lastDelete < THROTTLE then return end
	if InCombatLockdown() and not cfg.inCombat then return end
	if CursorHasItem() or Busy() then return end
	if settled and now - settledAt < RESCAN then return end
	local total, pick, unknown = FindShards(cfg.keepSoulBag)
	if unknown or total <= (cfg.keep or 0) or not pick then
		settled, settledAt = not unknown, now
		return
	end
	local bag, slot, stack = pick[1], pick[2], pick[3]

	lastDelete = now
	for _, id in ipairs(GEM_SOUNDS) do pcall(MuteSoundFile, id) end
	C_Timer.After(1, function() for _, id in ipairs(GEM_SOUNDS) do pcall(UnmuteSoundFile, id) end end)
	if stack > 1 then
		C_Container.SplitContainerItem(bag, slot, 1)
	else
		C_Container.PickupContainerItem(bag, slot)
	end
	local kind, itemID = GetCursorInfo()
	if kind == "item" and itemID == SHARD then
		DeleteCursorItem()
		if GetCursorInfo() then ClearCursor(); return end   -- the game refused: put it back
		M.deleted = M.deleted + 1
	elseif kind then
		ClearCursor()   -- not a shard after all: put it back untouched
	end
end

local keys
local function OnKeyDown(_, key)
	local cfg = ns.db and ns.db.profile.shards
	if not (cfg and cfg.enabled) then return end
	if cfg.anyKey or IsMovementKey(key) then DeleteOne() end
end

-- Soul Shard Auto Deleter does the same job: take its number the first time,
-- and say so while both are on.
local function OtherDeleter()
	local A = C_AddOns
	return A and A.IsAddOnLoaded and A.IsAddOnLoaded("SoulShardAutoDeleter")
		and type(SoulShardAutoDeleterDB) == "table" and SoulShardAutoDeleterDB.enabled
end
M.OtherDeleter = OtherDeleter

function M:Init()
	keys = CreateFrame("Frame", nil, UIParent)
	keys:EnableKeyboard(true)
	keys:SetPropagateKeyboardInput(true)
	keys:SetScript("OnKeyDown", OnKeyDown)
end

function M:Enable()
	local cfg = ns.db.profile.shards
	local ssad = type(SoulShardAutoDeleterDB) == "table" and SoulShardAutoDeleterDB
	if not cfg.imported and ssad and tonumber(ssad.cap) then
		cfg.keep = tonumber(ssad.cap)
		if ssad.keepSoulBag ~= nil then cfg.keepSoulBag = ssad.keepSoulBag and true or false end
		cfg.imported = true
	end
	if cfg.enabled and OtherDeleter() then
		ns.Print("Soul Shard Auto Deleter is on too. Lock Forever now deletes extra shards (keeping "
			.. cfg.keep .. "), so you can turn that addon off.")
	end
end

function M:Apply() Unsettle() end   -- the number kept or the soul bag rule may have changed

ns.On("PLAYER_ENTERING_WORLD", function() readyAt = GetTime() + LOAD_WAIT; Unsettle() end)
ns.On("BAG_UPDATE", Unsettle)
ns.On("BAG_UPDATE_DELAYED", Unsettle)
ns.On("ITEM_LOCK_CHANGED", Unsettle)   -- a locked stack isn't counted; unlocked it is
