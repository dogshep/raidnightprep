# Quickstart

Automated: `lua5.1 tests/run.lua` prints `0 failed`.

In game, in this order:
1. On the main: `/reload`, `/rnp check` (every line ok), `/rnp`, tick "This character raids" and DPS or Tank. Log out normally so the data is saved.
2. On a bank toon with a few consumables: open a mailbox. The checklist opens with the shortfall.
3. Untick everything except one cheap item that needs a split. Click Send. Check that the letter went to the right full name.
4. Tick the rest and Send. Reopen: nothing should be offered twice.
5. On the main, after about an hour: open the mailbox. The list shows "in mail". Take everything: the list shows Ready.

Buff reminder, on the main:
6. Open the character window: missing buffs from your ticked lists appear beside it.
7. Click a cheap one (Rumsey Rum). It is used and the entry disappears.
8. Click a stone entry: it lands on the right weapon.
9. Pull a mob with the panel open: it hides, no error, and returns after combat.
