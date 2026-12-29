# Raid Night Prep Constitution

## Core Principles

### I. One Click, No Math
The normal flow is: open a mailbox on a bank toon, click once, done. The add-on does every
calculation. A new option needs a reason that a sensible default cannot cover.

### II. Never Send the Wrong Thing (NON-NEGOTIABLE)
Mail cannot be taken back. Nothing is mailed without a click by the player. Before each letter goes
out, its real attachments MUST be compared with what was planned, and any mismatch stops the send.
The recipient is always one of the player's own characters, addressed by full name.

### III. Honest Numbers
Counts come from the game, not from assumptions. Items already in the mail count towards the target.
When something cannot be done (soulbound, no bag space, no postage) the add-on says so in plain words.

### IV. Logic Is Testable Outside the Game
Decisions (what is short, which stacks to use) live in files that make no game calls. Everything else
is tested against a simulated client. A simulated client is not real play, and we say so.

### V. No Dependencies
Plain Lua and the client's own templates. No embedded libraries. API use is checked against the
exported UI source of the current WoW: Forever build, not against memory.

## Constraints
- Target client: WoW: Forever, Interface 16001 (1.60.1).
- Never read, open or change another add-on's data.

## Development Workflow
Spec Kit: specify, plan, tasks, implement. `lua5.1 tests/run.lua` MUST pass before each push.

## Governance
This document wins over other practices in the repo. Amend it in a pull request with a version bump.

**Version**: 1.0.0 | **Ratified**: 2026-12-29 | **Last Amended**: 2026-12-29
