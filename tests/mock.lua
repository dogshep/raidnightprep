-- A small simulated WoW client: bags, bank, cursor, mail, timers.
-- It answers late, like the real one, so waiting code is really exercised.
local Mock = {}
Mock.__index = Mock

local LAG = 0.2 -- seconds before the "server" answers

-- Widgets accept any method. The few that matter keep state.
local function widget()
	local w = { shown = true, scripts = {}, attrs = {} }
	local real = {
		Show = function(s) s.shown = true if s.scripts.OnShow then s.scripts.OnShow(s) end end,
		Hide = function(s) s.shown = false if s.scripts.OnHide then s.scripts.OnHide(s) end end,
		SetShown = function(s, v) s.shown = v and true or false end,
		IsShown = function(s) return s.shown end,
		SetScript = function(s, k, f) s.scripts[k] = f end,
		HookScript = function(s, k, f) local old = s.scripts[k] s.scripts[k] = function(...) if old then old(...) end f(...) end end,
		SetText = function(s, t)
			s.text = tostring(t)
			if s.scripts.OnTextChanged then s.scripts.OnTextChanged(s) end
		end,
		GetText = function(s) return s.text or "" end,
		SetChecked = function(s, v) s.checked = v end,
		GetChecked = function(s) return s.checked end,
		SetEnabled = function(s, v) s.enabled = v end,
		SetAttribute = function(s, k, v) s.attrs[k] = v end,
		HasFocus = function(s) return Mock.focus == s end,
		SetFocus = function(s)
			if Mock.focus == s then return end
			if Mock.focus then Mock.focus:ClearFocus() end
			Mock.focus = s
			if s.scripts.OnEditFocusGained then s.scripts.OnEditFocusGained(s) end
		end,
		ClearFocus = function(s)
			if Mock.focus ~= s then return end
			Mock.focus = nil
			if s.scripts.OnEditFocusLost then s.scripts.OnEditFocusLost(s) end
		end,
		IsMouseOver = function(s) return Mock.over ~= nil and Mock.over[s] or false end,
		GetHeight = function() return 300 end,
		GetTop = function() return 1000 end,
		GetBottom = function() return 700 end,
		GetVerticalScroll = function() return 0 end,
		GetEffectiveScale = function() return 2 end,
		GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end,
	}
	return setmetatable(w, { __index = function(_, k)
		if real[k] then return real[k] end
		if k == "HasStickyFocus" then return nil end
		if type(k) == "string" and k:match("^%u") then
			if k:match("^Create") then return function() return widget() end end
			return function() end
		end
	end })
end

-- A menu that only remembers what was put in it.
local menu
function menu()
	local root = { items = {}, titles = {} }
	function root:CreateTitle(text) table.insert(self.titles, text) end
	function root:CreateCheckbox(text, isSelected, setSelected, data)
		table.insert(self.items, { text = text, on = function() return isSelected(data) end, click = function() setSelected(data) end })
	end
	root.CreateRadio = root.CreateCheckbox
	function root:SetScrollMode() end
	function root:CreateButton(text, click)
		local sub = menu()
		sub.click = click
		sub.text = text
		table.insert(self.items, sub)
		return sub
	end
	function root:find(text) for _, item in ipairs(self.items) do if item.text == text then return item end end end
	return root
end
local function opts_class(m) return m.class or "WARRIOR" end

function Mock.new(opts)
	local m = setmetatable({
		time = 1000, timers = {}, guid = opts.guid, first = opts.first, surname = opts.surname, class = opts.class, points = opts.points, trees = opts.trees,
		bags = {}, bank = opts.bank or {}, size = opts.size or { [0] = 16, 16, 16, 16, 16, 0 },
		money = 100000, out = {}, sentTo = opts.world or {}, inbox = {},
		bound = { [8410] = true }, frames = {}, letters = 0, lag = LAG,
	}, Mock)
	for bag = 0, 14 do m.bags[bag] = {} end
	Mock.now, Mock.focus = m, nil
	return m
