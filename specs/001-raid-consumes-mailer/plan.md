# Implementation Plan: Raid consumables mailer

**Branch**: `claude/project-thread-q9pe5c` | **Date**: 2026-12-29 | **Spec**: [spec.md](./spec.md)

## Summary

A small add-on that snapshots each character's bags and bank into account-wide saved data. At a mailbox
it works out what the raider is short of, and on one click splits, attaches and mails exactly that.
A second small panel compares active buffs with the same lists and offers secure click-to-use buttons.

## Technical Context

**Language/Version**: Lua 5.1 (WoW client)

**Primary Dependencies**: None. Blizzard templates only.

**Storage**: `RaidNightPrepDB` (account-wide SavedVariables)

**Testing**: `lua5.1 tests/run.lua` against a simulated client, then a short in-game checklist

**Target Platform**: WoW: Forever, Interface 16001 (checked against UI source build 1.60.1.71619)

**Project Type**: Game add-on

**Performance Goals**: Full DPS list sent in under one minute; no per-frame work when idle

**Constraints**: 12 attachments a letter; about one hour delivery; each step waits for the client

**Scale/Scope**: Tens of characters, about 25 items

## Constitution Check

| Principle | Status |
|---|---|
| I. One Click, No Math | Pass: window opens itself, one Send button |
| II. Never Send the Wrong Thing | Pass: click required, attachments verified before each letter, own characters only |
| III. Honest Numbers | Pass: letters on the way tracked by number and reconciled with the real inbox |
| IV. Testable Outside the Game | Pass: `Core.lua` makes no game calls; the rest runs against a mock |
| II, for buffs | Pass: the add-on never uses an item by itself; the click does |
| V. No Dependencies | Pass |

Re-checked after design: no change.

## Project Structure

### Documentation (this feature)

```text
specs/001-raid-consumes-mailer/
├── spec.md  plan.md  research.md  data-model.md  quickstart.md  tasks.md
├── checklists/requirements.md
└── contracts/commands.md
```

### Source Code (repository root)

```text
RaidNightPrep/            # the folder that goes into Interface/AddOns
├── RaidNightPrep.toc
├── Lists.lua             # default DPS and Tank lists
├── Core.lua              # pure logic: targets, shortfall, stack picking
├── Tracker.lua           # snapshots and letters on the way
├── Sender.lua            # split, attach, verify, mail
├── UI.lua                # checklist window
├── Buffs.lua             # buff reminder with secure buttons
└── Main.lua              # events, slash commands, self-check
tests/
├── mock.lua              # simulated client
└── run.lua
```

**Structure Decision**: One flat add-on folder, so installing is copying that folder.
