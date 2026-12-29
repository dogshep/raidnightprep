local _, ns = ...
local Core, Tracker, Sender = ns.Core, ns.Tracker, ns.Sender

-- The checklist window.
local UI = {}
ns.UI = UI

local WIDTH, ROW, VISIBLE = 590, 22, 20
local STATUS_X = 298 -- the status column takes the rest of the row
local frame
local lines = {}
local skip = {} -- itemID -> true when unticked, until the window closes

function ns.ItemName(id)
	local name = C_Item.GetItemNameByID(id)
	if not name then C_Item.RequestLoadItemDataByID(id) end
	return name or ns.DEFAULT_NAMES[id] or ("Item " .. id)
end

local GREEN, BLUE, YELLOW, ORANGE, RED, GREY =
	"|cff40d060", "|cff69b4ff", "|cffffd100", "|cffff9a3c", "|cffff5050", "|cff909090"

local function statusText(row)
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
	if row.here > 0 then return ORANGE .. "Take " .. row.here .. " out of this bank|r" end
	local other = row.others[1]
	if other then
		-- Amount first, so the part that matters survives a very long name.
		local text = ORANGE .. other.count .. " on " .. other.name .. "|r"
		if row.need > 0 then text = text .. RED .. ", get " .. row.need .. " more|r" end
		return text
	end
	return RED .. "Get " .. row.need .. " more|r"
end

