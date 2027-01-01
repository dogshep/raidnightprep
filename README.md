# Raid Night Prep

A World of Warcraft: Forever add-on that tops up your main's raid consumables from your bank toons.

## Set up once
1. Copy the `RaidNightPrep` folder into `World of Warcraft\_forever_\Interface\AddOns`.
2. Log in to your main, type `/rnp`, tick **This character raids**. It starts on the list for the talent tree with the most points. The list button offers every other spec too (feral tanks pick theirs there). With more than one list, the larger number counts.
3. Log out normally, so the game saves what your main has.

## Before a raid
Open a mailbox on a bank toon. If your main is short of something this toon has, the checklist opens.
Click **Send**. It splits stacks, fills as many letters as needed and mails exactly the difference.
Letters on the way count as covered, so a second bank toon does not send the same again.

At a banker the checklist opens too, if this toon's bank has something your main still needs. One click moves exactly
that into the bags, ready to send.

## After the raid
Open a mailbox on your raider and type `/rnp back` (or open the checklist and click **Send leftovers back**). It lists what is
left. Untick what you want to keep, then click **Confirm**. With several bank toons, pick one with the button at the top; it is
remembered. Your raider's list then shows the items as being on that toon, so you are not told to buy them again.

## Buy the rest
Open the auction house on any character. If your main is still short of something, the checklist opens.
1. Click **Check prices**. Each missing item shows what it costs. Untick what is too dear.
2. Click **Buy**. The game answers with the final price.
3. Click **Confirm** to pay. Then the next item is up.

Most consumables are sold by the piece, so one Confirm buys all that is missing. Items such as Field Repair Bot 74A are
sold one at a time, so each one gets its own Confirm.

It buys exactly what is missing after counting your toons' bags, banks and mail. Bought items count as in the mail at once.
Something you buy another way, such as with Auctionator, counts once you open the mailbox.

The checklist works anywhere with `/rnp`: it shows which toon has what, and what you still have to buy or craft.

## Change the lists
- **Add**: type part of a name in the box at the top right and click the item, or press Enter for the first one. You do not
  need to own it. An item ID works too, and so does dragging an item onto the window.
- **Change**: click a number and type.
- **Remove**: click the x at the end of the row.
- **Reorder**: drag a row up or down.
- **Alternatives**: when any of several items will do, such as Winterfall Firewater, Distilled Firewater or Juju Might,
  right-click one and tick the others. They form a section, such as **Attack power**, with one number. Each item is listed by name
  under it, and everything you hold of any of them counts. Untick one to use another instead. The auction house step buys
  whichever are cheapest. Right-click an item in the section to give it its own row again.
- **Delete a whole list**: click the list button, then **Delete a list**. It is gone for all your raiders.

Changes go to the lists you picked for that raider. A starter list moves to "Your lists" once you change it, and updates never change it.
The starter items follow the December 2026 class guides on [Wowhead](https://www.wowhead.com/forever/guides/classes). The
guides give no quantities, so the numbers are our own.

## Good to know
- R.O.I.D.S., Ground Scorpok Assay and Lung Juice Cocktail are soulbound and cannot be mailed.
- Mail between your own characters arrives at once. It counts as "in the mail" until your main takes it out.
- `/rnp help` lists all commands. `/rnp check` tests that everything the add-on needs is there.

## Development
Built with [GitHub Spec Kit](https://github.com/github/spec-kit): see `specs/001-raid-consumes-mailer`.
Tests: `lua5.1 tests/run.lua`. They use a simulated client, which is not the same as playing.

`curseforge/` holds the logo and texts for the CurseForge page.

To release: raise the version in the `.toc`, describe it in `CHANGELOG.md`, merge to `main`, then start **CurseForge release**
under Actions and type the version. Tick **publish** to upload; without it the run only tests the key and the zip. Nothing
is uploaded by a push or a merge. The key is the repository secret `CF_API_KEY`.

MIT licence.
