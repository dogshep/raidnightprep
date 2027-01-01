# Data Model

`RaidNightPrepDB`

| Field | Type | Notes |
|---|---|---|
| `version` | number | 2. Going from 1 to 2 replaces item 17048 with 21151 in saved lists |
| `nextTag` | number | next letter number, never reused |
| `chars` | map GUID to Character | |
| `lists` | map list name to array of ListItem | a starter from `Lists.lua` is copied here when it is first picked; saved lists are never replaced |
| `sendTo` | GUID or nil | raider last chosen |
| `point` | array | window position |

**Character**

| Field | Type | Rules |
|---|---|---|
| `name` | string | full name, never empty |
| `side` | string | faction and ruleset; only characters with the same value are offered |
| `raider` | boolean | |
| `class` | string | class token, to offer that class's starter lists first |
| `use` | map list name to true | the lists picked for this raider |
| `bags`, `bank` | map itemID to count | counts above 0 only |
| `mail` | array of Letter | letters on the way to this character |
| `updated` | time | |

**ListItem**: `id` (itemID), `want` (integer, 1 to 9999), `alts` (array of itemID or nil: other items that count towards the
same number), `pos` (integer or nil: place in the window, set once a row was moved; entries without one come last)

**Letter**: `tag`, `items` (map itemID to count), `sentAt`, `seen`

Letter states: on the way, then seen (contents follow the real inbox), then gone (taken, returned, or older than 31 days).
