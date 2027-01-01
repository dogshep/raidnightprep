local _, ns = ...
local Core = ns.Core

-- What each character has, and what is on its way to them.
local Tracker = {}
ns.Tracker = Tracker

local SUBJECT = "Raid Night Prep #"
local ARRIVAL = 3600
local MAIL_LIFE = 31 * 24 * 3600 -- the game returns or deletes mail before this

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

-- A fresh copy of a starter list, or nil when there is none with that name.
function Tracker.Starter(name)
	for _, specs in pairs(ns.STARTERS) do
		for _, spec in ipairs(specs) do
			if spec.name == name then
				local list = {}
				for i, item in ipairs(spec) do list[i] = { id = item[1], want = item[2] } end
				return list
			end
		end
	end
end

-- The number an item gets when it is added: what the starter lists use, or 20.
function Tracker.UsualWant(id)
	for _, specs in pairs(ns.STARTERS) do
		for _, spec in ipairs(specs) do
			for _, item in ipairs(spec) do
				if item[1] == id then return item[2] end
			end
		end
	end
	return 20
end

-- Points in each talent tree, read the way the game's talent window does. The game's
-- own "current specialization" always says the first tree in Forever.
local function talentTrees()
	local config = C_ClassTalents.GetActiveConfigID()
		or C_SpecializationInfo.GetCombatConfigIDForSpecGroup(C_SpecializationInfo.GetActiveSpecGroup())
	local tree = C_Traits.GetConfigInfo(config).treeIDs[1]
	local groups = C_Traits.GetGroupDisplayInfoByTreeID(tree)
	table.sort(groups, function(a, b) return a.orderIndex < b.orderIndex end)
	local ids, spent, trees = {}, {}, {}
	for i, group in ipairs(groups) do ids[i] = group.groupID end
	for _, info in ipairs(C_Traits.GetGroupCurrencyInfo(config, ids)) do -- skips trees without points
		spent[info.traitNodeGroupID] = info.currencyInfos[1] and info.currencyInfos[1].spent
	end
	for i, group in ipairs(groups) do trees[i] = { name = group.displayName, spent = spent[group.groupID] or 0 } end
	return trees
end

-- The starter list that fits this character, or nil when the talents do not tell.
function Tracker.SpecList()
	local specs = ns.STARTERS[ns.me.class]
	local ok, trees = pcall(talentTrees)
	return specs and ok and Core.SpecList(specs, trees) or nil
end

