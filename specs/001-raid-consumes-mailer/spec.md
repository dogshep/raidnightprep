# Feature Specification: Raid consumables mailer

**Feature Branch**: `claude/project-thread-q9pe5c`

**Created**: 2026-12-29

**Status**: Draft

**Input**: User description: "My biggest problem right now is moving consumables for Raid Night over from my bank toons to my main. This add-on should basically be a checklist, and when I click it on my bank toons, it will prompt me to send and then auto send consumes to get up to what I need as a minimum. It should be as simple as possible. Right now I log into my bank toon with a manual list and do the math to move over exactly what I need. This add-on should take care of all of that."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Top up my main from a bank toon (Priority: P1)

At a mailbox on a bank toon, the checklist opens by itself, shows what the main is short of, and one
click mails exactly the shortfall.

**Why this priority**: This is the whole problem being solved.

**Independent Test**: With a main that holds 8 of 20 Mongoose and a bank toon that holds 40, click Send and see 12 arrive.

**Acceptance Scenarios**:

1. **Given** the main holds 8 of 20, **When** I click Send on a bank toon with 40, **Then** 12 are mailed and 28 stay.
2. **Given** the bank toon has fewer than the shortfall, **When** I click Send, **Then** it mails all it has and the list shows what is still short.
3. **Given** more than 12 stacks to send, **When** I click Send once, **Then** as many letters as needed go out.
4. **Given** I unticked an item, **When** I click Send, **Then** that item stays.

---

### User Story 2 - Do not send twice (Priority: P1)

Items on their way to the main count as covered, whichever bank toon I open next.

**Why this priority**: The add-on only sees the items on the main after the main empties its mailbox. Without this, a second bank toon would send everything again.

**Independent Test**: Send from one bank toon, open a second one, and see nothing left to send for those items.

**Acceptance Scenarios**:

1. **Given** 12 are in the mail, **When** I open a second bank toon, **Then** those 12 are not offered again.
2. **Given** the main takes the items out of the mailbox, **When** I check the list, **Then** they count as held, once.

---

### User Story 3 - See what is missing and who has it (Priority: P2)

The checklist works on any character and tells me, per item, whether I am ready, which toon has more, or how many to buy or craft.

**Why this priority**: Saves logging through every bank toon to look.

**Independent Test**: Open the list on the main and see the name of the toon that holds a missing item.

**Acceptance Scenarios**:

1. **Given** the main is short and one toon holds the item, **When** I open the list on the main, **Then** that toon is named.
2. **Given** nobody holds enough, **When** I open the list, **Then** it shows how many are still needed.

---

### User Story 4 - Change the list (Priority: P2)

There is a starter list for every spec. I pick one or more from a menu and get my own copy, change a number, add an item or remove one, in the window.
Extended 2026-12-29: "a super simple way to edit this list and add/remove items from the lists".

**Why this priority**: The lists change with raids, but the defaults already work.

**Independent Test**: Change a number and see the shortfall change at once.

**Acceptance Scenarios**:

1. **Given** two lists are picked, **When** an item is on both, **Then** the larger number is the target.
2. **Given** I drag an item onto the window, **When** I drop it, **Then** it joins the lists in use.
3. **Given** I set a number to 0, **When** I press Enter, **Then** the item leaves the lists in use.
4. **Given** I own none of an item, **When** I type part of its name and pick it, **Then** it joins the lists in use and I can type its number.
5. **Given** an item on the list, **When** I click its x, **Then** it leaves the lists in use, and adding it again restores its number.
6. **Given** an item that is already listed, **When** I add it again, **Then** its number does not change.
7. **Given** Firewater with target 10 and Juju Might as its alternative, **When** the main holds 3 Juju Might, **Then** the row is short 7, and either item fills it.
8. **Given** a list, **When** I drag a row to another place, **Then** it stays there after logging out.

---

### User Story 5 - Take items out of the bank (Priority: P2)

At a banker, one click moves what the main still needs from this toon's bank into its bags, ready to mail.
Added 2026-12-29: "can we make it so it can move things out of the bank?"

**Why this priority**: Without it, part of the stock has to be counted and moved by hand.

**Independent Test**: Main short of 5 potions, 20 in the bank: one click puts 5 in the bags and leaves 15.

**Acceptance Scenarios**:

1. **Given** the bank is open and holds something the main still needs, **When** the bank opens, **Then** the checklist opens and offers the amount.
2. **Given** I click the button, **When** a stack is larger than needed, **Then** only the needed amount moves.
3. **Given** the bags are full, **When** I click, **Then** it stops and says why.
4. **Given** the items are in the bags, **When** I open a mailbox, **Then** Send offers them.

### Edge Cases

