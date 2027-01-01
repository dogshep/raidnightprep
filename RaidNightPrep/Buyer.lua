local _, ns = ...
local Core, Tracker = ns.Core, ns.Tracker

-- Buys at the auction house. It looks up prices one item at a time. A purchase takes two
-- clicks: the first asks the game for the final price, the second accepts it. Nothing is
-- ever bought without that second click.
--
-- Most items are commodities: sold by the piece, any number at once. The others are single
-- auctions, bought one by one. For those the final price is the buyout found by a fresh look.
local Buyer = { note = "" }
ns.Buyer = Buyer

local STEP, ANSWER = 0.1, 10 -- seconds between looks, and to wait for an answer
local SORTS = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
local SINGLE_SORTS = { { sortOrder = Enum.AuctionHouseSortOrder.Buyout, reverseSort = false } }
local HOLD = 60 -- seconds a single auction is offered before it needs a fresh look

-- itemID -> { tiers = { { price =, count =, auction = } }, single =, problem = text }. Forgotten when the
-- auction house closes.
local offers = {}
local unsure = {} -- items with a purchase that got no answer: not offered again this visit
local search -- the running price check: { ids =, at =, asked =, deadline = }. With
-- `buy` it is the fresh look at a single auction, and a purchase follows
local order -- the running purchase: { id =, count =, expected =, total =, state =, deadline = }
local settling -- until when a dropped question may still be answered, or nil
local ticker

local function say(text)
	Buyer.note = text
	ns.Changed()
end

function Buyer.State()
	return order and order.state or search and (search.buy and "quoting" or "checking") or settling and "settling" or nil
end

function Buyer.Order() return order end
function Buyer.Offer(id) return offers[id] end
function Buyer.Unsure(id) return unsure[id] or false end
function Buyer.Progress() return search.at, #search.ids end

-- Prices ----------------------------------------------------------------------------

local function endSearch()
	search = nil
	local problems = 0
	for _, offer in pairs(offers) do if offer.problem then problems = problems + 1 end end
	say(problems > 0 and "Some items could not be priced. The list says why." or "")
end

local offerSingle

local function priced(offer)
	offers[search.ids[search.at]] = offer
	if search.buy then
		local buy = search.buy
		search = nil
		return offerSingle(buy)
	end
	search.at, search.asked, search.deadline, search.plain = search.at + 1, nil, nil, nil
	if search.at > #search.ids then endSearch() else ns.Changed() end
end

