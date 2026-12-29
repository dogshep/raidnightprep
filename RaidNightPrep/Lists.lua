local _, ns = ...

-- The built-in lists: item ID, how many the raider should have, and the name.
-- They are copied into your saved data on first run. After that, change them in
-- the game window, or edit here and type /rnp reset confirm.
ns.LIST_NAMES = { "DPS", "Tank" }

ns.DEFAULT_LISTS = {
	DPS = {
		{ 274275, 2, "Flask of Natural Precision" },
		{ 9206, 20, "Elixir of Greater Strength" },
		{ 13452, 20, "Elixir of the Mongoose" },
		{ 12820, 20, "Winterfall Firewater" },
		{ 20452, 20, "Smoked Desert Dumplings" },
		{ 250329, 20, "Elixir of the Phalanx" },
		{ 8410, 1, "R.O.I.D.S." },
		{ 8412, 1, "Ground Scorpok Assay" },
		{ 8411, 1, "Lung Juice Cocktail" },
		{ 12404, 10, "Dense Sharpening Stone" },
		{ 12643, 10, "Dense Weightstone" },
		{ 13442, 20, "Mighty Rage Potion" },
		{ 5634, 5, "Free Action Potion" },
		{ 18641, 20, "Dense Dynamite" },
		{ 10646, 20, "Goblin Sapper Charge" },
		{ 12217, 20, "Dragonbreath Chili" },
		{ 17048, 20, "Rumsey Rum" },
		{ 20004, 20, "Major Troll's Blood Elixir" },
		{ 13446, 5, "Major Healing Potion" },
		{ 18232, 2, "Field Repair Bot 74A" },
	},
	Tank = {
		{ 13510, 2, "Flask of the Titans" },
		{ 13452, 20, "Elixir of the Mongoose" },
		{ 9206, 20, "Elixir of Greater Strength" },
		{ 250329, 20, "Elixir of the Phalanx" },
		{ 9088, 20, "Gift of Arthas" },
		{ 12820, 20, "Winterfall Firewater" },
		{ 17048, 20, "Rumsey Rum" },
		{ 20004, 20, "Major Troll's Blood Elixir" },
		{ 12217, 20, "Dragonbreath Chili" },
		{ 12404, 10, "Dense Sharpening Stone" },
		{ 12643, 10, "Dense Weightstone" },
		{ 13442, 20, "Mighty Rage Potion" },
		{ 5634, 5, "Free Action Potion" },
		{ 18641, 20, "Dense Dynamite" },
		{ 10646, 20, "Goblin Sapper Charge" },
		{ 20452, 20, "Smoked Desert Dumplings" },
		{ 13446, 5, "Major Healing Potion" },
		{ 18232, 1, "Field Repair Bot 74A" },
		{ 13455, 20, "Greater Stoneshield Potion" },
	},
}

-- Bind when picked up, so they can never be mailed.
ns.SOULBOUND = { [8410] = true, [8411] = true, [8412] = true }

-- Items that leave a buff worth keeping up. `spell` is the buff. Only one buff of a
-- `group` can be active at a time. `stone` items go on a weapon of that kind.
ns.BUFFS = {
	[274275] = { spell = 1293742, group = "flask" },
	[13510] = { spell = 17626, group = "flask" },
	[9206] = { spell = 11405 },
	[13452] = { spell = 17538 },
	[12820] = { spell = 17038 },
	[20452] = { spell = 1248422 },
	[250329] = { spell = 1250920 },
	[8410] = { spell = 10667, group = "blasted" },
	[8412] = { spell = 10669, group = "blasted" },
	[8411] = { spell = 10668, group = "blasted" },
	[12217] = { spell = 15852 },
	[17048] = { spell = 20875 },
	[20004] = { spell = 24361 },
	[9088] = { spell = 11371 },
	[12404] = { stone = "sharp", enchant = 1643 },
	[12643] = { stone = "blunt", enchant = 1703 },
}

-- Other buffs that fill the same place, so they count as covered.
ns.GROUP_SPELLS = {
	flask = { 17626, 1293742, 17627, 17628, 17629 },
	blasted = { 10667, 10668, 10669, 10692, 10693, 24382, 24383, 24417 },
}

ns.DEFAULT_NAMES = {}
for _, list in pairs(ns.DEFAULT_LISTS) do
	for _, item in ipairs(list) do
		ns.DEFAULT_NAMES[item[1]] = item[3]
	end
end