- Soulbound consumables (R.O.I.D.S., Ground Scorpok Assay, Lung Juice Cocktail) cannot be mailed: listed, marked "Soulbound", never attempted.
- Consumables in the bank toon's own bank cannot be attached at a mailbox: say how many to take out, and do it at a banker.
- A replacement bank window is in use: it makes no difference.
- No free bag slot to split a stack: send what fits first, then skip the item and say why.
- Not enough gold for postage, a refused letter, or a closed mailbox: stop and say so.
- The player adds something to the letter while a send is running: stop before that letter goes out.
- The add-on has never run on the main: say what to do instead of guessing.
- Two characters with the same first name: always use the full name.
- Mail returned to the bank toon stops counting as on its way.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: System MUST remember, per character on the account, what it holds in bags and bank.
- **FR-002**: Users MUST be able to mark a character as a raider and tick DPS, Tank or both for it.
- **FR-003**: System MUST compute shortfall as target minus bags, bank and items in the mail, never below zero.
- **FR-004**: System MUST open the checklist at a mailbox when the current character has something to send.
- **FR-005**: System MUST mail exactly the planned amounts after one click, splitting stacks and using several letters as needed.
- **FR-006**: System MUST NOT mail anything without a click.
- **FR-007**: System MUST compare each letter's attachments with the plan before it goes out, and stop on a mismatch.
- **FR-008**: System MUST record sent items as on their way, and stop counting them once taken or returned.
- **FR-009**: System MUST show for each item: ready, sendable amount, on its way, who else has it, still needed, or soulbound.
- **FR-010**: Users MUST be able to skip an item, change a target, add an item and remove an item, each in the window. Adding MUST NOT require owning the item.
- **FR-011**: System MUST stop safely when the mailbox closes or the user asks, and explain any item it could not send.
- **FR-012**: System MUST offer a self-check that reports whether the needed game features and item IDs are as expected.
- **FR-013**: At an open bank, System MUST move exactly the needed amounts from this character's bank to its bags after one click.
- **FR-015**: A new raider MUST start on the starter list of the talent tree with the most points. When that is not clear, the user picks. A raider that has lists keeps them.
- **FR-016**: At the auction house, System MUST offer to buy exactly what no character has, after a price check the user starts.
- **FR-017**: System MUST show the final price of each purchase and MUST NOT spend gold without a separate click on it.
- **FR-023**: Users MUST be able to delete a list of their own, with a confirm. A starter list MUST count as their own only once it was changed.
- **FR-021**: At a mailbox on a raider, System MUST offer to send everything mailable on its lists back to one remembered bank character, as a separate step with its own confirm. It MUST NOT open by itself.
- **FR-022**: Letters to any character MUST count as held by it, so returned items are not offered for buying.
- **FR-020**: Items sold as separate auctions MUST be bought one at a time, each at its shown buyout price after its own click.
- **FR-019**: System MUST drop an unconfirmed purchase as soon as the checklist no longer asks for exactly that item and number.
- **FR-018**: System MUST count a purchase as in the mail until it is taken out, and MUST NOT offer an item again after a purchase without an answer.
- **FR-024**: Users MUST be able to change the order of the rows by dragging, and the order MUST be kept. (Player feedback, 2027-01-01)
- **FR-025**: Users MUST be able to make items alternatives of each other. Alternatives form a section with one target, named after what they do; every item is listed by name with its own count and status, and what is held, mailed, banked or on other characters counts for any of them. (Player feedback, 2027-01-01; section asked for by Shep the same day)
- **FR-026**: For a section, System MUST buy the cheapest mix of its items that can be bought and are ticked.
- **FR-014**: The add-on MUST NOT contain anything specific to one player. Updates MUST keep lists the user has saved.

### Key Entities

- **Character**: full name, raider or not, lists in use, bags, bank, letters on the way.
- **Consumables list**: name (DPS, Tank) and ordered items with a target number.
- **Letter**: number, contents, time sent, seen in the recipient's mailbox or not.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Topping up the main takes one click per bank toon and no arithmetic.
- **SC-002**: A full DPS list (17 mailable items) is sent from one bank toon in under one minute.
- **SC-003**: After sending, held plus on-the-way equals the target for every item the bank toon had enough of.
- **SC-004**: Zero items are sent twice when a second bank toon is opened before the first mail arrives.

## Assumptions

- "Minimum" is the amount the main should have; the number after each item in the user's list is that target.
- The marks in front of the Tank items (11, x, b12, b9...) are notes from a manual count and are ignored.
- "Firewater" is Winterfall Firewater, "Chili" is Dragonbreath Chili, "FAP" is Free Action Potion, "Repair Bot" is Field Repair Bot 74A, "Troll's Blood Elixir" is the Major version, "Rumsey Rum" is Rumsey Rum Black Label (21151, confirmed by Shep 2026-12-29).
- "Dense/Weightsharp stones 10 each" is 10 Dense Sharpening Stones and 10 Dense Weightstones.
- All characters are on one game account and faction, so saved data is shared.
- What the main has in its own bank counts as held.
- Buff reminders are out of scope: Shep already uses Nova Consumes Helper for that (decided 2026-12-29).
- Starter items come from the 28 class guides on Wowhead (December 2026), first choice per row. Left out: ammo, conjured items, single-fight potions, and buffs that repeat a class buff. The guides give no quantities; the numbers are ours.
- Out of scope: putting items into a bank, crafting, selling, bidding.