local function readResults(id)
	local tiers, total = {}, 0
	for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(id) do
		local result = C_AuctionHouse.GetCommoditySearchResultInfo(id, i)
		local count = result and result.quantity - result.numOwnerItems or 0 -- not my own
		if count > 0 then
			tiers[#tiers + 1] = { price = result.unitPrice, count = count }
			total = total + count
		end
	end
	if total < search.need[id] and not C_AuctionHouse.HasFullCommoditySearchResults(id) then
		search.deadline = GetTime() + ANSWER
		C_AuctionHouse.RequestMoreCommoditySearchResults(id)
		return
	end
	-- With `more`, a larger number than `need` takes a new look.
	priced({ tiers = tiers, need = search.need[id], more = not C_AuctionHouse.HasFullCommoditySearchResults(id) })
end

local function readSingles(id, key)
	local tiers, total = {}, 0
	for i = 1, C_AuctionHouse.GetNumItemSearchResults(key) do
		local result = C_AuctionHouse.GetItemSearchResultInfo(key, i)
		local price = result and result.buyoutAmount or 0 -- 0 when it only takes bids
		if price > 0 and not result.containsOwnerItem and not result.containsAccountItem then
			tiers[#tiers + 1] = { price = price, count = result.quantity, auction = result.auctionID }
			total = total + result.quantity
		end
	end
	local full = C_AuctionHouse.HasFullItemSearchResults(key)
	if total < search.need[id] and not full then
		search.deadline = GetTime() + ANSWER
		C_AuctionHouse.RequestMoreItemSearchResults(key)
		return
	end
	if total == 0 and not search.plain then -- ask once more, the other way
		search.plain, search.asked, search.deadline = true, nil, nil
		return
	end
	table.sort(tiers, function(a, b)
		if a.price ~= b.price then return a.price < b.price end
		return a.auction < b.auction
	end)
	priced({ tiers = tiers, single = true, need = search.need[id], more = not full })
end

local function searchStep()
	local id, now = search.ids[search.at], GetTime()
	search.deadline = search.deadline or now + ANSWER
	if now > search.deadline then
		if search.received then return readResults(id) end
		return priced({ tiers = {}, problem = "no answer" })
	end
	if search.asked then return end
	local key = C_AuctionHouse.MakeItemKey(id)
	local info = C_AuctionHouse.GetItemKeyInfo(key) -- nil until the game has loaded it
	if not info then return end
	if not C_AuctionHouse.IsThrottledMessageSystemReady() then return end
	search.asked, search.received, search.deadline = true, false, now + ANSWER
	if info.isCommodity then
		C_AuctionHouse.SendSearchQuery(key, SORTS, false)
	elseif search.plain then
		C_AuctionHouse.SendSearchQuery(key, SINGLE_SORTS, false)
	else -- finds the item whatever its item level
		C_AuctionHouse.SendSellSearchQuery(key, SINGLE_SORTS, false)
	end
end

-- Purchases -------------------------------------------------------------------------

local function endOrder(text, answered)
	local quote = order.state ~= "buying" and not order.auction
	-- The game's answer does not say which item it is about. Asking about the next one
	-- waits for it, so that one never gets the price of this one.
	if order.state == "quoting" and not answered then settling = GetTime() + 3 end
	order = nil
	if quote then C_AuctionHouse.CancelCommoditiesPurchase() end
	say(text)
end

local function orderStep()
	if order.state == "quoted" and order.auction then
		if GetTime() > order.deadline then endOrder("That took a while. Click to look at the price again.") end
	elseif order.state == "quoted" then
		if C_AuctionHouse.GetQuoteDurationRemaining() <= 0 then
			endOrder("The price was only held for a moment. Click to ask again.")
		end
	elseif GetTime() > order.deadline then
		if order.state == "quoting" then
			offers[order.id] = nil
			endOrder("The auction house gave no price. Try again.")
		else
			unsure[order.id] = true
			local text = ("No answer about %s. It may have been bought: look in your mail."):format(ns.ItemName(order.id))
			ns.Print(text)
			endOrder(text)
		end
	end
end

local function step()
	if order then orderStep() elseif search then searchStep() end
	if settling and GetTime() > settling then
		settling = nil
		ns.Changed()
	end
	if ticker and not order and not search and not settling then
		ticker:Cancel()
		ticker = nil
	end
end

local function start()
	ticker = ticker or C_Timer.NewTicker(STEP, step)
	ns.Changed()
end

-- rows: { { id =, buy = } }
function Buyer.Check(rows)
	if not ns.auctionOpen or Buyer.State() or #rows == 0 then return end
	search = { ids = {}, need = {}, at = 1 }
	for i, row in ipairs(rows) do
		search.ids[i], search.need[row.id] = row.id, row.buy
	end
	Buyer.note = ""
	start()
end

-- buy: { id =, wanted =, once =, expected = the price of one, as last shown }
local function lookAtSingle(buy)
	search = { ids = { buy.id }, need = { [buy.id] = buy.wanted }, at = 1, buy = buy }
	start()
end

-- First click. The game answers with the final price. `wanted` is what the checklist asks
-- for, which can be more than the `count` that is for sale. With `once`, a single auction is
-- not followed by the next one, because an alternative may be cheaper by then.
function Buyer.Ask(id, count, wanted, once)
	if not ns.auctionOpen or Buyer.State() or count < 1 then return end
	if offers[id].single then
		Buyer.note = ""
		return lookAtSingle({ id = id, wanted = wanted, once = once, expected = offers[id].tiers[1].price })
	end
	local _, total = Core.Cost(offers[id].tiers, count)
	order = { id = id, count = count, wanted = wanted, expected = total, state = "quoting", deadline = GetTime() + ANSWER }
	Buyer.note = ""
	C_AuctionHouse.StartCommoditiesPurchase(id, count)
	start()
end

-- Second click. Spends the gold.
function Buyer.Confirm()
	if not order or order.state ~= "quoted" or GetTime() < order.readyAt then return end
	if order.total > GetMoney() then return end
	order.state, order.deadline = "buying", GetTime() + ANSWER
	if order.auction then
		C_AuctionHouse.PlaceBid(order.auction, order.total)
	else
		C_AuctionHouse.ConfirmCommoditiesPurchase(order.id, order.count)
	end
	ns.Changed()
end

-- Drops a price check or a price. A purchase that was confirmed cannot be called back.
function Buyer.Stop()
	if search then
		search = nil
		say("Stopped.")
	end
	if order and order.state ~= "buying" then endOrder("") end
end

-- The checklist changed. `wanted` is itemID -> number, for the ticked items that have to be
-- bought. A purchase that no longer fits it is dropped, unless it was already confirmed.
function Buyer.Review(wanted)
	if order and order.state ~= "buying" and wanted[order.id] ~= order.wanted then
		endOrder(("Cancelled buying %s, because the list changed."):format(ns.ItemName(order.id)))
	end
	if search and search.buy and wanted[search.buy.id] ~= search.buy.wanted then
		local id = search.buy.id
		search = nil
		say(("Cancelled buying %s, because the list changed."):format(ns.ItemName(id)))
	end
	if search then
		for i = #search.ids, search.at, -1 do
			local id = search.ids[i]
			if not wanted[id] then
				table.remove(search.ids, i)
				if i == search.at then search.asked, search.received, search.deadline, search.plain = nil, nil, nil, nil end
			else
				search.need[id] = wanted[id]
			end
		end
		if search.at > #search.ids then endSearch() end
	end
end

function Buyer.Opened()
	ns.auctionOpen = true
	offers, unsure, Buyer.note = {}, {}, ""
end

function Buyer.Closed()
	ns.auctionOpen = false
	Buyer.Stop()
	offers, Buyer.note = {}, ""
end

local function quoted(total)
	-- A price that changes under the mouse is not accepted by a click already on its way.
	if order.total ~= total then order.readyAt = GetTime() + 0.5 end
	order.total, order.state = total, "quoted"
	local text = "Click again to buy, or untick it to skip it."
	if order.auction and order.wanted > 1 then
		text = ("Sold one at a time, %d to go. "):format(order.wanted) .. text
	end
	if total > order.expected then
		text = ("The price went up from %s. "):format(GetMoneyString(order.expected)) .. text
	elseif not order.auction then
		local tiers = offers[order.id] and offers[order.id].tiers or {}
		local _, _, last = Core.Cost(tiers, order.count)
		if last and last >= tiers[1].price * 1.5 then
			text = ("Careful: from %s to %s each. "):format(GetMoneyString(tiers[1].price), GetMoneyString(last)) .. text
		end
	end
	say(text)
end

-- The fresh look is done: put the cheapest one up for the second click.
function offerSingle(buy)
	local best = offers[buy.id].tiers[1]
	if not best then return say(ns.ItemName(buy.id) .. " is not for sale any more.") end
	order = { id = buy.id, count = 1, wanted = buy.wanted, once = buy.once, expected = buy.expected, auction = best.auction,
		deadline = GetTime() + HOLD }
	quoted(best.price)
end

local function bought()
	local done = order
	Tracker.Bought(done.id, done.count)
	offers[done.id] = nil
	local text = ("Bought %d %s for %s. Pick it up at a mailbox."):format(done.count, ns.ItemName(done.id), GetMoneyString(done.total))
	ns.Print(text)
	endOrder(text)
	if done.auction and done.wanted > 1 and not done.once and ns.auctionOpen then
		lookAtSingle({ id = done.id, wanted = done.wanted - 1, expected = done.total })
	end
end

-- Errors that mean a single auction was certainly not bought.
local function refused(problem)
	local errors = Enum.AuctionHouseError
	return problem == errors.ItemNotFound or problem == errors.ItemNotAvailable
		or problem == errors.NotEnoughMoney or problem == errors.BidOwn
end

local FASTER = "That did not go through, somebody may have been faster. Check the price again."

function Buyer.OnEvent(event, a, b)
	if event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "COMMODITY_SEARCH_RESULTS_ADDED" then
		if search and search.asked and a == search.ids[search.at] then readResults(a) end
	elseif event == "ITEM_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_ADDED" then
		if search and search.asked and a.itemID == search.ids[search.at] then readSingles(a.itemID, a) end
	elseif event == "COMMODITY_SEARCH_RESULTS_RECEIVED" then
		-- Names no item. It only matters when nothing is for sale and no other event comes.
		if search and search.asked and not search.received then
			search.received, search.deadline = true, GetTime() + 1
		end
	elseif not order then
		if settling and (event == "COMMODITY_PRICE_UPDATED" or event == "COMMODITY_PRICE_UNAVAILABLE") then
			settling = nil
			C_AuctionHouse.CancelCommoditiesPurchase()
			ns.Changed()
		end
	elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
		if order.state == "buying" and order.auction == a then bought() end
	elseif order.auction and event ~= "AUCTION_HOUSE_SHOW_ERROR" then
		return -- the rest is about commodities
	elseif event == "COMMODITY_PRICE_UPDATED" then
		if order.state ~= "buying" then quoted(b) end
	elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
		if order.state == "buying" then bought() end
	elseif event == "COMMODITY_PURCHASE_FAILED" or event == "COMMODITY_PRICE_UNAVAILABLE" then
		offers[order.id] = nil
		endOrder(FASTER, true)
	elseif event == "AUCTION_HOUSE_SHOW_ERROR" then
		-- Could be about something else, so a confirmed purchase gets a moment to answer.
		if order.auction and order.state == "buying" and refused(a) then
			offers[order.id] = nil
			endOrder(FASTER)
		elseif order.state == "buying" then
			order.deadline = math.min(order.deadline, GetTime() + 2)
		elseif not order.auction then
			offers[order.id] = nil
			endOrder("The auction house refused. Check the price again.", true)
		end
	end
end