end

function Mock:put(bag, slot, id, count) self.bags[bag][slot] = { id = id, count = count } end

function Mock:total(id)
	local n = 0
	for bag = 0, 5 do for _, s in pairs(self.bags[bag]) do if s.id == id then n = n + s.count end end end
	return n
end

function Mock:after(delay, fn) table.insert(self.timers, { at = self.time + delay, fn = fn }) end

function Mock:fire(event, ...)
	for _, f in ipairs(self.frames) do
		if f.events and f.events[event] then f.scripts.OnEvent(f, event, ...) end
	end
end

-- Let time pass.
function Mock:run(seconds)
	local stop = self.time + seconds
	while self.time < stop do
		self.time = self.time + 0.05
		local due = {}
		for i = #self.timers, 1, -1 do
			if self.timers[i].at <= self.time then table.insert(due, 1, table.remove(self.timers, i)) end
		end
		for _, t in ipairs(due) do t.fn() end
	end
end

-- Take one attachment set out of the mailbox, as Open All would.
function Mock:takeAll()
	for _, letter in ipairs(self.inbox) do
		for id, n in pairs(letter.items) do
			for bag = 0, 4 do
				local placed
				for slot = 1, self.size[bag] do
					if not self.bags[bag][slot] then self:put(bag, slot, id, n) placed = true break end
				end
				if placed then break end
			end
		end
	end
	self.inbox = {}
	self:fire("BAG_UPDATE_DELAYED")
	self:fire("MAIL_INBOX_UPDATE")
end

