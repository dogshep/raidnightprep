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

**Why this priority**: Mail takes about an hour. Without this, a second bank toon would send everything again.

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

The DPS and Tank lists are built in. I pick one or both, change a number, add an item or remove one, in the window.

**Why this priority**: The lists change with raids, but the defaults already work.

**Independent Test**: Change a number and see the shortfall change at once.

**Acceptance Scenarios**:

1. **Given** both lists are ticked, **When** an item is on both, **Then** the larger number is the target.
2. **Given** I drag an item onto the window, **When** I drop it, **Then** it joins the ticked lists.
3. **Given** I set a number to 0, **When** I press Enter, **Then** the item leaves the ticked lists.

---

### User Story 5 - Re-up buffs before they run out (Priority: P2)

Based on the ticked lists, a small panel says which consumable buffs are missing or running low, and a click uses the item.
Added 2026-12-29: "check what buffs you have based off of what consumes you've chosen for your raid night, pop it next to
the character pane and have it say there's 20 minutes left on this buff, would you like to re-up it, and then be able to
click it, and it re-ups that buff for you."

**Why this priority**: Uses the same lists; separate from mailing.

**Independent Test**: With Mongoose at 19 minutes and one in bags, see the panel, click it, and see the buff at full time.

**Acceptance Scenarios**:

1. **Given** a chosen buff drops to 20 minutes or less, **When** I am out of combat, **Then** the panel offers it with the time left.
2. **Given** I click the entry, **When** the item is in my bags, **Then** it is used and the entry goes away.
3. **Given** I open the character window, **When** chosen buffs are missing, **Then** the panel sits next to it and lists them.
4. **Given** I am in a raid, **When** a chosen buff is missing, **Then** the panel appears without opening anything.
5. **Given** combat starts, **When** the panel is showing, **Then** it hides, and comes back after combat if still needed.
6. **Given** I close the panel, **When** nothing new is due, **Then** it stays closed.

### Edge Cases

- The game does not let add-ons read buffs or change a button's action in combat, so reminders only work out of combat.
- Short buffs (food, rum, chili: 10 to 15 minutes) are due at a third of their length, not at 20 minutes.
- Only one Blasted Lands buff and one flask can be active: any one of them counts for all.
- Stones are offered per weapon, only the kind that fits it, and never over another weapon enchant.
- Combat potions, explosives and repair bots are not buffs and never appear.

- Soulbound consumables (R.O.I.D.S., Ground Scorpok Assay, Lung Juice Cocktail) cannot be mailed: listed, marked "Soulbound", never attempted.
- Consumables in the bank toon's own bank cannot be attached at a mailbox: say how many to fetch.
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
- **FR-010**: Users MUST be able to skip an item, change a target, add an item and remove an item.
- **FR-011**: System MUST stop safely when the mailbox closes or the user asks, and explain any item it could not send.
- **FR-012**: System MUST offer a self-check that reports whether the needed game features and item IDs are as expected.

- **FR-013**: System MUST show chosen consumable buffs that are missing or low, out of combat, with the time left.
- **FR-014**: Users MUST be able to use the matching item with one click on that entry. The system MUST NOT use items by itself.
- **FR-015**: Users MUST be able to change the 20 minute threshold or turn reminders off.

### Key Entities

- **Character**: full name, raider or not, ticked lists, bags, bank, letters on the way.
- **Consumables list**: name (DPS, Tank) and ordered items with a target number.
- **Letter**: number, contents, time sent, seen in the recipient's mailbox or not.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Topping up the main takes one click per bank toon and no arithmetic.
- **SC-002**: A full DPS list (17 mailable items) is sent from one bank toon in under one minute.
- **SC-003**: After sending, held plus on-the-way equals the target for every item the bank toon had enough of.
- **SC-004**: Zero items are sent twice when a second bank toon is opened before the first mail arrives.

- **SC-005**: Out of combat, a chosen buff that falls under its threshold is offered within 15 seconds.

## Assumptions

- "Next to the character pane" is the character window. The panel docks there while it is open and otherwise pops up at a spot the user can drag.
- "20 minutes" is the default threshold.
- Items the user adds are mailed but not watched as buffs unless they are in the built-in buff table.
- "Minimum" is the amount the main should have; the number after each item in the user's list is that target.
- The marks in front of the Tank items (11, x, b12, b9...) are notes from a manual count and are ignored.
- "Firewater" is Winterfall Firewater, "Chili" is Dragonbreath Chili, "FAP" is Free Action Potion, "Repair Bot" is Field Repair Bot 74A, "Troll's Blood Elixir" is the Major version, "Rumsey Rum" is the plain one.
- "Dense/Weightsharp stones 10 each" is 10 Dense Sharpening Stones and 10 Dense Weightstones.
- All characters are on one game account and faction, so saved data is shared.
- What the main has in its own bank counts as held.
- Out of scope: taking items out of a bank, buying, crafting, gold.
