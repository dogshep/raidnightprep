local _, ns = ...

-- Decisions only. Nothing in this file calls the game.
local Core = {}
ns.Core = Core

-- How many of each item a character should have, as an ordered list. When an item
-- is on more than one ticked list the larger number wins.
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

function Core.Held(char, id)
	return (char.bags[id] or 0) + (char.bank[id] or 0)
end

function Core.InMail(char, id)
	local total = 0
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
		row.send, row.here, row.others, row.need = 0, 0, {}, row.short
		if not row.soulbound then
			if raiderKey ~= meKey then
				-- A raider only gives away what is above its own target.
				local spare = Core.Held(me, id) - (mine[id] and mine[id].want or 0)
				row.send = math.max(0, math.min(row.short, sendable[id] or 0, spare))
				row.here = math.max(0, math.min(me.bank[id] or 0, spare - row.send))
				if row.send == row.short then row.here = 0 end
			end
			local elsewhere = 0
			for key, char in pairs(db.chars) do
				if key ~= raiderKey and key ~= meKey and char.side == raider.side and not char.raider then
					local n = Core.Held(char, id)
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
			row.need = math.max(0, row.short - row.send - row.here - elsewhere)
		end
	end
	return rows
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

-- A buff is due when it is missing, or has `limit` seconds or less left. Buffs
-- shorter than three times the limit are due at a third of their length.
local function isDue(buff, limit)
	if not buff then return true end
	if not buff.left then return false end -- no end time
	if buff.duration and buff.duration > 0 then limit = math.min(limit, buff.duration / 3) end
	return buff.left <= limit
end

-- Which buffs from the lists to offer.
--   auras    spellID -> { left = seconds or nil, duration = seconds }
--   weapons  { { slot = 16, kind = "sharp", enchant = id or nil, left = seconds } }
--   bags     itemID -> count
function Core.BuffsDue(targets, buffs, groupSpells, auras, weapons, bags, limit)
	local out, groups = {}, {}
	local function add(id, left, slot)
		out[#out + 1] = { id = id, left = left, slot = slot, count = bags[id] or 0 }
	end
	for _, row in ipairs(targets) do
		local info = buffs[row.id]
		if info and info.stone then
			for _, weapon in ipairs(weapons) do
				if weapon.kind == info.stone then
					if not weapon.enchant then
						add(row.id, nil, weapon.slot)
					elseif weapon.enchant == info.enchant and isDue(weapon, limit) then
						add(row.id, weapon.left, weapon.slot)
					end
				end
			end
		elseif info and info.group then
			local group = groups[info.group]
			if not group then
				group = {}
				groups[info.group] = group
				for _, spell in ipairs(groupSpells[info.group]) do
					if auras[spell] then group.active, group.spell = auras[spell], spell end
				end
			end
			if group.active then
				-- Only the active one can be refreshed.
				if group.spell == info.spell and isDue(group.active, limit) then
					add(row.id, group.active.left)
				end
			elseif not group.entry then
				add(row.id)
				group.entry = #out
			elseif out[group.entry].count == 0 and (bags[row.id] or 0) > 0 then
				-- Prefer one we actually have.
				out[group.entry].id, out[group.entry].count = row.id, bags[row.id]
			end
		elseif info and isDue(auras[info.spell], limit) then
			add(row.id, auras[info.spell] and auras[info.spell].left)
		end
	end
	return out
end