function Mock:install(db)
	local m = self
	local G = _G
	RaidNightPrepDB = db
	G.time = function() return 1800000000 + math.floor(m.time) end
	G.GetTime = function() return m.time end
	G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
	G.print = function(s) table.insert(m.out, s) end
	G.UISpecialFrames, G.SlashCmdList = {}, {}
	local tip = widget()
	function tip:SetOwner(owner) self.owner, self.item = owner, nil end
	function tip:IsOwned(owner) return self.owner == owner end
	function tip:SetItemByID(id) self.item = id end
	function tip:Hide() self.owner, self.item = nil, nil end
	G.GameTooltip, G.GameTooltip_Hide = tip, function() tip:Hide() end
	G.UIParent, G.SendMailFrame = widget(), widget()
	SendMailFrame.shown = false
	G.CreateFrame = function()
		local f = widget()
		f.Instructions = widget()
		f.RegisterEvent = function(s, e) s.events = s.events or {} s.events[e] = true end
		f.RegisterUnitEvent = f.RegisterEvent
		table.insert(m.frames, f)
		return f
	end
	G.C_Timer = {
		After = function(d, fn) m:after(d, fn) end,
		NewTicker = function(d, fn)
			local t = { Cancel = function(s) s.dead = true end }
			local function tick() if not t.dead then fn() if not t.dead then m:after(d, tick) end end end
			m:after(d, tick)
			return t
		end,
	}
	G.geterrorhandler = function() return function(e) error(e, 0) end end
	G.NUM_BAG_SLOTS = 4
	G.Enum = { AuctionHouseSortOrder = { Price = 0, Buyout = 4 }, AuctionHouseError = { NotEnoughMoney = 0, BidOwn = 3, ItemNotFound = 4, DatabaseError = 10, ItemNotAvailable = 25 }, BagIndex = { CharacterBankTab_1 = 6, CharacterBankTab_9 = 14 }, GameRule = { HardcoreRuleset = 10, PvPRuleset = 213, RPRuleset = 214 } }
	G.Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
	G.C_GameRules = { IsGameRuleActive = function() return false end }
	G.UnitNameUnmodified = function() return m.first, m.surname end
	G.UnitClass = function() return "Warrior", opts_class(m), 1 end
	G.LOCALIZED_CLASS_NAMES_MALE = { DRUID = "Druid", WARRIOR = "Warrior" }
	G.MenuUtil = { CreateContextMenu = function(owner, build) m.menu = menu() build(owner, m.menu) end }
	G.C_ClassTalents = { GetActiveConfigID = function() return 77 end }
	G.C_SpecializationInfo = { GetActiveSpecGroup = function() return 1 end, GetCombatConfigIDForSpecGroup = function() return 77 end }
	-- As seen in the real client: ids fall in tree order, a tree without points is left out.
	G.C_Traits = {
		GetConfigInfo = function(id) if id == 77 and m.points then return { treeIDs = { 5 } } end end,
		GetGroupDisplayInfoByTreeID = function()
			local out = {}
			for i = 3, 1, -1 do out[#out + 1] = { groupID = 100 - i, orderIndex = i - 1, displayName = m.trees and m.trees[i] or "?" } end
			return out
		end,
		GetGroupCurrencyInfo = function()
			local out = {}
			for i, n in ipairs(m.points) do
				if n > 0 then out[#out + 1] = { traitNodeGroupID = 100 - i, currencyInfos = { { spent = n } } } end
			end
			return out
		end,
	}
	G.UnitGUID = function() return m.guid end
	G.UnitFactionGroup = function() return "Horde", "Horde" end
	G.GetBuildInfo = function() return "1.60.1", "71619", "", 16001 end
	G.NUM_TOTAL_EQUIPPED_BAG_SLOTS, G.ATTACHMENTS_MAX_SEND, G.ATTACHMENTS_MAX_RECEIVE = 5, 12, 16

	-- Bags and cursor
	local cursor
	local function unlock() if cursor and cursor.from then cursor.from.locked = nil end cursor = nil end
	G.ClearCursor = unlock
	G.CursorHasItem = function() return cursor ~= nil end
	G.GetCursorPosition = function() return 0, m.mouseY or 0 end
	G.GetCursorInfo = function() if m.drag then return "item", m.drag end end
	G.C_Container = {
		GetContainerNumSlots = function(bag) return m.size[bag] or 0 end,
		GetContainerNumFreeSlots = function(bag)
			local used = 0
			for _ in pairs(m.bags[bag]) do used = used + 1 end
			return (m.size[bag] or 0) - used, 0
		end,
		GetContainerItemInfo = function(bag, slot)
			local s = m.bags[bag] and m.bags[bag][slot]
			if bag >= 6 and not m.atBank then return nil end
			return s and { itemID = s.id, stackCount = s.count, isLocked = s.locked or false, isBound = m.bound[s.id] or false } or nil
		end,
		SplitContainerItem = function(bag, slot, n)
			local s = m.bags[bag][slot]
			if s.locked or n >= s.count then return end
			s.locked = true
			cursor = { from = s, id = s.id, count = n, split = true }
		end,
		PickupContainerItem = function(bag, slot)
			local s = m.bags[bag][slot]
			if cursor and not s then
				local c = cursor
				cursor = nil
				m:after(m.lag, function()
					c.from.count, c.from.locked = c.from.count - c.count, nil
					if not c.split then m.bags[c.bag][c.slot] = nil end
					m:put(bag, slot, c.id, c.count)
					m:fire("BAG_UPDATE_DELAYED")
				end)
			elseif s and not s.locked and not cursor then
				s.locked = true
				cursor = { from = s, id = s.id, count = s.count, bag = bag, slot = slot }
			end
		end,
	}
	G.C_Item = {
		GetItemCount = function(id, bank)
			local n = m:total(id)
			if bank then
				n = n + (m.bank[id] or 0)
				for tab = 6, 14 do for _, s in pairs(m.bags[tab]) do if s.id == id then n = n + s.count end end end
			end
			return n
		end,
		GetItemInfo = function(id) if m.bop and m.bop[id] then return "", "", 1, 1, 1, "", "", 1, "", 1, 1, 1, 1, 1 end end,
		GetItemNameByID = function(id) return Mock.names and Mock.names[id] end,
		GetItemIconByID = function() return 1 end, DoesItemExistByID = function(id) return id ~= 999999 end, RequestLoadItemDataByID = function() end,
	}

	-- Mail
	local slots = {}
	G.HasSendMailItem = function(i) return slots[i] ~= nil end
	G.GetSendMailItem = function(i) local s = slots[i] if s then return "x", s.id, 1, s.count end end
	G.ClickSendMailItemButton = function()
		if not cursor or m.refuseAttach == cursor.id then return end
		if m.bound[cursor.id] then return end
		for i = 1, 12 do if not slots[i] then slots[i] = cursor break end end
		cursor = nil
	end
	G.ClearSendMail = function() for i, s in pairs(slots) do s.from.locked = nil slots[i] = nil end end
	m.slip = function(id, n) for i = 1, 12 do if not slots[i] then slots[i] = { id = id, count = n, from = {} } return end end end
	G.GetSendMailPrice = function() local n = 0 for _ in pairs(slots) do n = n + 1 end return 30 * n end
	G.GetMoney = function() return m.money end
	G.SetSendMailMoney, G.SetSendMailCOD, G.SetSendMailShowing = function() end, function() end, function() end
	G.SendMail = function(name, subject)
		local going, items = slots, {}
		m:after(m.lag, function()
			if m.refuseMail then m:fire("MAIL_FAILED") return end
			slots = {}
			for _, s in pairs(going) do
				items[s.id] = (items[s.id] or 0) + s.count
				if s.bag then m.bags[s.bag][s.slot] = nil end
			end
			m.letters, m.money = m.letters + 1, m.money - 30
			table.insert(m.sentTo, { to = name, subject = subject, items = items })
			m:fire("MAIL_SUCCESS")
			m:fire("MAIL_SEND_SUCCESS")
			m:after(m.lag, function() m:fire("BAG_UPDATE_DELAYED") end)
		end)
	end
	G.GetInboxNumItems = function() return #m.inbox, m.inboxTotal or #m.inbox end
	G.GetInboxHeaderInfo = function(i)
		local l = m.inbox[i]
		return nil, nil, "x", l.subject, 0, 0, 30, 1, false, l.returned or false
	end
	G.GetInboxItem = function(i, a)
		local n = 0
		for id, count in pairs(m.inbox[i].items) do n = n + 1 if n == a then return "x", id, 1, count end end
	end

	-- Auction house. m.market: itemID -> { { price, count, mine }, ... }
	m.market, m.searches, m.spent, m.asks = m.market or {}, 0, 0, 0
	-- m.singles: itemID -> { { auctionID =, buyoutAmount =, quantity =, containsOwnerItem = }, ... }
	m.singles, m.bids = m.singles or {}, 0
	local function answer(event, ...)
		local args = { ... }
		m:after(m.lag, function() m:fire(event, unpack(args)) end)
	end
	local function total(id, count)
		local sum, left = 0, count
		for _, t in ipairs(m.market[id] or {}) do
			local n = math.min(left, t[2] - (t[3] or 0))
			sum, left = sum + n * t[1], left - n
		end
		return left == 0 and sum or nil
	end
	local quote
	G.GetMoneyString = function(n) return n .. "c" end
	G.C_AuctionHouse = {
		MakeItemKey = function(id) return { itemID = id } end,
		GetItemKeyInfo = function(key) return { isCommodity = not m.singles[key.itemID] } end,
		IsThrottledMessageSystemReady = function() return not m.throttled end,
		SendSearchQuery = function(key)
			m.searches = m.searches + 1
			if m.ahSilent then return end
			if m.singles[key.itemID] then answer("ITEM_SEARCH_RESULTS_UPDATED", key) return end
			if not m.market[key.itemID] then answer("COMMODITY_SEARCH_RESULTS_RECEIVED") return end
			answer("COMMODITY_SEARCH_RESULTS_UPDATED", key.itemID)
		end,
		SendSellSearchQuery = function(key) G.C_AuctionHouse.SendSearchQuery(key) end,
		GetNumItemSearchResults = function(key) return #m.singles[key.itemID] end,
		GetItemSearchResultInfo = function(key, i) return m.singles[key.itemID][i] end,
		HasFullItemSearchResults = function() return true end,
		PlaceBid = function(auction, price)
			m.bids = m.bids + 1
			m:after(m.lag, function()
				for id, list in pairs(m.singles) do
					for i, a in ipairs(list) do
						if a.auctionID == auction and a.buyoutAmount == price then
							table.remove(list, i)
							m.money, m.spent = m.money - price, m.spent + price
							table.insert(m.inbox, { subject = "Auction won", items = { [id] = 1 } })
							if not m.ahMute then m:fire("AUCTION_HOUSE_PURCHASE_COMPLETED", auction) end
							return
						end
					end
				end
				m:fire("AUCTION_HOUSE_SHOW_ERROR", 4)
			end)
		end,
		GetNumCommoditySearchResults = function(id) return #(m.market[id] or {}) end,
		HasFullCommoditySearchResults = function() return true end,
		RequestMoreCommoditySearchResults = function() error("already full") end,
		GetCommoditySearchResultInfo = function(id, i)
			local t = m.market[id][i]
			return { unitPrice = t[1], quantity = t[2], numOwnerItems = t[3] or 0 }
		end,
		StartCommoditiesPurchase = function(id, count)
			m.asks = m.asks + 1
			m:after(m.lag, function()
				local sum = total(id, count)
				if not sum then m:fire("COMMODITY_PRICE_UNAVAILABLE") return end
				quote = { id = id, count = count, total = sum, till = m.time + 30 }
				m:fire("COMMODITY_PRICE_UPDATED", sum / count, sum)
			end)
		end,
		GetQuoteDurationRemaining = function() return quote and math.max(0, quote.till - m.time) or 0 end,
		CancelCommoditiesPurchase = function() quote = nil end,
		ConfirmCommoditiesPurchase = function(id, count)
			assert(quote and quote.id == id and quote.count == count, "confirmed something else than the quote")
			local q = quote
			quote = nil
			m:after(m.lag, function()
				if m.ahFails then m:fire("COMMODITY_PURCHASE_FAILED") return end
				m.money, m.spent = m.money - q.total, m.spent + q.total
				table.insert(m.inbox, { subject = "Auction won", items = { [id] = count } })
				if not m.ahMute then m:fire("COMMODITY_PURCHASE_SUCCEEDED") end
			end)
		end,
	}

	-- Load the add-on in TOC order.
	local ns = {}
	for line in io.lines("RaidNightPrep/RaidNightPrep.toc") do
		local file = line:match("^(%S+%.lua)")
		if file then assert(loadfile("RaidNightPrep/" .. file))("RaidNightPrep", ns) end
	end
	self.ns = ns
	self:fire("PLAYER_LOGIN")
	self:run(0.5)
	return ns
end

function Mock:mailbox(open)
	self:fire(open and "MAIL_SHOW" or "MAIL_CLOSED")
	if open then self:fire("MAIL_INBOX_UPDATE") end
end

function Mock:atBanker(open)
	self.atBank = open
	self:fire(open and "BANKFRAME_OPENED" or "BANKFRAME_CLOSED")
end

function Mock:auction(open)
	self:fire(open and "AUCTION_HOUSE_SHOW" or "AUCTION_HOUSE_CLOSED")
end

-- A click as the client does it: mouse down takes the focus away first, unless the box
-- holds on to it, and a button that is gone by then gets no click.
-- `inside` are the frames under the mouse.
function Mock:click(button, ...)
	Mock.over = {}
	for _, f in ipairs({ button, ... }) do Mock.over[f] = true end
	local box = Mock.focus
	if box and not (box.HasStickyFocus and box:HasStickyFocus()) then box:ClearFocus() end
	Mock.over = nil
	for _, f in ipairs({ button, ... }) do
		if not f:IsShown() then return end
	end
	button.scripts.OnClick(button)
end

return Mock
