local _, ns = ...
local Core, Tracker = ns.Core, ns.Tracker

-- Moves items: out of the bank into the bags, and from the bags into the mail.
-- It works one careful step at a time. Every step waits for the game to
-- confirm the one before it.
local Sender = { status = "" }
ns.Sender = Sender

local STEP = 0.05
local job -- the running move, or nil

local function say(text)
	Sender.status = text
	ns.Changed()
end

-- Ends the send from inside it, with a reason for the player.
local function stop(reason)
	error({ reason = reason }, 0)
end

local function wait(condition, seconds)
	local deadline = GetTime() + seconds
	while true do
		if job.cancel then stop(job.cancel) end
		local result = condition()
		if result then return result end
		if GetTime() > deadline then return false end
		coroutine.yield()
	end
end

local function slotHas(bag, slot, id, count)
	local info = C_Container.GetContainerItemInfo(bag, slot)
	return info and info.itemID == id and info.stackCount == count and not info.isLocked
end

local function attached()
	local items, n = {}, 0
	for i = 1, ATTACHMENTS_MAX_SEND do
		if HasSendMailItem(i) then
			local _, id, _, count = GetSendMailItem(i)
			n = n + 1
			if id then items[id] = (items[id] or 0) + count end
		end
	end
	return items, n
end

-- An empty slot in a normal bag. Special bags may refuse the item.
local function emptySlot()
	for bag = 0, NUM_BAG_SLOTS do
		local free, family = C_Container.GetContainerNumFreeSlots(bag)
		if free and free > 0 and (family or 0) == 0 then
			for slot = 1, C_Container.GetContainerNumSlots(bag) do
				if not C_Container.GetContainerItemInfo(bag, slot) then return bag, slot end
			end
		end
	end
end

local function sendLetter()
	if job.count == 0 then return end
	local letter = attached()
	if not Core.SameItems(letter, job.letter) then
		stop("the letter does not match the plan. Nothing in it was sent")
	end
	if GetSendMailPrice() > GetMoney() then stop("not enough gold for postage") end

	local tag, subject = Tracker.NewTag()
	SetSendMailMoney(0)
	SetSendMailCOD(0)
	job.result = nil
	SendMail(job.name, subject, "")
	local done = wait(function()
		if job.result == "maybe" and select(2, attached()) == 0 then return "sent" end
		return job.result ~= "maybe" and job.result
	end, 20)
	if done == "failed" then stop("the game refused the letter to " .. job.name) end
	if not done then
		stop("no answer from the mail server. Check your bags before you send again")
	end

	Tracker.Sent(job.key, tag, letter)
	job.letters = job.letters + 1
	for _, n in pairs(letter) do job.sent = job.sent + n end
	-- Wait until the bags have caught up, so the next step sees the truth.
	local used = job.slots
	wait(function()
		for _, s in ipairs(used) do
			if C_Container.GetContainerItemInfo(s.bag, s.slot) then return false end
		end
		return true
	end, 5)
	job.letter, job.count, job.slots = {}, 0, {}
	Tracker.Snapshot()
	say(("Sent %d so far..."):format(job.sent))
end

local function attach(bag, slot, id, count)
	if not wait(function() return slotHas(bag, slot, id, count) end, 3) then return false end
	ClearCursor()
	C_Container.PickupContainerItem(bag, slot)
	ClickSendMailItemButton()
	local before = job.count
	if not wait(function() return select(2, attached()) > before end, 3) then
		ClearCursor()
		return false
	end
	job.count = before + 1
	job.letter[id] = (job.letter[id] or 0) + count
	table.insert(job.slots, { bag = bag, slot = slot })
	if job.count == ATTACHMENTS_MAX_SEND then sendLetter() end
	return true
end

-- Put a stack, or part of one, into an empty bag slot.
local function moveToBags(pick, id)
	local bag, slot = emptySlot()
	if not bag and job.count > 0 then
		sendLetter() -- frees the slots that are in the letter
		bag, slot = emptySlot()
	end
	if not bag then return nil, "no free bag slot" end
	ClearCursor()
	if pick.split then
		C_Container.SplitContainerItem(pick.bag, pick.slot, pick.count)
	else
		C_Container.PickupContainerItem(pick.bag, pick.slot)
	end
	if not wait(CursorHasItem, 3) then return nil, "the stack would not move" end
	C_Container.PickupContainerItem(bag, slot)
	if not wait(function() return slotHas(bag, slot, id, pick.count) end, 5) then
		ClearCursor()
		return nil, "the stack would not move"
	end
	return { bag = bag, slot = slot, count = pick.count }
