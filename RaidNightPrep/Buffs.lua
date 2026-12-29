local _, ns = ...
local Core = ns.Core

-- Offers chosen consumable buffs that are missing or running low. Clicking an
-- entry uses the item. The game does not let add-ons read buffs, or change what a
-- button does, in combat, so this only works between fights.
local Buffs = {}
ns.Buffs = Buffs

local WIDTH, ROW, MAX = 230, 32, 14
local MAINHAND, OFFHAND = 16, 17
local WEAPON_CLASS = 2
-- Weapon subclass -> which stone fits. Fist weapons are left out on purpose.
local STONE_FOR = {
	[0] = "sharp", [1] = "sharp", [6] = "sharp", [7] = "sharp", [8] = "sharp", [15] = "sharp",
	[4] = "blunt", [5] = "blunt", [10] = "blunt",
}

local panel
local buttons = {}
local closed = {} -- entries the player closed, until that buff is no longer due
local queued

local function entryKey(entry)
	return entry.id .. ":" .. (entry.slot or 0)
end

-- True while the game hides buffs from add-ons or locks buttons.
local function locked()
	return InCombatLockdown() or (C_Secrets and C_Secrets.ShouldAurasBeSecret()) or false
end

local function readAuras()
	local auras, now = {}, GetTime()
	local function read(spell)
		local aura = C_UnitAuras.GetPlayerAuraBySpellID(spell)
		if aura then
			local ends = aura.expirationTime
			auras[spell] = { left = ends and ends > 0 and ends - now or nil, duration = aura.duration }
		end
	end
	for _, info in pairs(ns.BUFFS) do if info.spell then read(info.spell) end end
	for _, spells in pairs(ns.GROUP_SPELLS) do for _, spell in ipairs(spells) do read(spell) end end
	return auras
end

local function readWeapons()
	local weapons = {}
	for _, hand in ipairs({ { MAINHAND, Enum.WeaponSlot.MainHand }, { OFFHAND, Enum.WeaponSlot.OffHand } }) do
		local id = GetInventoryItemID("player", hand[1])
		if id then
			local _, _, _, _, _, class, subclass = C_Item.GetItemInfoInstant(id)
			local kind = class == WEAPON_CLASS and STONE_FOR[subclass] or nil
			if kind then
				local weapon = { slot = hand[1], kind = kind }
				for _, enchant in ipairs(C_Item.GetWeaponEnchantInfo(hand[2]) or {}) do
					if enchant.hasEnchant then
						weapon.enchant = enchant.enchantID
						weapon.left = enchant.timeLeft / 1000
					end
				end
				weapons[#weapons + 1] = weapon
			end
		end
	end
	return weapons
end

local function timeText(seconds)
	if seconds < 60 then return "Less than a minute left" end
	local minutes = math.floor(seconds / 60 + 0.5)
	return minutes .. (minutes == 1 and " minute left" or " minutes left")
end

local function place()
	panel:ClearAllPoints()
	if panel.docked then
		-- Copy the position instead of anchoring: anchoring a panel with secure
		-- buttons to the character window would lock that window in combat.
		local scale = CharacterFrame:GetEffectiveScale() / panel:GetEffectiveScale()
		panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT",
			(CharacterFrame:GetRight() or 0) * scale + 6, (CharacterFrame:GetTop() or 0) * scale)
	else
		local p = ns.db.buffPoint
		if p then panel:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else panel:SetPoint("LEFT", 40, 60) end
	end
end

local function makeButton(index)
	local button = CreateFrame("Button", "RaidNightPrepBuff" .. index, panel, "SecureActionButtonTemplate")
	button:SetSize(WIDTH - 16, ROW - 2)
	button:SetPoint("TOPLEFT", 8, -26 - (index - 1) * ROW)
	button:RegisterForClicks("AnyUp", "AnyDown")
	button:SetAttribute("type", "item")
	button.icon = button:CreateTexture(nil, "ARTWORK")
	button.icon:SetSize(26, 26)
	button.icon:SetPoint("LEFT", 2, 0)
	button.name = button:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	button.name:SetPoint("TOPLEFT", 34, -3)
	button.name:SetWidth(WIDTH - 54)
	button.name:SetJustifyH("LEFT")
	button.name:SetWordWrap(false)
	button.text = button:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	button.text:SetPoint("TOPLEFT", 34, -16)
	button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	button:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetItemByID(self.itemID)
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", GameTooltip_Hide)
	return button
