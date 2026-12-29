# Research

Sources: Blizzard UI source for WoW: Forever build 1.60.1.71619 (Gethe/wow-ui-source, `forever` branch),
API lists from Ketho/BlizzardInterfaceResources (`forever`), and web pages where noted.

## Sending from an add-on
- **Decision**: `C_Container.PickupContainerItem` + `ClickSendMailItemButton()` + `SendMail(name, subject, body)`, one letter at a time, waiting for `MAIL_SEND_SUCCESS` or `MAIL_FAILED`.
- **Rationale**: These are the calls Blizzard's own Send tab makes, and TradeSkillMaster, which lists Interface 16001, uses the same sequence, several letters after one click.
- **Alternatives considered**: `UseContainerItem` (depends on which tab is open).
- **Risk**: Not proven in the live client by us. `/rnp check` and the in-game checklist cover it.

## Splitting stacks
- **Decision**: Split into an empty bag slot, wait for it to settle, then attach.
- **Alternatives considered**: Attaching the split stack straight from the cursor. Not confirmed to work.

## Character names
- **Decision**: Address mail to "First Surname" from `UnitNameUnmodified`, separator from `Constants.CharacterNameSeparatorConsts`. Identify characters by GUID.
- **Rationale**: Names have surnames in Forever. In the beta, mail that ignored the surname went to another character with the same first name; reported fixed in a 24 September beta build (epiccarry.com/blogs/?p=42432). Realm name and ID are announced to become empty (warcraft.wiki.gg, Patch 1.60.1 API changes), so neither is used.

## Delivery time
- **Decision**: Track sent letters and count them as covered.
- **Rationale**: Delivery takes about 60 minutes (same source).

## Tracking letters
- **Decision**: Number every letter in its subject ("Raid Night Prep #12"). On the raider's inbox, match numbers and read the real attachments.
- **Alternatives considered**: Clearing after an hour. Wrong when the main does not empty the mailbox.

## Bank contents
- **Decision**: `C_Item.GetItemCount(id, true)` minus the count without bank. Stored values change only while the bank is open.
- **Rationale**: Whether the client knows the bank before it is opened is unverified in Forever, and a false 0 must not overwrite a good number.

## Item IDs
Checked against the Forever data in the installed NovaConsumesHelper 1.52, except Field Repair Bot 74A
(18232, Wowhead). Nova calls 9206 "Elixir of Giants"; timesaver.gg lists it as "Elixir of Greater Strength" in Forever.
R.O.I.D.S. (8410), Lung Juice Cocktail (8411) and Ground Scorpok Assay (8412): metabot.gg shows the first and last as
"Binds when picked up", and Lung Juice is treated the same. `/rnp check` compares names with the client.

## Reading buffs
- **Decision**: `C_UnitAuras.GetPlayerAuraBySpellID` and `C_Item.GetWeaponEnchantInfo`, only when `C_Secrets.ShouldAurasBeSecret()` is false and out of combat.
- **Rationale**: The client marks aura data secret to add-ons in combat and encounters. NovaConsumesHelper 1.52, which supports Forever, holds its state the same way.
- **Alternatives considered**: AuraContainer (the game draws buffs itself, but it cannot tell us one is missing).

## Using the item from a click
- **Decision**: `SecureActionButtonTemplate` with `type=item`, plus `target-slot` 16 or 17 for stones.
- **Rationale**: Using items is protected. Secure buttons are the supported route, and their setup cannot change in combat, so the panel hides when combat starts.
- **Panel position**: The panel copies the character window's coordinates and is never anchored to it. Anchoring would make that window protected and break it in combat.
- The game may ask to confirm when a stone replaces an existing one. We do not click that for the user, because the same button could belong to another question.

## Buff rules in Forever
One flask, one Blasted Lands buff, one food, one alcohol; Dragonbreath Chili is separate; elixirs one per stat; stat elixirs last an hour,
Firewater 30 minutes, food 15, chili 10 (epiccarry.com, consumables stacking, read 2026-12-29). Spell IDs from NovaConsumesHelper's Forever data.
