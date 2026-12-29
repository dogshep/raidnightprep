# Research

Sources: Blizzard UI source for WoW: Forever build 1.60.1.71619 (Gethe/wow-ui-source, `forever` branch),
API lists from Ketho/BlizzardInterfaceResources (`forever`), and web pages where noted.

## Sending from an add-on
- **Decision**: `C_Container.PickupContainerItem` + `ClickSendMailItemButton()` + `SendMail(name, subject, body)`, one letter at a time, waiting for `MAIL_SEND_SUCCESS` or `MAIL_FAILED`.
- **Rationale**: These are the calls Blizzard's own Send tab makes, and TradeSkillMaster, which lists Interface 16001, uses the same sequence, several letters after one click.
- **Alternatives considered**: `UseContainerItem` (depends on which tab is open).
- **Risk**: Proven in game by Shep on 2026-12-29: 5 Free Action Potions, 1 letter.

## Splitting stacks
- **Decision**: Split into an empty bag slot, wait for it to settle, then attach.
- **Alternatives considered**: Attaching the split stack straight from the cursor. Not confirmed to work.

## Character names
- **Decision**: Address mail to "First Surname" from `UnitNameUnmodified`, separator from `Constants.CharacterNameSeparatorConsts`. Identify characters by GUID.
- **Rationale**: Names have surnames in Forever. In the beta, mail that ignored the surname went to another character with the same first name; reported fixed in a 24 September beta build (epiccarry.com/blogs/?p=42432). Realm name and ID are announced to become empty (warcraft.wiki.gg, Patch 1.60.1 API changes), so neither is used.

## Delivery time
- **Decision**: Track sent letters and count them as covered.
- **Rationale**: Mail between characters on one account is instant (confirmed in game by Shep, 2026-12-29; the 60 minutes in the source above is for other accounts). Tracking is still needed, because letters sit in the mailbox until the main takes them. No logic uses a delivery time.

## Tracking letters
- **Decision**: Number every letter in its subject ("Raid Night Prep #12"). On the raider's inbox, match numbers and read the real attachments.
- **Alternatives considered**: Clearing after an hour. Wrong when the main does not empty the mailbox.

## Bank contents
- **Decision**: `C_Item.GetItemCount(id, true)` minus the count without bank. Stored values are lowered only while the bank is open, and all bank items are noted then.
- **Rationale**: Whether the client knows the bank before it is opened is unverified in Forever, and a false 0 must not overwrite a good number.

## Item IDs
Checked against the Forever data in the installed NovaConsumesHelper 1.52, except Field Repair Bot 74A
(18232, Wowhead). Nova calls 9206 "Elixir of Giants"; timesaver.gg lists it as "Elixir of Greater Strength" in Forever.
R.O.I.D.S. (8410), Lung Juice Cocktail (8411) and Ground Scorpok Assay (8412): metabot.gg shows the first and last as
"Binds when picked up", and Lung Juice is treated the same. `/rnp check` compares names with the client.

## Taking items out of the bank
- **Decision**: Treat the character's bank tabs as containers (`Enum.BagIndex.CharacterBankTab_1` to `_9`), and move items with the same pick up, split and place calls as in the bags.
- **Rationale**: This is how the client's own Forever bank frame does it. It does not touch any window, so replacement bank windows make no difference.
- **Alternatives considered**: `UseContainerItem`, as a right click would. It always moves a whole stack.

## Starter lists
- **Decision**: One list per spec, from the class guides on Wowhead (`/forever/guide/classes/<class>/<spec>/enchants-consumables-pve-*`, read 2026-12-29; 28 guides, druid tanks have their own). Only item choices are used, no text.
- **Rationale**: Shep asked for this, so new players start with something that fits. The guides name items but not amounts.

## Finding the spec
- **Decision**: Points per talent tree from `C_Traits.GetGroupCurrencyInfo`, as the client's own talent window does. The tree with the most points wins. No points, a tie or an error: the player picks.
- **Rationale**: `C_SpecializationInfo.GetSpecialization()` always returns 1 in Forever (github.com/kaminaris/MaxDps/issues/50, github.com/kemicofa/highground/pull/310; the second has values read in the live client). Feral damage and feral tank share a tree, so feral starts on the damage list.

## The list menu
- **Decision**: `MenuUtil.CreateContextMenu` with checkboxes, the client's own menu.