end

local function create()
	panel = CreateFrame("Frame", "RaidNightPrepBuffFrame", UIParent, "TooltipBackdropTemplate")
	panel:Hide()
	panel:SetWidth(WIDTH)
	panel:SetFrameStrata("MEDIUM")
	panel:SetClampedToScreen(true)
	panel:SetMovable(true)
	panel:EnableMouse(true)
	panel:RegisterForDrag("LeftButton")
	panel:SetScript("OnDragStart", function(self)
		if not self.docked and not InCombatLockdown() then self:StartMoving() end
	end)
	panel:SetScript("OnDragStop", function(self)
		if InCombatLockdown() or self.docked then return end
		self:StopMovingOrSizing()
		local point, _, relative, x, y = self:GetPoint(1)
		ns.db.buffPoint = { point, relative, x, y }
	end)
	local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	title:SetPoint("TOPLEFT", 10, -8)
	title:SetText("Re-up your buffs?")
	panel.close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
	panel.close:SetSize(22, 22)
	panel.close:SetPoint("TOPRIGHT", -2, -2)
	panel.close:SetScript("OnClick", function()
		if InCombatLockdown() then return end
		for _, entry in ipairs(panel.entries) do closed[entryKey(entry)] = true end
		panel:Hide()
	end)
	Buffs.panel = panel
end

local function inRaid()
	local inside, kind = IsInInstance()
	return IsInRaid() or (inside and kind == "raid") or false
end

-- What to show right now.
function Buffs.Due()
	local docked = CharacterFrame ~= nil and CharacterFrame:IsShown()
	local minutes = ns.db.buffMinutes
	if minutes <= 0 or not ns.me.raider then return {}, docked end
	local targets = Core.Targets(ns.db.lists, ns.me.use, ns.LIST_NAMES)
	local due = Core.BuffsDue(targets, ns.BUFFS, ns.GROUP_SPELLS, readAuras(), readWeapons(), ns.me.bags, minutes * 60)

	local still, out, raiding = {}, {}, inRaid()
	for _, entry in ipairs(due) do still[entryKey(entry)] = true end
	for key in pairs(closed) do if not still[key] then closed[key] = nil end end
	for _, entry in ipairs(due) do
		-- Beside the character window: everything. Popping up by itself: only what one
		-- click can fix, and missing buffs only in a raid.
		if docked or (entry.count > 0 and (entry.left or raiding) and not closed[entryKey(entry)]) then
			out[#out + 1] = entry
		end
	end
	return out, docked
end

function Buffs.Refresh()
	queued = nil
	if locked() then return end
	local due, docked = Buffs.Due()
	if #due == 0 then
		if panel then panel:Hide() end
		return
	end
	if not panel then create() end
	panel.entries, panel.docked = due, docked
	local shown = math.min(#due, MAX)
	for i = 1, shown do
		local entry = due[i]
		local button = buttons[i] or makeButton(i)
		buttons[i] = button
		button.itemID = entry.id
		button:SetAttribute("item", entry.count > 0 and "item:" .. entry.id or nil)
		button:SetAttribute("target-slot", entry.slot)
		button.icon:SetTexture(C_Item.GetItemIconByID(entry.id))
		button.icon:SetDesaturated(entry.count == 0)
		local name = ns.ItemName(entry.id)
		if entry.slot then name = name .. (entry.slot == MAINHAND and " (main hand)" or " (off hand)") end
		button.name:SetText(name)
		local text = entry.left and timeText(entry.left) or "Missing"
		button.text:SetText(entry.count > 0 and text .. ". Click to use." or text .. ". None in your bags.")
		button:Show()
	end
	for i = shown + 1, #buttons do buttons[i]:Hide() end
	panel:SetHeight(32 + shown * ROW)
	place()
	panel:Show()
end

-- Many events can arrive together; look once.
function Buffs.Queue()
	if queued then return end
	queued = true
	C_Timer.After(0.2, Buffs.Refresh)
end

-- Fires just before the game locks buttons, so hiding is still allowed.
function Buffs.OnCombat()
	if panel and not InCombatLockdown() then panel:Hide() end
end

function Buffs.Load()
	if CharacterFrame then
		CharacterFrame:HookScript("OnShow", Buffs.Queue)
		CharacterFrame:HookScript("OnHide", Buffs.Queue)
	end
	C_Timer.NewTicker(10, Buffs.Queue)
end
