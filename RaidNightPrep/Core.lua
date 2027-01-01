local _, ns = ...

-- Decisions only. Nothing in this file calls the game.
local Core = {}
ns.Core = Core

-- The items that count for an entry of a list: the one it is named after, then its alternatives.
function Core.Ids(item)
	local ids = { item.id }
	for _, id in ipairs(item.alts or {}) do ids[#ids + 1] = id end
	return ids
end

-- Joins what the picked lists ask for into rows, in the player's order:
-- { id =, ids = every item that counts, want = }. Entries that share an item become one
-- row, and the larger number wins. Also returns itemID -> row.
function Core.Targets(lists, use, listNames)
	local all, seen = {}, {}
	for _, name in ipairs(listNames) do
		for _, item in ipairs(use and use[name] and lists[name] or {}) do
			local ids, row = Core.Ids(item), nil
			for _, id in ipairs(ids) do
				if seen[id] and (not row or seen[id].at < row.at) then row = seen[id] end
			end
			if not row then
				row = { id = item.id, ids = {}, want = item.want, pos = item.pos, at = #all + 1 }
				all[#all + 1] = row
			end
			local function join(from)
				row.want = math.max(row.want, from.want)
				row.pos = row.pos and from.pos and math.min(row.pos, from.pos) or row.pos or from.pos
			end
			join(item)
			for _, id in ipairs(ids) do
				local other = seen[id]
				if not other then
					row.ids[#row.ids + 1], seen[id] = id, row
				elseif other ~= row then
					join(other)
					other.gone = true
					for _, moved in ipairs(other.ids) do row.ids[#row.ids + 1], seen[moved] = moved, row end
				end
			end
		end
	end
	local out = {}
	for _, row in ipairs(all) do if not row.gone then out[#out + 1] = row end end
	table.sort(out, function(a, b) -- what was never moved comes last, in list order
		local x, y = a.pos or math.huge, b.pos or math.huge
		if x ~= y then return x < y end
		return a.at < b.at
	end)
	return out, seen
end

-- The names that contain every typed word, best match first, at most `max` of them.
-- `names` is itemID -> list of names it goes by; the first one is shown.
function Core.Search(names, text, max)
	local words, found = {}, {}
	text = text:lower():match("^%s*(.-)%s*$")
	for word in text:gmatch("%S+") do words[#words + 1] = word end
	if #words == 0 then return found end
	for id, known in pairs(names) do
		local best
		for _, name in ipairs(known) do
			local lower, all = name:lower(), true
			for _, word in ipairs(words) do all = all and lower:find(word, 1, true) end
			if all then
				local rank = lower:sub(1, #text) == text and 1 or (" " .. lower):find(" " .. words[1], 1, true) and 2 or 3
				best = math.min(best or 9, rank)
			end
		end
		if best then found[#found + 1] = { id = id, name = known[1], rank = best } end
	end
	table.sort(found, function(a, b)
		if a.rank ~= b.rank then return a.rank < b.rank end
		if a.name ~= b.name then return a.name < b.name end
		return a.id < b.id
	end)
	for i = #found, max + 1, -1 do found[i] = nil end
	return found
end

-- The starter list for the talent tree with the most points, or nil when that is not
-- clear. `trees` is in tree order: { name = , spent = }.
function Core.SpecList(specs, trees)
	local best, tied
	for i, tree in ipairs(trees) do
		if not best or tree.spent > trees[best].spent then
			best, tied = i, false
		elseif tree.spent == trees[best].spent then
			tied = true
		end
	end
	if not best or tied or trees[best].spent == 0 then return end
	for _, spec in ipairs(specs) do -- by name where the game is in English
		if spec.name:find(trees[best].name .. " ", 1, true) == 1 then return spec.name end
	end
	return #trees == 3 and specs[best].name or nil
end

function Core.Held(char, id)
	return (char.bags[id] or 0) + (char.bank[id] or 0)
end

-- Bought, or sent by somebody else, and still in the character's mailbox.
function Core.Waiting(char, id)
	local waiting = char.waiting and char.waiting[id]
	return waiting and waiting.count or 0
end

function Core.InMail(char, id)
	local total = Core.Waiting(char, id)
	for _, letter in ipairs(char.mail) do
		total = total + (letter.items[id] or 0)
	end
	return total
end

-- A count, such as Core.Held, for several items together.
function Core.Sum(count, char, ids)
	local total = 0
	for _, id in ipairs(ids) do total = total + count(char, id) end
	return total
end

-- What a character can give away. A raider keeps its own target, which may be shared by
-- several items, so they draw from one budget: `held` without and `all` with its mail.
local function budgets(me, mine)
	local known = {}
	return function(id)
		local own = mine[id]
		local key = own or id
		if not known[key] then
			local ids, keep = own and own.ids or { id }, own and own.want or 0
			local held = Core.Sum(Core.Held, me, ids) - keep
			known[key] = { held = held, all = held + Core.Sum(Core.InMail, me, ids) }
		end
		return known[key]
	end
end

-- The other characters that are not raiders and have any of these items, most first.
local function holders(db, raiderKey, meKey, ids)
	local out, total = {}, 0
	for key, char in pairs(db.chars) do
		if key ~= raiderKey and key ~= meKey and char.side == db.chars[raiderKey].side and not char.raider then
			local n = Core.Sum(Core.Held, char, ids) + Core.Sum(Core.InMail, char, ids)
			if n > 0 then
				out[#out + 1] = { name = char.name, count = n }
				total = total + n
			end
		end
	end
	table.sort(out, function(a, b)
		if a.count ~= b.count then return a.count > b.count end
		return a.name < b.name
	end)
	return out, total
end

-- One row per line on the raider's lists.
--   me        the character being played
--   sendable  itemID -> how many of it in my bags can be mailed
--   off       itemID -> true for an alternative that is unticked: another one takes its place
-- row.parts has one entry per item of the row, with how many of it to move:
-- { id =, soulbound =, held =, mail =, send =, here =, back =, kept =, others = }.
-- `kept` is what stays because it is unticked. The row itself has the totals.
function Core.Plan(db, raiderKey, meKey, sendable, listNames, soulbound, off)
	local raider, me = db.chars[raiderKey], db.chars[meKey]
	local rows = Core.Targets(db.lists, raider.use, listNames)
	local mine = {}
	if me.raider then
		local _, own = Core.Targets(db.lists, me.use, listNames)
		mine = own
	end
	local budget = budgets(me, mine)
	for _, row in ipairs(rows) do
		row.held = Core.Sum(Core.Held, raider, row.ids)
		row.mail = Core.Sum(Core.InMail, raider, row.ids)
		row.short = math.max(0, row.want - row.held - row.mail)
		row.send, row.here, row.post, row.back, row.kept = 0, 0, 0, 0, 0
		row.parts = {}
		local ticked, unticked, movable = {}, {}, {}
		for i, id in ipairs(row.ids) do
			local part = { id = id, soulbound = soulbound[id] or false, held = Core.Held(raider, id),
				mail = Core.InMail(raider, id), send = 0, here = 0, back = 0, kept = 0, others = {} }
			row.parts[i] = part
			if not part.soulbound then
				movable[#movable + 1] = id
				part.others = holders(db, raiderKey, meKey, { id })
				local to = #row.ids > 1 and off and off[id] and unticked or ticked
				to[#to + 1] = part
			end
		end
		row.soulbound = #movable == 0
		if raiderKey == meKey then
			for _, part in ipairs(ticked) do
				part.back = sendable[part.id] or 0
				row.back = row.back + part.back
			end
			for _, part in ipairs(unticked) do
				part.kept = sendable[part.id] or 0
				row.kept = row.kept + part.kept
			end
		else
			local left = row.short
			-- First what is in the bags, whichever item it is, then the bank, then the mail.
			local function take(parts, what, has)
				for _, part in ipairs(parts) do
					local spare = budget(part.id)
					local n = math.max(0, math.min(left, has(part.id), what == "post" and spare.all or spare.held))
					if what ~= "post" then
						part[what], spare.held = part[what] + n, spare.held - n
					end
					row[what], left, spare.all = row[what] + n, left - n, spare.all - n
				end
			end
			local function bags(id) return sendable[id] or 0 end
			local function bank(id) return me.bank[id] or 0 end
			local function mail(id) return Core.InMail(me, id) end
			take(ticked, "send", bags)
			take(ticked, "here", bank)
			take(ticked, "post", mail)
			take(unticked, "kept", bags)
			take(unticked, "kept", bank)
			take(unticked, "post", mail)
		end
		local elsewhere
		row.others, elsewhere = holders(db, raiderKey, meKey, movable)
		if row.soulbound then elsewhere = 0 end
		local stock = raiderKey == meKey and 0 or row.send + row.here + row.post + row.kept
		row.need = math.max(0, row.short - stock - elsewhere)
		row.buy = row.soulbound and 0 or row.need
	end
	return rows
end

-- What `count` pieces cost, cheapest first. `tiers` is in price order: { price =, count = }.
-- Returns how many of them there are, the total, and the price of the last one.
function Core.Cost(tiers, count)
	local got, total, last = 0, 0, nil
	for _, tier in ipairs(tiers) do
		local n = math.min(tier.count, count - got)
		if n <= 0 then break end
		got, total, last = got + n, total + n * tier.price, tier.price
	end
	return got, total, last
end

-- The cheapest way to get `need` pieces when any of several items will do.
-- `offers` is { { id =, tiers = } }. Returns { { id =, count =, total = } }, cheapest first.
function Core.Cheapest(offers, need)
	local all, picks, known = {}, {}, {}
	for _, offer in ipairs(offers) do
		for _, tier in ipairs(offer.tiers) do
			all[#all + 1] = { id = offer.id, price = tier.price, count = tier.count, at = #all + 1 }
		end
	end
	table.sort(all, function(a, b)
		if a.price ~= b.price then return a.price < b.price end
		return a.at < b.at
	end)
	for _, tier in ipairs(all) do
		local n = math.min(tier.count, need)
		if n <= 0 then break end
		local pick = known[tier.id]
		if not pick then
			pick = { id = tier.id, count = 0, total = 0 }
			known[tier.id], picks[#picks + 1] = pick, pick
		end
		pick.count, pick.total, need = pick.count + n, pick.total + n * tier.price, need - n
	end
	return picks
end

-- Choose stacks that add up to exactly `amount`. Prefers one exact stack, then
-- whole stacks from large to small, then at most one split. Returns nil if the
-- stacks do not hold enough.
function Core.PickStacks(stacks, amount)
	for _, s in ipairs(stacks) do
		if s.count == amount then return { { bag = s.bag, slot = s.slot, count = amount } } end
	end
	local sorted = {}
	for i, s in ipairs(stacks) do sorted[i] = s end
	table.sort(sorted, function(a, b)
		if a.count ~= b.count then return a.count > b.count end
		if a.bag ~= b.bag then return a.bag < b.bag end
		return a.slot < b.slot
	end)
	local picks, left, spare = {}, amount, nil
	for _, s in ipairs(sorted) do
		if left > 0 and s.count <= left then
			picks[#picks + 1] = { bag = s.bag, slot = s.slot, count = s.count }
			left = left - s.count
		else
			spare = s -- ends as the smallest stack we did not use
		end
	end
	if left > 0 then
		if not spare or spare.count < left then return nil end
		picks[#picks + 1] = { bag = spare.bag, slot = spare.slot, count = left, split = true }
	end
	return picks
end

function Core.SameItems(a, b)
	for id, n in pairs(a) do if b[id] ~= n then return false end end
	for id, n in pairs(b) do if a[id] ~= n then return false end end
	return true
end