-- Names of the lists the player has, in a fixed order.
function Tracker.ListNames()
	local names = {}
	for name in pairs(ns.db.lists) do names[#names + 1] = name end
	table.sort(names)
	return names
end

Tracker.EMPTY_LIST = "My own list" -- the one that starts without items

-- Is this list the player's own: made by them, or a starter list they changed?
function Tracker.IsOwnList(name)
	local list, starter = ns.db.lists[name], Tracker.Starter(name)
	if not list then return false end
	if not starter then return name ~= Tracker.EMPTY_LIST or #list > 0 end
	if #list ~= #starter then return true end
	local want = {}
	for _, item in ipairs(starter) do want[item.id] = item.want end
	for _, item in ipairs(list) do
		if want[item.id] ~= item.want or item.alts or item.pos then return true end
	end
	return false
end

-- A starter list that was only picked, not changed, goes again once no raider uses it.
local function dropUnused()
	for name in pairs(ns.db.lists) do
		local used = false
		for _, char in pairs(ns.db.chars) do used = used or char.use[name] end
		if not used and not Tracker.IsOwnList(name) then ns.db.lists[name] = nil end
	end
end

-- For every raider. A starter list can be picked again as it was.
function Tracker.DeleteList(name)
	ns.db.lists[name] = nil
	for _, char in pairs(ns.db.chars) do char.use[name] = nil end
	Tracker.Snapshot()
end

-- Pick a list for a raider or drop it. The first pick makes a copy that can be changed.
function Tracker.UseList(key, name, on)
	if on and not ns.db.lists[name] then ns.db.lists[name] = Tracker.Starter(name) or {} end
	ns.db.chars[key].use[name] = on or nil
	dropUnused()
	Tracker.Snapshot()
end

-- Changes to lists that were saved by an older version.
local function upgrade(db)
	if (db.version or 1) < 2 then -- the first lists had the plain rum by mistake
		for _, list in pairs(db.lists) do
			local has = false
			for _, item in ipairs(list) do has = has or item.id == 21151 end
			for i = #list, 1, -1 do
				if list[i].id == 17048 then
					if has then table.remove(list, i) else list[i].id = 21151 end
				end
			end
		end
	end
	db.version = 2
end

function Tracker.Load()
	local db = RaidNightPrepDB or {}
	RaidNightPrepDB = db
	db.nextTag = db.nextTag or 1
	db.chars = db.chars or {}
	db.lists = db.lists or {}
	upgrade(db)
	ns.db = db

	local key = UnitGUID("player")
	local me = db.chars[key] or { bags = {}, bank = {}, mail = {}, waiting = {}, use = {} }
	me.name, me.side, me.class = fullName(), side(), select(2, UnitClass("player"))
	db.chars[key] = me
	ns.meKey, ns.me = key, me
	dropUnused()

	local cutoff = time() - MAIL_LIFE
	for _, char in pairs(db.chars) do
		char.waiting = char.waiting or {}
		for id, waiting in pairs(char.waiting) do
			if waiting.at < cutoff then char.waiting[id] = nil end
		end
		for i = #char.mail, 1, -1 do
			if char.mail[i].sentAt < cutoff then table.remove(char.mail, i) end
		end
	end
end

local function lastBag()
	return NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4
end

-- Calls fn(bag, slot, info) for every filled slot, in the bags unless told otherwise.
function Tracker.EachSlot(fn, first, last)
	for bag = first or 0, last or lastBag() do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info then fn(bag, slot, info) end
		end
	end
end

-- itemID -> stacks that can be mailed right now. With `inBank`, the ones in the open bank.
function Tracker.Mailable(inBank)
	local tabs = Enum.BagIndex
	local stacks, totals = {}, {}
	Tracker.EachSlot(function(bag, slot, info)
		if not info.isBound and not info.isLocked then
			local id = info.itemID
			stacks[id] = stacks[id] or {}
			table.insert(stacks[id], { bag = bag, slot = slot, count = info.stackCount })
			totals[id] = (totals[id] or 0) + info.stackCount
		end
	end, inBank and tabs.CharacterBankTab_1, inBank and tabs.CharacterBankTab_9)
	return totals, stacks
end

function Tracker.SetBankOpen(open)
	ns.bankOpen = open
	if open then Tracker.Snapshot() end
end

function Tracker.Snapshot()
	local me = ns.me
	local bags = {}
	Tracker.EachSlot(function(_, _, info)
		bags[info.itemID] = (bags[info.itemID] or 0) + info.stackCount
	end)
	me.bags = bags
	-- The bank may read as empty until it has been opened, so a stored number is only
	-- lowered while it is open. Everything in it is noted then, so an item that joins a
	-- list later is known at once.
	if ns.bankOpen then
		local tabs = Enum.BagIndex
		me.bank = {}
		Tracker.EachSlot(function(_, _, info)
			me.bank[info.itemID] = (me.bank[info.itemID] or 0) + info.stackCount
		end, tabs.CharacterBankTab_1, tabs.CharacterBankTab_9)
	end
	for _, list in pairs(ns.db.lists) do
		for _, item in ipairs(list) do
			for _, id in ipairs(Core.Ids(item)) do
				local n = C_Item.GetItemCount(id, true) - C_Item.GetItemCount(id)
				if n > 0 then me.bank[id] = n end
			end
		end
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

-- Bought items come by mail. They count as on their way from the moment they are paid.
function Tracker.Bought(id, count)
	ns.me.waiting[id] = { count = Core.Waiting(ns.me, id) + count, at = time() }
end

local lastInbox -- itemID -> count at the previous look, since the mailbox was opened

function Tracker.MailOpened() lastInbox = nil end

-- Items in letters that are not from this add-on. What is gone since the last look was
-- taken. What was bought but is not there yet gets an hour to arrive.
local function scanLoose(inbox, complete)
	local waiting, before = ns.me.waiting, lastInbox or {}
	local ids = {}
	for id in pairs(inbox) do ids[id] = true end
	for id in pairs(waiting) do ids[id] = true end
	for id in pairs(ids) do
		local now = inbox[id] or 0
		local taken = math.max(0, (before[id] or 0) - now)
		local count = math.max(Core.Waiting(ns.me, id) - taken, now)
		local at = waiting[id] and waiting[id].at or time()
		if complete and time() - at > ARRIVAL then count = now end
		waiting[id] = count > 0 and { count = count, at = at } or nil
	end
	lastInbox = inbox
end

-- Match the open inbox with the letters we know about.
function Tracker.ScanInbox()
	local shown, total = GetInboxNumItems()
	local present, loose = {}, {}
	for i = 1, shown do
		local _, _, _, subject, _, cod, _, _, _, returned = GetInboxHeaderInfo(i)
		local tag = subject and tonumber(subject:match("^" .. SUBJECT .. "(%d+)$"))
		local items = {}
		if tag and returned then
			for _, char in pairs(ns.db.chars) do dropLetter(char, tag) end
		elseif tag then
			present[tag] = items
		end
		if not tag or returned then items = loose end
		if (cod or 0) == 0 then -- an item that still has to be paid for does not count
			for a = 1, ATTACHMENTS_MAX_RECEIVE do
				local _, id, _, count = GetInboxItem(i, a)
				if id then items[id] = (items[id] or 0) + count end
			end
		end
	end
	scanLoose(loose, shown == total)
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

-- Characters that can get the leftovers, by name.
function Tracker.BankToons()
	local keys = {}
	for key, char in pairs(ns.db.chars) do
		if key ~= ns.meKey and not char.raider and char.side == ns.me.side then keys[#keys + 1] = key end
	end
	table.sort(keys, function(a, b) return ns.db.chars[a].name < ns.db.chars[b].name end)
	return keys
end

-- The one that was picked. With only one to pick from, that one.
function Tracker.BankToon()
	local keys = Tracker.BankToons()
	for _, key in ipairs(keys) do
		if key == ns.db.bankToon then return key end
	end
	return #keys == 1 and keys[1] or nil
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

-- Cannot be mailed or bought. The game knows once it has loaded the item.
local soulbound = setmetatable({}, { __index = function(_, id)
	return ns.SOULBOUND[id] or select(14, C_Item.GetItemInfo(id)) == 1
end })

function Tracker.Rows()
	local key = Tracker.Viewed()
	if not key then return {}, nil end
	return Core.Plan(ns.db, key, ns.meKey, (Tracker.Mailable()), Tracker.ListNames(), soulbound, ns.skip), key
end

-- Lists ------------------------------------------------------------------------------

local function contains(item, ids)
	for _, known in ipairs(Core.Ids(item)) do
		for _, id in ipairs(ids) do if known == id then return true end end
	end
	return false
end

-- Name an entry after the first of `ids`, with the others as its alternatives.
local function setIds(item, ids)
	item.id, item.alts = ids[1], #ids > 1 and { unpack(ids, 2) } or nil
end

local function without(ids, gone)
	local out = {}
	for _, id in ipairs(ids) do if id ~= gone then out[#out + 1] = id end end
	return out
end

-- Set an item's number on some lists. It counts for its alternatives too, but 0 only takes
-- out the item itself. `mustExist` leaves lists alone that do not have it.
function Tracker.SetWant(id, want, use, mustExist)
	want = math.max(0, math.min(9999, math.floor(want)))
	for name in pairs(use) do
		local list, found = ns.db.lists[name] or {}, false
		for i = #list, 1, -1 do
			if contains(list[i], { id }) then
				found = true
				if want > 0 then
					list[i].want = want
				elseif list[i].alts then
					setIds(list[i], without(Core.Ids(list[i]), id))
				else
					table.remove(list, i)
				end
			end
		end
		if not found and not mustExist and want > 0 then
			table.insert(list, { id = id, want = want })
		end
	end
	Tracker.Snapshot()
end

-- Make these items one entry, named after the first, on every list that has any of them.
function Tracker.Group(ids, want, use, pos)
	for name in pairs(use) do
		local list, entry = ns.db.lists[name] or {}, nil
		for i = #list, 1, -1 do
			if contains(list[i], ids) then
				if entry then table.remove(list, entry) end
				entry = i
			end
		end
		if entry then
			setIds(list[entry], ids)
			list[entry].want, list[entry].pos = want, pos or list[entry].pos
		end
	end
	Tracker.Snapshot()
end

-- Turn an alternative back into an entry of its own, right after the one it was part of.
function Tracker.Ungroup(id, use)
	for name in pairs(use) do
		local list = ns.db.lists[name] or {}
		for i = #list, 1, -1 do
			if list[i].alts and contains(list[i], { id }) then
				setIds(list[i], without(Core.Ids(list[i]), id))
				table.insert(list, i + 1, { id = id, want = list[i].want, pos = list[i].pos })
			end
		end
	end
	Tracker.Snapshot()
end

-- Remember the order of these rows on the lists in use. An entry that is added later has
-- no place yet and comes last.
function Tracker.SetOrder(rows, use)
	for name in pairs(use) do
		for _, item in ipairs(ns.db.lists[name] or {}) do
			for i, row in ipairs(rows) do
				if contains(item, row.ids) then item.pos = i end
			end
		end
	end
end

-- Items the add box can find: the known names, and whatever any of
-- my characters carries. itemID -> names, the game's own name first.
function Tracker.Findable()
	local names = {}
	local function add(id, name)
		if not names[id] then
			names[id] = { C_Item.GetItemNameByID(id) }
			if not names[id][1] then C_Item.RequestLoadItemDataByID(id) end
		end
		if name and name ~= names[id][1] then table.insert(names[id], name) end
	end
	for id, name in pairs(ns.NAMES) do add(id, name) end
	for _, char in pairs(ns.db.chars) do
		for id in pairs(char.bags) do add(id) end
		for id in pairs(char.bank) do add(id) end
	end
	for id, known in pairs(names) do
		if not known[1] then names[id] = nil end
	end
	return names
end
