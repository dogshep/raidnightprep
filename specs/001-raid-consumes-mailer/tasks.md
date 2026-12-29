---
description: "Task list for the raid consumables mailer"
---

# Tasks: Raid consumables mailer

**Input**: Design documents from `/specs/001-raid-consumes-mailer/`

**Tests**: Included (constitution, principle IV).

## Phase 1: Setup

- [x] T001 Create `RaidNightPrep/RaidNightPrep.toc` for Interface 16001
- [x] T002 [P] Write the DPS and Tank lists and the soulbound and buff tables in `RaidNightPrep/Lists.lua` (`data-model.md` ListItem.want, 1 to 9999)
- [x] T003 [P] Write the simulated client in `tests/mock.lua`

## Phase 2: Foundational

- [x] T004 Targets, shortfall and stack picking in `RaidNightPrep/Core.lua`
- [x] T005 Saved data, full names (`data-model.md` Character.name) and side in `RaidNightPrep/Tracker.lua`

## Phase 3: User Story 1 - Top up my main (P1) 🎯 MVP

**Independent Test**: main has 8 of 20, bank toon has 40, one click mails 12.

- [x] T006 [US1] Tests for planning, stack picking, sending, multi-letter and failures in `tests/run.lua`
- [x] T007 [US1] Bag and bank snapshots in `RaidNightPrep/Tracker.lua`
- [x] T008 [US1] Split, attach, verify, mail in `RaidNightPrep/Sender.lua`
- [x] T009 [US1] Checklist window with one Send button in `RaidNightPrep/UI.lua`
- [x] T010 [US1] Open at a mailbox when there is something to send in `RaidNightPrep/Main.lua`

## Phase 4: User Story 2 - Do not send twice (P1)

**Independent Test**: a second bank toon has nothing left to send.

- [x] T011 [US2] Tests for letters on the way, partly taken, taken and returned in `tests/run.lua`
- [x] T012 [US2] Record letters and reconcile with the inbox in `RaidNightPrep/Tracker.lua`

## Phase 5: User Story 3 - See what is missing (P2)

- [x] T013 [US3] Status text and per-character tooltip in `RaidNightPrep/UI.lua`

## Phase 6: User Story 4 - Change the list (P2)

- [x] T014 [US4] Edit numbers, drag to add, 0 to remove, `/rnp add` and `/rnp reset` in `RaidNightPrep/UI.lua` and `RaidNightPrep/Main.lua`

## Phase 7: User Story 5 - Re-up buffs (P2)

**Independent Test**: Mongoose at 19 minutes with one in bags is offered; combat hides it.

- [x] T015 [US5] Tests for due rules, groups, weapons and combat in `tests/run.lua`
- [x] T016 [US5] Due rules in `RaidNightPrep/Core.lua`
- [x] T017 [US5] Panel with secure buttons in `RaidNightPrep/Buffs.lua`

## Phase 8: Polish

- [x] T018 `/rnp check`, `status`, `help`, `forget`, `clearmail` in `RaidNightPrep/Main.lua`
- [x] T019 [P] `README.md`, `LICENSE`
- [x] T020 Run `tests/run.lua` and install to the AddOns folder
- [ ] T021 In-game checklist in `quickstart.md` (Shep)

## Dependencies

Setup, then Foundational, then US1. US2 needs US1. US3, US4 and US5 need only Foundational and the window.
T002 and T003 can run in parallel. MVP is US1 plus US2, since US1 alone can double-send.
