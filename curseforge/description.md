## Stop doing raid math on your bank character

You keep a list of flasks, elixirs and potions that your raider should have. Before every raid you log in to your bank character, compare, subtract, split stacks and mail. Then you buy whatever is still missing. Raid Night Prep does that part for you.

## How it works

1. **Set up once.** On the character that raids, type `/rnp` and tick **This character raids**. It starts on the list for your spec, and you can pick another.
2. **At a banker**, on a bank character: if its bank holds something your raider is short of, the checklist opens. One click moves exactly that into your bags.
3. **At a mailbox**: one click mails exactly the difference, splitting stacks and using as many letters as it takes.
4. **At the auction house**, on any character: click to check prices, click to buy the next missing item, then confirm its final price.
5. **After the raid**, at a mailbox on your raider: type `/rnp back`, untick what you want to keep, and confirm. The leftovers go back to the bank character you picked.

Nothing is moved, mailed or bought until you click. Untick an item to leave it out this time.

## Features

- **Counts everything once.** Bags, bank, letters on the way and items you just bought are all included, so nothing is sent or bought twice.
- **Shows where things are.** Each row says ready, how many can be sent, which character has it, or how many you still have to get.
- **Buys only what is missing.** You see what every item costs before you spend anything, and each purchase needs its own confirm. It warns you when the price went up, or when the last pieces cost much more than the first. Removing or changing an item cancels its purchase if you have not confirmed it yet.
- **A starter list for every spec**, 28 in all, based on Wowhead's class guides for WoW: Forever. A new raider gets the one that fits its talents. Feral tanks choose theirs from the menu. Pick more than one list and the larger number counts, or start with an empty list.
- **Lists you can edit in seconds.** Type part of a name to add an item, even one you do not own yet, and mouse over a result to see its tooltip. Click a number to change it, click the x to remove an item, or drag an item onto the window. Drag a row to move it. Delete a whole list from the list menu.
- **Alternatives.** When any of several items will do, such as Winterfall Firewater, Distilled Firewater or Juju Might, right-click one and tick the others. They form a section such as "Attack power" with one number, and every item is listed by name with what you have of it. At the auction house the cheapest of them is bought.
- **Several raiders and several bank characters.** Click the name at the top to switch raider.
- **Checks each letter before it goes out**, and stops if the attachments do not match the plan.

## Commands

| Command | What it does |
|---|---|
| `/rnp` or `/raidprep` | Show or hide the checklist |
| `/rnp help` | List all commands |
| `/rnp status` | One line per raider |
| `/rnp check` | Test that everything the add-on needs is there |
| `/rnp add <item link or ID> <number> [list name]` | Add or change an item. Without a list name it uses the lists you picked |
| `/rnp back` | At a mailbox on your raider, send leftovers back to your bank character |
| `/rnp stop` | Stop sending or taking out |
| `/rnp clearmail` | Forget letters and purchases on the way to the raider shown |
| `/rnp forget <full name>` | Forget a character |
| `/rnp reset confirm` | Undo your changes to starter lists. Lists of your own are kept |

## Good to know

- Log in once on each character so the add-on knows what it carries. Open its bank once too.
- It works between characters on the same game account and faction.
- Bought items arrive by mail and count at once. Items you buy another way, such as with another auction add-on, count when you open the mailbox.
- Most consumables are bought in one go. Some, such as Field Repair Bot 74A, are sold one at a time, so each one needs its own confirm.
- Soulbound items such as R.O.I.D.S. can be on a list, but they cannot be mailed or bought.
- The starter lists follow the item choices in Wowhead's December 2026 class guides. The guides give no quantities, so the numbers are a rough guess for one raid night. Change both to fit your raid. This add-on is not affiliated with Wowhead.
- The window is in English. Item names appear in your game's language.

Found a problem? Run `/rnp check` and include any line marked FAILED in your report.
