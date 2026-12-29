local _, ns = ...
local Core = ns.Core

-- What each character has, and what is on its way to them.
local Tracker = {}
ns.Tracker = Tracker

local SUBJECT = "Raid Night Prep #"
local MAIL_LIFE = 31 * 24 * 3600 -- the game returns or deletes mail before this
local bankOpen = false

local function fullName()
	local first, surname = UnitNameUnmodified("player")
	if surname and surname ~= "" then
		return first .. Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. surname
	end
	return first
end

-- Characters can only mail each other inside one faction and ruleset. Realm names
-- are being removed from the Forever client, so the rules are used instead.
local function side()
	local parts = { UnitFactionGroup("player") or "?" }
	local rules = Enum.GameRule
	for _, rule in ipairs({ "HardcoreRuleset", "PvPRuleset", "RPRuleset" }) do
		if rules and rules[rule] and C_GameRules.IsGameRuleActive(rules[rule]) then
			parts[#parts + 1] = rule
		end
	end
	return table.concat(parts, "/")
end

function Tracker.DefaultLists()
	local lists = {}
	for name, items in pairs(ns.DEFAULT_LISTS) do
		lists[name] = {}
		for i, item in ipairs(items) do lists[name][i] = { id = item[1], want = item[2] } end
	end
	return lists
end

function Tracker.Load()
	local db = RaidNightPrepDB or {}
	RaidNightPrepDB = db
	db.version = 1
	db.nextTag = db.nextTag or 1
	db.chars = db.chars or {}
	db.lists = db.lists or Tracker.DefaultLists()
	db.buffMinutes = db.buffMinutes or 20
	ns.db = db

	local key = UnitGUID("player")
	local me = db.chars[key] or { bags = {}, bank = {}, mail = {}, use = {} }
	me.name, me.side = fullName(), side()
	db.chars[key] = me
	ns.meKey, ns.me = key, me

	local cutoff = time() - MAIL_LIFE
	for _, char in pairs(db.chars) do
		for i = #char.mail, 1, -1 do
			if char.mail[i].sentAt < cutoff then table.remove(char.mail, i) end
		end
	end
end

local function lastBag()
	return NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4
end
Tracker.LastBag = lastBag

-- Calls fn(bag, slot, info) for every filled bag slot.
function Tracker.EachSlot(fn)
	for bag = 0, lastBag() do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info then fn(bag, slot, info) end
		end
	end
end

-- itemID -> stacks that can be mailed right now.
function Tracker.Mailable()
	local stacks, totals = {}, {}
	Tracker.EachSlot(function(bag, slot, info)
		if not info.isBound and not info.isLocked then
			local id = info.itemID
			stacks[id] = stacks[id] or {}
			table.insert(stacks[id], { bag = bag, slot = slot, count = info.stackCount })
			totals[id] = (totals[id] or 0) + info.stackCount
		end
	end)
	return totals, stacks
end

function Tracker.SetBankOpen(open)
	bankOpen = open
	if open then Tracker.Snapshot() end
end

function Tracker.Snapshot()
	local me = ns.me
	local bags = {}
	Tracker.EachSlot(function(_, _, info)
		bags[info.itemID] = (bags[info.itemID] or 0) + info.stackCount
	end)
	me.bags = bags
	-- The bank may read as empty until it has been opened, so a stored number only
	-- changes while it is open, or the first time.
	if bankOpen or not me.bankSeen then
		local bank = {}
		for _, list in pairs(ns.db.lists) do
			for _, item in ipairs(list) do
				local n = C_Item.GetItemCount(item.id, true) - C_Item.GetItemCount(item.id)
				if n > 0 then bank[item.id] = n end
			end
		end
		me.bank = bank
		if bankOpen then me.bankSeen = true end
	end
	me.updated = time()
end

-- Letters -----------------------------------------------------------------------

function Tracker.NewTag()
	local tag = ns.db.nextTag
	ns.db.nextTag = tag + 1
	return tag, SUBJECT .. tag
end

function Tracker.Sent(key, tag, items)
	table.insert(ns.db.chars[key].mail, { tag = tag, items = items, sentAt = time() })
end

local function dropLetter(char, tag)
	for i = #char.mail, 1, -1 do
		if char.mail[i].tag == tag then table.remove(char.mail, i) end
	end
end

-- Match the open inbox with the letters we know about.
function Tracker.ScanInbox()
	local shown, total = GetInboxNumItems()
	local present = {}
	for i = 1, shown do
		local _, _, _, subject, _, _, _, _, _, returned = GetInboxHeaderInfo(i)
		local tag = subject and tonumber(subject:match("^" .. SUBJECT .. "(%d+)$"))
		if tag and returned then
			for _, char in pairs(ns.db.chars) do dropLetter(char, tag) end
		elseif tag then
			local items = {}
			for a = 1, ATTACHMENTS_MAX_RECEIVE do
				local _, id, _, count = GetInboxItem(i, a)
				if id then items[id] = (items[id] or 0) + count end
			end
			present[tag] = items
		end
	end
	local mail = ns.me.mail
	for i = #mail, 1, -1 do
		local letter = mail[i]
		if present[letter.tag] then
			letter.items, letter.seen = present[letter.tag], true
			present[letter.tag] = nil
		elseif letter.seen and shown == total then
			table.remove(mail, i) -- it was here and now it is gone: taken
		end
	end
	for tag, items in pairs(present) do
		if next(items) then
			table.insert(mail, { tag = tag, items = items, sentAt = time(), seen = true })
		end
	end
end

-- Characters ----------------------------------------------------------------------

-- Keys of the raiders I could mail or look at, by name.
function Tracker.Raiders()
	local keys = {}
	for key, char in pairs(ns.db.chars) do
		if char.raider and char.side == ns.me.side then keys[#keys + 1] = key end
	end
	table.sort(keys, function(a, b) return ns.db.chars[a].name < ns.db.chars[b].name end)
	return keys
end

-- The raider the window is about.
function Tracker.Viewed()
	local function ok(key)
		local char = key and ns.db.chars[key]
		return char and char.raider and char.side == ns.me.side
	end
	if ok(ns.viewKey) then return ns.viewKey end
	if ns.me.raider then return ns.meKey end
	if ok(ns.db.sendTo) then return ns.db.sendTo end
	return Tracker.Raiders()[1]
end

function Tracker.NextRaider()
	local keys, now = Tracker.Raiders(), Tracker.Viewed()
	for i, key in ipairs(keys) do
		if key == now then
			ns.viewKey = keys[i % #keys + 1]
			if not ns.me.raider then ns.db.sendTo = ns.viewKey end
			return
		end
	end
end

function Tracker.Rows()
	local key = Tracker.Viewed()
	if not key then return {}, nil end
	return Core.Plan(ns.db, key, ns.meKey, (Tracker.Mailable()), ns.LIST_NAMES, ns.SOULBOUND), key
end

-- Lists ------------------------------------------------------------------------------

-- Set an item's number on some lists. `mustExist` leaves lists alone that do not have it.
function Tracker.SetWant(id, want, use, mustExist)
	want = math.max(0, math.min(9999, math.floor(want)))
	for name in pairs(use) do
		local list, found = ns.db.lists[name], false
		for i = #list, 1, -1 do
			if list[i].id == id then
				found = true
				if want == 0 then table.remove(list, i) else list[i].want = want end
			end
		end
		if not found and not mustExist and want > 0 then
			table.insert(list, { id = id, want = want })
		end
	end
	Tracker.Snapshot()
end
