local _, ns = ...
local Core, Tracker, Sender, Buyer = ns.Core, ns.Tracker, ns.Sender, ns.Buyer

-- The checklist window.
local UI = {}
ns.UI = UI

local WIDTH, ROW, VISIBLE = 610, 22, 20
local STATUS_X = 298 -- the status column takes the rest of the row
local MATCHES = 8 -- most suggestions the add box shows
local frame
local lines = {}
local returning = false -- since when the player is choosing what goes back to the bank toon
local skip = {} -- itemID -> true when unticked, until the window closes
ns.skip = skip

local kindOf = {} -- itemID -> its entry in ns.KINDS
for _, kind in ipairs(ns.KINDS) do
	for _, id in ipairs(kind) do kindOf[id] = kind end
end

-- What a section of alternatives is called: what its items do, if that is the same.
local function sectionName(row)
	local kind = kindOf[row.id]
	for _, id in ipairs(row.ids) do
		if kindOf[id] ~= kind then return "Any of these" end
	end
	return kind and kind.name or "Any of these"
end

local function rowName(row)
	return #row.ids > 1 and sectionName(row) or ns.ItemName(row.id)
end

-- Alternatives are ticked one by one. The row is off when none is left.
local function isOff(row)
	if #row.ids == 1 then return skip[row.id] or false end
	for _, part in ipairs(row.parts) do
		if not part.soulbound and not skip[part.id] then return false end
	end
	return true
end

function ns.ItemName(id)
	local name = C_Item.GetItemNameByID(id)
	if not name then C_Item.RequestLoadItemDataByID(id) end
	return name or ns.NAMES[id] or ("Item " .. id)
end

local GREEN, BLUE, YELLOW, ORANGE, RED, GREY =
	"|cff40d060", "|cff69b4ff", "|cffffd100", "|cffff9a3c", "|cffff5050", "|cff909090"

