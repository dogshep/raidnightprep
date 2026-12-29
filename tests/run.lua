-- Run from the repository root: lua5.1 tests/run.lua
package.path = "tests/?.lua;" .. package.path
local Mock = require("mock")
local realPrint = print
local passed, failed = 0, 0

local function eq(got, want, what)
	if got ~= want then
		error(("%s: got %s, want %s"):format(what or "value", tostring(got), tostring(want)), 2)
	end
end
local function test(name, fn)
	local ok, err = xpcall(fn, debug.traceback)
	print = realPrint
	if ok then passed = passed + 1 else failed = failed + 1 realPrint("FAIL " .. name .. "\n  " .. err) end
end

local MONGOOSE, FAP, STONE, ROIDS, RUM = 13452, 5634, 12404, 8410, 17048

-- The main, seen by the add-on once, with some items already held.
local function mainDB(held, lists)
	local m = Mock.new({ guid = "main", first = "Shep", surname = "Dog" })
	local slot = 0
	for id, n in pairs(held or {}) do slot = slot + 1 m:put(0, slot, id, n) end
	local ns = m:install(nil)
	ns.me.raider, ns.me.use = true, { DPS = true }
	if lists then ns.db.lists = lists end
	return ns.db, m, ns
end

local function only(...)
	local dps = {}
	for _, item in ipairs({ ... }) do dps[#dps + 1] = { id = item[1], want = item[2] } end
	return { DPS = dps, Tank = {} }
end

local function banker(db, fill, opts)
	opts = opts or {}
	opts.guid, opts.first, opts.surname = opts.guid or "bank1", opts.first or "Mule", "One"
	local m = Mock.new(opts)
	fill(m)
	local ns = m:install(db)
	m:mailbox(true)
	return m, ns
end

local function send(m, ns)
	m:click(ns.UI.frame.send)
	m:run(60)
	assert(not ns.Sender.Running(), "still running")
end

test("sends exactly the shortfall and splits a stack", function()
	local db = mainDB({ [MONGOOSE] = 8 }, only({ MONGOOSE, 20 }))
	local m, ns = banker(db, function(m) m:put(0, 1, MONGOOSE, 20) m:put(0, 2, MONGOOSE, 20) end)
	assert(ns.UI.frame:IsShown(), "window should open at the mailbox")
	eq(ns.UI.frame.send:GetText(), "Send 12 items to Shep Dog")
	eq(#m.sentTo, 0, "nothing goes out without a click")
	send(m, ns)
	eq(#m.sentTo, 1, "letters")
	eq(m.sentTo[1].to, "Shep Dog", "full name")
	eq(m.sentTo[1].items[MONGOOSE], 12)
	eq(m:total(MONGOOSE), 28, "left on the bank toon")
	eq(ns.UI.frame.send:GetText(), "Nothing to send from this character")
end)

test("sends all it has when that is not enough", function()
	local db = mainDB({}, only({ MONGOOSE, 20 }))
	local m, ns = banker(db, function(m) m:put(0, 1, MONGOOSE, 5) m:put(1, 3, MONGOOSE, 2) end)
	send(m, ns)
	eq(m.sentTo[1].items[MONGOOSE], 7)
	eq(ns.Tracker.Rows()[1].short, 13)
end)

test("the full DPS list goes out in several letters in under a minute", function()
	local db = mainDB({})
	local m, ns = banker(db, function(m)
		local n = 0
		for _, item in ipairs(db.lists.DPS) do
			-- stacks of 5, plus some extra so splits are needed too
			for _ = 1, math.ceil((item.want + 3) / 5) do
				m:put(math.floor(n / 16), n % 16 + 1, item.id, 5)
				n = n + 1
			end
		end
	end, { size = { [0] = 16, 16, 16, 16, 16, 16 } })
	m:click(ns.UI.frame.send)
	local start = m.time
	while ns.Sender.Running() do m:run(0.5) end
	assert(m.time - start < 60, "took " .. (m.time - start))
	local got = {}
	for _, letter in ipairs(m.sentTo) do
		for id, n in pairs(letter.items) do got[id] = (got[id] or 0) + n end
	end
	for _, item in ipairs(db.lists.DPS) do
		eq(got[item.id], not ns.SOULBOUND[item.id] and item.want or nil, ns.ItemName(item.id))
	end
	assert(m.letters > 2, "several letters")
end)

test("a second bank toon does not send again", function()
	local db = mainDB({ [MONGOOSE] = 8 }, only({ MONGOOSE, 20 }))
	local m, ns = banker(db, function(m) m:put(0, 1, MONGOOSE, 20) end)
	send(m, ns)
	local m2, ns2 = banker(db, function(m) m:put(0, 1, MONGOOSE, 20) end, { guid = "bank2", first = "Vault" })
	assert(not (ns2.UI.frame and ns2.UI.frame:IsShown()), "nothing to send, window stays closed")
	eq(ns2.Tracker.Rows()[1].mail, 12)
end)

test("letters follow the main's inbox: arrive, partly taken, taken", function()
	local db = mainDB({ [MONGOOSE] = 8 }, only({ MONGOOSE, 20 }, { FAP, 5 }))
	local world = {}
	local m, ns = banker(db, function(m) m:put(0, 1, MONGOOSE, 20) m:put(0, 2, FAP, 5) end, { world = world })
	send(m, ns)

	local main = Mock.new({ guid = "main", first = "Shep", surname = "Dog" })
	main:put(0, 1, MONGOOSE, 8)
	local mns = main:install(db)
	main:mailbox(true) -- not delivered yet
	eq(mns.Tracker.Rows()[1].mail, 12, "still on its way")
	main.inbox = { world[1] }
	main:fire("MAIL_INBOX_UPDATE")
	eq(mns.Tracker.Rows()[1].mail, 12, "arrived")
	world[1].items[FAP] = nil
	main:fire("MAIL_INBOX_UPDATE")
	eq(mns.Tracker.Rows()[2].mail, 0, "FAP taken")
	main:takeAll()
	local row = mns.Tracker.Rows()[1]
	eq(row.held, 20) eq(row.mail, 0) eq(row.short, 0)
	eq(#mns.me.mail, 0, "letter forgotten")
end)

test("a letter hidden by a full inbox is kept", function()
	local db, m, ns = mainDB({}, only({ MONGOOSE, 20 }))
	ns.me.mail = { { tag = 7, items = { [MONGOOSE] = 5 }, sentAt = time(), seen = true } }
	m.inboxTotal = 60
	m:mailbox(true)
	eq(#ns.me.mail, 1)
	m.inboxTotal = nil
	m:fire("MAIL_INBOX_UPDATE")
	eq(#ns.me.mail, 0)
end)

test("a returned letter stops counting", function()
	local db = mainDB({}, only({ MONGOOSE, 20 }))
	db.chars.main.mail = { { tag = 3, items = { [MONGOOSE] = 20 }, sentAt = time() } }
	local m, ns = banker(db, function() end)
	m.inbox = { { subject = "Raid Night Prep #3", returned = true, items = { [MONGOOSE] = 20 } } }
	m:fire("MAIL_INBOX_UPDATE")
	eq(#db.chars.main.mail, 0)
	eq(#ns.me.mail, 0)
end)

test("soulbound items are never sent", function()
	local db = mainDB({}, only({ ROIDS, 1 }))
	local m, ns = banker(db, function(m) m:put(0, 1, ROIDS, 1) end)
	eq(ns.Tracker.Rows()[1].send, 0)
	assert(not (ns.UI.frame and ns.UI.frame:IsShown()))
end)

test("an unticked item stays", function()
	local db = mainDB({}, only({ MONGOOSE, 20 }, { FAP, 5 }))
	local m, ns = banker(db, function(m) m:put(0, 1, MONGOOSE, 20) m:put(0, 2, FAP, 5) end)
	for _, f in ipairs(m.frames) do
		if f.row and f.row.id == FAP then f.check.checked = false m:click(f.check) end
	end
	eq(ns.UI.frame.send:GetText(), "Send 20 items to Shep Dog")
	send(m, ns)
	eq(m:total(FAP), 5)
end)

test("closing the mailbox stops the send", function()
	local db = mainDB({}, only({ MONGOOSE, 20 }, { FAP, 3 }))
	local m, ns = banker(db, function(m) m:put(0, 1, MONGOOSE, 20) m:put(0, 2, FAP, 5) end)
	m:click(ns.UI.frame.send)
	m:run(0.1)
	m:mailbox(false)
	m:run(30)
	assert(not ns.Sender.Running())
	eq(#m.sentTo, 0)
	eq(#db.chars.main.mail, 0)
end)

test("a refused letter is reported and not counted", function()
	local db = mainDB({}, only({ MONGOOSE, 20 }))
	local m, ns = banker(db, function(m) m:put(0, 1, MONGOOSE, 20) end)
	m.refuseMail = true
	send(m, ns)
	eq(#db.chars.main.mail, 0)
	assert(ns.Sender.status:find("refused"), ns.Sender.status)
end)

test("an item added by hand stops the letter", function()
	local db = mainDB({}, only({ MONGOOSE, 20 }, { FAP, 3 }))
	local m, ns = banker(db, function(m) m:put(0, 1, MONGOOSE, 20) m:put(0, 2, FAP, 5) end)
	m:click(ns.UI.frame.send)
	m:run(0.15)
	m.slip(19019, 1)
	m:run(30)
	eq(#m.sentTo, 0)
	assert(ns.Sender.status:find("does not match"), ns.Sender.status)
end)

test("no postage stops the send", function()
	local db = mainDB({}, only({ MONGOOSE, 20 }))
	local m, ns = banker(db, function(m) m:put(0, 1, MONGOOSE, 20) end)
	m.money = 5
	send(m, ns)
	eq(#m.sentTo, 0)
	assert(ns.Sender.status:find("postage"))
end)

test("full bags: whole stacks go first, then the split uses the freed slot", function()
	local db = mainDB({}, only({ MONGOOSE, 20 }, { FAP, 3 }))
	local m, ns = banker(db, function(m) m:put(0, 1, MONGOOSE, 20) m:put(0, 2, FAP, 5) end,
		{ size = { [0] = 2, 0, 0, 0, 0, 0 } })
	send(m, ns)
	eq(#m.sentTo, 2)
	eq(m.sentTo[2].items[FAP], 3)
end)

test("full bags and nothing to free: skips and says why", function()
	local db = mainDB({}, only({ FAP, 3 }))
	local m, ns = banker(db, function(m) m:put(0, 1, FAP, 5) end, { size = { [0] = 1, 0, 0, 0, 0, 0 } })
	send(m, ns)
	eq(#m.sentTo, 0)
	assert(table.concat(m.out, "\n"):find("no free bag slot"))
end)

test("both lists: the larger number wins", function()
	local db, m, ns = mainDB({})
	ns.me.use = { DPS = true, Tank = true }
	local rows, seen = ns.Core.Targets(db.lists, ns.me.use, ns.LIST_NAMES)
	eq(seen[18232].want, 2, "repair bot")
	eq(#rows, 23, "items on both lists together")
end)

test("a raider only gives away what it can spare", function()
	local db = mainDB({}, only({ MONGOOSE, 20 }))
	local m, ns = banker(db, function(m) m:put(0, 1, MONGOOSE, 26) end, { guid = "alt", first = "Alt" })
	ns.me.raider, ns.me.use = true, { DPS = true }
	eq(ns.Tracker.Viewed(), "alt")
	ns.Tracker.NextRaider()
	eq(ns.Tracker.Rows()[1].send, 6)
end)

test("bank contents: shown, not sent, and not wiped while the bank is closed", function()
	local db = mainDB({}, only({ MONGOOSE, 20 }))
	local m, ns = banker(db, function() end, { bank = { [MONGOOSE] = 15 } })
	m:fire("BANKFRAME_OPENED")
	m:fire("BANKFRAME_CLOSED")
	m.bank = {}
	m:fire("BAG_UPDATE_DELAYED")
	local row = ns.Tracker.Rows()[1]
	eq(row.send, 0) eq(row.here, 15) eq(row.need, 5)
end)

test("commands: add, remove, reset, check", function()
	local db, m, ns = mainDB({})
	local slash = SlashCmdList.RAIDNIGHTPREP
	slash("add |cnIQ1:|Hitem:13444::::|h[Major Mana Potion]|h|r 15 dps")
	local _, seen = ns.Core.Targets(db.lists, { DPS = true }, ns.LIST_NAMES)
	eq(seen[13444].want, 15)
	_, seen = ns.Core.Targets(db.lists, { Tank = true }, ns.LIST_NAMES)
	eq(seen[13444], nil)
	slash("add 13444 0")
	_, seen = ns.Core.Targets(db.lists, { DPS = true }, ns.LIST_NAMES)
	eq(seen[13444], nil)
	slash("reset") slash("status") slash("help") slash("forget Nobody") slash("nonsense")
	Mock.names = ns.DEFAULT_NAMES
	m.out = {}
	slash("check")
	Mock.names = nil
	assert(not table.concat(m.out, "\n"):find("FAILED"), table.concat(m.out, "\n"))
end)

-- Buffs -------------------------------------------------------------------------------

local HOUR = 3600
local function buffMain(held, items)
	local db, m, ns = mainDB(held, only(unpack(items)))
	m:run(1)
	return m, ns, function() ns.Buffs.Queue() m:run(0.5) return ns.Buffs.panel and ns.Buffs.panel:IsShown() or false end
end
local function entries(ns)
	local out = {}
	for i, e in ipairs(ns.Buffs.panel.entries) do out[i] = e.id .. (e.slot and "@" .. e.slot or "") end
	return table.concat(out, " ")
end

test("a buff is offered at 20 minutes and the button uses the item", function()
	local m, ns, shown = buffMain({ [MONGOOSE] = 3 }, { { MONGOOSE, 20 } })
	m.auras[17538] = { left = 21 * 60, duration = HOUR }
	eq(shown(), false, "21 minutes left")
	m.auras[17538].left = 20 * 60
	eq(shown(), true, "20 minutes left")
	local button
	for _, f in ipairs(m.frames) do if f.attrs.item then button = f end end
	eq(button.attrs.type, "item")
	eq(button.attrs.item, "item:" .. MONGOOSE)
	assert(button.text:GetText():find("20 minutes left"), button.text:GetText())
	m.auras[17538].left = HOUR
	eq(shown(), false, "refreshed")
end)

test("short buffs are due at a third of their length", function()
	local m, ns, shown = buffMain({ [RUM] = 3 }, { { RUM, 20 } })
	m.auras[20875] = { left = 10 * 60, duration = 15 * 60 }
	eq(shown(), false)
	m.auras[20875].left = 5 * 60
	eq(shown(), true)
end)

test("missing buffs: only in a raid, or beside the character window", function()
	local m, ns, shown = buffMain({ [MONGOOSE] = 3 }, { { MONGOOSE, 20 }, { RUM, 20 } })
	eq(shown(), false, "in town")
	m.raid = true
	eq(shown(), true, "in a raid")
	eq(entries(ns), "13452", "only what I carry")
	m.raid = false
	CharacterFrame:Show()
	eq(shown(), true)
	eq(entries(ns), "13452 17048", "everything")
	CharacterFrame:Hide()
	eq(shown(), false)
end)

test("combat: hides first, then touches nothing until it ends", function()
	local m, ns, shown = buffMain({ [MONGOOSE] = 3 }, { { MONGOOSE, 20 } })
	m.auras[17538] = { left = 600, duration = HOUR }
	eq(shown(), true)
	m:fire("PLAYER_REGEN_DISABLED")
	m.combat = true
	eq(ns.Buffs.panel:IsShown(), false)
	m:fire("UNIT_AURA", "player")
	CharacterFrame:Show()
	m:run(15)
	eq(ns.Buffs.panel:IsShown(), false)
	CharacterFrame:Hide()
	m.combat = false
	m:fire("PLAYER_REGEN_ENABLED")
	m:run(0.5)
	eq(ns.Buffs.panel:IsShown(), true)
end)

test("closing the panel keeps it closed until something new is due", function()
	local m, ns, shown = buffMain({ [MONGOOSE] = 3, [RUM] = 3 }, { { MONGOOSE, 20 }, { RUM, 20 } })
	m.auras[17538] = { left = 600, duration = HOUR }
	m.auras[20875] = { left = 800, duration = 900 }
	eq(shown(), true)
	m:click(ns.Buffs.panel.close)
	eq(shown(), false)
	m.auras[20875].left = 60
	eq(shown(), true)
	eq(entries(ns), "17048")
end)

test("one flask and one Blasted Lands buff cover their group", function()
	local db, m, ns = mainDB({})
	local C, B, G = ns.Core, ns.BUFFS, ns.GROUP_SPELLS
	local targets = { { id = 274275 }, { id = 13510 }, { id = 8410 }, { id = 8412 }, { id = 8411 } }
	local due = C.BuffsDue(targets, B, G, {}, {}, { [13510] = 1, [8412] = 1 }, 1200)
	eq(#due, 2) eq(due[1].id, 13510) eq(due[2].id, 8412)
	due = C.BuffsDue(targets, B, G, { [17626] = { left = 7000, duration = 7200 }, [10668] = { left = 60, duration = HOUR } }, {}, {}, 1200)
	eq(#due, 1) eq(due[1].id, 8411)
end)

test("stones: right kind, right hand, not over another enchant", function()
	local m, ns, shown = buffMain({ [STONE] = 10, [12643] = 10 }, { { STONE, 10 }, { 12643, 10 } })
	m.raid = true
	m.equipped = { [16] = 7, [17] = 4 } -- sword, mace
	eq(shown(), true)
	eq(entries(ns), "12404@16 12643@17")
	m.enchants[0] = { { hasEnchant = true, enchantID = 1643, timeLeft = 25 * 60 * 1000 } }
	m.enchants[1] = { { hasEnchant = true, enchantID = 9999, timeLeft = 1000 } }
	eq(shown(), false)
	m.enchants[0][1].timeLeft = 5 * 60 * 1000
	eq(shown(), true)
	eq(entries(ns), "12404@16")
end)

test("reminders can be turned off", function()
	local m, ns, shown = buffMain({ [MONGOOSE] = 3 }, { { MONGOOSE, 20 } })
	m.raid = true
	SlashCmdList.RAIDNIGHTPREP("buffs off")
	eq(shown(), false)
end)

realPrint(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
