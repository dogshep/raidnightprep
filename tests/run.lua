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

local MONGOOSE, FAP, ROIDS = 13452, 5634, 8410

-- The main, seen by the add-on once, with some items already held.
local function mainDB(held, lists)
	local m = Mock.new({ guid = "main", first = "Shep", surname = "Dog" })
	local slot = 0
	for id, n in pairs(held or {}) do slot = slot + 1 m:put(0, slot, id, n) end
	local ns = m:install(nil)
	ns.me.raider, ns.me.use = true, { DPS = true }
	ns.db.lists = lists or { DPS = ns.Tracker.Starter("Fury Warrior"), Tank = ns.Tracker.Starter("Protection Warrior") }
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

test("a whole starter list goes out in several letters in under a minute", function()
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
	assert(m.letters > 1, "several letters")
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
	eq(ns.UI.frame.send:GetText(), "Tick an item to move it")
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
	local db, m, ns = mainDB({}, {
		DPS = { { id = 18232, want = 2 }, { id = FAP, want = 5 } },
		Tank = { { id = 18232, want = 1 }, { id = MONGOOSE, want = 20 }, { id = FAP, want = 9 } },
	})
	ns.me.use = { DPS = true, Tank = true }
	local rows, seen = ns.Core.Targets(db.lists, ns.me.use, ns.Tracker.ListNames())
	eq(seen[18232].want, 2, "repair bot") eq(seen[FAP].want, 9)
	eq(#rows, 3, "items on both lists together")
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
	db.lists.DPS[1].want = 5
	eq(ns.Tracker.Rows()[1].here, 5, "only what is needed")
end)

-- A bank toon with things in two bank tabs, standing at the banker.
local function atBank(want, opts)
	local db = mainDB({}, only(unpack(want)))
	opts = opts or {}
	opts.guid, opts.first, opts.surname = "bank1", "Mule", "One"
	opts.size = opts.size or { [0] = 16, 16, 16, 16, 16, 0 }
	opts.size[6], opts.size[7] = 98, 98
	local m = Mock.new(opts)
	m:put(6, 3, MONGOOSE, 20)
	m:put(6, 9, FAP, 5)
	m:put(7, 1, FAP, 5)
	if opts.fill then opts.fill(m) end
	local ns = m:install(db)
	m:atBanker(true)
	return m, ns
end

test("bank: takes out exactly what is needed, then the mailbox sends it", function()
	local m, ns = atBank({ { MONGOOSE, 12 }, { FAP, 7 } })
	assert(ns.UI.frame:IsShown(), "opens at the bank")
	eq(ns.UI.frame.send:GetText(), "Take 19 items out of the bank")
	eq(m:total(MONGOOSE), 0, "nothing moves without a click")
	send(m, ns)
	eq(m:total(MONGOOSE), 12) eq(m:total(FAP), 7)
	eq(m.bags[6][3].count, 8, "rest stays")
	eq(ns.me.bank[MONGOOSE], 8, "counted")
	eq(ns.UI.frame.send:GetText(), "Nothing to take out of this bank")
	m:atBanker(false)
	eq(ns.UI.frame:IsShown(), false, "closes with the bank")
	m:mailbox(true)
	eq(ns.UI.frame.send:GetText(), "Send 19 items to Shep Dog")
	send(m, ns)
	eq(m.sentTo[1].items[MONGOOSE], 12) eq(m.sentTo[1].items[FAP], 7)
end)

test("bank: only the part the bags do not cover", function()
	local m, ns = atBank({ { MONGOOSE, 12 } }, { fill = function(m) m:put(0, 1, MONGOOSE, 9) end })
	eq(ns.UI.frame.send:GetText(), "Take 3 items out of the bank")
	send(m, ns)
	eq(m:total(MONGOOSE), 12)
end)

test("bank: full bags are reported", function()
	local m, ns = atBank({ { MONGOOSE, 12 }, { FAP, 5 } }, { size = { [0] = 1, 0, 0, 0, 0, 16 } })
	send(m, ns)
	eq(m:total(MONGOOSE), 12) eq(m:total(FAP), 0)
	assert(table.concat(m.out, "\n"):find("Free Action Potion: no free bag slot"), table.concat(m.out, "\n"))
end)

test("bank: walking away stops it", function()
	local m, ns = atBank({ { MONGOOSE, 12 }, { FAP, 7 } })
	m:click(ns.UI.frame.send)
	m:run(0.1)
	m:atBanker(false)
	m:run(10)
	assert(not ns.Sender.Running())
	eq(m:total(FAP), 0)
end)

test("bank: an unticked item stays", function()
	local m, ns = atBank({ { MONGOOSE, 12 }, { FAP, 7 } })
	for _, f in ipairs(m.frames) do
		if f.row and f.row.id == FAP then f.check.checked = false m:click(f.check) end
	end
	send(m, ns)
	eq(m:total(MONGOOSE), 12) eq(m:total(FAP), 0)
end)

-- The list window on the main, and helpers that act like a player in it.
local function editing(lists, use)
	local db, m, ns = mainDB({}, lists)
	ns.me.use = use or { DPS = true }
	ns.UI.Show()
	local ui = { m = m, ns = ns, db = db, f = ns.UI.frame }
	function ui.type(text) ui.f.add:SetFocus() ui.f.add:SetText(text) end
	function ui.enter(box) box.scripts.OnEnterPressed(box) end
	function ui.line(id)
		for _, f in ipairs(m.frames) do if f.row and f.remove and f.row.id == id then return f end end
	end
	return ui
end

test("add box: finds an item nobody owns, adds it, and asks for the number", function()
	local ui = editing(only({ MONGOOSE, 20 }))
	ui.type("mana maj")
	eq(ui.f.matches:IsShown(), true)
	eq(ui.f.matches.buttons[1].text:GetText(), "Major Mana Potion")
	ui.m:click(ui.f.matches.buttons[1], ui.f.matches, ui.f)
	eq(ui.f.matches:IsShown(), false)
	eq(ui.f.add:GetText(), "")
	local item = ui.db.lists.DPS[2]
	eq(item.id, 13444) eq(item.want, 10, "the usual number for it")
	eq(#ui.db.lists.Tank, 0, "only the list in use")
	local want = ui.line(13444).want
	eq(want:HasFocus(), true, "ready to type the number")
	want:SetText("15")
	ui.enter(want)
	eq(item.want, 15)
end)

test("add box: Enter, item IDs, duplicates and nothing found", function()
	local ui = editing(only({ MONGOOSE, 7 }))
	ui.type("mongoose") ui.enter(ui.f.add)
	eq(#ui.db.lists.DPS, 1) eq(ui.db.lists.DPS[1].want, 7, "number untouched")
	assert(ui.f.status:GetText():find("already here"), ui.f.status:GetText())
	ui.type("19019") ui.enter(ui.f.add)
	eq(ui.db.lists.DPS[2].id, 19019)
	for _, nothing in ipairs({ "zzz", "999999" }) do
		ui.type(nothing) ui.enter(ui.f.add)
		eq(#ui.db.lists.DPS, 2, nothing)
	end
	assert(ui.f.matches.buttons[1].text:GetText():find("Not found"))
	ui.type("elixir")
	eq(ui.f.matches.buttons[8]:IsShown(), true, "eight at most")
end)

test("search results show the item tooltip, also when typing changes the item", function()
	local ui = editing(only({ MONGOOSE, 7 }))
	local first, tip = ui.f.matches.buttons[1], GameTooltip
	ui.type("mana maj")
	first.scripts.OnEnter(first)
	eq(tip.item, 13444)
	ui.type("mongoose")
	eq(tip.item, MONGOOSE)
	ui.type("zzz")
	eq(tip.item, nil, "nothing found, no tooltip")
	ui.type("mana maj") first.scripts.OnEnter(first) first.scripts.OnLeave(first)
	eq(tip.item, nil)
end)

test("the x removes an item, and adding it again brings the number back", function()
	local ui = editing(only({ MONGOOSE, 7 }, { FAP, 5 }))
	ui.m:click(ui.line(MONGOOSE).remove)
	eq(#ui.db.lists.DPS, 1) eq(ui.db.lists.DPS[1].id, FAP)
	assert(ui.f.status:GetText():find("Removed Elixir of the Mongoose from the DPS list"), ui.f.status:GetText())
	ui.type("mongoose") ui.enter(ui.f.add)
	eq(ui.db.lists.DPS[2].want, 7)
end)

test("numbers: clicking elsewhere keeps, Escape restores, 0 removes", function()
	local ui = editing(only({ MONGOOSE, 7 }, { FAP, 5 }))
	local want = ui.line(MONGOOSE).want
	want:SetFocus() want:SetText("9") ui.line(FAP).want:SetFocus()
	eq(ui.db.lists.DPS[1].want, 9)
	want:SetFocus() want:SetText("33") want.scripts.OnEscapePressed(want)
	eq(ui.db.lists.DPS[1].want, 9) eq(want:GetText(), "9")
	want:SetFocus() want:SetText("4") ui.m:click(ui.line(FAP).remove)
	eq(#ui.db.lists.DPS, 1) eq(ui.db.lists.DPS[1].want, 4)
	want:SetFocus() want:SetText("0") ui.enter(want)
	eq(#ui.db.lists.DPS, 0)
end)

test("0 typed in one row, then the x of another: exactly those two go", function()
	local ui = editing(only({ MONGOOSE, 7 }, { FAP, 5 }, { 13444, 3 }))
	local want, x = ui.line(MONGOOSE).want, ui.line(FAP).remove
	want:SetFocus() want:SetText("0")
	ui.m:click(x, ui.f)
	eq(#ui.db.lists.DPS, 1) eq(ui.db.lists.DPS[1].id, 13444)
end)

test("dragging an item that is listed keeps its number", function()
	local ui = editing(only({ MONGOOSE, 7 }))
	ui.m.drag = MONGOOSE ui.f.scripts.OnReceiveDrag()
	ui.m.drag = FAP ui.f.scripts.OnReceiveDrag()
	eq(ui.db.lists.DPS[1].want, 7) eq(ui.db.lists.DPS[2].id, FAP)
end)

test("no list picked: nothing is added and it says why", function()
	local ui = editing(only({ MONGOOSE, 7 }), {})
	ui.type("free action") ui.enter(ui.f.add)
	eq(#ui.db.lists.DPS, 1)
	eq(ui.f.status:GetText(), "Pick a list first.")
end)

test("a new player: picks a spec from the menu and owns the copy", function()
	local m = Mock.new({ guid = "new", first = "Any", surname = "One", class = "DRUID" })
	local ns = m:install(nil)
	eq(next(ns.db.lists), nil, "starts with no lists")
	ns.UI.Show()
	local f = ns.UI.frame
	f.raider.checked = true m:click(f.raider)
	eq(f.lists:GetText(), "Pick a list")
	assert(f.empty:GetText():find("Pick a list above"))
	m:click(f.lists)
	assert(m.menu:find("Balance Druid"), "own class first")
	local warrior = m.menu:find("Warrior")
	assert(warrior and warrior:find("Fury Warrior"), "other classes in submenus")
	eq(m.menu:find("Druid"), nil)
	m.menu:find("Balance Druid").click()
	eq(f.lists:GetText(), "Balance Druid")
	eq(#ns.Tracker.Rows(), #ns.STARTERS.DRUID[1])
	ns.Tracker.SetWant(13512, 9, ns.me.use)
	eq(ns.STARTERS.DRUID[1][1][2], 2, "the starter itself does not change")
	m:click(f.lists)
	eq(m.menu.titles[1], "Your lists") eq(m.menu:find("Balance Druid").on(), true)
	m.menu:find("Balance Druid").click()
	eq(#ns.Tracker.Rows(), 0)
	m.menu:find("Balance Druid").click()
	eq(ns.Tracker.Rows()[1].want, 9, "changes survive")
	m.menu:find("My own list (empty)").click()
	eq(f.lists:GetText(), "Balance Druid + My own list")
	SlashCmdList.RAIDNIGHTPREP("add 19019 3 my own list")
	eq(ns.db.lists["My own list"][1].want, 3)
	SlashCmdList.RAIDNIGHTPREP("reset confirm")
	eq(ns.Tracker.Rows()[1].want, 2) eq(#ns.db.lists["My own list"], 1, "own list kept")
end)

test("a new raider starts on the list for its talents", function()
	local function start(class, points, trees)
		local m = Mock.new({ guid = "new", first = "Any", class = class, points = points, trees = trees })
		local ns = m:install(nil)
		ns.UI.Show()
		ns.UI.frame.raider.checked = true m:click(ns.UI.frame.raider)
		return ns.UI.frame.lists:GetText(), ns, m
	end
	eq((start("WARRIOR", { 17, 34, 0 }, { "Arms", "Fury", "Protection" })), "Fury Warrior")
	eq((start("DRUID", { 0, 40, 11 }, { "Balance", "Feral Combat", "Restoration" })), "Feral Druid")
	eq((start("DRUID", { 0, 11, 40 })), "Restoration Druid", "names unknown: by order")
	eq((start("ROGUE", { 1, 0, 23 }, { "Meucheln", "Kampf", "Täuschung" })), "Subtlety Rogue")
	eq((start("MAGE", { 0, 0, 0 })), "Pick a list", "no points")
	eq((start("MAGE", { 20, 20, 0 })), "Pick a list", "a tie")
	local text, ns, m = start("MAGE", nil)
	eq(text, "Pick a list", "talents cannot be read")
	-- A raider that already has lists keeps them.
	ns.me.use = { DPS = true } ns.db.lists.DPS = { { id = FAP, want = 5 } }
	m.points = { 0, 0, 51 }
	local box = ns.UI.frame.raider
	box.checked = false m:click(box) box.checked = true m:click(box)
	eq(ns.UI.frame.lists:GetText(), "DPS")
end)

test("starter lists: 28 specs, known names, no doubles, sensible numbers", function()
	local _, _, ns = mainDB({})
	local count = 0
	for _, specs in pairs(ns.STARTERS) do
		for _, spec in ipairs(specs) do
			count = count + 1
			local seen = {}
			for _, item in ipairs(spec) do
				assert(not seen[item[1]], spec.name .. " twice " .. item[3])
				seen[item[1]] = true
				eq(ns.NAMES[item[1]], item[3]) assert(item[2] >= 1 and item[2] <= 20)
			end
		end
	end
	eq(count, 28)
end)

test("saved lists from an older version: rum becomes Black Label, the rest is kept", function()
	local db = mainDB({})
	db.version = 1
	db.lists = { DPS = { { id = 17048, want = 12 }, { id = 19019, want = 3 } }, Tank = { { id = 21151, want = 6 }, { id = 17048, want = 9 } } }
	local m = Mock.new({ guid = "main", first = "Shep", surname = "Dog" })
	m:install(db)
	eq(db.lists.DPS[1].id, 21151) eq(db.lists.DPS[1].want, 12) eq(db.lists.DPS[2].want, 3) eq(#db.lists.DPS, 2)
	eq(#db.lists.Tank, 1) eq(db.lists.Tank[1].want, 6)
	eq(#Mock.now.ns.Tracker.ListNames(), 2, "nothing added to them")
	db.lists.DPS[1].id = 17048 -- put back on purpose
	Mock.new({ guid = "main", first = "Shep", surname = "Dog" }):install(db)
	eq(db.lists.DPS[1].id, 17048, "changed once only")
end)

test("an item added later is known from the last bank visit", function()
	local m, ns = atBank({ { MONGOOSE, 12 } })
	m:atBanker(false)
	ns.Tracker.SetWant(FAP, 7, { DPS = true })
	eq(ns.Tracker.Rows()[2].here, 7)
end)

test("commands: add, remove, reset, check", function()
	local db, m, ns = mainDB({})
	local slash = SlashCmdList.RAIDNIGHTPREP
	slash("add |cnIQ1:|Hitem:13444::::|h[Major Mana Potion]|h|r 15 dps")
	local _, seen = ns.Core.Targets(db.lists, { DPS = true }, ns.Tracker.ListNames())
	eq(seen[13444].want, 15)
	_, seen = ns.Core.Targets(db.lists, { Tank = true }, ns.Tracker.ListNames())
	eq(seen[13444], nil)
	slash("add 13444 0")
	_, seen = ns.Core.Targets(db.lists, { DPS = true }, ns.Tracker.ListNames())
	eq(seen[13444], nil)
	slash("reset") slash("status") slash("help") slash("forget Nobody") slash("nonsense")
	Mock.names = ns.NAMES
	m.out = {}
	slash("check")
	Mock.names = nil
	assert(not table.concat(m.out, "\n"):find("FAILED"), table.concat(m.out, "\n"))
end)

test("partly in the mail: says so next to what is missing", function()
	local db = mainDB({}, only({ MONGOOSE, 20 }))
	local m, ns = banker(db, function(m) m:put(0, 1, MONGOOSE, 16) end)
	send(m, ns)
	for _, f in ipairs(m.frames) do
		if f.row then eq((f.status:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), "16 in the mail, get 4 more") end
	end
end)

test("on the main: says how many each toon has and what is still missing", function()
	local db = mainDB({}, only({ MONGOOSE, 20 }, { FAP, 5 }, { ROIDS, 1 }))
	banker(db, function(m) m:put(0, 1, MONGOOSE, 8) m:put(0, 2, FAP, 9) end, { first = "Shep" })
	local main = Mock.new({ guid = "main", first = "Dog", surname = "Shep" })
	local ns = main:install(db)
	ns.UI.Show()
	local text = {}
	for _, f in ipairs(main.frames) do
		if f.row then text[f.row.id] = f.status:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
	end
	eq(text[MONGOOSE], "8 on Shep One, get 12 more")
	eq(text[FAP], "9 on Shep One")
	eq(text[ROIDS], "Soulbound, can't be mailed")
end)

test("lists: a starter list is only the player's own once it is changed", function()
	local ui = editing({ DPS = { { id = FAP, want = 5 } } })
	local function menu() ui.m:click(ui.f.lists) return ui.m.menu end
	local function yours(name)
		local m = menu()
		local delete = m:find("Delete a list")
		return delete ~= nil and delete:find(name) ~= nil
	end
	menu():find("Fury Warrior").click()
	eq(yours("Fury Warrior"), false) eq(menu():find("Fury Warrior").on(), true, "still ticked")
	assert(#ui.ns.Tracker.Rows() > 5)
	menu():find("Fury Warrior").click()
	eq(ui.db.lists["Fury Warrior"], nil, "nothing left behind")
	menu():find("Fury Warrior").click()
	local item = ui.db.lists["Fury Warrior"][1]
	item.want = item.want + 1
	eq(yours("Fury Warrior"), true)
	menu():find("Fury Warrior").click()
	assert(ui.db.lists["Fury Warrior"], "a changed list is kept when it is not used")
	menu():find("My own list (empty)").click()
	eq(yours("My own list"), false)
	ui.type("mongoose") ui.enter(ui.f.add)
	eq(yours("My own list"), true)
end)

test("lists: deleting takes a second step, for every raider, and starters come back as they were", function()
	local ui = editing({ DPS = { { id = FAP, want = 5 } }, ["Fury Warrior"] = { { id = FAP, want = 1 } } }, { DPS = true, ["Fury Warrior"] = true })
	ui.db.chars.other = { name = "Other", bags = {}, bank = {}, mail = {}, waiting = {}, use = { DPS = true } }
	local function delete(name)
		ui.m:click(ui.f.lists)
		return ui.m.menu:find("Delete a list"):find(name)
	end
	eq(delete("DPS").click, nil, "the name alone does nothing")
	delete("DPS"):find("Yes, delete DPS").click()
	eq(ui.db.lists.DPS, nil) eq(ui.db.chars.other.use.DPS, nil) eq(ui.ns.me.use.DPS, nil)
	assert(ui.f.status:GetText():find("Deleted the DPS list"))
	delete("Fury Warrior"):find("Yes, delete Fury Warrior").click()
	eq(#ui.ns.Tracker.Rows(), 0)
	ui.m:click(ui.f.lists)
	eq(ui.m.menu:find("Delete a list"), nil)
	ui.m.menu:find("Fury Warrior").click()
	eq(#ui.db.lists["Fury Warrior"], #ui.ns.Tracker.Starter("Fury Warrior"))
end)

test("lists: old unused copies of starter lists are cleaned up at login, others stay", function()
	local db, _, ns = mainDB({}, only({ FAP, 5 }))
	db.lists["Fury Warrior"], db.lists["Arms Warrior"] = ns.Tracker.Starter("Fury Warrior"), ns.Tracker.Starter("Arms Warrior")
	table.remove(db.lists["Arms Warrior"])
	Mock.new({ guid = "main", first = "Shep", surname = "Dog" }):install(db)
	eq(db.lists["Fury Warrior"], nil)
	assert(db.lists["Arms Warrior"] and db.lists.DPS and db.lists.Tank)
end)

-- Leftovers ---------------------------------------------------------------------------

-- The raider at a mailbox after the raid, with some known bank toons.
local function afterRaid(items, toons, list)
	local db = mainDB({}, list or only({ MONGOOSE, 20 }, { FAP, 5 }, { ROIDS, 1 }))
	for i, name in ipairs(toons) do
		Mock.new({ guid = "bank" .. i, first = name, surname = "One" }):install(db)
	end
	local m = Mock.new({ guid = "main", first = "Shep", surname = "Dog" })
	for i, item in ipairs(items) do m:put(0, i, item[1], item[2]) end
	local ns = m:install(db)
	m:mailbox(true)
	return m, ns, db
end

test("leftovers: two clicks send everything on the list back, soulbound stays", function()
	local m, ns, db = afterRaid({ { MONGOOSE, 12 }, { MONGOOSE, 3 }, { FAP, 5 }, { ROIDS, 1 }, { 2589, 9 } }, { "Mule" })
	assert(not (ns.UI.frame and ns.UI.frame:IsShown()), "does not open by itself")
	ns.UI.Show()
	eq(ns.UI.frame.send:GetText(), "2 of 3 ready. Raid over? Send leftovers back")
	m:click(ns.UI.frame.send) m:click(ns.UI.frame.send)
	m:run(5)
	eq(#m.sentTo, 0, "the first click only shows what would go")
	eq(ns.UI.frame.send:GetText(), "Confirm: send 20 items back to Mule One")
	send(m, ns)
	eq(m.sentTo[1].to, "Mule One")
	eq(m.sentTo[1].items[MONGOOSE], 15) eq(m.sentTo[1].items[FAP], 5)
	eq(m:total(ROIDS), 1) eq(m:total(2589), 9, "not on the list, stays")
	-- The raider is short again, but nothing has to be bought.
	local row = ns.Tracker.Rows()[1]
	eq(row.short, 20) eq(row.others[1].count, 15) eq(row.need, 5) eq(row.buy, 5)
	eq(ns.Tracker.Rows()[2].buy, 0)
	-- The bank toon collects it: counted once, before and after.
	local bank = Mock.new({ guid = "bank1", first = "Mule", surname = "One" })
	bank.inbox = { { subject = m.sentTo[1].subject, items = m.sentTo[1].items } }
	local bns = bank:install(db)
	eq(bns.Tracker.Rows()[1].post, 15) eq(bns.Tracker.Rows()[1].need, 5)
	bank:mailbox(true)
	eq(bns.Tracker.Rows()[1].post, 15)
	bank:takeAll()
	eq(bns.Tracker.Rows()[1].post, 0) eq(bns.Tracker.Rows()[1].send, 15) eq(bns.Tracker.Rows()[1].need, 5)
end)

test("leftovers: unticked items are kept, and cancel goes back to the checklist", function()
	local m, ns = afterRaid({ { MONGOOSE, 12 }, { FAP, 5 } }, { "Mule" })
	ns.UI.Show()
	m:click(ns.UI.frame.send)
	for _, f in ipairs(m.frames) do
		if f.row and f.remove and f.row.id == FAP then f.check.checked = false m:click(f.check) end
	end
	eq(ns.UI.frame.send:GetText(), "Confirm: send 12 items back to Mule One")
	m:click(ns.UI.frame.who)
	eq(ns.UI.frame.send:GetText(), "1 of 3 ready. Raid over? Send leftovers back")
	m:click(ns.UI.frame.send)
	eq(ns.UI.frame.send:GetText(), "Confirm: send 17 items back to Mule One", "ticks start fresh")
	m:mailbox(false)
	eq(ns.UI.frame.send:GetText(), "1 of 3 ready", "leaving the mailbox ends it")
end)

test("leftovers: several bank toons, the pick is remembered", function()
	local m, ns, db = afterRaid({ { FAP, 5 } }, { "Mule", "Vault" })
	SlashCmdList.RAIDNIGHTPREP("back")
	eq(ns.UI.frame.send:GetText(), "Pick a bank toon first") eq(ns.UI.frame.send.enabled, false)
	send(m, ns)
	eq(#m.sentTo, 0)
	m:click(ns.UI.frame.lists)
	eq(#m.menu.items, 2)
	m.menu:find("Vault One").click()
	eq(ns.UI.frame.lists:GetText(), "To: Vault One")
	send(m, ns)
	eq(m.sentTo[1].to, "Vault One")
	eq(db.bankToon, "bank2")
	db.chars.bank2.raider = true
	eq(ns.Tracker.BankToon(), "bank1", "a raider is no bank toon")
end)

test("leftovers: no bank toon known, or not at a mailbox", function()
	local m, ns = afterRaid({ { FAP, 5 } }, {})
	SlashCmdList.RAIDNIGHTPREP("back")
	eq(ns.UI.frame.send:GetText(), "Log in to your bank toon once first")
	m:mailbox(false)
	SlashCmdList.RAIDNIGHTPREP("back")
	eq(ns.UI.frame.send:GetText(), "1 of 3 ready")
end)

-- Auction house ----------------------------------------------------------------------

-- A character at the auction house. `list` as for only(), `market` as in the mock.
local function atAuction(list, market, setup)
	local db, m, ns = mainDB({}, list)
	m.money = 1000000
	for id, offers in pairs(market) do m.market[id] = offers end
	if setup then setup(m, ns) end
	m:auction(true)
	local ah = { m = m, ns = ns, db = db, button = ns.UI.frame and ns.UI.frame.send }
	function ah.click(seconds) m:click(ah.button) m:run(seconds or 3) end
	function ah.says(text, what) eq(ah.button:GetText(), text, what) end
	function ah.line(id)
		for _, f in ipairs(m.frames) do if f.row and f.remove and f.row.id == id then return f end end
	end
	function ah.status(id)
		return (ah.line(id).status:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
	end
	return ah
end

test("auction house: prices, then two clicks per item, exactly what is missing", function()
	local ah = atAuction(only({ MONGOOSE, 20 }, { FAP, 5 }, { ROIDS, 1 }), {
		[MONGOOSE] = { { 10, 5 }, { 12, 100 } }, [FAP] = { { 7, 50 } },
	}, function(m) m:put(0, 1, MONGOOSE, 12) m:fire("BAG_UPDATE_DELAYED") end)
	assert(ah.ns.UI.frame:IsShown(), "opens by itself")
	eq(ah.m.searches, 0, "no traffic before a click")
	ah.says("Check prices for 2 items")
	ah.click()
	eq(ah.m.searches, 2)
	eq(ah.status(MONGOOSE), "Get 8 more: 86c")
	assert(ah.ns.UI.frame.status:GetText():find("costs about 121c"), ah.ns.UI.frame.status:GetText())
	ah.says("Buy 8 Elixir of the Mongoose for 86c")
	ah.click()
	eq(ah.m.spent, 0, "asking costs nothing")
	ah.says("Confirm: buy 8 Elixir of the Mongoose for 86c")
	ah.click()
	eq(ah.m.spent, 86)
	eq(ah.status(MONGOOSE), "8 in the mail")
	ah.says("Buy 5 Free Action Potion for 35c")
	ah.click() ah.click()
	eq(ah.m.spent, 121)
	ah.says("Nothing to buy")
	ah.click()
	eq(ah.m.asks, 2, "nothing bought twice")
	-- Another visit before the mail is collected.
	ah.m:auction(false) ah.m:auction(true) ah.ns.UI.Show()
	ah.says("Nothing to buy")
	ah.m:auction(false)
	ah.m:mailbox(true)
	eq(ah.ns.Tracker.Rows()[1].mail, 8)
	ah.m:takeAll()
	eq(ah.ns.Tracker.Rows()[1].mail, 0, "taken out of the mailbox")
	eq(ah.ns.Tracker.Rows()[1].held, 20)
end)

test("auction house: fast clicking cannot confirm before the price is there", function()
	local ah = atAuction(only({ FAP, 5 }), { [FAP] = { { 7, 50 } } })
	ah.click()
	for _ = 1, 3 do ah.m:click(ah.button) ah.m:run(0.05) end
	eq(ah.m.asks, 1) eq(ah.m.spent, 0)
end)

test("auction house: a higher final price is pointed out before it is accepted", function()
	local ah = atAuction(only({ FAP, 5 }), { [FAP] = { { 7, 50 } } })
	ah.click()
	ah.m.market[FAP] = { { 9, 50 } }
	ah.click()
	ah.says("Confirm: buy 5 Free Action Potion for 45c")
	assert(ah.ns.UI.frame.status:GetText():find("went up from 35c"), ah.ns.UI.frame.status:GetText())
	ah.m:fire("COMMODITY_PRICE_UPDATED", 20, 100)
	ah.m:click(ah.button)
	ah.m:run(1)
	eq(ah.m.spent, 0, "a price that just changed is not accepted by a late click")
	ah.says("Confirm: buy 5 Free Action Potion for 100c")
end)

test("auction house: unticking, closing and waiting too long all drop the price", function()
	local function quoted()
		local ah = atAuction(only({ FAP, 5 }), { [FAP] = { { 7, 50 } } })
		ah.click() ah.click()
		eq(ah.ns.Buyer.State(), "quoted")
		return ah
	end
	local ah = quoted()
	local check = ah.line(FAP).check
	check.checked = false
	ah.m:click(check)
	eq(ah.ns.Buyer.State(), nil)
	ah.says("Tick an item to buy it")
	ah = quoted()
	ah.m:auction(false)
	eq(ah.ns.Buyer.State(), nil) eq(ah.m.spent, 0)
	eq(ah.ns.UI.frame:IsShown(), false)
	ah = quoted()
	ah.m:run(40)
	ah.says("Buy 5 Free Action Potion for 35c") eq(ah.m.spent, 0)
end)

test("auction house: any change to the item drops its unconfirmed purchase", function()
	local changes = {
		remove = function(ah) ah.m:click(ah.line(FAP).remove) end,
		untick = function(ah) local c = ah.line(FAP).check c.checked = false ah.m:click(c) end,
		number = function(ah) ah.line(FAP).want:SetFocus() ah.line(FAP).want:SetText("9") ah.line(FAP).want:ClearFocus() end,
		list = function(ah)
			ah.m:click(ah.ns.UI.frame.lists)
			ah.m.menu:find("DPS").click()
		end,
		raider = function(ah) ah.ns.me.raider = false ah.ns.Changed() end,
	}
	for name, change in pairs(changes) do
		for _, pause in ipairs({ 0.05, 3 }) do -- while the price is asked, and once it is there
			local ah = atAuction(only({ FAP, 5 }, { MONGOOSE, 2 }), { [FAP] = { { 7, 50 } }, [MONGOOSE] = { { 3, 50 } } })
			ah.click() ah.click(pause)
			eq(ah.ns.Buyer.Order().id, FAP, name)
			change(ah)
			eq(ah.ns.Buyer.Order(), nil, name)
			ah.m:run(1)
			eq(ah.ns.Buyer.Order(), nil, name .. ", late price")
			ah.m:click(ah.button) ah.m:run(1)
			eq(ah.m.spent, 0, name)
		end
	end
end)

test("auction house: the price of a dropped item is never shown for the next one", function()
	local ah = atAuction(only({ FAP, 5 }, { MONGOOSE, 2 }), { [FAP] = { { 7, 50 } }, [MONGOOSE] = { { 3, 50 } } })
	ah.click() ah.click(0.05)
	ah.m:click(ah.line(FAP).remove)
	ah.says("One moment...")
	ah.click(0.05)
	eq(ah.m.asks, 1, "waits for the old answer")
	ah.m:run(1)
	ah.says("Buy 2 Elixir of the Mongoose for 6c")
	ah.click()
	ah.says("Confirm: buy 2 Elixir of the Mongoose for 6c")
	ah.click()
	eq(ah.m.spent, 6)
end)

test("auction house: changing another item leaves the purchase alone", function()
	local ah = atAuction(only({ FAP, 5 }, { MONGOOSE, 2 }), { [FAP] = { { 7, 50 } }, [MONGOOSE] = { { 3, 50 } } })
	ah.click() ah.click()
	ah.m:click(ah.line(MONGOOSE).remove)
	ah.click()
	eq(ah.m.spent, 35)
end)

test("auction house: removing an item takes it out of the price check", function()
	local ah = atAuction(only({ FAP, 5 }, { MONGOOSE, 2 }, { 13444, 5 }), { [FAP] = { { 7, 50 } }, [MONGOOSE] = { { 3, 50 } }, [13444] = { { 1, 9 } } })
	ah.click(0.15)
	ah.m:click(ah.line(FAP).remove) -- the one being looked up
	ah.m:click(ah.line(MONGOOSE).remove) -- one still to come
	ah.m:run(5)
	eq(ah.ns.Buyer.State(), nil)
	eq(ah.ns.Buyer.Offer(FAP), nil) eq(ah.ns.Buyer.Offer(MONGOOSE), nil)
	ah.says("Buy 5 Major Mana Potion for 5c")
end)

test("auction house: few for sale, my own auctions, none for sale", function()
	local ah = atAuction(only({ MONGOOSE, 20 }, { FAP, 5 }), {
		[MONGOOSE] = { { 10, 3, 3 }, { 12, 4 } },
	})
	ah.click(8)
	eq(ah.status(MONGOOSE), "Get 20 more, only 4 for 48c")
	eq(ah.status(FAP), "Get 5 more, none for sale")
	ah.click() ah.click()
	eq(ah.m.spent, 48)
	eq(ah.status(MONGOOSE), "Get 16 more")
	ah.says("Check prices for 1 item")
end)

local BOT = 18232
local function bots(...)
	local list = {}
	for i, price in ipairs({ ... }) do list[i] = { auctionID = 100 + i, buyoutAmount = price, quantity = 1 } end
	return list
end
local function atBots(want, list, more)
	return atAuction(only({ BOT, want }, more), more and { [more[1]] = { { 7, 50 } } } or {}, function(m) m.singles[BOT] = list end)
end

test("auction house: single auctions are bought one by one, cheapest first", function()
	local list = bots(95, 93, 100)
	table.insert(list, 1, { auctionID = 1, buyoutAmount = nil, quantity = 1 }) -- bids only
	table.insert(list, 1, { auctionID = 2, buyoutAmount = 5, quantity = 1, containsOwnerItem = true })
	local ah = atBots(2, list, { FAP, 5 })
	ah.click()
	eq(ah.status(BOT), "Get 2 more: 188c")
	ah.says("Buy 2 Field Repair Bot 74A for 188c")
	ah.click()
	eq(ah.m.bids, 0, "looking costs nothing")
	ah.says("Confirm: buy 1 Field Repair Bot 74A for 93c")
	assert(ah.ns.UI.frame.status:GetText():find("one at a time, 2 to go"), ah.ns.UI.frame.status:GetText())
	ah.click()
	eq(ah.m.spent, 93)
	ah.says("Confirm: buy 1 Field Repair Bot 74A for 95c", "the next one comes up by itself")
	ah.click()
	eq(ah.m.spent, 188) eq(ah.m.bids, 2)
	eq(ah.status(BOT), "2 in the mail")
	ah.says("Buy 5 Free Action Potion for 35c")
end)

test("auction house: a single auction that is gone, dearer, or the last one", function()
	local ah = atBots(2, bots(93, 120))
	ah.click()
	table.remove(ah.m.singles[BOT], 1)
	ah.click()
	ah.says("Confirm: buy 1 Field Repair Bot 74A for 120c")
	assert(ah.ns.UI.frame.status:GetText():find("went up from 93c"))
	ah.m.singles[BOT] = {}
	ah.click()
	eq(ah.m.spent, 0)
	ah.says("Check prices for 1 item", "sold to somebody else")
	ah.m.singles[BOT] = bots(50)
	ah.click() ah.click() ah.click()
	eq(ah.m.spent, 50)
	eq(ah.status(BOT), "Get 1 more, none for sale")
end)

test("auction house: changing a single item drops it, and waiting too long does", function()
	for _, pause in ipairs({ 0.05, 3 }) do -- during the fresh look, and when it is up for confirming
		local ah = atBots(2, bots(93, 95))
		ah.click() ah.click(pause)
		ah.m:click(ah.line(BOT).remove)
		ah.m:run(2)
		eq(ah.ns.Buyer.State(), nil)
		ah.m:click(ah.button) ah.m:run(2)
		eq(ah.m.bids, 0)
	end
	local ah = atBots(2, bots(93, 95))
	ah.click() ah.click() ah.click()
	ah.line(BOT).want:SetFocus() ah.line(BOT).want:SetText("1") ah.line(BOT).want:ClearFocus()
	ah.click()
	eq(ah.m.bids, 1, "one is enough now")
	ah = atBots(1, bots(93))
	ah.click() ah.click() ah.m:run(70)
	ah.says("Buy 1 Field Repair Bot 74A for 93c") eq(ah.m.bids, 0)
end)

test("auction house: a single purchase without an answer is not repeated", function()
	local ah = atBots(2, bots(93, 95))
	ah.m.ahMute = true
	ah.click() ah.click() ah.click(15)
	eq(ah.m.bids, 1)
	eq(ah.status(BOT), "Get 2 more, look in your mail first")
	eq(ah.button.enabled, false)
end)

test("auction house: not enough gold", function()
	local ah = atAuction(only({ MONGOOSE, 20 }, { FAP, 5 }), {
		[MONGOOSE] = { { 100, 50 } }, [FAP] = { { 7, 50 } },
	}, function(m) m.money = 50 end)
	ah.click()
	ah.says("Buy 5 Free Action Potion for 35c", "skips what is too dear")
	ah.click() ah.click()
	ah.says("Not enough gold: 20 Elixir of the Mongoose for 2000c")
	eq(ah.button.enabled, false)
end)

test("auction house: failed and unanswered purchases", function()
	local ah = atAuction(only({ FAP, 5 }), { [FAP] = { { 7, 50 } } }, function(m) m.ahFails = true end)
	ah.click() ah.click() ah.click()
	eq(ah.m.spent, 0)
	ah.says("Check prices for 1 item")
	ah.m.ahFails, ah.m.ahMute = nil, true
	ah.click() ah.click() ah.click(15)
	eq(ah.m.spent, 35)
	eq(ah.status(FAP), "Get 5 more, look in your mail first")
	eq(ah.button.enabled, false, "not offered again")
	ah.m:auction(false) ah.m:mailbox(true)
	eq(ah.ns.Tracker.Rows()[1].mail, 5, "the mailbox tells the truth")
end)

test("auction house: a silent auction house gives up", function()
	local ah = atAuction(only({ FAP, 5 }), { [FAP] = { { 7, 50 } } }, function(m) m.ahSilent = true end)
	ah.click(12)
	eq(ah.status(FAP), "Get 5 more, no answer")
	ah.says("None for sale. Check again")
end)

test("a bank toon buys for the raider, collects and sends", function()
	local db = mainDB({ [FAP] = 2 }, only({ FAP, 5 }))
	local m = Mock.new({ guid = "bank1", first = "Mule", surname = "One" })
	m.market = { [FAP] = { { 7, 50 } } }
	local ns = m:install(db)
	m:auction(true)
	for _ = 1, 3 do m:click(ns.UI.frame.send) m:run(3) end
	eq(m.spent, 21)
	local row = ns.Tracker.Rows()[1]
	eq(row.post, 3) eq(row.need, 0) eq(row.send, 0)
	m:auction(false) m:mailbox(true) m:takeAll()
	ns.UI.Show()
	send(m, ns)
	eq(m.sentTo[1].items[FAP], 3)
end)

test("bought items that never show up in the mailbox stop counting after an hour", function()
	local _, m, ns = mainDB({}, only({ FAP, 5 }))
	ns.Tracker.Bought(FAP, 5)
	m:mailbox(true)
	eq(ns.Tracker.Rows()[1].mail, 5, "may still be on its way")
	m:mailbox(false)
	m.time = m.time + 4000
	m:mailbox(true)
	eq(ns.Tracker.Rows()[1].mail, 0)
end)

-- Firewater and its stand-ins, as asked for by a player.
local FIREWATER, DISTILLED, MIGHT = 12820, 246948, 12460

local function grouped(want, ...)
	return { DPS = { { id = FIREWATER, want = want, alts = { MIGHT, DISTILLED } }, ... }, Tank = {} }
end

test("alternatives: the main's count is shared, and the send mixes what there is", function()
	local db = mainDB({ [MIGHT] = 3 }, grouped(10))
	local m, ns = banker(db, function(m) m:put(0, 1, DISTILLED, 20) m:put(0, 2, FIREWATER, 4) end)
	local row = ns.Tracker.Rows()[1]
	eq(#ns.Tracker.Rows(), 1) eq(row.held, 3) eq(row.short, 7)
	eq(ns.UI.frame.send:GetText(), "Send 7 items to Shep Dog")
	send(m, ns)
	eq(m.sentTo[1].items[FIREWATER], 4) eq(m.sentTo[1].items[DISTILLED], 3)
	eq(ns.Tracker.Rows()[1].short, 0, "the mail counts")
end)

test("alternatives: bags go before the bank, and the bank moves the right item", function()
	local db = mainDB({}, grouped(10))
	local m = Mock.new({ guid = "bank1", first = "Mule", surname = "One", size = { [0] = 16, 16, 16, 16, 16, 0, 98 } })
	m:put(0, 1, MIGHT, 6) m:put(6, 1, FIREWATER, 20)
	local ns = m:install(db)
	m:atBanker(true)
	eq(ns.UI.frame.send:GetText(), "Take 4 items out of the bank")
	send(m, ns)
	eq(m:total(FIREWATER), 4) eq(m:total(MIGHT), 6)
end)

test("alternatives: a raider keeps its own shared target, once", function()
	local db = mainDB({}, grouped(10))
	local m, ns = banker(db, function(m) m:put(0, 1, MIGHT, 8) m:put(0, 2, FIREWATER, 8) end, { guid = "alt", first = "Alt" })
	ns.me.raider, ns.me.use = true, { DPS = true }
	ns.Tracker.NextRaider()
	eq(ns.Tracker.Rows()[1].send, 6)
	db.lists.Tank = { { id = MIGHT, want = 10 }, { id = FIREWATER, want = 10 } } -- the main has two rows, the alt one
	db.chars.main.use = { Tank = true }
	local rows = ns.Tracker.Rows()
	eq(rows[1].send + rows[2].send, 6, "never more than it can spare")
end)

local function statusOf(m, id, part)
	for _, f in ipairs(m.frames) do
		if f.row and f.remove and f.shown and (part and f.part and f.part.id == id or not part and f.row.id == id) then
			return (f.status:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), f
		end
	end
end

test("alternatives: other toons' stock counts, and the cheapest of them is bought", function()
	local db = mainDB({}, grouped(10))
	banker(db, function(m) m:put(0, 1, MIGHT, 4) end)
	local m = Mock.new({ guid = "main", first = "Shep", surname = "Dog" })
	m.market = { [FIREWATER] = { { 7, 2 }, { 9, 50 } }, [DISTILLED] = { { 8, 3 } }, [MIGHT] = { { 1, 50 } } }
	m.bop = { [MIGHT] = true } -- cannot be bought, so its price does not matter
	local ns = m:install(db)
	m:auction(true)
	eq(ns.Tracker.Rows()[1].need, 10, "a soulbound item on another toon is no help")
	eq(ns.UI.frame.send:GetText(), "Check prices for 2 items")
	m:click(ns.UI.frame.send) m:run(3)
	assert(statusOf(m, FIREWATER, true):find("^Buy 7"), statusOf(m, FIREWATER, true))
	assert(statusOf(m, DISTILLED, true):find("^Buy 3"), statusOf(m, DISTILLED, true))
	eq(statusOf(m, MIGHT, true), "Soulbound, can't be mailed")
	local _, line = statusOf(m, FIREWATER, true)
	line.check.checked = false m:click(line.check)
	eq(statusOf(m, FIREWATER, true), "Not ticked")
	assert(ns.UI.frame.send:GetText():find("^Buy 3"), ns.UI.frame.send:GetText())
	line.check.checked = true m:click(line.check)
	for _ = 1, 2 do m:click(ns.UI.frame.send) m:run(3) end
	m.market[FIREWATER] = { { 9, 45 } } -- the cheap ones are gone
	for _ = 1, 4 do m:click(ns.UI.frame.send) m:run(3) end
	eq(m.spent, 2 * 7 + 5 * 9 + 3 * 8)
	eq(ns.Tracker.Rows()[1].need, 0)
end)

test("alternatives: unticking one sends another instead, and never asks to buy what is there", function()
	local db = mainDB({}, grouped(10))
	local m, ns = banker(db, function(m) m:put(0, 1, FIREWATER, 20) m:put(0, 2, DISTILLED, 4) end)
	eq(statusOf(m, FIREWATER, true), "Send 10") eq(statusOf(m, DISTILLED, true), "")
	local _, line = statusOf(m, FIREWATER, true)
	line.check.checked = false m:click(line.check)
	eq(statusOf(m, FIREWATER, true), "Not ticked, has 6") eq(statusOf(m, DISTILLED, true), "Send 4")
	eq(ns.Tracker.Rows()[1].need, 0)
	send(m, ns)
	eq(m.sentTo[1].items[DISTILLED], 4) eq(m.sentTo[1].items[FIREWATER], nil)
end)

test("alternatives: leftovers of every kind go back", function()
	local db = mainDB({}, grouped(10))
	banker(db, function() end)
	local m = Mock.new({ guid = "main", first = "Shep", surname = "Dog" })
	m:put(0, 1, MIGHT, 2) m:put(0, 2, FIREWATER, 3)
	local ns = m:install(db)
	m:mailbox(true)
	ns.UI.SendBack()
	m:run(1)
	send(m, ns)
	eq(m.sentTo[1].items[MIGHT], 2) eq(m.sentTo[1].items[FIREWATER], 3)
end)

local function rightClick(ui, id)
	local line = ui.line(id)
	line.scripts.OnMouseUp(line, "RightButton")
	return ui.m.menu
end

test("alternatives: picked from a menu, shown by name, removed, brought back and split", function()
	local ui = editing(only({ MONGOOSE, 7 }, { FIREWATER, 12 }, { FAP, 5 }, { MIGHT, 10 }))
	local function names()
		local out = {}
		for i, row in ipairs(ui.ns.Tracker.Rows()) do out[i] = table.concat(row.ids, "+") end
		return table.concat(out, " ")
	end
	local menu = rightClick(ui, FIREWATER)
	eq(menu:find("Winterfall Firewater"), nil, "not an alternative to itself")
	menu:find("Distilled Firewater").click() -- was not on the list
	menu:find("Juju Might").click() -- had its own row
	eq(menu:find("Juju Might").on(), true) eq(menu:find("Distilled Firewater").on(), true)
	local all = FIREWATER .. "+" .. DISTILLED .. "+" .. MIGHT
	eq(names(), MONGOOSE .. " " .. all .. " " .. FAP)
	eq(ui.ns.Tracker.Rows()[2].want, 12)
	assert(ui.line(FIREWATER).name:GetText():find("Attack power.*any of these 3"), ui.line(FIREWATER).name:GetText())
	for _, id in ipairs({ FIREWATER, DISTILLED, MIGHT }) do
		local _, line = statusOf(ui.m, id, true)
		eq(line.name:GetText(), ui.ns.ItemName(id)) eq(line.want:IsShown(), false)
	end
	eq(ui.line(FAP).name:GetText(), "Free Action Potion")

	local _, line = statusOf(ui.m, DISTILLED, true)
	ui.m:click(line.remove)
	eq(names(), MONGOOSE .. " " .. FIREWATER .. "+" .. MIGHT .. " " .. FAP)
	ui.type("distilled") ui.enter(ui.f.add)
	eq(names(), MONGOOSE .. " " .. FIREWATER .. "+" .. MIGHT .. "+" .. DISTILLED .. " " .. FAP, "undo")

	local want = ui.line(FIREWATER).want
	want:SetFocus() want:SetText("9") ui.enter(want)
	eq(ui.ns.Tracker.Rows()[2].want, 9)
	ui.m:click(ui.line(FIREWATER).remove)
	eq(names(), MONGOOSE .. " " .. FAP, "the whole section goes")
	ui.type("winterfall") ui.enter(ui.f.add)
	eq(names(), MONGOOSE .. " " .. FIREWATER .. "+" .. MIGHT .. "+" .. DISTILLED .. " " .. FAP, "undo, in its old place")
	eq(ui.ns.Tracker.Rows()[2].want, 9)

	_, line = statusOf(ui.m, MIGHT, true)
	line.scripts.OnMouseUp(line, "RightButton")
	ui.m.menu:find("Give Juju Might its own row").click()
	eq(names(), MONGOOSE .. " " .. FIREWATER .. "+" .. DISTILLED .. " " .. MIGHT .. " " .. FAP)
	menu = rightClick(ui, MONGOOSE)
	menu:find("Something else on this list"):find("Free Action Potion").click()
	assert(ui.line(MONGOOSE).name:GetText():find("Any of these"), "different kinds")
end)

test("kinds: known items, each in one kind", function()
	local _, _, ns = mainDB({})
	local seen = {}
	for _, kind in ipairs(ns.KINDS) do
		assert(#kind > 1, kind.name)
		for _, id in ipairs(kind) do
			assert(ns.NAMES[id] and not seen[id], id)
			seen[id] = true
		end
	end
end)

test("alternatives: two lists that share an item make one row, and edits reach both", function()
	local _, m, ns = mainDB({}, { DPS = { { id = FIREWATER, want = 5 }, { id = FAP, want = 5 }, { id = MIGHT, want = 8 } },
		Tank = { { id = MIGHT, want = 9, alts = { FIREWATER } } } })
	ns.me.use = { DPS = true, Tank = true }
	local rows = ns.Tracker.Rows()
	eq(#rows, 2) eq(rows[1].want, 9) eq(#rows[1].ids, 2) eq(rows[2].id, FAP)
	ns.Tracker.Ungroup(MIGHT, ns.me.use)
	eq(#ns.Tracker.Rows(), 3, "split on every list")
	ns.Tracker.Group({ MIGHT, FIREWATER }, 4, ns.me.use)
	rows = ns.Tracker.Rows()
	eq(#rows, 2) eq(rows[1].id, MIGHT) eq(rows[1].want, 4)
end)

-- Drag a row to the gap above place `to`.
local function drag(ui, id, to)
	local line = ui.line(id)
	line.scripts.OnDragStart(line)
	ui.m.mouseY = (1000 - (to - 1) * 22) * 2
	Mock.over = { [ui.f.scroll] = true }
	ui.f.marker.scripts.OnUpdate(ui.f.marker, 0.05)
	line.scripts.OnDragStop(line)
	Mock.over = nil
end

test("rows can be dragged into another order, which is kept", function()
	local ui = editing(only({ MONGOOSE, 7 }, { FAP, 5 }, { MIGHT, 10 }))
	local function order()
		local names = {}
		for i, row in ipairs(ui.ns.Tracker.Rows()) do names[i] = row.id end
		return table.concat(names, " ")
	end
	drag(ui, MIGHT, 1) eq(order(), MIGHT .. " " .. MONGOOSE .. " " .. FAP, "up")
	drag(ui, MIGHT, 3) eq(order(), MONGOOSE .. " " .. MIGHT .. " " .. FAP, "down")
	drag(ui, MIGHT, 4) eq(order(), MONGOOSE .. " " .. FAP .. " " .. MIGHT, "last")
	ui.type("firewater wint") ui.enter(ui.f.add)
	eq(order(), MONGOOSE .. " " .. FAP .. " " .. MIGHT .. " " .. FIREWATER, "a new item comes last")
	ui.m:click(ui.line(FAP).remove) ui.type("free action") ui.enter(ui.f.add)
	eq(order(), MONGOOSE .. " " .. FAP .. " " .. MIGHT .. " " .. FIREWATER, "undo puts it back in place")
	local line = ui.line(FAP)
	line.scripts.OnDragStart(line) ui.m.mouseY = 2000 line.scripts.OnDragStop(line)
	eq(order(), MONGOOSE .. " " .. FAP .. " " .. MIGHT .. " " .. FIREWATER, "dropped outside the window")
end)

test("rows of two lists can be mixed", function()
	local ui = editing({ DPS = { { id = MONGOOSE, want = 1 }, { id = FAP, want = 1 } },
		Tank = { { id = MIGHT, want = 1 }, { id = FAP, want = 2 } } }, { DPS = true, Tank = true })
	drag(ui, MIGHT, 1)
	local rows = ui.ns.Tracker.Rows()
	eq(rows[1].id, MIGHT) eq(rows[2].id, MONGOOSE) eq(rows[3].id, FAP)
	eq(#ui.db.lists.Tank, 2, "nothing moved between lists") eq(rows[3].want, 2)
end)

test("a starter list that was only reordered is the player's own, and Oil of Immolation is found", function()
	local ui = editing(nil)
	ui.ns.db.lists = { ["Fury Warrior"] = ui.ns.Tracker.Starter("Fury Warrior") }
	ui.ns.me.use = { ["Fury Warrior"] = true }
	ui.ns.Changed()
	eq(ui.ns.Tracker.IsOwnList("Fury Warrior"), false)
	drag(ui, ui.ns.Tracker.Rows()[3].id, 1)
	eq(ui.ns.Tracker.IsOwnList("Fury Warrior"), true)
	ui.type("immolation") eq(ui.f.matches.buttons[1].id, 8956)
end)

realPrint(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
