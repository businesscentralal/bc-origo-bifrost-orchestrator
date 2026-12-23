# Transform Lookup and Filter Text

Issue #429 adds two operations, so that a playbook reads values from another table once instead of once per line. The public Help.Orchestrator.Get chapter "Look up values from another table" holds the rules for users and the runnable example `LINE-LOOKUP`. This note holds what a developer needs.

## Lookup

| Field | Meaning |
|---|---|
| Source Path | value to find |
| Argument 1 | list: input path, `@workspace` or `@_row` reference |
| Argument 2 | property to match, dot path without brackets |
| Argument 3 | property to return, dot path without brackets |

- `Playbook Transform Exec ori` reads the list once into a dictionary per mapping. `Playbook Runner ori` holds one executor for a whole forEach step execution and calls `KeepIndexesBetweenRows`; without that call every Execute starts with an empty index.
- An index is kept only for a list in `@_initial` or in another step, named without `@_iter`. Lists in the input row, `@_row`, `@_current`, the run status and the step's own output are indexed again for each row.
- Internal event `OnAfterIndexLookupList` is raised once per list scan. Tests count it: one scan for 1,000 rows against 1,000 entries. The whole run, with its 1,001 step log entries, took 6 to 7 seconds as one `Orchestrator.Playbook.Run` round trip on a local Business Central 29 tenant.
- Keys are ordinal text in a dictionary. Numbers are normalized on their digits, never through Decimal or floating point. A number written with a fraction or an exponent and more than 15 significant digits is refused, because the platform reads such a number as floating point. A longer literal that the platform has already shortened to 15 digits or fewer cannot be recognized; send such values as text.
- No match becomes null only when `HasFallback` finds a later Default mapping in the step whose Source Path is exactly `@_row.<target>` and whose target does not overlap.

## Filter Text

A value is written as `'value'&?????`. Each part answers something measured through `Data.Records.Get` on Business Central 29, W1:

| Finding | What the filter does |
|---|---|
| Quotes make `\|`, `&`, `(`, `)`, `..`, `<`, `>`, `=`, `,` and `"` literal | value in quotes, embedded quotes doubled |
| Quotes do not stop `*`, `?` and `@`: `'GL0000045?'` selected ten records | a range from the value to itself, which selected none of them |
| The database takes `þ`=`th`, `æ`=`ae`, `ß`=`ss`, `œ`=`oe`, `ﬁ`=`fi` and `ab`=`ab ` as equal, also in a CONST | one `?` for each character, which fixes the length |
| A combining accent is not counted by `?`, and `Ａ` (full width) equals `A` | a value with such a character is refused |
| Foundation refuses a view whose parentheses are not in balance, and counts quoted ones | an extra term `''&')'` or `''&'('`; no value is both blank and a parenthesis, so it selects nothing |
| 2,090 constants were accepted and 2,200 refused ("up to about 2000 filter values"); 42,027 characters were accepted | fixed limits of 2,000 constants and 40,000 characters |

- A constant is a value, the second end of a range, a length or half of a balancing term. Most values take two, so the limit is about 1,000 different values.
- What remains: a record stored with a decomposed accent or in full width is equal to its ordinary twin for the database, and any filter on the twin selects it too.
- `Scenario_429_AC3_*` in codeunit 96468 compares the exact records that `Data.Records.Get` returns with near misses of every value, also through an embedded `@10.codes`.
