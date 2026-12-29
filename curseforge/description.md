## Stop doing raid math on your bank character

You keep a list of flasks, elixirs and potions that your raider should have. Before every raid you log in to your bank character, compare, subtract, split stacks and mail. Raid Night Prep does that part for you.

## How it works

1. On the character that raids, type `/rnp`, tick **This character raids**. It starts on the list for your spec, and you can pick another.
2. On a bank character, visit a banker. If its bank holds something your raider is short of, the checklist opens. One click moves exactly that into your bags.
3. Visit a mailbox. One click mails exactly the difference, splitting stacks and using as many letters as it takes.

4. Still short? Open the auction house on any character. Click to check prices, click to buy the next missing item, and confirm its final price.

Nothing is moved, mailed or bought until you click. Untick an item to leave it out this time.

## Features

- **Counts everything once.** Bags, bank and letters on the way are all included, so a second bank character does not send the same items again.
- **Shows where things are.** Each row says ready, how many can be sent, which character has it, or how many you still have to buy or craft.
- **Buys only what is missing.** The auction house step counts every character first, then buys the exact number. It warns you when the price went up or the last pieces cost much more than the first.
- **Lists you can edit in seconds.** Type part of a name in the box to add an item, even one you do not own yet. Click a number to change it, click the x to remove an item, or drag an item onto the window.
- **A starter list for every spec**, 28 in all, picked for you from your talents. Feral tanks choose theirs from the menu. Pick more than one and the larger number counts. You can also start with an empty list.
- **Several raiders and several bank characters.** Click the name at the top to switch raider.
- **Checks each letter before it goes out**, and stops if the attachments do not match the plan.

## Commands

| Command | What it does |
|---|---|
| `/rnp` or `/raidprep` | Show or hide the checklist |
| `/rnp status` | One line per raider |
| `/rnp check` | Test that everything the add-on needs is there |
| `/rnp add <item link or ID> <number> [list name]` | Add or change an item. Without a list name it uses the lists you picked |
| `/rnp stop` | Stop sending or taking out |
| `/rnp clearmail` | Forget letters on the way to the raider shown |
| `/rnp forget <full name>` | Forget a character |
| `/rnp reset confirm` | Undo your changes to starter lists. Lists of your own are kept |

## Good to know

- Log in once on each character so the add-on knows what it carries. Open its bank once too.
- It works between characters on the same game account and faction.
- Bought items arrive by mail and count at once. Items you buy another way count when you open the mailbox.
- Soulbound items such as R.O.I.D.S. can be on a list, but they cannot be mailed.
- The starter lists follow the item choices in the December 2026 class guides on Wowhead. The guides give no quantities, so the numbers are a rough guess for one raid night. Change both to fit your raid. This add-on is not affiliated with Wowhead.
- The window is in English. Item names appear in your game's language.

Found a problem? Run `/rnp check` and include any line marked FAILED in your report.
