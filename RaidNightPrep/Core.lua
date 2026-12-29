local _, ns = ...

-- Decisions only. Nothing in this file calls the game.
local Core = {}
ns.Core = Core

-- How many of each item a character should have, as an ordered list. When an item
-- is on more than one picked list the larger number wins.
function Core.Targets(lists, use, listNames)
	local out, seen = {}, {}
	for _, name in ipairs(listNames) do
		if use and use[name] and lists[name] then
			for _, item in ipairs(lists[name]) do
				local row = seen[item.id]
				if not row then
					row = { id = item.id, want = item.want }
					seen[item.id] = row
					out[#out + 1] = row
				elseif item.want > row.want then
					row.want = item.want
				end
			end
		end
	end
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

-- One row per item on the raider's lists.
--   me        the character being played
--   sendable  itemID -> how many of it in my bags can be mailed
function Core.Plan(db, raiderKey, meKey, sendable, listNames, soulbound)
	local raider, me = db.chars[raiderKey], db.chars[meKey]
	local rows = Core.Targets(db.lists, raider.use, listNames)
	local mine = {}
	if me.raider then
		local _, own = Core.Targets(db.lists, me.use, listNames)
		mine = own
	end
	for _, row in ipairs(rows) do
		local id = row.id
		row.held = Core.Held(raider, id)
		row.mail = Core.InMail(raider, id)
		row.short = math.max(0, row.want - row.held - row.mail)
		row.soulbound = soulbound[id] or false
		row.send, row.here, row.post, row.others, row.need, row.buy, row.back = 0, 0, 0, {}, row.short, 0, 0
		if not row.soulbound then
			if raiderKey == meKey then row.back = sendable[id] or 0 end
			if raiderKey ~= meKey then
				-- A raider only gives away what is above its own target.
				local spare = Core.Held(me, id) - (mine[id] and mine[id].want or 0)
				row.send = math.max(0, math.min(row.short, sendable[id] or 0, spare))
				row.here = math.max(0, math.min(me.bank[id] or 0, spare - row.send, row.short - row.send))
				row.post = math.max(0, math.min(Core.InMail(me, id), spare + Core.InMail(me, id) - row.send - row.here,
					row.short - row.send - row.here))
			end
			local elsewhere = 0
			for key, char in pairs(db.chars) do
				if key ~= raiderKey and key ~= meKey and char.side == raider.side and not char.raider then
					local n = Core.Held(char, id) + Core.InMail(char, id)
					if n > 0 then
						row.others[#row.others + 1] = { name = char.name, count = n }
						elsewhere = elsewhere + n
					end
				end
			end
			table.sort(row.others, function(a, b)
				if a.count ~= b.count then return a.count > b.count end
				return a.name < b.name
			end)
			row.need = math.max(0, row.short - row.send - row.here - row.post - elsewhere)
			row.buy = row.need
		end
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
