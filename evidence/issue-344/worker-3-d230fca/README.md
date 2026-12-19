# Partial verify-close evidence for Orchestrator #344

Verifier: Sindri, worker-3. Tenant: BC290 / w129-13, CRONUS International Ltd. Date: 2026-12-19.

The verify-close is incomplete. Follow-ups: [AC2 timing #392](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/392) and [AC9 Icelandic footage #393](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/393). No product restriction failure is inferred from the UI harness errors.

## Pinned source and local packages

| Repository | Full source SHA | App and test versions |
|---|---|---|
| Orchestrator main | d230fca1d6962a895e77057b62967aef0fddb079 | 28.0.9.1303 |
| Core main | fde801659fa044a5bcffc120076f3adfd4003f6a | 28.0.26.1303 |

The Orchestrator head contains merge 195422de9f3986dab9c40dfd81c3073ffdafb50f. Both main SHAs were verified against GitHub before execution. Only the four local manifest versions changed; no source or translation edits were made. All packages were compiled by this verifier. Microsoft and freshly published dependency symbols came through `bc_dev_get_symbols` into the project's `.alpackages` under `/workspace/private`.

Old Foundation Tests was uninstalled with extension data deletion and unpublished. Foundation, Foundation Tests, Orchestrator and Orchestrator Tests were then published at tenant scope, in that order. `Test.Eula.Set {"approved":true}` ran after Foundation Tests. Installed extensions were read back after every publish. Data Shipping and its Tests were already present and are outside this verification.

Foundation and Foundation Tests compiled with 0 errors and 0 warnings. Orchestrator compiled with 0 errors/29 AL0432 warnings; its Tests with 0 errors/7 AL0432 warnings. These are the same obsolete targets accepted by [Architect comment 7657301912](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/pull/345#issuecomment-7657301912). The individual sites, current lines, columns and objects are in `compile.app.diagnostics.json` and `compile.testApp.diagnostics.json`. No warning suppression was added. Product compilation used CodeCop/UICop/AppSourceCop; the non-AppSource Orchestrator test app used CodeCop/UICop. Initial preparation errors were corrected by downloading two missing Microsoft test dependencies and removing the mistakenly selected AppSource distribution profile from the test-only app build.

## Evidence and limits

- AC1: shared-check call sites in `ac1-calls.txt`; the shared codeunit delegates to public Foundation probes, uses false for Force, and the scoped source has no Iceland dependency.
- AC6: `AGENTS.md` at the pinned head documents the shared-check/PermissionDenied rule for any future TableData message type. TableData has no message type; CopyMapping remains outside this verification.
- AC2: metadata count 2,625; the page's Normal/No-or-Pending selection count 2,236. The completed first-display-plus-hide timing is NOT_RUN. Both attempts timed out waiting for a disabled checkbox; a later read-only inspection showed disabled and enabled instances of the same control. See the two `ui-timing*.json` files and #392. No third attempt occurred.
- AC9 docs: met under ruling 7866701412; docs promotion #439 does not block #344. English footage is `list-and-refusal-1033.webm`, with stills `list-marks-1033.png` and `refused-open-1033.png`. The list pairs open Test Run Marker 96450 with restricted Setup 10077901; the worksheet refuses the latter before displaying rows. Recording began after sign-in. The Icelandic clip is NOT_RUN: the session remained English when its language URL parameter changed. See `ui-clips-attempt1.json` and #393.
- Licence-path verification: NOT_RUN, per standing rule.

The source/owner branch and #344 labels were not changed. This separate evidence branch contains no product changes. Runtime results and cleanup are recorded in the accompanying summary when available.

## Final runtime and cleanup result

Normal isolation: 946 passed / 0 failed / 0 skipped / 0 runner errors, matching all 946 methods across 74 codeunits. The 24 methods in codeunit 96449 include all 16 AC344 language-specific methods (eight scenarios in both 1033 and 1039). Disabled isolation (293 selected methods across six codeunits): INCOMPLETE. After 671,930 ms the runner reported ClientSession TimedOut, then its C/AL fallback rejected extensionId. Its reported failure is a runner diagnostic, not an identified AL assertion failure. See `runner-finding.md`, the two result files, `test-inventory.json` and `runtime-summary.json`. No full-suite green result is claimed.

All four verifier packages were uninstalled with extension data deletion and then unpublished. The post-cleanup extension read contains only the two pre-existing Data Shipping apps from publisher Origo. Browser and test sessions were closed. No gate-package lock was acquired.