end

local function problemWith(row, problem)
	table.insert(job.problems, ns.ItemName(row.id) .. ": " .. problem)
end

local function runWithdraw()
	ClearCursor()
	for _, row in ipairs(job.rows) do
		local _, stacks = Tracker.Mailable(true)
		local picks = Core.PickStacks(stacks[row.id] or {}, row.here)
		if not picks then problemWith(row, "the stacks changed") end
		for _, pick in ipairs(picks or {}) do
			local moved, problem = moveToBags(pick, row.id)
			if not moved then
				problemWith(row, problem)
				break
			end
			job.sent = job.sent + pick.count
			say(("Took %d out so far..."):format(job.sent))
		end
	end
end

local function runMail()
	ClearCursor()
	ClearSendMail()
	wait(function() return select(2, attached()) == 0 end, 2)
	for _, row in ipairs(job.rows) do
		local _, stacks = Tracker.Mailable()
		local picks = Core.PickStacks(stacks[row.id] or {}, row.send)
		local problem = not picks and "the stacks changed" or nil
		for _, pick in ipairs(picks or {}) do
			local from = pick
			if pick.split then from, problem = moveToBags(pick, row.id) end
			if not from then break end
			if not attach(from.bag, from.slot, row.id, from.count) then
				problem = "it could not be attached"
				break
			end
		end
		if problem then problemWith(row, problem) end
	end
	sendLetter()
end

local function finish(failure)
	local done = job
	done.ticker:Cancel()
	job = nil
	ClearCursor()
	if done.name and ns.mailOpen then
		ClearSendMail()
		SetSendMailShowing(SendMailFrame:IsShown())
	end
	Tracker.Snapshot()
	local text = not done.name and ("Took %d items out of the bank. Open a mailbox to send them."):format(done.sent)
		or done.sent == 0 and "Nothing was sent."
		or ("Sent %d items to %s in %d letter%s. Ready to pick up at a mailbox."):format(
			done.sent, done.name, done.letters, done.letters == 1 and "" or "s")
	if failure then text = text .. " Stopped: " .. failure .. "." end
	ns.Print(text)
	for _, problem in ipairs(done.problems) do ns.Print("Skipped " .. problem .. ".") end
	say(failure and ("Stopped: " .. failure .. ".") or text)
end

local function step()
	local ok, problem = coroutine.resume(job.thread)
	if not ok then
		local reason = type(problem) == "table" and problem.reason
		finish(reason or "an unexpected error")
		if not reason then geterrorhandler()(problem) end
	elseif coroutine.status(job.thread) == "dead" then
		finish()
	end
end

local function begin(run)
	job.letter, job.count, job.slots, job.problems, job.sent, job.letters = {}, 0, {}, {}, 0, 0
	job.thread = coroutine.create(run)
	say("Working...")
	job.ticker = C_Timer.NewTicker(STEP, step)
end

-- Bank to bags. rows: { { id =, here = } }
function Sender.Withdraw(rows)
	if job or not ns.bankOpen or #rows == 0 then return false end
	job = { rows = rows }
	begin(runWithdraw)
	return true
end

-- Bags to mail. rows: { { id =, send = } }
function Sender.Start(key, rows)
	if job or not ns.mailOpen or #rows == 0 then return false end
	assert(key ~= ns.meKey, "cannot mail yourself")
	job = { key = key, name = ns.db.chars[key].name, rows = rows }
	SetSendMailShowing(true)
	begin(runMail)
	return true
end

function Sender.Running()
	return job ~= nil
end

function Sender.Stop(reason)
	if job then job.cancel = reason or "you asked" end
end

function Sender.OnEvent(event)
	if not job then return end
	if event == "MAIL_SEND_SUCCESS" then
		job.result = "sent"
	elseif event == "MAIL_SUCCESS" then
		-- Also fires when taking mail, so it only counts once the letter is empty.
		job.result = job.result or "maybe"
	elseif event == "MAIL_FAILED" then
		job.result = "failed"
	end
end
