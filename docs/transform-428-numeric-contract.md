# Transform calculations: numeric carriers and precision

Issue #428 adds Add, Subtract, Multiply, Round, Sum, Count, Default and Join Lists. The public Help.Orchestrator.Get chapter contains their arguments and the two-step shipment-weight example. No new object IDs are allocated.

JSON numbers arrive through the platform JSON reader, which safely carries about 15 significant digits. Send longer inputs as invariant numeric text, for example `"a": "0.100000000000000001"`. Numeric text does not accept locale decimals or scientific notation. Numeric JSON tokens can serialize with an exponent, including `0.0000001`; these remain supported.

A calculation first tries a JSON numeric result and reads it back. If that changes the Decimal, invariant numeric text is used only when parsing it succeeds and reproduces the original Decimal. Otherwise the operation refuses the result. Later mappings and later runner steps accept that exact text as a numeric operand.

On BC 29, multiplying Decimals `123456789.123456789` and `1.000000001` produced `123456789.246913578`: the arithmetic already lost the remaining digits before serialization. The regression probe compares Decimals directly, without Format or JSON. The calculation guard therefore refuses results whose integer digits plus possible decimal places exceed 18. Multiply adds the operands’ decimal places; Add, Subtract and each Sum addition use their maximum. Operand trailing zeros do not count. This is conservative: even an exactly cancelling result can be refused. Round retains AL Round semantics. Free formulas are not included.

Issue #464 adds Divide, Min, Max and Absolute. Divide is defined as AL `Round(Left / Right, Precision, Direction)` with a required precision, rounded once. The unrounded quotient may have any number of decimals, otherwise 1 / 3 would fail; the guard counts the integer digits of the result plus the decimal places of the precision and refuses more than 18. A zero divisor has its own refusal. Min, Max and Absolute do not calculate new digits, so the guard does not apply. For a percentage multiply first and divide last: only the last operation rounds.

Verify validates selectors in all @_row references and in the source/reference arguments of the eight new operations. An array selector requires a property name and one nonnegative decimal-digit index ending the segment. Workspace references retain @_iter substitution; plain input and @_row paths do not substitute it. Default cannot hide malformed paths behind its fallback. Existing operations retain their other path behavior.

Regression evidence is named by `Scenario_428_AC1_ArithmeticPrecisionProbe`, `Scenario_428_AC1_PreciseTextAndSmallNumbers`, `Scenario_428_AC1_PreciseResultsThroughRunner` and `Scenario_428_AC6_MalformedSelectorsRefused` in units 96468 and 96469. The unchanged operation matrix, weight, 1,000-row, export/import, restricted-permission and localization scenarios run alongside them. The PR Current state records exact-head counts, bilingual MCP results, measured timing boundary and accepted compiler diagnostics.

The prior BIFT106-BILL XML equivalence and Web Client captures carry forward under ruling 7960163616: Join Lists, the Transforms page, its table and captions are unchanged by this amendment. No provider send is involved.

## Dates (#464)

Calculate Date and Days Between read and write `YYYY-MM-DD` only. A date with a time is refused, because `@_sys.today` is the day of the session while Format Date reads a time as UTC. Dates outside 1753-01-01 to 9999-12-31, the range Business Central can store, are refused as source and as result. The formula grammar (D, WD, W, M, Q, Y, C in upper case, digits, + and -) is checked before Business Central evaluates the formula in angle brackets, so that the session language is never used. Codeunit 10035508 `Transform Date ori` holds both.
