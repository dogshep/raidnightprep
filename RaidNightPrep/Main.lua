local addonName, ns = ...
local Core, Tracker, Sender, Buyer, UI = ns.Core, ns.Tracker, ns.Sender, ns.Buyer, ns.UI

function ns.Print(text)
	print("|cff69b4ffRaid Night Prep:|r " .. text)
end

-- Something the window shows may have changed.
function ns.Changed()
	UI.Refresh()
end

function RaidNightPrep_Toggle()
	if ns.db then UI.Toggle() end
end

-- Events ----------------------------------------------------------------------------

local events = CreateFrame("Frame")
local on = {}

function on.PLAYER_LOGIN()
	Tracker.Load()
	Tracker.Snapshot()
	for event in pairs(on) do events:RegisterEvent(event) end
end

function on.BAG_UPDATE_DELAYED()
	Tracker.Snapshot()
	ns.Changed()
end

function on.BANKFRAME_OPENED()
	Tracker.SetBankOpen(true)
	UI.OnArrive("here")
end

function on.BANKFRAME_CLOSED()
	if not ns.bankOpen then return end -- can fire twice
	Tracker.SetBankOpen(false)
	Sender.Stop("the bank closed")
	UI.OnLeave()
end

function on.MAIL_SHOW()
	ns.mailOpen = true
	Tracker.MailOpened()
	Tracker.Snapshot()
	UI.OnArrive("send")
end

function on.MAIL_CLOSED()
	if not ns.mailOpen then return end -- can fire twice
	ns.mailOpen = false
	Sender.Stop("the mailbox closed")
	UI.OnLeave()
end

function on.MAIL_INBOX_UPDATE()
	if not ns.mailOpen then return end
	Tracker.ScanInbox()
	ns.Changed()
end

on.MAIL_SEND_SUCCESS = Sender.OnEvent
on.MAIL_SUCCESS = Sender.OnEvent
on.MAIL_FAILED = Sender.OnEvent

function on.AUCTION_HOUSE_SHOW()
	Buyer.Opened()
	Tracker.Snapshot()
	UI.OnArrive("buy")
end

function on.AUCTION_HOUSE_CLOSED()
	if not ns.auctionOpen then return end -- can fire twice
	Buyer.Closed()
	UI.OnLeave()
end

for _, event in ipairs({ "COMMODITY_SEARCH_RESULTS_UPDATED", "COMMODITY_SEARCH_RESULTS_ADDED",
	"COMMODITY_SEARCH_RESULTS_RECEIVED", "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE",
	"COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED", "AUCTION_HOUSE_SHOW_ERROR",
	"ITEM_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_ADDED", "AUCTION_HOUSE_PURCHASE_COMPLETED" }) do
	on[event] = Buyer.OnEvent
end

function on.PLAYER_MONEY()
	if ns.auctionOpen then ns.Changed() end
end

function on.ITEM_DATA_LOAD_RESULT() ns.Changed() end

events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, ...) on[event](event, ...) end)

-- Commands ----------------------------------------------------------------------------

local commands = {}

function commands.help()
	ns.Print("commands")
	print("  /rnp  show or hide the checklist")
	print("  /rnp check  test that everything the add-on needs is there")
	print("  /rnp status  one line per raider")
	print("  /rnp add <item link or ID> <number> [list name]  add or change an item")
	print("  /rnp back  at a mailbox, send leftovers back to your bank toon")
	print("  /rnp stop  stop sending or taking out")
	print("  /rnp clearmail  forget letters on the way to the raider shown")
	print("  /rnp forget <full name>  forget a character")
	print("  /rnp reset confirm  put the starter lists you use back as they were")
end

