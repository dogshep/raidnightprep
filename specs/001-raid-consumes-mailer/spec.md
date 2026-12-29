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

The DPS and Tank lists are built in. I pick one or both, change a number, add an item or remove one, in the window.

**Why this priority**: The lists change with raids, but the defaults already work.

**Independent Test**: Change a number and see the shortfall change at once.

**Acceptance Scenarios**:

1. **Given** both lists are ticked, **When** an item is on both, **Then** the larger number is the target.
2. **Given** I drag an item onto the window, **When** I drop it, **Then** it joins the ticked lists.
3. **Given** I set a number to 0, **When** I press Enter, **Then** the item leaves the ticked lists.

### Edge Cases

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

## Assumptions

- "Minimum" is the amount the main should have; the number after each item in the user's list is that target.
- The marks in front of the Tank items (11, x, b12, b9...) are notes from a manual count and are ignored.
- "Firewater" is Winterfall Firewater, "Chili" is Dragonbreath Chili, "FAP" is Free Action Potion, "Repair Bot" is Field Repair Bot 74A, "Troll's Blood Elixir" is the Major version, "Rumsey Rum" is the plain one.
- "Dense/Weightsharp stones 10 each" is 10 Dense Sharpening Stones and 10 Dense Weightstones.
- All characters are on one game account and faction, so saved data is shared.
- What the main has in its own bank counts as held.
- Buff reminders are out of scope: Shep already uses Nova Consumes Helper for that (decided 2026-12-29).
- Out of scope: taking items out of a bank, buying, crafting, gold.
