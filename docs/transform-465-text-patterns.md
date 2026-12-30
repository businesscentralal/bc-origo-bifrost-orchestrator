# Transform: trim, cut and match text (#465)

Codeunit 10035509 `Transform Text ori` holds the eight text operations. All arguments are constants; only
Source Path may be a reference.

| Operation | Argument 1 | Argument 2 | Result |
|---|---|---|---|
| Trim, Upper Case, Lower Case | | | text |
| Substring | start, from 1 | optional length | text |
| Regex Replace | pattern | replacement | text |
| Regex Extract | pattern | optional group, number or name | text, or null when a later Default allows no match |
| Regex Is Match | pattern | | JSON Boolean |
| Regex Extract All (#557) | pattern | optional groups separated by commas | list of `{"value":…}` |

Regex Extract All takes Argument 3: empty (each value once) or `KeepDuplicates`. A group can be named or numbered, also the number of a named group. An empty match and an empty value are left out, no match
gives an empty list, and more than 10,000 values stop the row. Values are compared as exact text.

## Decisions

- **Time limit.** 1,000 ms, the smallest limit that System Application's `Regex` accepts, set explicitly. The
  pattern is compiled in one try function and matched in another. A failure in the second is therefore reported
  as the time limit, and the platform text is never read. .NET applies the limit to each matching operation, not
  to the step. After a stop, `Playbook Transform Exec ori` remembers the mapping and refuses the later rows of
  the same step execution at once.
- **Patterns from data.** A pattern or group that starts with `@` is refused by the page, Verify and the run.
  `[@]` matches a literal @ at the start.
- **No match.** Regex Extract follows the rule of Lookup: null only when a later Default reads exactly
  `@_row.<target>`. A group that took no part in the match counts as no match; a group that matched an empty
  text gives an empty text.
- **Source.** Numbers and booleans become the same invariant text as a Lookup key. Missing, null, object and
  list values are refused. No refusal repeats the source value.
- **Letter case.** Turkish and Azerbaijani sessions pair i and I differently. The code replaces those letters
  itself before it calls `ToUpper` or `ToLower`, and keeps the dotless i and the dotted capital I as they are.

## Differences from Copy Table

| Copy Table | Transform |
|---|---|
| Substring needs a length | an empty length means the rest |
| a start beyond the source field length is refused | a start after the end gives an empty text |
| RegexReplace sets no options, so `(?i)` follows the user's culture | culture invariant |
| an error names table and field | an error names step, target, row and source |
