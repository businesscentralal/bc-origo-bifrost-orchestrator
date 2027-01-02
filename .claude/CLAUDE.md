# Extension: Bifrost Orchestrator

> **Story writers and checkers:** read [docs/big-picture.md](../docs/big-picture.md) first: scope, neighbours, standing design rules with date and source, and what a story in this repository must always state. The cross-app rules are on the portfolio page in the private support repository.

> Renamed 2026-09-06 from **Bifrost Nornir** (repository `bc-origo-bifrost-nornir`) to the
> descriptive name **Bifrost Orchestrator** (repository `bc-origo-bifrost-orchestrator`).
> Message-type keys (`Orchestrator.*`, `Help.Orchestrator.Get`) were already descriptive and
> did not change.

## Prefix
(none - objects use raw names with the mandatory `ori` suffix inside the `Origo.Bifrost.Orchestrator` namespace)

## Namespace
Origo.Bifrost.Orchestrator (tests: Origo.Bifrost.Orchestrator.Test)

## Object ID Range
App:   10035485-10035634 and 10035105-10035134 (second range since 25.12.2026, issue #463; first range extended down 03.12.2026 to absorb the ex-ODBC block 10035485-10035534, see issue #287 and the object ID ranges artifact https://claude.ai/artifact/WhVkArRSdEdq3eAjLuPqja; originally migrated from the legacy Orchestrator range 10076035-10076134, offset -40500)
Tests: 96400-96499 (moved 2026-09-05 from the originally proposed 96300-96399: that block
  collides with the still-unregistered `Cloud Events Gagnatorg - Tests` app, which also occupies
  96300-96399 on bc28-is/bc28-w1. Legacy Orchestrator test range was 93000-93099.)

### Object IDs in use / free
- #654: table 10035109 `Playbook Prepared Line ori` (temporary), fields 184–188 on `Playbook Step ori`. Tests `L654_*` extend 96407.
- #552: no product objects; test report 96452 `Test Marker Report ori` and permission set 96429 `Orch T MarkInd ori`.
- #623: test permission set 96435 `Orch T AppSet ori` grants only direct NAV App Setting read for the restricted Telegram setup-refusal caller. Tests extend 96422 and 96452.
- #600: page 10035111 `Playbook Confirm Details ori`. Tests `AC600_*` extend 96407 (no free test codeunit ID).
- #529: no product objects; test permission sets 96410-96422 and 96424-96427, tests `M19_*` in the existing codeunits, shared caller in 96457. `M19_EventSetupGet_Refused` adds test permission set 96437 `Orch T EventDoc ori`.
- #624: no new object IDs; internal event `OnBeforeSendRequest` on `Telegram Send ori` (10035586). Tests `T624_*` extend 96403 (now a manual subscriber with `TestHttpRequestPolicy = BlockOutboundRequests`).
- #560: codeunits 10035131 `Playbook Edit Lines ori`, 10035132 `Playbook Edit Verify ori` and 10035133 `Playbook UpdateRun Msg ori`, page 10035108 `Playbook Prepared Lines ori`, message type value 10035133, fields 181–183 on `Playbook Step ori`, field 114 on `Playbook Instance ori` (10035128 and 10035129 are used by PR #593). Tests `L560_*` extend 96407.
- #401: no product objects; test table 96407 `Card Charge Fixture ori`, enumextension 96449 `Card Charge Test Types ori`, message type values 96492-96496. Tests `AC401_*` in 96444 (no free test codeunit ID).
- #573: pages 10035487 `Playbook Event Guide ori` and 10035488 `Playbook Event Choices ori`, codeunit 10035125 `Playbook Event Guide ori`; test permission sets 96432 `Orch T SendPrf ori` and 96433 `Orch T Assert ori`. Tests `Guide573_*` in 96414 (no free test codeunit ID).
- #555: codeunits 10035128 `Playbook XSLT ori` and 10035129 `XSLT Check ori`, page 10035110 `Playbook Stylesheet ori`, field 70 `Stylesheet` on `Playbook Transform ori`, `Transform Operation ori` value 33. Tests `Scenario_555_*` extend 96468, 96469 and 96498 (no free test codeunit ID).
- #512: no product objects; test permission set 96409 `Guard Caller ori`, tests `AC512_*` in 96428.
- #559: codeunits 10035126 `Playbook Question ori` and 10035127 `Playbook Question Verify ori`, pages 10035106 `Playbook Answer ori` and 10035109 `Playbook Answer Choices ori`, fields 174–180 on `Playbook Step ori`, field 36 on `JQ Parameter ori` (10035125 is used by PR #585). Tests `Q559_*` extend 96407.
- #536: permission set 10035109 `BIFROST EmailSnd ori`; test permission set 96431 `Orch Mock Email ori`. Tests extend 96436 and 96452.
- #612: test permission set 96434 `Orch T Lock612 ori`; no product object IDs. Tests `Lock612_*` in 96455; `Ok Sample` (96410) holds the locks (action `TARGET`).
- #498: no new object IDs; `Copy Issue Code ori` value 28 `RecordLocked`. Tests `AC498_*` in 96408; the second session that holds the locks is `Ok Sample` (96410) with a `LOCK498|` parameter (no free test codeunit ID).
- #533: table 10035108 `Playbook Log Read Right ori`, permission set 10035108 `BIFROST PlaybLog ori`, codeunit 10035124 `Playbook Log Access ori` (10035107 table and permission set are used by PR #539). Tests extend 96495; test permission set 96430 `Orch T Execute ori`.
- #469: tables 10035105/10035106, page 10035105, permission sets 10035105/10035106, codeunits 10035116–10035122 and enumextension 10035106. Confirmation scenarios extend 96407 (`Confirm469_*`); its former free listing below was stale (already allocated by #426).
- #438: second block 10035105-10035134: codeunits 10035111 `Event Msg Handler ori`, 10035112 `Event List Msg ori`, 10035113 `Event Setup Get Msg ori`, 10035114 `Event Setup Set Msg ori`, 10035115 `Event Preview Msg ori`; message type values 10035112-10035115. Tests are `EventAC438_*` in 96414 (no free test codeunit ID).
- #465: codeunit 10035509 `Transform Text ori` (10035510-10035512 are used by PR #458); `Transform Operation ori` values 25-31. Tests extend 96468/96469.
- #464: codeunit 10035508 `Transform Date ori` (10035502-10035507 are used by PR #459); `Transform Operation ori` values 19-24. Tests extend 96468/96469.
- #431: codeunit 10035499 `Playbook XML ori`; `Transform Operation ori` values 17-18 (15-16 are reserved for Lookup and Filter Text, PR #452). Tests extend 96468/96469 (no free test codeunit ID).
- #384: codeunits 10035494 `Copy Parameters ori`, 10035495 `Copy Delete Registry ori`; enums 10035547 `Copy Read Isolation ori`, 10035548 `Copy Value Source ori`. Mapping fields 44–45; active field-rule fields 20–21; legacy field-mapping fields 29–30; temporary buffer fields 5–8; issue ordinals 21–25. AC384 tests extend 96476 because the test codeunit range is full; test permission set 96406 `Copy Source Edit ori` provides source RIM without delete.
- #355: no new product objects; test fixture tables 96404/96405 `Atomic Measure Source ori` / `Atomic Measure Target ori`; regression and manual sizing procedures extend test codeunit 96476. Mapping field 43, run fields 21–23, Scheduler Setup field 70, issue enum value 20.
- #356: no new object IDs; `Copy Table Run ori` field 25 `Job Queue Entry ID` + key `JobQueueEntry`; tests `AC356_*` in 96476.
- #286: tables 10035577/10035578 and pages 10035580/10035604/10035608 are Pending (28.0.9.0). Internal generator codeunit 10035622 and Copy Plan test codeunits 96465/96466 are deleted; their IDs are reserved, not reused. Retirement regressions use existing codeunit 96467.
- #321: codeunits 10035490 `Playbook Integrity ori` and 10035491 `Playbook Integrity Events ori`; child-table FlowField 321 `Step Exists`. No free test codeunit ID remains, so AC321 bilingual regression scenarios extend existing integrity/deletion codeunit 96450.
- #283 (native engine draft; runtime verification pending): product tables 10035547 `Copy Table Run ori`, 10035548 `Copy Table Run Issue ori`, 10035549 `Copy Key Map ori`; enums 10035544 `Copy Run Status ori`, 10035545 `Copy Issue Code ori`; permission set 10035542 `BIFROST CopyExec ori`. Engine codeunit 10035624 is reworked in place. Existing test fixture tables 96476–96478 retain their released names; #283 tests qualify the new product table references. Tests: existing codeunit 96476 `Data Copy Tests ori` (binding ruling 7525651792), with 96474/96459 regressions; marker fixture tables 96400 `Copy Marker Source ori`, 96401 `Copy Marker Target ori`, 96402 `Copy Marker Line Source ori`, 96403 `Copy Marker Line Target ori`; permission sets 96404 `Copy Marker Read ori`, 96405 `Copy Marker Wr ori` (free on main and no open PRs on 08.12.2026).
- #353: enum 10035546 `Copy Source Kind ori`, temporary table 10035550 `Copy Column Buffer ori`; fields 40-42 on `Copy Table Mapping ori`, field 7 on `Copy Key Map ori`; test table 96479 `Copy Exch Target ori`; tests `AC353_*` in 96476 and 96474 (no new codeunit).
- #285: codeunits 10035569 `Copy Preview Msg ori`, 10035485 `Copy Run Msg ori`, 10035486 `Copy Enqueue Msg ori`, 10035487 `Copy Run Get Msg ori`, 10035488 `Copy Msg Common ori`, 10035489 `Copy Msg Handler ori`; enum values in `MsgType.EnumExt ori`; tests `AC285_*` in 96476 (no free test codeunit ID is left in 96400-96499).
- #360: no new object IDs. `Copy Msg Handler ori` (10035489) skips the 5000-row cap when the invocation source is Dispatcher. Help and copy-contract text updated in 10035485, 10035486, 10035487, 10035569 and 10035576. Tests extend 96476.
- #301: no new object IDs; shared field-rule page, existing upgrade and copy engine; tests in 96474/96476/96459.
- #284 (Claude Code ruling 04.12.2026): codeunit 10035565 `Copy Mapping Check ori`; tables 10035541 `Copy Field Rule ori`, 10035545 `Copy Value Map ori`, 10035546 `Copy Value Map Entry ori`; enums 10035537, 10035540–10035543; permission set 10035541 `BIFROST CopyAuth ori`; test codeunit 96474 and fixture tables 96474–96475; permission sets 96474–96475 for source-read/target-write denial fixtures; empty run-name fixture tables 96476–96478. #290 must move its conflicting codeunit IDs. Released Copy Table/Field Mapping IDs and primary keys remain unchanged.
- Used app ids: 10035535-10035556, 10035559-10035562, 10035566-10035568, 10035570-10035572,
  10035574, 10035576, 10035579, 10035581-10035610.
  **Free: 10035557-10035558, 10035563-10035565, 10035569, 10035573, 10035575, 10035577-10035578,
  10035580, 10035611-10035634.**
  (10035606 = codeunit `Secrets ori`, added 2026-09-06 for the secret store migration;
  10035607 = codeunit `Orchestrator Registration ori`, added 2026-09-07 for the Bifröst
  application registry; 10035608 = codeunit `App Takeover State ori`, added 2026-09-15 for #21;
  10035609 = codeunit `Orch B1 Contract Parts ori` and 10035610 = codeunit `Orch B2 Contract Parts ori`,
  added 2026-09-29 for #56.)
- #261 (Table Data Management port): app tables 10035630-10035631, pages 10035627-10035631, codeunits 10035601, 10035602,
  10035604, 10035605, 10035608, permission set 10035540; test codeunit 96449, test permission set 96493 (checked against the
  sources of main on 2026-11-22; the free lists above are older than the sources, which are authoritative).
- #273: pageextension 10035538 `Overview Orchestrator ori`; test codeunit 96467 `Overview Navigation Tests ori`.
- #268: test codeunit 96463 `Table Data Nav Tests ori`.
- #266: its tests (`AC01`/`AC02` Copy Mapping indentation) are in 96463 since #422.
- #422 (split of 96476): test codeunits 96476 `Data Copy Tests ori` (Data Exchange source, plus the shared fixtures and manual subscribers), 96408 `Data Copy Job Tests ori`, 96424 `Data Copy Run Tests ori`, 96455 `Data Copy Playbook Tests ori`, 96459 `Data Copy Native Tests ori`, 96470 `Data Copy Read Tests ori`, 96475 `Data Copy Atomic Tests ori`. Keep each under 120 s in CI. Older notes saying "tests in 96476" now mean one of these.
- Codeunit 96407 is free; the other ids in 96400-96499 are in use. The list of free numbers below covers other object types only if the sources confirm it; the sources are authoritative.
  (96403 = codeunit `Orchestr Secret Tests`, added 2026-09-06; 96404 = codeunit `Test Upgrade`;
  96423 = codeunit `Orchestr Registration Tests`, added 2026-09-07; `Report Layout Msg Tests` moved into 96458;
  96425 = `App Takeover Tests`; 96426 = `App Takeover Probe Tests` (#21); 96428 = `Data Records Hint Tests` (#19);
  96450 = table `Test Run Marker` and report `Test Process Report`; 96451 = report `Test Failing Report`;
  96452 = `Orch B1 Contract Tests` and 96453 = `Orch B2 Contract Tests` (#56).
  96454 = `Report Boundary Tests ori` and report `Test Output Report ori` (PR #67 report validation regressions).
  96427 `Test No Source Read` permission set removed; codeunit 96427 `SE Run Msg Tests` remains allocated.)
- #262 Data Copy (port of Tools for Power Users): tables 10035632-10035633, pages 10035612-10035616,
  codeunits 10035577, 10035578, 10035580, 10035591, 10035623, 10035624, enum 10035625, enumextension 10035606;
  test codeunit 96476 `Data Copy Tests ori` (split by #422). Checked against main and open PR #264 (#261 Table Data) on 2026-11-22.
- #194: codeunit 96490 `Playbook Condition Path Tests` and fixture codeunit/enumextension 96491
  `Condition Response Msg ori` / `Condition Response Type ori`; #191: codeunit 96492 `Effect Audit Tests ori`
  (moved from 96490 after merging #194; checked against main and all open PR heads on 2026-11-17).
- Nothing was freed by the secret store migration: only table fields were removed
  (`Scheduler Setup ori` field 60, `Client Credentials ori` fields 30 and 40), no objects.
- Nothing was freed by the removal of `GetMessageHelpAsMarkdownDocument` (#57): the per-type builders
  left `Help ori` (10035576), which stays for the `Help.Orchestrator.Get` overview; no object was deleted.

## Setup Page and Secrets (Bifröst platform rules)
- `Setup JQ ori` (10035537) retains only `OrchestratorSetup` in `Apps` and its promoted actionref.
- `Overview Orchestrator ori` (10035538) extends `Bifrost ori` (Foundation >= 28.0.26, core#1878): Orchestrator
  setup and Playbooks `addafter(BifrostSetup)` in `NavSetup` with actionrefs in `Category_Setup`; `PlaybookExecutionLog` `addafter(RequestLog)` with an actionref in `Category_Messages`; `TableDataTool`, hidden `TableDataWorksheetTool` and `CopyTablesMappingTool` `addlast(NavTools)` with actionrefs in `Category_Tools`. The released `group(Tools)` and its actions stay under Setup, hidden (#364, #368). The actions retain the destination pages and permissions.
- `Scheduler Setup ori` (10035536) remains the application setup page, with client credentials,
  secrets and the setup wizard. It has no setup notification of its own.
- **Setup notifications live on Bifröst Setup only** (Foundation's `Setup ori`). This app raises no
  setup banner of its own - no HTTP banner, no missing-credentials banner, no "run the setup wizard"
  banner, on any page. Foundation aggregates them, one banner per topic naming the applications
  concerned, and each banner carries the single action *Start setup wizard*. The app makes itself
  known through codeunit `Orchestrator Registration ori` (10035607, `Access = Internal`), whose only
  subscriber answers `Codeunit::"App Registry ori", OnRegisterApps` with
  `AppRegistry.AddApp(Apps, AppInfo.Id(), AppInfo.Name(), Page::"Scheduler Setup ori")`. The
  subscriber parameter must be named `Apps` - AL matches event-subscriber parameters by name.
- **Secrets live in the Foundation secret store**, never in app-private IsolatedStorage. Codeunit
  `Secrets ori` (10035606, `Access = Internal`) is the only place that composes secret codes and calls
  `Secret Store ori`. Codes, all scope `Company`:

  | Code | Value |
  |---|---|
  | `TELEGRAM-BOT-TOKEN` | Telegram bot token |
  | `CREDENTIAL-<CODE>-CLIENT-ID` | OAuth 2.0 client id of a `Client Credentials ori` record |
  | `CREDENTIAL-<CODE>-CLIENT-SECRET` | OAuth 2.0 client secret of that record |

  `<CODE>` is the record code uppercased. The composed code must fit `Code[50]`, which leaves 25
  characters; a longer record code is shortened to its first 16 characters + `-` + the first 8 hex
  digits of its SHA256 hash, so long codes sharing a prefix stay distinct.
- `RegisterAll()` runs from `App Install ori`, `App Upgrade ori` and `Scheduler Setup ori.OnOpenPage`;
  `Register` is idempotent. `Client Credentials ori` registers on insert, moves both values on rename
  and clears both on delete.
- Pages never show or edit a secret. They show a non-editable **Set** / **Not set** status and offer
  *Set …* / *Clear …* actions calling `SetFromDialog`. The old masked fields and the `'***'` sentinel
  are gone.

### Deviations from the shared secret contract
- `Scheduler API Client ori` does **not** use codeunit `OAuth2`: every overload types the client id as
  `Text`, a stored secret is only available as `SecretText`, and `SecretText.Unwrap` is `OnPrem` only.
  The client credentials grant is therefore posted directly to the Entra token endpoint with a form
  body built by `SecretStrSubstNo`. Trade-off: Microsoft's MSAL token handling is not used (the app
  keeps its own 3500-second cache) and the access token from the JSON response is briefly a `Text`
  inside the `[NonDebuggable]` parsing procedure.

## Target BC Version
28.x (application/platform 28.0.0.0, runtime 17.0)

## Source Control
Platform: GitHub
Organization: businesscentralal
Repository: bc-origo-bifrost-orchestrator
Default branch: main

## Dependencies
- Bifrost Foundation (`7505e808-6e52-4b96-a328-82573391297a`, **28.0.0.100**) - the only AL dependency (≥ core#20 / PR #45; take-over probe ≥ core#43). `.AL-Go` core probing uses `release_status: latestBuild`.
  Bifrost Orchestrator does **not** depend on Bifrost Bragi (chat, language models, MCP Tool Server).

## Legacy take-over (#21)
- `App Takeover ori` (10035604) uses permission-tolerant probe via `TryProbeTakeOverPermissions` /
  `TryRunTakeOverAtInstall`; state seam `App Takeover State ori` (10035608) — telemetry-only skip
  (A1), never Foundation `Setup ori` migration reads; Telegram Bot Token ID mapping dropped (A2).

## Naming Rules
- Every object carries the `ori` suffix (AppSource mandatory affix), max 30 characters.
- The brand name "Bifrost" lives in the namespace, the app name, the permission sets
  (`BIFROST Orchestr ori`, `BIFROST OrchSet ori`, `BIFROST OrchMgt ori`, `BIFROST PlaybAdm ori`,
  `BIFROST PlaybVw ori`) and in user-facing captions - never as an object-name prefix.
- Permission-set object names have a hard 20-character ceiling (the `Role ID` is `Code[20]`).
  `BIFROST OrchSetup ori` would be 21, so the setup role is `BIFROST OrchSet ori`.
- Icelandic brand form: the app is **Bifröst stjórnandi** (genitive *Bifröst stjórnanda*,
  accusative *Bifröst stjórnandann*). English: **Bifrost Orchestrator**.
- The documentation slug stays `nornir` (`help`, `contextSensitiveHelpUrl`,
  `ContextSensitiveHelpPage = 'nornir-setup'`) until the folders under
  `businesscentralal/bifrost` are renamed. Do not change the slugs before the site is renamed -
  the published help pages would 404.
- The legacy `CE ` prefix is gone. Scheduling objects are named after what they do:
  `Scheduled Entry ori`, `Scheduler Setup ori`, `Scheduler Handler ori`, `Scheduler Mgt ori`,
  `Scheduler Events ori`, `Scheduler API Client ori`, `Scheduler Setup Wizard ori`, `Playbook ori`.
- Icelandic captions use "Bifröst".

## Development Standards

This project follows the **Origo BC Development Standards** (https://github.com/OrigoSoftwareSolutions/bc-dev-standards).

Before writing any AL code, load the relevant skills:
- **`bc-al-coding-standards`** - namespaces, XML docs, naming, formatting, performance, enums, Format/Evaluate, events, error handling, JSON, security
- **`bc-test-writer`** - test structure, AAA pattern, coverage checklists, mock patterns
- **`bc-documentation-writer`** - XML doc comments, markdown reference docs, help codeunits, sync rules

Agent context for this repository is in [AGENTS.md](../AGENTS.md).

Key rules always in effect:
- Namespace: `Origo.Bifrost.Orchestrator` at the top of every file
- XML documentation on every object and non-local procedure
- Bilingual captions (en-US + is-IS) on all user-facing text
- `SetLoadFields` on all record reads
- `Format(guid, 0, 4)` for GUIDs, `Format(value, 0, 9)` / `Evaluate(var, text, 9)` for culture-invariant serialization
- Never use `Format()` / `Evaluate()` on enum values - use `.Names()`, `.Ordinals()`, `.AsInteger()`, `.FromInteger()`
- Implementation = code + tests + documentation (help codeunit, HTML help)

## Development Environment
- Two COSMO Alpaca containers, both defined in `app/.vscode/launch.json` (git-ignored, the authority for
  instance ids): `launch: bc28-is` (Icelandic CRONUS IS, the legacy Cloud Events apps installed side by
  side, used for the MCP message-type tests) and `launch: bc28-w1` (W1, unit tests).
  Publish and run the unit tests on **both**; select the target with `-LaunchConfiguration 'launch: bc28-w1'`.
- Compile locally with alc.exe + CodeCop/UICop/AppSourceCop (symbols in `app/.alpackages`, test symbols in
  `test/.alpackages` including the freshly built Bifrost Foundation and Bifrost Orchestrator .app files).
- Publish and test without VS Code (pwsh 7, credential from the user-level env vars `BC28IS_USER` /
  `BC28IS_PASSWORD`, never from files - never write them into files, commands or chat), using the shared
  tooling in the Foundation repo:
  `..\..\OrigoSoftwareSolutions\bc-origo-bifrost-core\tools\Publish-BifrostApp.ps1 -AppFile <.app>` and
  `..\..\OrigoSoftwareSolutions\bc-origo-bifrost-core\tools\Run-BifrostTests.ps1`.
  Both read the instance from `app/.vscode/launch.json`; check it matches the MCP server's baseUrl before
  publishing.
- `AppSourceCop.json` sets `mandatoryAffixes`/`mandatorySuffix` to `ori` and the supported countries
  (IS, GB, DK, NO, SE, FI, DE, FR, NL, AT, CH, IE, PT, ES). Command-line alc does not raise AS0011 here -
  AL-Go CI is the gate, so check affixes yourself.

## Message Type Conventions
- Enum extension `MsgType.EnumExt ori` (10035536) extends Foundation's `Message Type ori` with 20 values.
  Keys keep the `Orchestrator.*` prefix (and `Help.Orchestrator.Get` as the help directory) - they are the
  published external API contract and must never be renamed or removed.
- Each type has an `<Area> <Verb> Msg ori` impl codeunit implementing `Msg Interface ori`, usually
  delegating to a shared `<Area> Msg Handler ori` under `app/src/MessageTypes/<Area>/`. The same codeunit
  implements `Msg Contract ori`: its chapters are the type's only help (`Help.Implementation.Get`); facts
  go in JSON chapters, explanation in `GetNotes`. There is no `GetMessageHelpAsMarkdownDocument` (#57).
  `Help ori` builds only the module overview that `Help.Orchestrator.Get` returns.
- Errors must be returned as `status = Error` with a helpful message through the Foundation argument;
  never let an unhandled exception reach the API.

## Playbook Conventions
- `Playbook Runner ori` walks the steps and creates a `Playbook Instance ori`;
  `Playbook Step Executor ori` resolves the request template against `Playbook Workspace ori` and calls
  `Msg Executor ori`.
- `Msg Executor ori` (10035603, `Access = Internal`, `SingleInstance`) is the **only** path from playbook
  code to Foundation's `Dispatcher ori`. It wraps the dispatch in a `Codeunit.Run` scope so a message type
  that commits or fails cannot abort the playbook run. Non-text responses are base64-encoded into a JSON
  envelope (`contentType`, `size`, `base64`).
- `Playbook Log Mgt ori` writes a `Playbook Step Log ori` per step with request, response and workspace
  snapshot. Retention policies for `Playbook Instance ori` and `Playbook Step Log ori` are registered by
  `App Install ori` / `App Upgrade ori`.
- The legacy field `Max Iterations` (field 71 on `Playbook Step ori`) was dropped on purpose - do not
  reintroduce it.

## Migration Notes
- Migrated 2026-09-05 from `Origo Cloud Events Orchestrator`
  (`D:\Git\Origo\OrigoSoftwareSolutions\bc-cloudevents-orchestrator`, still published and installed side by
  side) with the parameterised migration tooling in `bc-origo-bifrost-core/tools/migration/`.
- The chat integration was dropped: Foundation no longer contains the chat module (it moved to **Bifrost
  Bragi**), so the "Bifrost Chat" actions and chat FactBoxes were removed from `Playbooks ori`,
  `Playbook Card ori`, `Playbook Instances ori`, `Playbook Instance Card ori` and
  `Scheduled Entry Card ori`. Do not reintroduce chat or MCP Tool Server references.
- See [CHANGELOG.md](../CHANGELOG.md) for the full migration record.

## Test App Rules
- **The test app uses Bifröst Foundation's public API only.** Bifrost Orchestrator - Tests is not listed in
  Foundation's `app.json` `internalsVisibleTo` and must never be added back. A test that needs a
  message type executed runs it through the public `Dispatcher ori` (`Execute` for a lightweight
  dispatch, `EnqueueAndProcess` when the persisted queue row is needed); the dispatcher marks the
  call licensed itself, so the internal `SetLicensed` is never needed. An Impl may still be called
  directly on a temporary `Message Argument ori` when that Impl does not call `AssertIsLicensed`.

## Testing Through the MCP Server
- `invoke_message_type` / `get_message_type_help` / `get_records` / `set_records` on the `origo-bc-bc28-is`
  server reach this app through Foundation (route `origo/bifrost/v1.0`). Keep calls serial - parallel
  bursts crash the server. Test data uses the `BIFT-<letter>` prefix in CRONUS IS.
- Telegram and Email message types need the `TELEGRAM-BOT-TOKEN` secret (Bifröst secret store, entered
  on Bifrost Orchestrator Setup), a Telegram Chat ID on `Bifrost User Setup`, and enabled HTTP client requests.

## Documentation
- Documentation lives in businesscentralal/bifrost (site bifrost.origo.is); no Help/ or docs/ folders in
  this repo - deviation from the Origo PR gateway check 8 approved by the user 2026-09-06.
- `app.json` points at `https://businesscentralal.github.io/bifrost/en-us/nornir/` (help) and
  `https://businesscentralal.github.io/bifrost/{0}/help/nornir/` (context-sensitive help).
- `ContextSensitiveHelpPage` values are Docusaurus slugs without the `.html` extension - each one must
  match a page under `help/nornir/` in the site repo.

## Report capability objects (#5, merged 2026-10-19)

- App codeunits 10035611 `Report Layout Read Handler ori`, 10035612 `Report Layout List Msg ori`,
  10035613 `Report Layout Get Msg ori`, 10035614 `Report Parameters ori`; enum values 10035612/10035613.
- Tests: codeunit 96409 `Report Layout Read Tests ori`, codeunit 96431 `Report Parameter Tests ori`,
  fixture report 96455 `Layout Sample Report ori` (shares its number with codeunit 96455, a different object type).

## Worker-9 issue batch reservations (2026-10-13)

- #10: test codeunit 96407 `Entry Registration Tests ori`.
- #63: test codeunit 96408 `WhoAmI Contract Tests ori`; existing app codeunit 10035585.
- #59: app codeunit 10035554 `Playbook Effect Guard ori`; tests codeunit 96461 `Playbook Effect Tests ori`, enumextension 96461 (values 96461/96462) and fixture codeunit 96462 `Effect Contract Fixture ori` (96406/96430 were taken by other objects before #59 landed).
- #62: 10035557 and 96405 remain reserved to Claude; no custody transfer.

## Verify gap tests (#217 / PR #222)

- Test codeunit 96497 is reserved for `Playbook Verify Gaps Tests ori`. It moved
  from 96495 to avoid the allocations in sibling PRs #220 and #221.

## Report contract regression tests (#235)

- Test codeunit 96499 `Report Contract 235 Tests ori` verifies bilingual report/layout help and response contracts.

## Report output regression tests (#239)

- Test codeunit 96464 `Report Output 239 Tests ori` verifies format-specific MIME types and rendered byte lengths.

## Commit After Step (#288)

- No new object IDs: the group rules are internal procedures of `Playbook Effect Guard ori` (10035554) and the per-item
  scope is the `OnRun` trigger of `Playbook Runner ori` (10035547); table field 140 on `Playbook Step ori`.
  10035565, 10035569, 96474 and 96479 stay reserved for the Copy Table chain (#284/#285), Claude Code 04.12.2026.
- Tests: in `Playbook Runner Defects ori` (96485); fixture value 96466 `Test.Orchestrator.CommitGroupWrite` in enumextension
  96461, implemented by `Effect Contract Fixture ori` (96462, commit-group mode via `SetCommitGroupWrite`).

## Issue #289 object reservation

- Test codeunit 96483 `Delete Disabled Tests ori`: transactional disabled-step cleanup and Steps page actions. Test permission set 96483 `Cleanup ReadOnly ori` adds only table-object execute rights, no data writes. No new product objects.

## Issue #305 app status objects

- App codeunit 10035573 `Orchestrator App Status ori` reports read-only setup status to `Help.Apps.Get`.
- Test codeunit 96493 `Orch App Status Tests ori` covers Dispatcher detail/overview in 1033 and 1039 and foreign-app isolation.
- Codeunit 10035573 was free in main and the open PR heads; the absorbed ODBC block remains unused by this change.

## Issue #344 object reservation
- Internal codeunit 10035492 `Table Data Restriction ori`; shared table/field policy and temporary listing helpers.
- Regression tests `AC344_*` extend codeunit 96449 because 96400–96499 has no free test codeunit ID.