-- What the auction house step may buy for a row: itemIDs.
local function buyable(row)
	local ids = {}
	for _, part in ipairs(row.parts) do
		if not part.soulbound and (#row.ids == 1 or not skip[part.id]) then ids[#ids + 1] = part.id end
	end
	return ids
end

-- A purchase for this row got no answer. It may have worked, so nothing more is bought for it.
local function rowUnsure(row)
	for _, id in ipairs(row.ids) do if Buyer.Unsure(id) then return true end end
	return false
end

-- The cheapest way to buy what a row needs, as far as prices are known.
local function cheapest(row)
	local offers = {}
	for _, id in ipairs(buyable(row)) do
		local offer = Buyer.Offer(id)
		if offer then offers[#offers + 1] = { id = id, tiers = offer.tiers } end
	end
	return Core.Cheapest(offers, row.buy), offers
end

-- At the auction house, for a row that has to be bought.
local function buyText(row)
	if isOff(row) then return GREY .. "Not ticked, get " .. row.buy .. " more|r" end
	local text = RED .. "Get " .. row.buy .. " more|r"
	if rowUnsure(row) then return text .. GREY .. ", look in your mail first|r" end
	local picks, offers = cheapest(row)
	if #offers < #buyable(row) then return text end
	local problem = #row.ids == 1 and Buyer.Offer(row.id).problem
	if problem then return text .. GREY .. ", " .. problem .. "|r" end
	local count, total = 0, 0
	for _, pick in ipairs(picks) do count, total = count + pick.count, total + pick.total end
	if count == 0 then return text .. GREY .. ", none for sale|r" end
	return text .. (count < row.buy and GREY .. ", only " .. count .. " for|r " or ": ") .. GetMoneyString(total)
end

local function backText(row)
	if row.back == 0 then
		if row.kept > 0 then return GREY .. "Not ticked, keep " .. row.kept .. "|r" end
		return GREY .. (row.soulbound and "Soulbound, stays here" or "Nothing to send back") .. "|r"
	end
	return skip[row.id] and GREY .. "Not ticked, keep " .. row.back .. "|r" or YELLOW .. "Send back " .. row.back .. "|r"
end

-- For one alternative in a section: where it is, or what happens with it.
local function partText(row, part)
	if returning then
		if part.kept > 0 then return GREY .. "Not ticked, keep " .. part.kept .. "|r" end
		return part.back > 0 and YELLOW .. "Send back " .. part.back .. "|r" or ""
	end
	if part.soulbound then return GREY .. "Soulbound, can't be mailed|r" end
	if ns.auctionOpen and row.buy > 0 then
		if skip[part.id] then return GREY .. "Not ticked|r" end
		local offer = Buyer.Offer(part.id)
		if Buyer.Unsure(part.id) then return GREY .. "Look in your mail first|r" end
		if not offer then return "" end
		if offer.problem then return GREY .. offer.problem .. "|r" end
		if not offer.tiers[1] then return GREY .. "None for sale|r" end
		for _, pick in ipairs((cheapest(row))) do
			if pick.id == part.id then return YELLOW .. "Buy " .. pick.count .. "|r: " .. GetMoneyString(pick.total) end
		end
		return GREY .. "From|r " .. GetMoneyString(offer.tiers[1].price) .. GREY .. " each|r"
	end
	if part.kept > 0 then return GREY .. "Not ticked, has " .. part.kept .. "|r" end
	local texts = {}
	if part.send > 0 then texts[1] = YELLOW .. "Send " .. part.send .. "|r" end
	if part.here > 0 then texts[#texts + 1] = ORANGE .. part.here .. " in this bank|r" end
	if part.mail > 0 then texts[#texts + 1] = BLUE .. part.mail .. " in the mail|r" end
	local other = part.others[1]
	if other and #texts == 0 then texts[1] = ORANGE .. other.count .. " on " .. other.name .. "|r" end
	return table.concat(texts, ", ")
end

local function statusText(row)
	if returning then return backText(row) end
	if ns.auctionOpen and row.buy > 0 then return buyText(row) end
	if row.short == 0 then
		if row.held >= row.want then return GREEN .. "Ready|r" end
		return BLUE .. row.mail .. " in the mail|r"
	end
	if row.soulbound then return GREY .. "Soulbound, can't be mailed|r" end
	if row.send > 0 then
		if skip[row.id] then return GREY .. "Not ticked, has " .. row.send .. "|r" end
		local text = YELLOW .. "Send " .. row.send .. "|r"
		if row.send < row.short then text = text .. GREY .. " of " .. row.short .. "|r" end
		if row.here > 0 then text = text .. ORANGE .. ", " .. row.here .. " in bank|r" end
		return text
	end
	if row.here > 0 and skip[row.id] then return GREY .. "Not ticked, " .. row.here .. " in bank|r" end
	if row.here > 0 then return ORANGE .. "Take " .. row.here .. " out of this bank|r" end
	if row.kept > 0 then return GREY .. "Not ticked, has " .. row.kept .. "|r" end
	if row.post > 0 then
		local text = BLUE .. row.post .. " in this mailbox|r"
		if row.need > 0 then text = text .. RED .. ", get " .. row.need .. " more|r" end
		return text
	end
	local other = row.others[1]
	if other then
		-- Amount first, so the part that matters survives a very long name.
		local text = ORANGE .. other.count .. " on " .. other.name .. "|r"
		if row.need > 0 then text = text .. RED .. ", get " .. row.need .. " more|r" end
		return text
	end
	if row.mail > 0 then return BLUE .. row.mail .. " in the mail|r" .. RED .. ", get " .. row.need .. " more|r" end
	return RED .. "Get " .. row.need .. " more|r"
end

local function rowTooltip(line)
	local row, part = line.row, line.part
	if not row then return end
	GameTooltip:SetOwner(line, "ANCHOR_RIGHT")
	local ids, others = part and { part.id } or row.ids, part and part.others or row.others
	if part or #row.ids == 1 then
		GameTooltip:SetItemByID(ids[1])
	else
		GameTooltip:SetText(sectionName(row))
		GameTooltip:AddLine("Everything in this section counts towards " .. row.want .. ".", 1, 1, 1)
	end
	local raider = ns.db.chars[Tracker.Viewed()]
	local bags, bank, mail = 0, 0, 0
	for _, id in ipairs(ids) do
		bags, bank = bags + (raider.bags[id] or 0), bank + (raider.bank[id] or 0)
		mail = mail + Core.InMail(raider, id)
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddDoubleLine(raider.name .. ", bags", bags, 1, 1, 1, 1, 1, 1)
	GameTooltip:AddDoubleLine(raider.name .. ", bank", bank, 1, 1, 1, 1, 1, 1)
	if mail > 0 then GameTooltip:AddDoubleLine("In the mail", mail, 1, 1, 1, 1, 1, 1) end
	if Tracker.Viewed() ~= ns.meKey then
		GameTooltip:AddDoubleLine("This character", Core.Sum(Core.Held, ns.me, ids), 1, 1, 1, 1, 1, 1)
	end
	for _, other in ipairs(others) do
		GameTooltip:AddDoubleLine(other.name, other.count, 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
	end
	if row.need > 0 and not part then GameTooltip:AddDoubleLine("Still to get", row.need, 1, 0.3, 0.3, 1, 0.3, 0.3) end
	GameTooltip:AddLine("Drag to move. Right-click for alternatives.", 0.6, 0.6, 0.6)
	GameTooltip:Show()
end

-- Editing the lists ------------------------------------------------------------------

local removed = {} -- itemID -> the row it was, so adding it again brings that back

-- The bottom line of the window. Moving items has the first say in it.
local function say(text)
	if not Sender.Running() then Sender.status = text end
end

-- The lists in use, and their names as text. Nil when there are none to edit.
local function inUse()
	local key = Tracker.Viewed()
	local use, names = key and ns.db.chars[key].use or {}, {}
	for _, name in ipairs(Tracker.ListNames()) do
		if use[name] then names[#names + 1] = name end
	end
	if #names == 0 then
		say(key and "Pick a list first." or "Tick \"This character raids\" on your main first.")
		return
	end
	return use, table.concat(names, " and ") .. (#names > 1 and " lists" or " list")
end

local function lineFor(id)
	for i, line in ipairs(lines) do
		for _, known in ipairs(line.row and line.row.ids or {}) do
			if known == id then return line, i end
		end
	end
end

-- Scroll to an item and put the cursor in its number.
local function editNumber(id)
	local line, i = lineFor(id)
	if not line then return end
	local view = frame.scroll:GetHeight()
	frame.scroll:UpdateScrollChildRect()
	frame.scroll:SetVerticalScroll(math.max(0, math.min((i - 1) * ROW, frame.content:GetHeight() - view)))
	line.want:SetFocus()
	line.want:HighlightText()
end

local function addItem(id)
	local use, where = inUse()
	if use then
		if lineFor(id) then
			say(ns.ItemName(id) .. " is already here. Change its number.")
		else
			local old, ids = removed[id], { id }
			local section = old and old.section and lineFor(old.section)
			Tracker.SetWant(id, old and old.want or Tracker.UsualWant(id), use)
			for _, alt in ipairs(old and old.ids or {}) do
				if alt ~= id and not lineFor(alt) then ids[#ids + 1] = alt end
			end
			if section then -- back to the alternatives it was with
				ids = { unpack(section.row.ids) }
				ids[#ids + 1] = id
				Tracker.Group(ids, section.row.want, use)
			elseif old then
				Tracker.Group(ids, old.want, use, old.pos)
			end
			say(("Added %s to the %s. Type how many you want."):format(ns.ItemName(id), where))
		end
	end
	ns.Changed()
	if use then editNumber(id) end
end

-- A number being typed counts as soon as something else is clicked.
local function finishEdit()
	for _, line in ipairs(lines) do
		if line.want:HasFocus() then line.want:ClearFocus() end
	end
end

local function removeItem(row)
	local use, where = inUse()
	if not use then return end
	removed[row.id] = row
	for _, id in ipairs(row.ids) do Tracker.SetWant(id, 0, use) end
	local what = #row.ids > 1 and ("the %s section (%d items)"):format(sectionName(row), #row.ids) or ns.ItemName(row.id)
	say(("Removed %s from the %s. Add %s again to undo."):format(what, where, #row.ids > 1 and ns.ItemName(row.id) or "it"))
	ns.Changed()
end

-- Take one alternative off the list. The others stay.
local function removePart(row, id)
	local use, where = inUse()
	if not use then return end
	Tracker.SetWant(id, 0, use)
	local rest = row.ids[1] == id and row.ids[2] or row.ids[1]
	removed[id] = { want = row.want, section = rest }
	say(("Removed %s from the %s. Add it again to undo."):format(ns.ItemName(id), where))
	ns.Changed()
end

-- Moving rows and alternatives -------------------------------------------------------

-- Put a row above the one that is at `place` now. One past the end makes it the last.
local function moveRow(id, place)
	local use, rows, from = inUse(), Tracker.Rows(), nil
	for i, row in ipairs(rows) do if row.id == id then from = i end end
	if not use or not from or place == from or place == from + 1 then return end
	local row = table.remove(rows, from)
	table.insert(rows, place > from and place - 1 or place, row)
	Tracker.SetOrder(rows, use)
	say("")
end

-- The items of `row` join the section of `into`.
local function joinRows(row, into)
	local use = inUse()
	if not use then return end
	local rows, ids = Tracker.Rows(), {}
	for _, id in ipairs(into.ids) do ids[#ids + 1] = id end
	for _, id in ipairs(row.ids) do ids[#ids + 1] = id end
	for i = #rows, 1, -1 do if rows[i].id == row.id then table.remove(rows, i) end end
	Tracker.SetOrder(rows, use) -- the other rows stay where they are
	local place
	for i, other in ipairs(rows) do if other.id == into.id then place = i end end
	Tracker.Group(ids, into.want, use, place)
	say("They share one number now. Having any of them counts.")
	ns.Changed()
end

local function splitRow(id)
	local use = inUse()
	if not use then return end
	Tracker.Ungroup(id, use)
	say(ns.ItemName(id) .. " has its own row again.")
	ns.Changed()
end

local function rowWith(id)
	for _, row in ipairs(Tracker.Rows()) do
		for _, known in ipairs(row.ids) do if known == id then return row end end
	end
end

-- Tick or untick an item in the menu of alternatives.
local function toggleAlternative(row, id)
	local use = inUse()
	if not use then return end
	local now = rowWith(id)
	if now and now.id == row.id then
		if #row.ids > 1 then removePart(row, id) end
		return
	end
	if now and #now.ids > 1 then Tracker.Ungroup(id, use) end
	joinRows(now and rowWith(id) or { id = id, ids = { id } }, row)
end

-- The menu under a right click on a row. `part` is the alternative that was clicked, if any.
-- It stays open while ticking, so it looks up the row anew each time.
local function rowMenu(row, part)
	local known = { unpack(row.ids) }
	local function live()
		for _, id in ipairs(known) do
			local now = rowWith(id)
			if now then return now end
		end
	end
	local function ticked(id)
		local now, with = live(), rowWith(id)
		return now ~= nil and with ~= nil and now.id == with.id
	end
	local function toggle(id)
		finishEdit()
		local now = live()
		if not now then return end
		toggleAlternative(now, id)
		known[#known + 1] = id
	end
	return function(_, root)
		root:SetScrollMode(500)
		local kind = kindOf[part and part.id or row.id]
		root:CreateTitle("What else will do?")
		if kind then
			for _, id in ipairs(kind) do
				if #row.ids > 1 or id ~= row.id then root:CreateCheckbox(ns.ItemName(id), ticked, toggle, id) end
			end
		end
		local others = {}
		for _, other in ipairs(Tracker.Rows()) do
			if other.id ~= row.id and not (kind and #other.ids == 1 and kindOf[other.id] == kind) then others[#others + 1] = other end
		end
		if #others > 0 then
			local join = root:CreateButton(kind and "Something else on this list" or "Pick from this list")
			join:SetScrollMode(400)
			for _, other in ipairs(others) do
				join:CreateButton(rowName(other), function()
					local now = live()
					if now then joinRows(other, now) end
				end)
			end
		end
		if part then root:CreateButton("Give " .. ns.ItemName(part.id) .. " its own row", function() splitRow(part.id) end) end
	end
end

-- How many lines a row takes: a section has one for its name and one per alternative.
local function height(row)
	return #row.ids > 1 and #row.ids + 1 or 1
end

-- Which place the mouse is nearest to, and how many lines down that is. 1 is above the first row.
local function placeUnderMouse()
	local _, y = GetCursorPosition()
	local down = (frame.content:GetTop() - y / frame.content:GetEffectiveScale()) / ROW
	local place, at, edge = 1, 0, 0
	for i, row in ipairs(Tracker.Rows()) do
		edge = edge + height(row)
		if math.abs(down - edge) < math.abs(down - at) then place, at = i + 1, edge end
	end
	return place, at
end

local function endDrag(drop)
	local marker = frame.marker
	local id = marker.id
	if not id then return end
	marker.id = nil
	marker:Hide()
	if drop and frame.scroll:IsMouseOver(ROW, -ROW) then moveRow(id, (placeUnderMouse())) end
	ns.Changed()
end

local function startDrag(line)
	if GetCursorInfo() then return end -- an item on its way to the list
	finishEdit()
	if not line.row then return end
	frame.marker.id = line.row.id
	frame.marker:Show()
	GameTooltip:Hide()
	ns.Changed()
end

-- The line that shows where a dragged row will land.
local function makeMarker()
	local marker = CreateFrame("Frame", nil, frame.content)
	marker:SetSize(WIDTH - 54, 2)
	marker:SetFrameStrata("DIALOG")
	local color = marker:CreateTexture(nil, "OVERLAY")
	color:SetAllPoints()
	color:SetColorTexture(1, 0.82, 0, 1)
	marker:SetScript("OnUpdate", function(self, elapsed)
		-- Near the edge of the window the list scrolls along.
		local scroll, _, y = frame.scroll, GetCursorPosition()
		y = y / scroll:GetEffectiveScale()
		local way = y > scroll:GetTop() - ROW / 2 and -1 or y < scroll:GetBottom() + ROW / 2 and 1 or 0
		if way ~= 0 then
			local most = math.max(0, frame.content:GetHeight() - scroll:GetHeight())
			scroll:SetVerticalScroll(math.max(0, math.min(most, scroll:GetVerticalScroll() + way * 10 * ROW * elapsed)))
		end
		self:ClearAllPoints()
		self:SetPoint("TOPLEFT", 0, 1 - select(2, placeUnderMouse()) * ROW)
	end)
	marker:Hide()
	frame.marker = marker
end

-- Add whatever item is on the cursor to the lists in use.
local function dropItem()
	finishEdit()
	local kind, id = GetCursorInfo()
	if kind ~= "item" then return end
	ClearCursor()
	addItem(id)
end

-- What the text in the add box could mean, best guess first.
local function matches(text)
	local id = tonumber(text:match("^%s*(%d+)%s*$"))
	if id then
		return C_Item.DoesItemExistByID(id) and { { id = id, name = ns.ItemName(id) } } or {}
	end
	return Core.Search(Tracker.Findable(), text, MATCHES)
end

local function matchTooltip(button)
	if not button.id then return GameTooltip:Hide() end
	GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
	GameTooltip:SetItemByID(button.id)
	GameTooltip:Show()
end

local function showMatches()
	local list, text = frame.matches, frame.add:GetText()
	local found = matches(text)
	for i, button in ipairs(list.buttons) do
		local item = found[i]
		button.id = item and item.id
		if item then
			button.icon:SetTexture(C_Item.GetItemIconByID(item.id))
			button.text:SetText(item.name)
		elseif i == 1 then
			button.icon:SetTexture(nil)
			button.text:SetText(GREY .. "Not found. Drag it here, or type its item ID.|r")
		end
		button:SetShown(item ~= nil or i == 1)
		-- Typing on can put another item under the mouse.
		if GameTooltip:IsOwned(button) then matchTooltip(button) end
	end
	list:SetHeight(math.max(1, #found) * ROW + 8)
	list:SetShown(text:find("%S") ~= nil and frame.add:HasFocus())
end

local function pick(id)
	if not id then return end
	frame.add:SetText("")
	frame.add:ClearFocus()
	frame.matches:Hide()
	addItem(id)
end

local function makeAddBox()
	local box = CreateFrame("EditBox", nil, frame, "SearchBoxTemplate")
	box:SetSize(276, 20)
	box:SetPoint("TOPRIGHT", -16, -56)
	box:SetAutoFocus(false)
	box.Instructions:SetText("Add an item: type its name")
	box:HookScript("OnEditFocusGained", showMatches)
	box:HookScript("OnEditFocusLost", function() frame.matches:Hide() end)
	-- The game takes the focus away as soon as the mouse goes down somewhere else. Without
	-- this the results would be gone before the click on one of them counts.
	function box:HasStickyFocus() return frame.matches:IsShown() and frame.matches:IsMouseOver() end
	box:HookScript("OnTextChanged", showMatches)
	box:SetScript("OnEnterPressed", function() pick(frame.matches.buttons[1].id) end)
	frame.add = box

	local list = CreateFrame("Frame", nil, frame, "TooltipBackdropTemplate")
	list:SetFrameStrata("DIALOG")
	list:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", 0, -2)
	list:SetWidth(290)
	list:EnableMouse(true)
	local back = list:CreateTexture(nil, "BACKGROUND")
	back:SetPoint("TOPLEFT", 3, -3)
	back:SetPoint("BOTTOMRIGHT", -3, 3)
	back:SetColorTexture(0.06, 0.06, 0.09, 1) -- so the rows behind it do not show through
	list.buttons = {}
	for i = 1, MATCHES do
		local button = CreateFrame("Button", nil, list)
		button:SetSize(282, ROW)
		button:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ROW)
		button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
		button.icon = button:CreateTexture(nil, "ARTWORK")
		button.icon:SetSize(18, 18)
		button.icon:SetPoint("LEFT", 4, 0)
		button.text = button:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
		button.text:SetPoint("LEFT", 28, 0)
		button.text:SetPoint("RIGHT", -4, 0)
		button.text:SetJustifyH("LEFT")
		button.text:SetWordWrap(false)
		button:SetScript("OnClick", function(self) pick(self.id) end)
		button:SetScript("OnEnter", matchTooltip)
		button:SetScript("OnLeave", GameTooltip_Hide)
		list.buttons[i] = button
	end
	list:Hide()
	frame.matches = list
end

local function makeLine(parent, index)
	local line = CreateFrame("Frame", nil, parent)
	line:SetSize(WIDTH - 50, ROW)
	line:SetPoint("TOPLEFT", 0, -(index - 1) * ROW)
	line:EnableMouse(true)
	line:SetScript("OnEnter", rowTooltip)
	line:SetScript("OnLeave", GameTooltip_Hide)
	line:SetScript("OnReceiveDrag", dropItem)
	line:SetScript("OnMouseUp", function(self, button)
		if button ~= "RightButton" or GetCursorInfo() then return dropItem() end
		finishEdit()
		if self.row then MenuUtil.CreateContextMenu(self, rowMenu(self.row, self.part)) end
	end)
	line:RegisterForDrag("LeftButton")
	line:SetScript("OnDragStart", startDrag)
	line:SetScript("OnDragStop", function() endDrag(true) end)

	line.band = line:CreateTexture(nil, "BACKGROUND") -- behind the name of a section
	line.band:SetPoint("TOPLEFT", 0, -1)
	line.band:SetPoint("BOTTOMRIGHT", 0, 1)
	line.band:SetColorTexture(1, 0.82, 0, 0.12)
	line.bar = line:CreateTexture(nil, "ARTWORK") -- ties alternatives to their section
	line.bar:SetPoint("TOPLEFT", 6, 0)
	line.bar:SetPoint("BOTTOMLEFT", 6, 0)
	line.bar:SetWidth(2)
	line.bar:SetColorTexture(1, 0.82, 0, 0.5)

	line.check = CreateFrame("CheckButton", nil, line, "UICheckButtonTemplate")
	line.check:SetSize(20, 20)
	line.check:SetPoint("LEFT", 0, 0)
	line.check:SetScript("OnClick", function(self)
		skip[line.part and line.part.id or line.row.id] = not self:GetChecked() or nil
		ns.Changed()
	end)

	line.icon = line:CreateTexture(nil, "ARTWORK")
	line.icon:SetSize(18, 18)
	line.icon:SetPoint("LEFT", 24, 0)

	line.name = line:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	line.name:SetPoint("LEFT", 48, 0)
	line.name:SetWidth(160)
	line.name:SetJustifyH("LEFT")
	line.name:SetWordWrap(false)

	line.held = line:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	line.held:SetPoint("LEFT", 208, 0)
	line.held:SetWidth(40)
	line.held:SetJustifyH("RIGHT")

	line.want = CreateFrame("EditBox", nil, line, "InputBoxTemplate")
	line.want:SetSize(32, 18)
	line.want:SetPoint("LEFT", 258, 0)
	line.want:SetAutoFocus(false)
	line.want:SetNumeric(true)
	line.want:SetMaxLetters(4)
	-- Enter or clicking elsewhere keeps the new number, Escape puts the old one back.
	-- Inside the window finishEdit does this, so rows cannot move under a click.
	function line.want:HasStickyFocus() return frame:IsMouseOver() end
	line.want:SetScript("OnEditFocusGained", function(self) self.row = line.row end)
	line.want:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	line.want:SetScript("OnEscapePressed", function(self)
		self.row = nil
		self:ClearFocus()
	end)
	line.want:SetScript("OnEditFocusLost", function(self)
		local row, want, key = self.row, tonumber(self:GetText()), Tracker.Viewed()
		self.row = nil
		if row and key and want == 0 then
			removeItem(row)
		elseif row and key and want and want ~= row.want then
			for _, id in ipairs(row.ids) do Tracker.SetWant(id, want, ns.db.chars[key].use, true) end
			say("")
			ns.Changed()
		elseif line.row then
			self:SetText(line.row.want)
		end
	end)

	line.status = line:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	line.status:SetPoint("LEFT", STATUS_X, 0)
	line.status:SetWidth(WIDTH - 50 - STATUS_X - 24)
	line.status:SetJustifyH("LEFT")
	line.status:SetWordWrap(false)

	line.remove = CreateFrame("Button", nil, line, "UIPanelCloseButtonNoScripts")
	line.remove:SetSize(16, 16)
	line.remove:SetPoint("RIGHT", -2, 0)
	line.remove:SetAlpha(0.5)
	line.remove:SetScript("OnEnter", function(self)
		self:SetAlpha(1)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(line.part and "Remove this alternative"
			or line.row and #line.row.ids > 1 and "Remove the whole section" or "Remove from the list")
		GameTooltip:Show()
	end)
	line.remove:SetScript("OnLeave", function(self)
		self:SetAlpha(0.5)
		GameTooltip:Hide()
	end)
	line.remove:SetScript("OnClick", function()
		local row, part = line.row, line.part
		if line.want:HasFocus() then line.want.row = nil end -- no use for its new number
		finishEdit()
		if part then removePart(row, part.id) else removeItem(row) end
	end)
	return line
end

-- The menu under the list button: lists the player has, then starters by class.
local function listMenu(_, root)
	local key = Tracker.Viewed()
	if not key then return end
	local raider = ns.db.chars[key]
	local function used(name) return raider.use[name] or false end
	local function toggle(name)
		finishEdit()
		Tracker.UseList(key, name, not raider.use[name])
		say("")
		ns.Changed()
	end
	local names = {}
	for _, name in ipairs(Tracker.ListNames()) do
		if Tracker.IsOwnList(name) then names[#names + 1] = name end
	end
	if #names > 0 then
		root:CreateTitle("Your lists")
		for _, name in ipairs(names) do root:CreateCheckbox(name, used, toggle, name) end
	end
	local function starters(menu, class)
		for _, spec in ipairs(ns.STARTERS[class]) do
			if not Tracker.IsOwnList(spec.name) then menu:CreateCheckbox(spec.name, used, toggle, spec.name) end
		end
	end
	root:CreateTitle("Starter lists")
	if ns.STARTERS[raider.class] then starters(root, raider.class) end
	local classes = {}
	for class in pairs(ns.STARTERS) do classes[#classes + 1] = class end
	table.sort(classes)
	for _, class in ipairs(classes) do
		if class ~= raider.class then
			starters(root:CreateButton((LOCALIZED_CLASS_NAMES_MALE or {})[class] or class), class)
		end
	end
	local empty = Tracker.EMPTY_LIST
	if not Tracker.IsOwnList(empty) then root:CreateCheckbox(empty .. " (empty)", used, toggle, empty) end
	if #names > 0 then
		local delete = root:CreateButton("Delete a list")
		for _, name in ipairs(names) do
			-- One level deeper to confirm, because a deleted list cannot be brought back.
			delete:CreateButton(name):CreateButton("Yes, delete " .. name, function()
				finishEdit()
				Tracker.DeleteList(name)
				say(("Deleted the %s list."):format(name))
				ns.Changed()
			end)
		end
	end
end

-- Which character gets the leftovers.
local function bankToonMenu(_, root)
	root:CreateTitle("Send leftovers to")
	for _, key in ipairs(Tracker.BankToons()) do
		root:CreateCheckbox(ns.db.chars[key].name, function(k) return Tracker.BankToon() == k end, function(k)
			ns.db.bankToon = k
			ns.Changed()
		end, key)
	end
end

local function setReturning(on)
	returning = on and GetTime() -- a double click must not confirm by accident
	wipe(skip)
	if on then say("Untick what you want to keep.") else say("") end
end

local function setRaider(on)
	finishEdit()
	setReturning(false)
	ns.me.raider = on
	ns.viewKey = nil
	say("")
	if on and not next(ns.me.use) then
		local name = Tracker.SpecList()
		if name then
			Tracker.UseList(ns.meKey, name, true)
			say(("Started with the %s list, from your talents. Click the list button to change it."):format(name))
		end
	end
	ns.Changed()
end

-- What one click would move: "here" is bank to bags, "send" is bags to mail. "buy" is
-- what the auction house step is about.
local function movable(rows, what)
	local out, items, unticked = {}, 0, false
	for _, row in ipairs(rows) do
		if row[what] > 0 and not isOff(row) then
			out[#out + 1] = row
			items = items + row[what]
		elseif row[what] > 0 or (row.kept > 0 and what ~= "buy") then
			unticked = true
		end
	end
	return out, items, unticked
end

-- The items behind those rows: { { id =, [as] = } }. A row can hold several.
local function itemsOf(rows, what, as)
	local out = {}
	for _, row in ipairs(rows) do
		for _, part in ipairs(row.parts) do
			if part[what] > 0 then out[#out + 1] = { id = part.id, [as] = part[what] } end
		end
	end
	return out
end

-- A purchase only stands as long as the checklist asks for it.
local function reviewPurchase(rows)
	local wanted = {}
	for _, row in ipairs((movable(rows, "buy"))) do
		for _, id in ipairs(buyable(row)) do wanted[id] = row.buy end
	end
	Buyer.Review(wanted)
end

-- The auction house step: what the button says, whether it works, and what it does.
local function buyStep(rows)
	local state = Buyer.State()
	if state == "checking" then
		return ("Checking prices, %d of %d. Click to stop"):format(Buyer.Progress()), true, Buyer.Stop
	elseif state == "quoting" then
		return "Asking for the final price...", false
	elseif state == "settling" then
		return "One moment...", false
	elseif state == "buying" then
		return "Buying...", false
	elseif state == "quoted" then
		local order = Buyer.Order()
		local what = ("%d %s for %s"):format(order.count, ns.ItemName(order.id), GetMoneyString(order.total))
		if order.total > GetMoney() then return "Not enough gold: " .. what, false end
		return "Confirm: buy " .. what, true, Buyer.Confirm
	end

	local ticked, _, unticked = movable(rows, "buy")
	local wanted = {}
	for _, row in ipairs(ticked) do -- one without an answer is not offered again this visit
		if not rowUnsure(row) then wanted[#wanted + 1] = row end
	end
	local unpriced, items, sum, best, dear = {}, {}, 0, nil, nil
	for _, row in ipairs(wanted) do
		local known = true
		for _, id in ipairs(buyable(row)) do
			local offer, item = Buyer.Offer(id), { id = id, buy = row.buy }
			items[#items + 1] = item
			if not offer or (offer.more and row.buy > offer.need) then
				unpriced[#unpriced + 1] = item
				known = false
			end
		end
		for _, pick in ipairs(known and cheapest(row) or {}) do
			sum = sum + pick.total
			local choice = { id = pick.id, count = pick.count, total = pick.total, wanted = row.buy, once = #row.ids > 1 }
			if pick.total <= GetMoney() then best = best or choice else dear = dear or choice end
		end
	end
	if #unpriced > 0 then
		return ("Check prices for %d item%s"):format(#unpriced, #unpriced == 1 and "" or "s"), true,
			function() Buyer.Check(unpriced) end
	end
	local next = best or dear
	if next then
		local text = ("%d %s for %s"):format(next.count, ns.ItemName(next.id), GetMoneyString(next.total))
		if not best then return "Not enough gold: " .. text, false end
		return "Buy " .. text, true, function() Buyer.Ask(next.id, next.count, next.wanted, next.once) end,
			("Everything ticked costs about %s. Untick what you do not want."):format(GetMoneyString(sum))
	end
	if #items > 0 then return "None for sale. Check again", true, function() Buyer.Check(items) end end
	return unticked and "Tick an item to buy it" or "Nothing to buy", false
end

local function onSend()
	finishEdit()
	if ns.auctionOpen then
		local rows = Tracker.Rows()
		reviewPurchase(rows)
		local _, _, act = buyStep(rows)
		if act then act() end
		return
	end
	if Sender.Running() then
		Sender.Stop()
		return
	end
	local rows, key = Tracker.Rows()
	if not key then return end
	if key == ns.meKey then
		if not ns.mailOpen then return end
		if not returning then
			setReturning(true)
			ns.Changed()
			return
		end
		local back, to = itemsOf((movable(rows, "back")), "back", "send"), Tracker.BankToon()
		if to and #back > 0 and GetTime() - returning > 0.5 then
			setReturning(false)
			Sender.Start(to, back)
		end
		return
	end
	if ns.bankOpen then
		Sender.Withdraw(itemsOf((movable(rows, "here")), "here", "here"))
	else
		Sender.Start(key, itemsOf((movable(rows, "send")), "send", "send"))
	end
end

local function create()
	frame = CreateFrame("Frame", "RaidNightPrepFrame", UIParent, "BasicFrameTemplateWithInset")
	frame:Hide()
	frame:SetSize(WIDTH, 150 + VISIBLE * ROW)
	local p = ns.db.point
	if p then frame:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else frame:SetPoint("CENTER", 120, 40) end
	frame:SetFrameStrata("HIGH")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local point, _, relative, x, y = self:GetPoint(1)
		ns.db.point = { point, relative, x, y }
	end)
	frame:SetScript("OnReceiveDrag", dropItem)
	frame:SetScript("OnMouseUp", dropItem)
	frame:SetScript("OnHide", function()
		endDrag(false)
		finishEdit()
		Buyer.Stop()
		setReturning(false)
	end)
	table.insert(UISpecialFrames, "RaidNightPrepFrame") -- Escape closes it

	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOP", 0, -5)
	title:SetText("Raid Night Prep")

	frame.who = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	frame.who:SetSize(270, 22)
	frame.who:SetPoint("TOPLEFT", 14, -30)
	frame.who:SetScript("OnClick", function()
		if Sender.Running() then return end
		finishEdit()
		Buyer.Stop()
		if returning then setReturning(false) else Tracker.NextRaider() end
		ns.Changed()
	end)

	frame.raider = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
	frame.raider:SetSize(24, 24)
	frame.raider:SetPoint("TOPLEFT", 300, -29)
	frame.raider:SetScript("OnClick", function(self) setRaider(self:GetChecked() and true or false) end)
	local raids = frame.raider:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	raids:SetPoint("LEFT", frame.raider, "RIGHT", 0, 0)
	raids:SetText("This character raids")

	frame.lists = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	frame.lists:SetSize(270, 22)
	frame.lists:SetPoint("TOPLEFT", 14, -55)
	frame.lists:SetScript("OnClick", function(self)
		MenuUtil.CreateContextMenu(self, returning and bankToonMenu or listMenu)
	end)

	makeAddBox()

	frame.scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
	frame.scroll:SetPoint("TOPLEFT", 14, -82)
	frame.scroll:SetPoint("BOTTOMRIGHT", -34, 66)
	frame.content = CreateFrame("Frame", nil, frame.scroll)
	frame.content:SetSize(WIDTH - 50, 1)
	frame.scroll:SetScrollChild(frame.content)
	makeMarker()

	frame.empty = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	frame.empty:SetPoint("CENTER", 0, 10)
	frame.empty:SetWidth(WIDTH - 80)

	frame.status = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	frame.status:SetPoint("BOTTOMLEFT", 16, 42)
	frame.status:SetWidth(WIDTH - 32)
	frame.status:SetJustifyH("LEFT")

	frame.send = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	frame.send:SetSize(WIDTH - 28, 26)
	frame.send:SetPoint("BOTTOM", 0, 10)
	frame.send:SetScript("OnClick", onSend)
	UI.frame = frame
end

-- Put a row in a line. With `part` the line is for that alternative of it.
local function fill(line, row, part)
	local section = #row.ids > 1 and not part
	local id = part and part.id or row.id
	line.row, line.part = row, part
	line:SetAlpha(frame.marker.id == row.id and 0.4 or 1)
	line.band:SetShown(section)
	line.bar:SetShown(part ~= nil)
	local indent = part and 16 or 0
	line.check:SetPoint("LEFT", indent, 0)
	line.icon:SetPoint("LEFT", 24 + indent, 0)
	line.icon:SetShown(not section)
	line.icon:SetTexture(not section and C_Item.GetItemIconByID(id) or nil)
	line.name:SetPoint("LEFT", section and 6 or 48 + indent, 0)
	line.name:SetWidth(section and 202 or 160 - indent)
	line.name:SetText(section and YELLOW .. sectionName(row) .. "|r" .. GREY .. "  any of these " .. #row.ids .. "|r" or ns.ItemName(id))
	line.held:SetText(part and part.held or row.held)
	line.want:SetShown(not part)
	if not part and not line.want:HasFocus() then line.want:SetText(row.want) end
	line.status:SetText(part and partText(row, part) or statusText(row))
	local tick
	if section then
		tick = false
	elseif part then
		tick = part.send > 0 or part.here > 0 or part.back > 0 or part.kept > 0
			or (not returning and ns.auctionOpen and row.buy > 0 and not part.soulbound)
	elseif returning then
		tick = row.back > 0
	else
		tick = row.send > 0 or row.here > 0 or (ns.auctionOpen and row.buy > 0)
	end
	line.check:SetShown(tick)
	line.check:SetChecked(not skip[id])
	line:Show()
end

function UI.Refresh()
	if not frame or not frame:IsShown() then return end
	local rows, key = Tracker.Rows()
	local raider = key and ns.db.chars[key]
	local many = #Tracker.Raiders() > 1
	if ns.auctionOpen then reviewPurchase(rows) end

	frame.raider:SetChecked(ns.me.raider or false)
	frame.who:SetText(raider and ((key == ns.meKey and "Checklist for " or "Send to ") .. raider.name) or "No raider yet")
	frame.who:SetEnabled(many)
	local picked = {}
	for _, name in ipairs(Tracker.ListNames()) do
		if raider and raider.use[name] then picked[#picked + 1] = name end
	end
	frame.lists:SetText(#picked == 0 and "Pick a list" or #picked < 3 and table.concat(picked, " + ")
		or #picked .. " lists")
	frame.lists:SetEnabled(raider ~= nil)

	local bankToon = Tracker.BankToon()
	if returning then
		frame.who:SetText("Cancel, show the checklist")
		frame.who:SetEnabled(true)
		frame.lists:SetText(bankToon and "To: " .. ns.db.chars[bankToon].name or "Pick a bank toon")
		frame.lists:SetEnabled(#Tracker.BankToons() > 0)
	end

	local ready, shown = 0, 0
	local function add(row, part)
		shown = shown + 1
		lines[shown] = lines[shown] or makeLine(frame.content, shown)
		fill(lines[shown], row, part)
	end
	for _, row in ipairs(rows) do
		add(row)
		if #row.ids > 1 then
			for _, part in ipairs(row.parts) do add(row, part) end
		end
		if row.short == 0 then ready = ready + 1 end
	end
	for i = shown + 1, #lines do
		lines[i].row, lines[i].part = nil, nil
		lines[i]:Hide()
	end
	frame.content:SetHeight(math.max(1, shown * ROW))

	if not raider then
		frame.empty:SetText("Log in to your main, type /rnp and tick \"This character raids\".\n\nThen come back here.")
	elseif #rows == 0 then
		frame.empty:SetText(#picked > 0 and "This list is empty. Add an item above."
			or "Pick a list above. There is a starter list for every spec.")
	else
		frame.empty:SetText("")
	end

	local _, items, unticked = movable(rows, ns.bankOpen and "here" or "send")
	local hint
	if ns.auctionOpen and raider and ready < #rows then
		local text, works, _, about = buyStep(rows)
		frame.send:SetText(text)
		frame.send:SetEnabled(works)
		hint = Buyer.note ~= "" and Buyer.note or about
	elseif Sender.Running() then
		frame.send:SetText("Stop")
		frame.send:SetEnabled(true)
	elseif returning then
		local _, leftovers, kept = movable(rows, "back")
		if leftovers == 0 then
			frame.send:SetText(kept and "Tick an item to send it back" or "Nothing to send back")
		elseif not bankToon then
			frame.send:SetText(#Tracker.BankToons() > 0 and "Pick a bank toon first" or "Log in to your bank toon once first")
		else
			frame.send:SetText(("Confirm: send %d items back to %s"):format(leftovers, ns.db.chars[bankToon].name))
		end
		frame.send:SetEnabled(leftovers > 0 and bankToon ~= nil)
	elseif raider and key == ns.meKey and ns.mailOpen and select(2, movable(rows, "back")) > 0 then
		frame.send:SetText(("%d of %d ready. Raid over? Send leftovers back"):format(ready, #rows))
		frame.send:SetEnabled(true)
	elseif not raider or key == ns.meKey then
		frame.send:SetText(raider and ("%d of %d ready"):format(ready, #rows) or "Nothing to do yet")
		frame.send:SetEnabled(false)
	elseif items == 0 then
		frame.send:SetText(unticked and "Tick an item to move it"
			or ns.bankOpen and "Nothing to take out of this bank" or "Nothing to send from this character")
		frame.send:SetEnabled(false)
	elseif ns.bankOpen then
		frame.send:SetText(("Take %d items out of the bank"):format(items))
		frame.send:SetEnabled(true)
	elseif not ns.mailOpen then
		frame.send:SetText(("Open a mailbox to send %d items"):format(items))
		frame.send:SetEnabled(false)
	else
		frame.send:SetText(("Send %d items to %s"):format(items, raider.name))
		frame.send:SetEnabled(true)
	end
	frame.status:SetText(hint or Sender.status ~= "" and Sender.status
		or "Click a number to change it. Drag a row to move it. Right-click it to pick what else will do.")
end

function UI.Show()
	if not frame then create() end
	Sender.status = Sender.Running() and Sender.status or ""
	Tracker.Snapshot()
	frame:Show()
	UI.Refresh()
end

function UI.Toggle()
	if frame and frame:IsShown() then frame:Hide() else UI.Show() end
end

-- At a mailbox, a bank or the auction house: open by itself, but only when there is something to do there.
function UI.OnArrive(what)
	local rows, key = Tracker.Rows()
	if key and (key ~= ns.meKey or what == "buy") and select(2, movable(rows, what)) > 0 then
		UI.openedItself = not (frame and frame:IsShown())
		UI.Show()
	else
		UI.Refresh()
	end
end

-- Straight to choosing what goes back.
function UI.SendBack()
	ns.viewKey = nil
	UI.Show()
	if Sender.Running() then return end
	setReturning(true)
	ns.Changed()
end

function UI.OnLeave()
	if returning then setReturning(false) end
	if UI.openedItself and frame then frame:Hide() end
	UI.openedItself = nil
	UI.Refresh()
end