function commands.status()
	local keys = Tracker.Raiders()
	if #keys == 0 then ns.Print("No raider yet. Log in to your main and tick \"This character raids\".") end
	for _, key in ipairs(keys) do
		local char, ready = ns.db.chars[key], 0
		local rows = Core.Targets(ns.db.lists, char.use, Tracker.ListNames())
		for _, row in ipairs(rows) do
			if Core.Sum(Core.Held, char, row.ids) + Core.Sum(Core.InMail, char, row.ids) >= row.want then ready = ready + 1 end
		end
		ns.Print(("%s: %d of %d ready, %d letters on the way."):format(char.name, ready, #rows, #char.mail))
	end
end

local function starterNames()
	local names = {}
	for _, specs in pairs(ns.STARTERS) do
		for _, spec in ipairs(specs) do
			for _, item in ipairs(spec) do names[item[1]] = item[3] end
		end
	end
	return names
end

function commands.check()
	local bad = 0
	local function line(ok, text)
		if not ok then bad = bad + 1 end
		print((ok and "  |cff40d060ok|r  " or "  |cffff5050FAILED|r  ") .. text)
	end
	ns.Print("self-check")
	local version, build, _, interface = GetBuildInfo()
	line(interface >= 16000 and interface < 17000, ("WoW: Forever client (%s, build %s, %d)"):format(version, build, interface))
	line(ns.me.name and ns.me.name ~= "", "this character is \"" .. tostring(ns.me.name) .. "\", mail will use that name")
	line(SendMail and ClickSendMailItemButton and ClearSendMail and GetSendMailItem and SetSendMailShowing, "mail functions")
	line(MenuUtil and MenuUtil.CreateContextMenu, "menu functions")
	line(C_Container.SplitContainerItem and C_Container.PickupContainerItem, "bag functions")
	line(C_AuctionHouse and C_AuctionHouse.SendSearchQuery and C_AuctionHouse.StartCommoditiesPurchase
		and C_AuctionHouse.ConfirmCommoditiesPurchase and C_AuctionHouse.PlaceBid and GetMoneyString, "auction house functions")
	line(Enum.BagIndex and Enum.BagIndex.CharacterBankTab_1 and Enum.BagIndex.CharacterBankTab_9, "bank tabs")
	local spec = Tracker.SpecList()
	print("  spec from your talents: " .. (spec or "not clear, so you pick the list yourself"))
	local waiting, different = 0, 0
	for id, expected in pairs(starterNames()) do
		local name = C_Item.GetItemNameByID(id)
		if not name then
			C_Item.RequestLoadItemDataByID(id)
			waiting = waiting + 1
		elseif name ~= expected then
			different = different + 1
			print(("  |cffffd100look|r  item %d is \"%s\" in the game, the list calls it \"%s\""):format(id, name, expected))
		end
	end
	if waiting > 0 then
		ns.Print(waiting .. " item names are still loading. Run /rnp check again in a moment.")
	elseif different == 0 then
		line(true, "all item names match")
	end
	ns.Print(bad == 0 and "Everything needed is there." or bad .. " problem(s) found. Please report the FAILED lines.")
end

function commands.add(rest)
	local id = tonumber(rest:match("item:(%d+)") or rest:match("^(%d+)"))
	local tail = rest:gsub("|c.-|r", ""):gsub("|H.-|h.-|h", "")
	if not rest:find("item:") then tail = tail:gsub("^%d+", "") end
	local want, list = tail:match("(%d+)%s*(.-)%s*$")
	want = tonumber(want)
	local use = {}
	for _, name in ipairs(Tracker.ListNames()) do
		if list and list:lower() == name:lower() then use[name] = true end
	end
	if list == "" and Tracker.Viewed() then use = ns.db.chars[Tracker.Viewed()].use end
	if not id or not want or not next(use) then
		ns.Print("Use: /rnp add <item link or ID> <number> [" .. (table.concat(Tracker.ListNames(), ", ")) .. "]")
		return
	end
	Tracker.SetWant(id, want, use)
	ns.Print(ns.ItemName(id) .. ": target is now " .. want .. ".")
	ns.Changed()
end

function commands.back()
	if not ns.mailOpen or not ns.me.raider then
		ns.Print("Open a mailbox on the character that raids, then type /rnp back.")
		return
	end
	UI.SendBack()
end

function commands.stop() Sender.Stop() end

function commands.clearmail()
	local key = Tracker.Viewed()
	if not key then return end
	ns.db.chars[key].mail, ns.db.chars[key].waiting = {}, {}
	ns.Print("Forgot letters on the way to " .. ns.db.chars[key].name .. ".")
	ns.Changed()
end

function commands.forget(rest)
	for key, char in pairs(ns.db.chars) do
		if key ~= ns.meKey and char.name:lower() == rest:lower() then
			ns.db.chars[key] = nil
			ns.Print("Forgot " .. char.name .. ".")
			ns.Changed()
			return
		end
	end
	ns.Print("No other character is called \"" .. rest .. "\".")
end

function commands.reset(rest)
	if rest ~= "confirm" then
		ns.Print("This undoes your changes to starter lists. Lists of your own are kept. Type /rnp reset confirm.")
		return
	end
	for name in pairs(ns.db.lists) do ns.db.lists[name] = Tracker.Starter(name) or ns.db.lists[name] end
	Tracker.Snapshot()
	ns.Print("The starter lists are back as they were.")
	ns.Changed()
end

SLASH_RAIDNIGHTPREP1, SLASH_RAIDNIGHTPREP2 = "/rnp", "/raidprep"
SlashCmdList.RAIDNIGHTPREP = function(text)
	if not ns.db then return end
	local name, rest = text:match("^%s*(%S*)%s*(.-)%s*$")
	if name == "" then UI.Toggle() else (commands[name:lower()] or commands.help)(rest) end
end
