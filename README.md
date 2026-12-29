# Raid Night Prep

A World of Warcraft: Forever add-on that tops up your main's raid consumables from your bank toons.

## Set up once
1. Copy the `RaidNightPrep` folder into `World of Warcraft\_forever_\Interface\AddOns`.
2. Log in to your main, type `/rnp`, tick **This character raids** and pick the DPS or Tank list (or both, then the larger number counts).
3. Log out normally, so the game saves what your main has.

## Before a raid
Open a mailbox on a bank toon. If your main is short of something this toon has, the checklist opens.
Click **Send**. It splits stacks, fills as many letters as needed and mails exactly the difference.
Letters on the way count as covered, so a second bank toon does not send the same again.

The checklist works anywhere with `/rnp`: it shows which toon has what, and what you still have to buy or craft.
Change a number in the list, set it to 0 to remove the item, or drag an item onto the window to add it.

## Buff reminder
On your main, a small panel offers buffs from your lists that have 20 minutes or less left (shorter buffs: a third of their
length). Click an entry to use the item. In a raid it also offers missing buffs. Next to the character window it lists everything.
`/rnp buffs 15` changes the time and `/rnp buffs off` turns it off.

The game blocks add-ons from reading buffs in combat, so the panel hides during fights.

## Good to know
- R.O.I.D.S., Ground Scorpok Assay and Lung Juice Cocktail are soulbound and cannot be mailed.
- Items in a bank toon's bank have to be taken out first. The list tells you how many.
- Mail takes about an hour.
- `/rnp help` lists all commands. `/rnp check` tests that everything the add-on needs is there.

## Development
Built with [GitHub Spec Kit](https://github.com/github/spec-kit): see `specs/001-raid-consumes-mailer`.
Tests: `lua5.1 tests/run.lua`. They use a simulated client, which is not the same as playing.

MIT licence.