local function rowTooltip(line)
	local row = line.row
	if not row then return end
	GameTooltip:SetOwner(line, "ANCHOR_RIGHT")
	GameTooltip:SetItemByID(row.id)
	local raider = ns.db.chars[Tracker.Viewed()]
	GameTooltip:AddLine(" ")
	GameTooltip:AddDoubleLine(raider.name .. ", bags", raider.bags[row.id] or 0, 1, 1, 1, 1, 1, 1)
	GameTooltip:AddDoubleLine(raider.name .. ", bank", raider.bank[row.id] or 0, 1, 1, 1, 1, 1, 1)
	if row.mail > 0 then GameTooltip:AddDoubleLine("In the mail", row.mail, 1, 1, 1, 1, 1, 1) end
	if Tracker.Viewed() ~= ns.meKey then
		GameTooltip:AddDoubleLine("This character", Core.Held(ns.me, row.id), 1, 1, 1, 1, 1, 1)
	end
	for _, other in ipairs(row.others) do
		GameTooltip:AddDoubleLine(other.name, other.count, 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
	end
	if row.need > 0 then GameTooltip:AddDoubleLine("Still to get", row.need, 1, 0.3, 0.3, 1, 0.3, 0.3) end
	GameTooltip:Show()
end

-- Add whatever item is on the cursor to the ticked lists.
local function dropItem()
	local kind, id = GetCursorInfo()
	if kind ~= "item" then return end
	ClearCursor()
	local key = Tracker.Viewed()
	if not key then return end
	Tracker.SetWant(id, 20, ns.db.chars[key].use)
	ns.Print(("Added %s with a target of 20. Change the number in the list."):format(ns.ItemName(id)))
	ns.Changed()
end

local function makeLine(parent, index)
	local line = CreateFrame("Frame", nil, parent)
	line:SetSize(WIDTH - 50, ROW)
	line:SetPoint("TOPLEFT", 0, -(index - 1) * ROW)
	line:EnableMouse(true)
	line:SetScript("OnEnter", rowTooltip)
	line:SetScript("OnLeave", GameTooltip_Hide)
	line:SetScript("OnReceiveDrag", dropItem)
	line:SetScript("OnMouseUp", dropItem)

	line.check = CreateFrame("CheckButton", nil, line, "UICheckButtonTemplate")
	line.check:SetSize(20, 20)
	line.check:SetPoint("LEFT", 0, 0)
	line.check:SetScript("OnClick", function(self)
		skip[line.row.id] = not self:GetChecked() or nil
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
	line.want:SetScript("OnEnterPressed", function(self)
		local want, key = tonumber(self:GetText()), Tracker.Viewed()
		self:ClearFocus()
		if want and key then
			Tracker.SetWant(line.row.id, want, ns.db.chars[key].use, true)
			ns.Changed()
		end
	end)
	line.want:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	line.want:SetScript("OnEditFocusLost", function(self)
		if line.row then self:SetText(line.row.want) end
	end)

	line.status = line:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	line.status:SetPoint("LEFT", STATUS_X, 0)
	line.status:SetWidth(WIDTH - 50 - STATUS_X)
	line.status:SetJustifyH("LEFT")
	line.status:SetWordWrap(false)
	return line
end

local function makeCheck(parent, label, x, onClick)
	local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	check:SetSize(24, 24)
	check:SetPoint("TOPLEFT", x, -54)
	local text = check:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	text:SetPoint("LEFT", check, "RIGHT", 0, 0)
	text:SetText(label)
	check:SetScript("OnClick", function(self) onClick(self:GetChecked() and true or false) end)
	return check
end

local function setList(name, on)
	local key = Tracker.Viewed()
	if key then ns.db.chars[key].use[name] = on or nil end
	ns.Changed()
end

local function setRaider(on)
	ns.me.raider = on
	ns.viewKey = nil
	if on and not next(ns.me.use) then ns.me.use.DPS = true end
	ns.Changed()
end

-- What one click would mail.
local function sendable(rows)
	local out, items, unticked = {}, 0, false
	for _, row in ipairs(rows) do
		if row.send > 0 and not skip[row.id] then
			out[#out + 1] = row
			items = items + row.send
		elseif row.send > 0 then
			unticked = true
		end
	end
	return out, items, unticked
end

local function onSend()
	if Sender.Running() then
		Sender.Stop()
		return
	end
	local rows, key = Tracker.Rows()
	if key and key ~= ns.meKey then Sender.Start(key, (sendable(rows))) end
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
	frame:SetScript("OnHide", function() wipe(skip) end)
	table.insert(UISpecialFrames, "RaidNightPrepFrame") -- Escape closes it

	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOP", 0, -5)
	title:SetText("Raid Night Prep")

	frame.who = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	frame.who:SetSize(250, 22)
	frame.who:SetPoint("TOPLEFT", 14, -30)
	frame.who:SetScript("OnClick", function()
		if Sender.Running() then return end
		Tracker.NextRaider()
		ns.Changed()
	end)

	frame.raider = makeCheck(frame, "This character raids", 280, setRaider)
	frame.raider:ClearAllPoints()
	frame.raider:SetPoint("TOPLEFT", 280, -29)
	frame.lists = {}
	for i, name in ipairs(ns.LIST_NAMES) do
		frame.lists[name] = makeCheck(frame, name .. " list", 14 + (i - 1) * 100, function(on) setList(name, on) end)
	end

	frame.scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
	frame.scroll:SetPoint("TOPLEFT", 14, -82)
	frame.scroll:SetPoint("BOTTOMRIGHT", -34, 66)
	frame.content = CreateFrame("Frame", nil, frame.scroll)
	frame.content:SetSize(WIDTH - 50, 1)
	frame.scroll:SetScrollChild(frame.content)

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

function UI.Refresh()
	if not frame or not frame:IsShown() then return end
	local rows, key = Tracker.Rows()
	local raider = key and ns.db.chars[key]
	local many = #Tracker.Raiders() > 1

	frame.raider:SetChecked(ns.me.raider or false)
	frame.who:SetText(raider and ((key == ns.meKey and "Checklist for " or "Send to ") .. raider.name) or "No raider yet")
	frame.who:SetEnabled(many)
	for name, check in pairs(frame.lists) do
		check:SetChecked(raider and raider.use[name] or false)
		check:SetEnabled(raider ~= nil)
	end

	local ready = 0
	for i, row in ipairs(rows) do
		local line = lines[i] or makeLine(frame.content, i)
		lines[i] = line
		line.row = row
		line.icon:SetTexture(C_Item.GetItemIconByID(row.id))
		line.name:SetText(ns.ItemName(row.id))
		line.held:SetText(row.held)
		if not line.want:HasFocus() then line.want:SetText(row.want) end
		line.status:SetText(statusText(row))
		line.check:SetShown(row.send > 0)
		line.check:SetChecked(not skip[row.id])
		if row.short == 0 then ready = ready + 1 end
		line:Show()
	end
	for i = #rows + 1, #lines do
		lines[i].row = nil
		lines[i]:Hide()
	end
	frame.content:SetHeight(math.max(1, #rows * ROW))

	if not raider then
		frame.empty:SetText("Log in to your main, type /rnp and tick \"This character raids\".\n\nThen come back here.")
	elseif #rows == 0 then
		frame.empty:SetText("Tick a list above.")
	else
		frame.empty:SetText("")
	end

	local _, items, unticked = sendable(rows)
	if Sender.Running() then
		frame.send:SetText("Stop")
		frame.send:SetEnabled(true)
	elseif not raider or key == ns.meKey then
		frame.send:SetText(raider and ("%d of %d ready"):format(ready, #rows) or "Nothing to do yet")
		frame.send:SetEnabled(false)
	elseif items == 0 then
		frame.send:SetText(unticked and "Tick an item to send it" or "Nothing to send from this character")
		frame.send:SetEnabled(false)
	elseif not ns.mailOpen then
		frame.send:SetText(("Open a mailbox to send %d items"):format(items))
		frame.send:SetEnabled(false)
	else
		frame.send:SetText(("Send %d items to %s"):format(items, raider.name))
		frame.send:SetEnabled(true)
	end
	frame.status:SetText(Sender.status ~= "" and Sender.status
		or "Drag an item here to add it. Set a number to 0 to remove it.")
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

-- At a mailbox: open by itself, but only when there is something to send.
function UI.OnMailShow()
	local rows, key = Tracker.Rows()
	if key and key ~= ns.meKey and select(2, sendable(rows)) > 0 then
		UI.openedByMail = not (frame and frame:IsShown())
		UI.Show()
	else
		UI.Refresh()
	end
end

function UI.OnMailClosed()
	if UI.openedByMail and frame then frame:Hide() end
	UI.openedByMail = nil
	UI.Refresh()
end
