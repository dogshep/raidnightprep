# Data Model

`RaidNightPrepDB`

| Field | Type | Notes |
|---|---|---|
| `version` | number | 1 |
| `nextTag` | number | next letter number, never reused |
| `chars` | map GUID to Character | |
| `lists` | map list name to array of ListItem | copied from `Lists.lua` on first run |
| `sendTo` | GUID or nil | raider last chosen |
| `point`, `buffPoint` | array | window positions |
| `buffMinutes` | number | reminder threshold, default 20, 0 is off |

**Character**

| Field | Type | Rules |
|---|---|---|
| `name` | string | full name, never empty |
| `side` | string | faction and ruleset; only characters with the same value are offered |
| `raider` | boolean | |
| `use` | map list name to true | at least one for a raider |
| `bags`, `bank` | map itemID to count | counts above 0 only |
| `mail` | array of Letter | letters on the way to this character |
| `updated` | time | |

**ListItem**: `id` (itemID), `want` (integer, 1 to 9999)

**Letter**: `tag`, `items` (map itemID to count), `sentAt`, `seen`

Letter states: on the way, then seen (contents follow the real inbox), then gone (taken, returned, or older than 31 days).
