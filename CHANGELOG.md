## Unreleased — #658 (the refusal of Orchestrator.EventSetup.Get names the table)
- A caller who cannot read the settings of a Document Sent line is told "You do not have permission to read the table Playbook Event Document." (is-IS: "Þú hefur ekki heimild til að lesa töfluna Skjal atburðar."). The code `PermissionDenied`, the parameter `data.code`, the next step and the rights needed are unchanged. The help errors chapter lists the new text.
- One unused label removed. No new objects or message types.

## Unreleased — #552 (a missing table right is answered with PermissionDenied)

- 20 message types answer `PermissionDenied`, name the table and give a next step in the call language, instead of Business Central's permission error: `Orchestrator.CopyRun.Get`, `Email.Send`, `Entry.Register`, `Entry.Restart`, `Entry.Run`, `Entry.Schedule`, `JobQueueEntry.Restart`, `JobQueueEntry.RestartIfNeeded`, `Playbook.Run`, `Playbook.Enqueue`, `Playbook.Schedule`, `Playbook.Verify`, `Workspace.Preview`, `Report.Get`, `Report.Run`, `Report.SaveAs`, `ReportLayout.Set`, `Status.Restart`, `Status.RestartIfNeeded` and `Telegram.Message` (all `Orchestrator.`). Their help errors chapters list the code.
- `Orchestrator.Report.Run` answers a refused right with the code and keeps `reportId`. `Orchestrator.Report.SaveAs` stages nothing and returns no file after a refusal. Other report errors are answered as before.
- The right is read of the named table, an indirect right included. Rights missing deeper (write rights, other tables), outside the two report runs, keep Business Central's error. No shipped permission set grants execute on codeunit 10035600.
- No new product objects, permissions or message types. Test objects: report 96452 `Test Marker Report ori` and permission set 96429 `Orch T MarkInd ori`.
## Unreleased — #529 (rights test for Orchestrator.EventSetup.Get)
- Tests only, no change for users: `M19_EventSetupGet_Refused` in 96414 dispatches the type in 1033 and 1039 as a caller without the right to the Document Sent settings, then with read on that one table. Test permission set 96437 `Orch T EventDoc ori`.
## Unreleased — #654 (confirmation step: remove lines and edit allowed columns in a staged file)
- New settings on a Wait for Confirmation step: **Editable File**, **Lines May Be Removed**, **Shown Properties**, **Total Property** and **Total By** (fields 184–188). The list can be inside a staged JSON file, which is held with the run; confirming makes a new file with the lines that are left and the changed values. A file without changes keeps its exact bytes.
- `Orchestrator.Playbook.UpdateRun` takes `remove`, the complete list of line keys that are out; `lines` is now optional. The answer adds `removedLines` and `remaining`. `GetRun` adds `mayRemove`, `shown`, `removed`, `removedCount`, `remaining` and `totals`. Later steps read `@<step>.data` and `@<step>.removed`.
- **Prepared Lines** shows the shown properties, the editable ones and the line key, with totals, lines left, **Remove Lines** and **Put Back Lines**, a **Search** field, and filters on the columns.
- The limit of 1,000 lines of #560 is removed (Gunnar, 01.01.2027). The limit of 1,000 choices of a question is unchanged.
- In a changed file the way a number is written may differ (1500.00 comes back with one decimal), and a number with more than about 15 significant digits can lose digits (20 digits keep 17), also in a line that was not changed; write such values as text.
- A number in Total Property that is too large to add up (more than 999,999,999,999,999.99 in all) stops the step before it waits, and is refused in an update. Total By masks secret-like properties inside an object or a list. When `GetRun` is above 1 MB only because of the workspace or the files, the refusal says to use `include ["editable"]`. **Prepared Lines** opens also when a shown number is larger than Business Central can format.
- `GetRun` keeps large grouped totals from blocking line pages: `editable.totalsCount` always counts all groups; `editable.totals` is complete or omitted with a translated next step before size refusals. Read all groups through `include ["totals"]` alone, with `skip`/`take` and version-aware paging. Group labels are cut after masking to 250 characters, with `byCut` and `linePosition` to read the full value, without merging equal prefixes. No page or permission changes.
- New table 10035109 `Playbook Prepared Line ori` (temporary). Tests `L654_*` in 96407.
- The playbook help describes the new settings, with a payment file as the example, and suggests at most 10,000 lines in a file and 5,000 in the workspace, from measured times.

## Unreleased — #652 (Close Abandoned Runs closes only runs the list shows)
- **Close Abandoned Runs** in the Playbook Execution Log keeps the filters and marks of the list. Before, a filter on Status or Started At was replaced, and a list opened from **Runs to Confirm** was not respected, so runs the list did not show were closed.
- The action needs modify rights to Playbook Instance, as **Stop Waiting Run** does.
- No new objects, message types, labels or permissions. Changes in codeunit 10035549 and page 10035550; tests `Close652_*` in 96496.

## Unreleased — #644 (Transform XML and prepared lines: silent cases and wrong texts)
- **Transform XML**: a row that has both a stylesheet and a path in Argument 1 now stops the run with the reason Verify gives. Before, the run used the path and ignored the stylesheet without a word. **A playbook that has both and runs today stops after the update: remove one of them.** `Orchestrator.Playbook.Verify` finds such rows.
- **Prepared Lines**: when someone else changes the lines while the page is open, the page opens again with the newest lines and your edits on top, and names the values that both of you changed. Choose OK again to save. Before, the page closed and the edits were lost. The other refusals close the page with their reason, as before.
- **Prepared Lines** says why it cannot open when the playbook changed while the run waited. Before, the action did nothing.
- The help says which white space a stylesheet writes, and the help and the refusal say that `xsl:with-param` counts towards the limit of variables and parameters. The limit is the same.
- Corrected the caption of enum 10035539 (Playbook Instance Status) and the tooltip of Step Kind in the step log. Texts in English and Icelandic; the help is in English.
- No new objects, message types, parameters or permissions. Tests `L644_*` in 96407 and `Scenario_644_*` in 96468.

## Unreleased — #623 (Telegram setup refusals)

- `Orchestrator.Telegram.Message` returns `PreconditionFailed` with a next step in the call language when HTTP requests are disabled, the bot token is absent, or the calling user has no Telegram Chat ID. A missing Bifrost User Setup record returns the same refusal as an empty Chat ID. Existing error texts and permission errors are preserved.
- The English help errors chapter lists the three setup refusals. Tests in 96422 cover all four states in 1033 and 1039; 96452 checks the complete help chapter. Test permission set 96435 `Orch T AppSet ori` supplies only direct NAV App Setting read to the restricted caller; product permissions stay unchanged.

## Unreleased — #612 (a playbook run that a lock ended says whether it can be started again)
- `Orchestrator.Playbook.Run`: when the step named by `failedStepNo` failed on a deadlock or a lock timeout, the answer adds `errorCode` `RecordLocked` and `nextStep`. The text says that the whole run can be started again only when nothing from the run was saved and no step that ran reaches outside Business Central; otherwise it says that part of the run may be done and names the first step that did not complete. The run is never repeated automatically. Other failures answer as before. The help names every message type that counts as inside Business Central; all others, such as `Help.Apps.Get`, do not. The same holds for a step that sends `"expectedCount": "@preview"` and for a Transform step that meets a lock. No new object, parameter or message type.
- No new product objects. Test permission set 96434 `Orch T Lock612 ori`; tests `Lock612_*` in 96455.

## Unreleased — #633 (next steps for refused copy runs)
- `Orchestrator.CopyMapping.Run` now explains whether to wait for an active run or which batch runs can be resumed, in English and Icelandic. The `PreconditionFailed` code and `Blocked` name stay the same. A blocked mapping keeps its existing next step.
- Refusal causes survive nested engine calls and are cleared for each operation. No new objects or permission changes. Changes in codeunits 10035488, 10035489 and 10035624; bilingual dispatcher tests in 96424.
## Unreleased — #624 (tests that send a Telegram message)
- Tests only, no change for users: `T624_*` in 96403 run `Orchestrator.Telegram.Message` past the setup checks. They answer the request themselves and check the POST, the answer, the error in English and Icelandic, and that the bot token is in no answer or error text.
- `Telegram Send ori` (10035586) has a new internal event, `OnBeforeSendRequest`, that only the test app can subscribe to. It never carries the bot token or the address. No new objects or labels.

## Unreleased — #630 (Schedule Now writes to the Activity Log)
## Unreleased — #629 and #630 (copy mapping texts and scheduling activity)
- **Conflict Mode**, **Match Strategy** and **On Error** now show words in English: Insert Only, Insert or Modify, Modify Only, Skip Existing, Primary Key, Key Map and Skip Row. The value names are unchanged, so requests that send for example `InsertOrModify` or `onError:SkipRow` work as before.
- `Data.Records.Get` on Copy Table Mapping returns the new texts under `fields` in an English call, for example `Insert or Modify` instead of `InsertOrModify`. `Data.Records.Set` accepts the text, the name and the number.
- The Icelandic caption of **Data Template Code** is now **Kóði gagnasniðmáts**, and its tooltip uses the same word. No new objects, fields or parameters. Tests `AC629_*` in 96474 and 96475.
- With **Log Job Queue Activity** on, scheduling an entry by hand (Schedule Now, the API page, `Orchestrator.Entry.Schedule` and `Orchestrator.Entry.Restart` of an entry on hold) now writes **Task Scheduled** to the activity log of the entry. Before, only the management job wrote it. The Emit Telemetry setting is read for these callers too.
- Limit: a user without the right to write table Activity Log still schedules, but no line is written. No permission set changes, no new objects or labels. Tests `T630_*` in 96411.
## Unreleased — #600 (Playbook Execution Log: the list first, the confirmation in FactBoxes)
- The page **Playbook Execution Log** now shows only the list. The title, the text and the expiry of the confirmation, and the prepared files, are in two FactBoxes. They are shown only when the selected run waits for confirmation, and they follow the selected line.
- When a filter or a search empties the list, nothing of the earlier run stays in the FactBoxes. Only their captions can remain.
- **Workspace** and **Waiting Runs** are no longer on this page. The run card shows the workspace, and the view **Waiting for Confirmation** lists the waiting runs.
- Confirm, Reject and the other actions, the columns, the views and the permissions are unchanged. The help of the playbook message types says where the details and the workspace are shown.
- New page 10035111 `Playbook Confirm Details ori`. Tests `AC600_*` in 96407.

## Unreleased — #632 (a type can say that it commits when it runs)
- A message type whose effect contract says `"commits": true` can no longer be a member of a **Commit After Step** group, because a later failure could not undo it. It is refused when its app declares it; until then it works as before.
- Verify reports `CommitGroupSelfCommitting`, and a run is refused before any step of the group runs. **Run `Orchestrator.Playbook.Verify` on playbooks that have Commit After Step off.**
- The refusal of a type that commits now says what to do: turn Commit After Step on for the step and for the step before it.
- A `commits` value that is not true or false is refused as an invalid effect contract. Help and the field tooltip state the rule. No new objects, message types or parameters. Tests `Declared*` and `HelpStatesWhichStepsMustCommit` in 96461.

## Unreleased — #635 (whole numbers do not depend on the session format)
- `Orchestrator.CopyMapping.Preview`, `.Run`, `.Enqueue` and `Orchestrator.CopyRun.Get`: a fractional number in a whole-number parameter (`sampleSize`, `expectedCount`, `version`, `batchSize`, `last`, `waitSeconds`, `maxWaitMinutes`) is now refused with `InvalidParameterFormat` in every session. Before, a session with Icelandic formats read `1.5` as 15. Whole numbers are read as before, also when written as `61.0`.
- `Orchestrator.Playbook.Verify`: `1.8` as the table of a `Data.Records.Get` step is no longer read as table 18 in such a session.
- The errors chapters of the four types name fractional numbers; `Orchestrator.CopyRun.Get` has a new `InvalidParameterFormat` entry. No new objects, labels or translations. Tests `Scenario_AC01_*` to `Scenario_AC28_*` in 96424 and 96497.

## Unreleased — #639 (the step log shows why a called playbook failed)
- When a step runs another playbook, that playbook fails and the Success condition of the step does not hold, Error Text now shows the condition and then the error of the called playbook. Before, it showed only the condition, so you had to open the other run to find the cause. The same text is shown on the calling run and for each item of a repeating step.
- A long text is cut at the end of the called error. When the called playbook gives no error text, the step says so. Steps that do not run another playbook, checks that answer no, and playbooks stopped by Stop with error show the same text as before.
- The tooltips of Error Text and Outcome in the step log say what the fields hold, in English and Icelandic, and so do the help of `Orchestrator.Playbook.GetRun` and the playbook guide. No new objects, fields or parameters. Tests `Called639_*` in 96430.
## Unreleased — #636 (maintenance: CodeCop and UICop in the build)
- The build runs CodeCop and UICop for the app and the test app, and their warnings are fixed. Copy Plan Card, Webhook Event Setup, Playbook Event Params and Playbook Event Doc now state explicitly that they are not searchable; they were not found by search before either, and they open from the same pages as before. No new objects, texts or behaviour changes.

## Unreleased — #628 (what can be reviewed on prepared lines)
- The help now says that **Prepared Lines** shows the line key and the properties that may be changed. Other values, such as the amount, stay unchanged and can be read in **Workspace** on the run. It advises including a description or explaining the lines in the confirmation text, without making a property editable just to show it.
- Icelandic refusals to answer or change another user's run use Business Central's term **heimildasamstæða**. Who may confirm or change the lines stays the same.
- No new objects, message types or parameters. Tests `C628_*` extend codeunit 96407.

## Unreleased — #626 (Start conditions on a later step of a commit group)
- `Orchestrator.Playbook.Verify` has a new warning, `CommitGroupStartConditionIgnored`: a step has Start conditions but is not the first step of its commit group. A run ignores them; only the Start conditions of the first step decide whether the group starts. The next step says how to correct the playbook, in English and Icelandic.
- `Orchestrator.Playbook.Run`, `Orchestrator.Playbook.Schedule` and the Schedule action check a playbook before they start it, so an existing playbook with such conditions is refused there until it is corrected or `ignoreWarnings` is true (the action asks). Existing schedules, `Orchestrator.Playbook.Enqueue` and job queue runs are not affected, and the run itself is unchanged.
- The help of commit groups and of Verify lists the warning. No new objects, fields or parameters. Tests `Scenario_AC01_*` to `Scenario_AC13_*` in 96485.

## Unreleased — #551 (every refusal in the help of the copy mapping types)
- The errors chapters of `Orchestrator.CopyMapping.Preview`, `.Run` and `.Enqueue` now list every refusal the type can answer. New entries: `sourceFilter`, the Data Exchange entry, `InvalidParameterFormat`, `ClassificationFailed`, `SetupModeRequired`, `ForegroundOnly`, `ParameterUnknown` of a stored rule and `Failed`. Preview also gets `level`, `sampleSize` and `VersionChanged`; Run an unsupported `onError`, `batchSize`, `resume` and `Blocked` of a run; Enqueue `DeleteSourceNotAllowed` and an `expectedCount` that does not match.
- Preview declares the optional parameter `onError`, which it already read: `SkipRow` is refused when the preview is atomic, and any other value is ignored. Side effect: Foundation no longer adds its `UnknownParameter` warning for `onError` on Preview, and `strict:true` no longer refuses it.
- The parameters `code` and `id` of Preview and Run say that one of them is required.
- Help text only; the answers are otherwise unchanged. No new objects. Tests `AC551_*` in 96424.

## Unreleased — #594 (refusal of a data.code with the wrong JSON type)
- `Orchestrator.EventSetup.Get`, `Orchestrator.EventSetup.Set` and `Orchestrator.Event.Preview` now answer `InvalidParameterFormat` when `data.code` is an object or a list. Before, they answered `MissingParameter` although a code was sent. A code that is null or empty, or left out in Set and Preview, still answers `MissingParameter`.
- The help of the three types lists every refusal of `data.code`. No new objects, labels or translations. Tests `Scenario594_*` in 96414.
## Unreleased — #560 (change prepared lines before a run is confirmed)
- A **Wait for Confirmation** step has three new settings, fields 181–183 on `Playbook Step ori`: **Editable List**, **Line Key** and **Editable Properties**. They are hidden columns on the playbook steps. The list is copied when the run stops, and only the named properties can change. A step without an editable list works as before, also for a run that waited during the update.
- New message type `Orchestrator.Playbook.UpdateRun` (write): changes lines of your own waiting run, all or nothing, and answers with the new version.
- `Orchestrator.Playbook.GetRun` returns `editable` with the version, the lines and what has changed; `include` takes `editable`. `Orchestrator.Playbook.Resume` takes `version`, which is required to confirm a step with an editable list.
- New page **Prepared Lines**, opened from the run list and the run card. **Confirm** opens it first when the step has an editable list, and the user confirms the version the page showed.
- Later steps read the current list at `@<step>.data`, also in a forEach step. A changed value is data and never a reference.
- The step log has the original list and every change with who and when, from the moment the run stops.
- `Orchestrator.Playbook.Verify` has new findings `EditableListPathInvalid`, `EditableListSourceDisabled`, `EditableLineKeyInvalid`, `EditablePropertiesInvalid` and `EditableSettingsWithoutList`, and reports a reference to `data` on a step without an editable list as `UnknownFieldReference`.
- New: codeunits 10035131 `Playbook Edit Lines ori`, 10035132 `Playbook Edit Verify ori` and 10035133 `Playbook UpdateRun Msg ori`, page 10035108 `Playbook Prepared Lines ori`, message type value 10035133, field 114 `List Version` on `Playbook Instance ori`. Tests `L560_*` in 96407.

## Unreleased — #506 (copy mapping lookup by `code` or `id`)
- `Orchestrator.CopyMapping.Preview`, `.Run`, `.Enqueue` and `Orchestrator.CopyRun.Get`: an `id` that is not a GUID is now refused with `InvalidParameter` and parameter `id`, not as a missing `code`. The `MissingParameter` text says that `code` or `id` can be sent. A GUID that matches no mapping of yours is `RecordNotFound` with parameter `id`.
- The help of the four types lists `MissingParameter` and the `id` refusal. No new objects or parameters. Tests `AC506_*` in 96424.

## Unreleased — #603 (document sending profile guidance)
- The last Document Sent guide step now says to choose the sending profile on the customer or vendor and leave the send dialog options as they are, in English and Icelandic.
- The refusal for a profile without an enabled event line says to send with the profile unchanged. Updated the event guide documentation and Icelandic translations. No behaviour changes or new object IDs.

# Changelog

## Unreleased — #543 (confirmation sources and the full permission set)
- The run card shows Answer Source in the reader's language: Run log / Keyrsluskrá and Message type / Skilaboðagerð. Existing and new stored audit values stay unchanged, blank stays blank and unknown values are shown as stored. The raw field cannot be added through personalization.
- The full Orchestrator role includes internal confirmation access, so a starter can inspect prepared files and confirm or reject their own run on the card and through GetRun/Resume. Rights to answer another user's run remain separate. Corrected the full-role description to identify its separate capability sets.
- No new object IDs. Tests `Confirm543_*` extend codeunit 96407; existing cue grants are retained.

## Unreleased — #616 (deleting a Data Exchange entry does not wait for another import)
- Two files imported at the same time with different mappings no longer stop each other. When one import deleted its Data Exchange entry, it could wait for the other import and fail with a lock timeout, and the whole playbook run was rolled back. The delete now touches only the rows of its own entry.
- As before, the internal key map rows of an entry are deleted together with the entry, and both come back if the run is rolled back.
- No new objects, fields, message types or parameters. Tests `AC616_*` in 96408.

## Unreleased — #614 (check before sending a document again)
- The notes in the help of `Purchase.Order.Send`, `Sales.OrderConfirmation.Send` and `Sales.Quote.Send` now say what to check when a call gives no answer: `No. Printed` on the document compared with the value from before the call, on a quote also `Quote Sent to Customer`, and with an e-mail profile also Sent Emails, the Email Outbox and Job Queue Entries. `No. Printed` is a sign, not proof.
- Help text only: a retry still sends again, `idempotent` is still false, and requests and answers are unchanged. No new objects. Test `SendHelp_TellsToCheckBeforeSendingAgain` in 96472.

## Unreleased — #607 (help lists `status` of a staged answer)
- The help of `Orchestrator.Report.SaveAs`, `Sales.OrderConfirmation.Pdf`, `Sales.Quote.Pdf` and `Purchase.Order.Pdf` now lists `status` and says that it is present only when the file is saved for later use (staged). The staged examples show `"status":"Success"`.
- `Orchestrator.Report.SaveAs` also lists `warnings`, which a staged answer has when the request holds an unknown data key or a subject.
- Help text only; the answers are unchanged. No new objects. Tests `Scenario607_*` in 96464 and the three PDF test codeunits.

## Unreleased — #597 (ODBC-IMPORT README describes paging)
- The ODBC-IMPORT playbook README no longer says there is no paging. It describes `pageKey` of `ODBC.Query.Run` (Bifrost ODBC 28.0.1 or later), the limits per page and for the staged file, what to change in step 10, and what to do with 28.0.0. Markdown only; the templates are unchanged.

## Unreleased — #534 amendment (long headline with an already named problem)
- A failed step reserves space for its actual step number, so a near-full headline that already names the first problem keeps the whole remaining-problem count in the step, run, Run/Resume/GetRun answers and run card. A count that cannot fit is omitted whole. English and Icelandic boundary regressions extend codeunit 96430. No new object IDs.

## Unreleased — #608 (the customer of a sent shipment in the preview)
- The preview of a **Document Sent** line no longer presents one customer as certain for a posted shipment whose sell-to and bill-to customers differ. **Post and Send** on the sales order gives the sell-to customer, **Send** on the posted shipment the bill-to customer. `Orchestrator.Event.Preview` has a new optional response field `note`, and the **Preview** action shows the same text under the request. `customerNo` in the preview is still the bill-to customer.
- The event itself is unchanged. With the same customer in both fields the preview is as before.
- The table is in the help of `Orchestrator.Event.Preview`, `Help.Orchestrator.Get` and `docs/playbook-events.md`; `Orchestrator.Event.List` describes `customerNo` in the same way. No new object IDs. Tests `Sent608_*` in 96414.

## Unreleased — #606 (sent documents and background job rights)
- Tests cover sending a posted sales invoice through an Async Document Sent line with `ORCH NOJQ POST ORI`: sending succeeds, no job is queued, the notification names the invoice and telemetry records the missing job rights. The same user with `BIFROST EventUse ori` queues exactly one job. Both tests first check the effective insert permission and clean their fixtures.
- Compile cleanup: eight existing copy-job test diagnostics in codeunit 96408 use locked labels without changing their text or assertions.
- Test-only change in codeunit 96414 `Enqueue Playbook Tests`; no new object IDs or product changes.
## Unreleased — #601 (help examples that can be copied and run)
- The help examples of `Orchestrator.Report.Run` and `Orchestrator.Entry.Run` now send `expectedCount` 1. Without it, the copied request was answered with `ConfirmationRequired` when **Require Confirmation for Irreversible Messages** is on.
- The failure example of `Orchestrator.Report.Run` uses report 99003805, which stops on its missing Starting Date. The success example shows `usedPreset` false. Both titles say that no preset is saved for the calling user.
- Help text only; the message types work as before. No new objects. Test `IrreversibleTypes_EveryExampleRequestCarriesExpectedCount` in 96492.
## Unreleased — #401 (three sample playbooks for monthly card charges)
- New sample playbook `CARD-CHARGE-MONTH`: selects the open invoices with a table view, once, and starts the charge. With nothing to charge the run ends Completed.
- New sample playbook `CARD-CHARGE-DAILY`: continues the batches that have been started, releases invoices the card cannot pay to another payment method, and lists cards that expire, charges with an unknown outcome, batches nobody has started and lines that still wait. It never makes a new selection and never charges an Unknown line again. Its lists are read page by page (needs #589 and #604).
- New sample playbook `CARD-CHARGE-RELEASE`: CARD-CHARGE-DAILY calls it once per invoice line; it finds the line, then rereads and releases it in one commit group (steps 20–30). Start conditions on the first group member skip lines already released; Success conditions on the reread reject a line that has changed. Both language guides specify the commit settings and step-number ordering.
- Without `BIFROST TCharge ori` or `BIFROST TToken ori` the run ends as Failed with the reason in the step log, and there is no new try in the same run.
- They use message types of Bifrost Iceland Treasury. The guides are in English and Icelandic and name the permissions, the schedule and who reads the report. Keep the fallback payment method out of the table view, as the sample does.
- No product objects. Tests `AC401_*` in 96444 with scripted `Test.CardCharge.*` and `Test.CardToken.List` types; new test objects: table 96407 `Card Charge Fixture ori`, enumextension 96449 `Card Charge Test Types ori` (values 96492-96496).

## Unreleased — #604 (a paged step also accepts `total`)
- A paged playbook step reads the row count from `noOfRecords` as before. When the answer has no `noOfRecords`, `total` is used if the same answer also has `skip` and `take` as whole numbers. An invalid `noOfRecords` still fails the step.
- The error of a refused page names both fields. No new object, field, parameter or message type. Tests `PagedStep_Total*`, `PagedStep_InvalidNoOfRecordsBesideTotal_Refused` and `PagedStep_ZeroInTotal_Completes` in `Playbook Run Msg Tests`.
## Unreleased — #555 (Transform XML with an XSLT stylesheet)
- Fixed: XML and referenced stylesheets with long leading whitespace are recognized within the existing size limits. Runtime argument refusals retain the first explanation. Argument 3 help now states that Transform XML requires it to be empty. Regression tests extend codeunit 96468; no new object IDs.
- New Transform operation **Transform XML** (is-IS: **Umbreyta XML**, enum value 33 of `Transform Operation ori`): converts XML with an XSLT 1.0 stylesheet into XML, text or HTML. The stylesheet comes from the row, from a staging id, or from a value of an earlier step (XML text or base64). The result is text.
- New field 70 `Stylesheet` on `Playbook Transform ori`, with **Edit Stylesheet**, **Import Stylesheet** and **Export Stylesheet** on **Transform Fields**. It goes with the playbook in export and import. A changed stylesheet ends a run that waits, as other changes of the playbook do.
- A stylesheet that could stop the service is refused before it runs: templates that can start themselves without going down in the XML, and stylesheets over the limits listed in the help. `Orchestrator.Playbook.Verify` makes the same checks for a stylesheet on the row, with the new findings `TransformStylesheetMissing` and `TransformStylesheetInvalid`. For a stylesheet from an earlier step it can only check the path, and says so with `TransformStylesheetNotChecked`, a finding with the new severity `info` that never stops a run or a schedule.
- New objects: codeunits 10035128 `Playbook XSLT ori` and 10035129 `XSLT Check ori`, page 10035110 `Playbook Stylesheet ori`. Tests `Scenario_555_*` in 96468, 96469 and 96498.

## Unreleased — #574 (playbook run figures on the Bifröst page)
- The **Playbook Runs** part on the Bifröst page gets **Runs (24 h)**, **Failed Runs (24 h)**, **Running Now** and **Waiting**. Each opens **Playbook Execution Log** with the runs it counted, newest first. **Runs to Confirm** is unchanged.
- The part is now shown to a user who may open the page **Playbook Cues** (`AccessByPermission` on the page instead of the run table). **BIFROST Orchestr ori** gets that page. **BIFROST EventAdm ori** is unchanged, so a user with only that set does not see the part.
- Two new non-unique keys on **Playbook Instance ori** (`"Started At", Status` and `Status`). No new fields, message types or parameters.
- New codeunit 10035130 `Playbook Run Cues ori`. Tests `Cue574_*` in 96407.
## Unreleased — #589 (a playbook keeps its own workspace when it calls another playbook)
- Fixed: after a step with `Orchestrator.Playbook.Run`, later steps, conditions and rounds of the calling playbook read the values of the called playbook, or nothing. The calling playbook now continues with its own workspace (`_run`, `_steps`, `_sys`, `_initial` and the step values) after every call, whatever the outcome: single, For Each and search steps, also in a paged block, and steps with a preview count.
- **Changed:** values of the called playbook can no longer be read from the workspace after the call. Read the fields of the response with **Result Log Paths**, for example `playbookStatus>called`. The step results of the called playbook are in the step log of its `instanceId`.
- **Changed:** a playbook whose own earlier step failed now ends Failed, also when a playbook it calls later succeeds.
- **Changed:** a called playbook that ends Failed makes the calling run Failed, also from a Check step whose condition holds, unless the calling step has **Exclude From Run Status**. The calling step keeps its status and path; its log row holds the error of the called run, and the run error names the calling step with that error. A step in a paged block that calls a playbook on every page marks the run once, when the step has its final answer.
- The help of `Orchestrator.Playbook.Run` and the playbook guide describe this. No new objects. Tests `Call589_*` in 96430 and 96414.

## Unreleased — #559 (a confirmation step can ask the user to choose or type a value)
- A **Wait for Confirmation** step has seven new settings, fields 174–180 on `Playbook Step ori`: **Answer Name**, **Answer Label**, **Choices From**, **Choice Property**, **Allow Another Value**, **Answer Required** and **Answer Pattern**. They are hidden columns on the playbook steps; show them with page customization. A step without an answer name works as before, also for a run that waited during the update.
- **Confirm** on the run opens a dialog where the user picks one of the choices or types a value. Cancel leaves the run waiting. Reject asks for nothing.
- `Orchestrator.Playbook.GetRun` returns `question` for a waiting run with a question. `Orchestrator.Playbook.Resume` takes `answer`, for example `{"plate":"AB123"}`. Both ways use the same check, and a refused answer changes nothing.
- Later steps read `@<step>.answer.<name>`. The run log shows the answer, who gave it and when; a secret-like name is masked.
- `Orchestrator.Playbook.Verify` has new findings `AnswerNameInvalid`, `AnswerChoicesPathInvalid`, `AnswerPatternInvalid`, `AnswerWithoutChoices`, `AnswerSettingsWithoutName` and `UnknownFieldReference`.
- **Changed:** a reference in a request template is filled in once. Text that comes from a value, such as `@10.x` or `{{...}}` in an answer, is sent as it is and not read as a reference.
- **Changed:** when a playbook step starts another playbook with `Orchestrator.Playbook.Run` or `.Enqueue`, the request counts as filled in. A step without a request template sends it unchanged. A request from outside is filled in as before.
- Fixed: a run failed with "An invalid argument was passed to a 'List' data type method." when a start condition skipped a confirmation step.
- New: codeunits 10035126 `Playbook Question ori` and 10035127 `Playbook Question Verify ori`, pages 10035106 `Playbook Answer ori` and 10035109 `Playbook Answer Choices ori`, field 36 on `JQ Parameter ori`. Sample playbook `PLATE-QUESTION`. Tests `Q559_*` in 96407.

## Unreleased — #545 (Answered By on the run card)
- Tests that **Answered By** on **Playbook Execution Detail** is empty while a run waits, shows the user name (never a security ID) after confirm or reject, and is empty for a deleted or unknown user, also for a user with only playbook view rights. The behaviour itself came with #511 and #535. No new objects. Tests `AC545_*` in 96407.
## Unreleased — #519 (a copy run does not wait for a run of an unrelated mapping)
- A run of one mapping no longer meets the locks of an uncommitted copy run of another mapping, standalone or in a Commit After Step group. Execution takes an update lock on its own mapping row and reads other mappings at ReadCommitted; opening a run locks only its own run rows, not the run table. Saving a mapping keeps the locked duplicate-code check.
- In a Commit After Step group, `Last Copy Time` is written right after the group has committed, not inside its transaction. It holds the finish time of the run, is written only while the caller still owns the mapping, and is not written when the group rolls back.
- No retry, no queue, no new objects, fields, message contracts or user-facing texts. Tests `AC519_*` in codeunit 96408 with the holder in 96410.

## Unreleased — #566 (complete the permission-set reference)
- Both README permission-set tables now list every assignable set with its existing object ID and purpose. The Permissions table describes copy authoring and execution, event setup and optional background queueing rights, rejection and confirmation of others' runs, and read-only Table Data access.
- Documentation only; no permission grants or objects change, and no new object IDs are allocated.

## Unreleased — #590 (the management job runs around the clock)
- A new management job has no starting time and no ending time. It was created with a starting time of 08:00, so the first run of a playbook scheduled for 07:30, and a restart after an error at night, could wait until 08:00.
- **Restart Job Queue**, the setup wizard, `Orchestrator.Status.Restart`, `Orchestrator.Status.RestartIfNeeded` and the upgrade of a job in Error keep the starting and ending time that are on the job.
- **After the update:** existing installations keep 08:00 until someone clears it. Open **Job Queue Orchestrator Status** on **Bifrost Orchestrator Setup** and clear **Starting Time** on the job.
- `Orchestrator.Playbook.Schedule` answers with `warnings` (`OutsideManagementJobHours`), and the **Schedule Playbook** dialog shows a message, when the schedule starts outside the hours of the management job. The schedule is saved. English and Icelandic.
- No new objects. Tests `AC590_*` in 96415, 96419, 96443 and 96451.

## Unreleased — #580 (a sending profile with no channel is refused)
- `Sales.Quote.Send`, `Sales.OrderConfirmation.Send` and `Purchase.Order.Send` answered "Document sent successfully." for a document sending profile with Printer, E-Mail, Disk and Electronic Document all set to No. They now refuse it with `PreconditionFailed` and parameter `documentSendingProfile`, in English and Icelandic, before anything is sent or written. A quote keeps its **Quote Sent to Customer** value.
- **After the update:** a caller or playbook step that uses such a profile now gets an error and follows its failure setting. An extension that sends on its own from the send events of such a profile is refused too. A profile whose only channel is Bifröst Playbook still works.
- Quotes that got a time in **Quote Sent to Customer** from such a call keep it.
- The help lists the refusal; the help of `Sales.Quote.Send` says that a successful call fills in Quote Sent to Customer. No new objects. Tests in 96472 and 96414.
## Unreleased — #548 (confirming a copy run while setup mode is on)
- **Confirm** on the run log (card and list) now continues the run in the session when setup mode is on for the playbook source and an `Orchestrator.CopyMapping.Run` or `Preview` step can follow the confirmation, and says so. Before, the job failed with `ForegroundOnly` and the run was lost.
- `Orchestrator.Playbook.Resume` with `background` true is refused in that case (`PreconditionFailed`, parameter `background`, expected `false`); the run stays waiting. When setup mode cannot be read, both act the same way.
- Without setup mode, or without such a step, the run continues in a background job as before.
- No new objects. Tests `Issue548_*` in 96407.

## Unreleased — #579 (coded refusals for ReportLayout, Report.Run and Report.SaveAs)
- `Orchestrator.ReportLayout.Set`, `Get` and `List` answer a wrong request with `MissingParameter`, `InvalidParameter`, `InvalidParameterFormat`, `RecordNotFound` or `PreconditionFailed` instead of `BusinessCentralError`, with `parameter`, `expected` and `nextStep`.
- The request page `parameters` refusals of `Orchestrator.Report.Run` and `SaveAs` do the same, with `parameter` `parameters`, `parameters.<name>` or `requestPageXml`.
- Error texts, the order of the checks and what counts as sent are unchanged. Errors Business Central raises stay `BusinessCentralError`. The help error lists name the codes. No new objects. Tests `*579*` in 96409, 96417, 96431, 96458 and 96494.

## Unreleased — #581 (next step on three refusals of Orchestrator.EventSetup.Set)
- An unknown playbook, an unknown property and a code over 20 characters now answer with a `nextStep`, in English and Icelandic. The long code also answers with `expected`; `Orchestrator.EventSetup.Get` and `Orchestrator.Event.Preview` do the same for a long code.
- Codes, parameter names and error texts are unchanged. No new objects. Test `Scenario_581_*` in 96414.
## Unreleased — #573 (a guide that sets up an event)
- New action **Set Up Event** (is-IS: **Setja upp atburð**) on **Bifrost Playbook Events**. The guide asks for the event, the playbook and how it runs, and shows what it will make before **Finish**. *Document Sent* is offered first; for it the guide also asks for the documents and the document sending profile, and can make a new profile.
- **Finish** makes everything or nothing. Lines that already exist are named, not changed and not made again. A new profile is never made the default, and no existing profile, customer or vendor is changed.
- A line for another event is made turned off, and the settings of the event open when it has any.
- `BIFROST EventAdm ori` gives the guide. Making a new sending profile also needs the right to Business Central's document sending profiles; without read permission on them only other events can be set up.
- New objects: page 10035487 `Playbook Event Guide ori`, page 10035488 `Playbook Event Choices ori`, codeunit 10035125 `Playbook Event Guide ori`. Tests `Guide573_*` in 96414, test permission sets 96432 and 96433.

## Unreleased — #578 (onError and batchSize of one run are not saved on the copy mapping)
- `Orchestrator.CopyMapping.Run` no longer saves the `onError` and `batchSize` parameters on the copy mapping. They apply to that call only, as the help says, also for a resumed run.
- **After the update:** check On Error and Batch Size on mappings that were run with these parameters. An earlier run may have changed them, and the previous values are not stored.
- No new objects, fields or texts. Tests `AC578_*` in 96475.

## Unreleased — #570 (AllowInCustomizations on 11 table fields)
- `Never`: `JQ Parameter ori`."Language ID", `Playbook Instance ori`."Answered By".
- `AsReadOnly`: `Playbook Instance ori`."Answered At" and "Answer Reason", `Playbook Event Doc ori`.Document and "Sending Profile Code", `Scheduler Setup ori`."Atomic Max Rows".
- `AsReadWrite`: `Playbook Step ori`."Confirmation Title", "Confirmation Text", "Confirmation Files" and "Confirmation Hours".
- The property only controls whether page customization can add the field. Existing page controls are unchanged. No new object IDs.
## Unreleased — #572 (open Playbook Events from the playbook pages)
- **Bifrost Playbook Events** is no longer found with search. It opens with the new action **Playbook Events** on **Bifrost Orchestrator Setup**, **Bifröst**, **Bifrost Playbooks** and the playbook card. The card shows only the lines of that playbook, and a new line gets the playbook. A user without the right to the page does not see the action.
- The page has the chat FactBox, with the current line as its context.
- Texts that send a person to the page name the way to it. No message type, field or object changed.

## Unreleased — #558 (stop a repeating step at the first success)
- New setting **Stop At First Success** (is-IS: **Hætta við fyrsta árangur**), field 71 on table `Playbook Step ori`, for a repeating `Check` step that sends a message. Off by default.
- The items run in order until one meets the Success conditions. `RecordNotFound` and a condition that is not met try the next item; any other error fails the step. No hit takes **Next Step No. (Failure)** without failing the run.
- Later steps read `@<step>.first.item` and `@<step>.first.response`. In a paged block no page is read after the hit.
- `Orchestrator.Playbook.Verify` has new findings `StopAtFirstSuccessNotApplicable`, `StopAtFirstSuccessFailureInBlock`, `StopAtFirstSuccessTwiceInBlock`, `StopOnItemErrorIgnored` and `FirstReferenceNotAvailable`.
- No new app objects. Tests are in `Playbook Gate Tests` (96437).
## Unreleased — #575 (a repeating step that uses @_current on its own)
- `Orchestrator.Playbook.Verify` and `Orchestrator.Playbook.Run` no longer fail with "An invalid argument was passed to a 'List' data type method." when a repeating step uses `@_current` on its own. The step verifies and each iteration sends the current element.
- Verify no longer fails on a text that starts with digits and a dot before `@_iter` (for example `12.@_iter.x`). No new objects. Tests in 96421 and 96439.

## Unreleased — #546 (expiry time of a confirmation)
- The text for an expired confirmation now shows the time as `YYYY-MM-DD HH:mm UTC`, for example `2026-04-03 08:32 UTC`, in English and Icelandic: in the answer of `Orchestrator.Playbook.Resume`, in the error stored on the run and in `error` of `Orchestrator.Playbook.GetRun`. It was written in the regional format of the service session, without a time zone. The field `expiresAt` is unchanged. No new objects.

## Unreleased — #496, #499, #494 (copy mapping: resume, ended session, trial counts)
- #496: `Blocked` and `Description` no longer raise the Version of a copy mapping. A copy that `Blocked` stops ends with issue code `Blocked` (it was `VersionChanged`) and can be resumed when the mapping is open again. When `resume` is refused because the mapping changed, the next step says that the run cannot be resumed and how to copy the remaining rows. Runs that were stopped by blocking before this version stay refused.
- #499: `Orchestrator.CopyRun.Get` answers a run whose session has ended as `Stopped`, with `stopPolling` true and a `nextStep`: by run, by job and in the list. The stored run is not changed.
- #494: level `trial` of `Orchestrator.CopyMapping.Preview` counts an existing row without a changed value as `wouldSkip`, as the run does. The help says that `simulate` does not compare values.
- #496: the Version also stays the same for a mapping with a source view. Every save of such a mapping raised it before.
- No new objects. Tests `AC496_*`, `AC499_*` and `AC494_*` in 96424, and `AC496_FilteredMappingKeepsVersion` in 96474.
- is-IS: ný næstu skref þegar ekki er hægt að halda keyrslu áfram og þegar lotu keyrslu er lokið.

## Unreleased — #527 (coded refusals of Playbook.Schedule and Event.Preview)
- `Orchestrator.Playbook.Schedule` refuses a playbook that is already scheduled with `PreconditionFailed`, the parameter `playbookCode` and a next step that says how to open and remove the orchestrator entry. It answered `BusinessCentralError` before. The error text is unchanged.
- `Orchestrator.Event.Preview` refuses a bad `days`, `webhook`, `webhook.source` or `webhook.type` with `InvalidParameter` (outside the range or too long) or `InvalidParameterFormat` (wrong type), and names the parameter as `data.<name>`. It answered `BusinessCentralError` before. Values that were accepted are still accepted.
- The errors in the help of the two types say the same. No new objects. Tests `AC527_*` in 96415 and 96447.
## Unreleased — #536 (who can send an e-mail draft)
- `Orchestrator.Email.Send` sends a draft for the user who created it, for users who are assigned the new permission set `BIFROST EmailSnd ori` and for SUPER. Everyone else is refused with `PermissionDenied` before anything is sent, and the draft stays unchanged. Until now the SystemId of the draft was enough.
- **After the update:** setups and playbooks where one user drafts and another sends, including a person who confirms a playbook run that another user's draft belongs to, need the new set for the user who sends.
- New object: permission set 10035109 `BIFROST EmailSnd ori`. No other set includes it.
- Solves the known issue of 07.09.2026 that the ownership of the draft was not checked.
## Unreleased — #557 (Regex Extract All)
- New Transform operation **Regex Extract All** (enum value 32 of `Transform Operation ori`): every match of a pattern, or the joined groups in Argument 2, as a list of objects with the property `value`. Argument 3 `KeepDuplicates` keeps repeated values. At most 10,000 values. An empty match gives no value, and a named group can also be given by its number.
- No new objects. Existing operations are unchanged. Tests `Scenario_557_*` in 96468 and 96469.

## Unreleased — #553 (Orchestrator.Email.Send says when the email was not sent)
- `Orchestrator.Email.Send` answers with an error when Business Central could not send the email: code `BusinessCentralError`, the reason from the Email Outbox, and the next step. It answered `Success` before. The draft stays in the Email Outbox and the same `outboxSystemId` can be sent again.
- **Playbooks:** a step with this type now fails when the send fails, and the run follows the failure setting of the step. Such a run was Completed before.
- **Sending account:** the email goes out from the account the draft was saved for. It went out from the account of the default scenario before, so drafts for another `emailScenario` now have another sender. A draft without an account is still sent from the default account.
- When Business Central queues the email (rate or concurrency limit), the answer is `Success` with the new fields `sendStatus` = `Queued` and `message`. Business Central sends it later by itself: do not send it again. Other successful answers are unchanged.
- No new objects. Tests `AC553_*` in 96486.
## Unreleased — #563 (Result Log Paths on the playbook card)
- The Steps part of **Playbook Card** shows **Result Log Paths** next to **Summary Paths**, editable in the same cases, so a person can see and set what later steps read. Changing it while a run waits counts as a playbook change, as before.
- No new field, message type, parameter or object.

## Unreleased — #537 (rights to read the event setup)
- `Orchestrator.EventSetup.Get` refuses with `PermissionDenied` when the answer includes a Document Sent line and the caller cannot read `Playbook Event Doc ori`. Without `data.code` the whole list is refused. The caller got Business Central's own permission error before. Every other line can be read by every user, as before.
- The errors of `Orchestrator.EventSetup.Get` name the event Document Sent. `Orchestrator.Event.Preview` no longer lists a refusal for reading the event setup, which could not happen; its refusal for the tables of the event is unchanged.
- No new objects or texts. Tests `Scenario_AC01`–`AC11` in 96414.

## Unreleased — #530 (setup-mode master data writes)
- An approved source in the active setup window can write Scheduled Entry Notification Recipient and Report Request Preset, including Base64 request-page XML and other-user presets. Preset responses contain keys only; reads stay restricted.
- Job Queue User ID on both tables, mapping Version/Version Pending/system fields, playbook run state, confirmation files and copy run logs stay closed. Explicit Field Access restrictions and BC permissions still apply.
- Added bilingual wizard scope and updated English help and README. No new object IDs; guards 10035557/10035590 and tests 96405/96428 extended.
## Unreleased — #549 (@collect:N directly in a Transform mapping)

- A Transform mapping now reads `@collect:N` directly, as a request template does: Source Path of Copy, Count, Sum, Filter Text, Join Lists and Default, Argument 1 of Join Lists, Lookup and Default, and Argument 2 of Join Lists. Verify accepted the Source Path before, but the run failed with "the value is missing".
- `Orchestrator.Playbook.Verify` now reports `TransformSourceUnknown` for `@collect:N` in any other position, when N is not a number, and when step N has no Iterate Array Path.
- The help for Transform steps says how to pass all iterations of a forEach step. No new objects.
## Unreleased — #529 (tests: a caller without the right is refused)
- 25 message types have a test `M19_*_Refused` in their existing test codeunit: a caller without the table right gets an error that names the table, in 1033 and 1039, and the same caller with that one right succeeds or stops at one pinned later error. Each test accepts one form of refusal only: the code `PermissionDenied` with the exact table, the raised Business Central error, or for `Orchestrator.Report.Run` that error returned with the status `Error`. Each test also checks that the refusal shows no value of its test record, where it has one, and that no row changed in the denied table or the tables these types write to. Test code only: no change to the product.
- New test permission sets 96410-96422 and 96424-96427. `Orch Dispatch Helper ori` (96457) is now a test codeunit, because it lowers permissions.
- Not covered: `Orchestrator.EventSetup.Get`, `Orchestrator.ReportLayout.List` and `Orchestrator.ReportLayout.Get` answer a caller with no table right.
- `.github/AL-Go-Settings.json`: pull request builds always compile the product app and the test app from source (`incrementalBuilds.onPull_Request` is `false`), so a test-only change is not tested against an older product app.

## Unreleased — #533 (who can read the stored content of a playbook run)
- The request, answer, iterated element and workspace snapshot of each step, and the start request of the run, are read by the user who started the run and, for every run, by users with the new permission set `BIFROST PlaybLog ori`. This covers **Selected Step**, the three downloads, `Data.Records.Get` and the other record tools. It applies to runs logged earlier too.
- A playbook administrator without the new set no longer sees the content of runs that others or the job queue started.
- `Orchestrator.Playbook.GetRun` has a new optional include value `stepLog` (`stepNo`, `skip`, `take`) for the starter.
- New objects: table 10035108 `Playbook Log Read Right ori`, permission set 10035108 `BIFROST PlaybLog ori`, codeunit 10035124 `Playbook Log Access ori`.
## Unreleased — #535 (the confirmation is visible when the run card opens)
- On **Playbook Execution Detail** (page 10035549) the **Confirmation** section comes directly after **General**, so the title, the text and the expiry time of a waiting run are visible when the card opens.
- **Confirmation Answer** is shown only when the run has been answered. While a later confirmation waits, the earlier answer is shown below it.
- No new objects and no new texts. Tests `AC535_*` in 96407.

## Unreleased — #528 (is-IS: one word for a playbook)

- is-IS: a playbook is now always "keðja". The RecordNotFound and MissingParameter refusals of Orchestrator.Playbook.Run, .Enqueue, .Schedule, .Verify and Orchestrator.Workspace.Preview, the related help and contract texts, the two copy mapping parameter tooltips and the help heading on retiring a playbook no longer say "verkáætlun", "leikbók" or "verkflæði". No English text, error code, parameter or logic changed.
## Unreleased — #526 (a playbook code that is too long)
- `Orchestrator.Playbook.Run`, `.Enqueue`, `.Schedule` and `.Verify` refuse a `playbookCode` (or subject) longer than 20 characters with `RecordNotFound` and the full value sent. The code was cut to 20 characters before, so another playbook could run. `ignoreWarnings` does not change this. The target chapter of the help of the four types says so.
- `Orchestrator.Playbook.Schedule` refuses a `recurringTemplateCode` longer than 20 characters in the same way.
- The length is that of the value as sent, so spaces at the end count. A stored playbook step that calls `Orchestrator.Playbook.Run` with a code that is too long now fails instead of running the shortened code.
- No new objects and no new texts. Tests `AC526_*` in 96447.

## Unreleased — #495 (Status.Get permission tests run alone)
- The five tests of codeunit 96451 `Status Get Perm Tests ori` pass when the codeunit runs alone in a new session. They prepare and remove their data with full rights; the rights active while `Orchestrator.Status.Get` runs are unchanged.
- Permission set 96401 `Status Seed ori` is removed and the ID is free. Test code only: no change to the product, no new objects.

## Unreleased — #501 (reason of a failed atomic copy in a playbook)
- The step error of an atomic Copy Table step in a Commit After Step group names the mapping code and the target table and field, and the source field or column, by caption with the number. It says that the reason from Business Central is left out because it can contain row values, and how to see it. The write pass uses the translated issue name, as the trial pass does.
- `Orchestrator.Playbook.Run` adds `failedStepNo` and `error` when `playbookStatus` is Failed (not for a **Stop with error** step, whose answer is unchanged). `Orchestrator.CopyMapping.Run` outside a playbook is unchanged. No new objects or message types.
- When a commit group fails, the run error (instance and `Playbook.Run`) names the member that failed, not an earlier member that was rolled back. This also holds when an earlier failed group is excluded from the run status, and when the run is continued after a wait or a confirmation. `_run.firstFailedStepNo` is unchanged.
- is-IS: villutexti skrefsins.

## Unreleased — #534 (first problem in failed playbook steps)
- Step and run errors include the first readable problem from an `errors` array and a localized count of the other entries. This also covers a Success answer whose Success condition fails an Action; successful steps and Checks that answer no keep their behavior.
- Long problem text leaves room for the headline, count and run prefix. Missing, empty and malformed lists keep the previous text. No new object IDs; tests extend codeunit 96430 `Check Step Error Tests`.

## Unreleased — #502 (test: event preview and locks on Job Queue Entry)
- Codeunit 96414 `Enqueue Playbook Tests` reads its own job queue entries without waiting for locks that other sessions hold. Test code only: no change to the product, no new objects.
## Unreleased — #508 (document names in order refusals)
- The `RecordNotFound` message of `Purchase.Order.Pdf` and `Sales.OrderConfirmation.Pdf` names the document (`Purchase order`, `Sales order`; `Innkaupapöntun`, `Sölupöntun`) instead of the table. `code`, `parameter`, `received`, `expected` and `nextStep` are unchanged.
- The same message of `Purchase.Order.Send`, `Sales.OrderConfirmation.Send` and `Sales.Quote.Send` has the document name in Icelandic in an `is-IS` call. No new objects.
## Unreleased — #500 (Copy Mapping preview checks the mapping once)
- `Orchestrator.CopyMapping.Preview` (`simulate` and `trial`, with a sample or the whole mapping) checks the mapping once and then tries the rows one by one, as the run's own trial does. Before, every row checked the whole mapping again. Counts, issues and sample lines are unchanged. No new objects or message types.

## Unreleased — #512 (data guards run for every caller)
- A user without any Orchestrator permission set can again use generic reads and writes, and `Help.WhoAmI.Get`, when this app is installed. The calls failed with "Sorry, the current permissions prevented the action".
- `WhoAmI Subscriber ori` (10035585), `Report Data Restriction ori` (10035590), `Sched Field Restrict ori` (10035557) and `Copy Mapping Check ori` (10035565) have `InherentPermissions = X` and `InherentEntitlements = X`. This is the right to run the check, not a right to data: the same tables and fields are still refused. No permission set changed.
- No new product objects. Tests `AC512_*` in 96428; test permission set 96409 `Guard Caller ori`.

## Unreleased — #507, #503 (coded refusals for wrong values)
- `Orchestrator.EventSetup.Set` refuses a value it checks itself with `InvalidParameterFormat` (wrong type, unreadable) or `InvalidParameter` (not allowed, outside its range), and settings on an event without settings with `PreconditionFailed`, instead of `BusinessCentralError`. The answer names `data.<name>`, what is expected and the next step. Nothing is saved.
- `Orchestrator.ReportLayout.Get`, `List` and `Set` answer `MissingParameter` or `InvalidParameterFormat` for `reportId`; `Orchestrator.Report.List` answers `InvalidParameterFormat` for `processingOnly` (null counts as left out).
- A value of another JSON type is not converted: a number or true/false for a text or choice, a decimal, text or true/false as a field number, and 1 or "true" as `processingOnly` are refused. `parameters.value` still takes a number or true/false. Every value is checked before the event line is written.
- is-IS: synjanirnar og næstu skref. No new objects.

## Unreleased — #497 (mapped values survive the insert trigger)
- A value that a field rule sets on a new record is still there after the insert trigger has run, for example **Document Date** on a purchase or sales document. Changed fields are set again in rule order (validated when the rule validates) and saved once without the modify trigger, in the same transaction. Primary key and empty values are left to the trigger. No new objects or message types.
## Unreleased — #509 (copy of payment journal lines with an applied document)
- A table mapping can write a vendor or customer payment journal line with both Amount and Applies-to Doc. No. The standard payment tolerance check committed inside the copy, which the copy refuses, so the row failed with Validation. The commit is now suppressed while a row is written; all field validation and insert triggers still run, and an atomic run still rolls back.
- New object: codeunit 10035123 `Copy Suppress Commit ori`.

## Unreleased — #510 (tests in Icelandic sessions)
- The tests of 17 codeunits check the Icelandic text in an `is-IS` session and the English text otherwise. The template test in 96465 writes its default value in the number format of the session. Test code only; no new objects.
## Unreleased — #504 (expectedCount advice in Playbook Verify)
- The next step of the `IrreversibleWithoutConfirmation` finding, in both languages, and its row in `Help.Orchestrator.Get` now advise `"expectedCount": "@preview"` with Max Count first. A fixed number is advised only when the call always affects the same number, and it is the number the type counts, not the number of messages. Severity, code and when the finding appears are unchanged. No new objects.
## Unreleased — #498 (Copy Table: a lock is not a policy refusal)
- A deadlock or lock timeout during a Copy Table run is reported as the new issue code `RecordLocked` (28), never as `Policy`. It is recognised by the platform codes `NDBCS:Deadlock` and `NDBCS:LockTimeout`, recorded with two sessions on Business Central 29.
- `Orchestrator.CopyMapping.Run`, `.Enqueue` and `.Preview` answer `Retryable` with the next step to send the same call again when nothing was written.
- A run in batches tries the same batch up to three more times, after about 1, 2 and 4 seconds, and checks version, Blocked and policy again each time. If the lock stays, the run is Stopped with `RecordLocked`, keeps its checkpoint, and `nextStep` in Run and `Orchestrator.CopyRun.Get` names `resume` with the run ID. Locked rows are not counted as failed, also with SkipRow. An atomic run is not repeated: it writes nothing and answers `Retryable`.
- The start of a run keeps the mapping version of its first try. If the mapping changes while the start waits for a lock, the call is refused with `VersionChanged` and nothing is copied.
- `Orchestrator.CopyMapping.Preview`: a preview that ended with a lock no longer leaves row issues behind for the next preview in the same session.
- New objects: none; enum value 28 on `Copy Issue Code ori` (10035545).
- is-IS: Færsla læst; svör og næsta skref þegar önnur lota heldur lás.

## Unreleased — #481 (orphan client credential removal)
- Upgrade removes orphan `CREDENTIAL-*` registrations through Foundation's app-owned secret listing API, including for users without direct registry read and companies where the old credential cleanup tag is already set.
- A separate completion tag is set only after removal. If listing fails, one generic telemetry event records the pending step for retry on the next upgrade; deletion failures still roll back the upgrade.
- Other apps' registrations and non-credential secrets remain untouched. No new objects or message types.
## Unreleased — #469 (confirmation boundary)
- Another user with the new permission set `BIFROST PlaybCnf ori` (table and permission set 10035107) can confirm a prepared run on the run list and run card; the rest of the run uses that user's rights, and the step log names who confirmed. This also works when the run repeats a step that is already in the log. The Bifröst page has a new cue, Runs to Confirm (page 10035107).
- Wait for Confirmation saves the current run and holds its named staged files together until its starter confirms, rejects or the answer expires. Later steps receive identical bytes with fresh IDs; no continuation is automatically replayed after losing its session.
- `Orchestrator.Playbook.GetRun` reads starter-owned summaries, masked workspace and paged JSON file rows. `Orchestrator.Playbook.Resume` shares authorization and locking with the run-list/card Confirm and Reject actions. Other users may reject only on the run log with `BIFROST PlaybRej ori`.
- Generic record tools cannot read/write confirmation files or saved workspace, including as SUPER. Pages show metadata only. Deleting a run cleans its state/files; retention leaves waiting confirmations alone.
- New objects: tables 10035105 (confirmation file), 10035106 (rejection capability); page 10035105 (temporary file metadata); permission sets 10035105/10035106; codeunits 10035116–10035122 (policy, files, handler, two message implementations, Verify and retention); enumextension 10035106 (run retention).
- Additive statuses and step kind, bilingual captions/refusals, English contract help and the harmless CONFIRM-FILES example. Tests share existing codeunit 96407 because all test codeunit IDs are allocated.

## Unreleased — #438 (events through messages, preview and help)
- New message types `Orchestrator.Event.List`, `Orchestrator.EventSetup.Get`, `Orchestrator.EventSetup.Set` and `Orchestrator.Event.Preview`, chargeable, one unit per call. Set creates, changes and turns off an event line with the checks of the pages; it never enables and never deletes. Preview starts nothing and builds the request with the code of a real run.
- `Help.Orchestrator.Get` explains playbook events with one example for each of the seven groups.
- The **Preview** action of a Document Sent line now takes a sample that the table filter of the line accepts, and also works for a line without a document (every document in the list). `customerNo` in the preview is the bill-to customer. A real send of a posted shipment can carry the sell-to customer instead (#608).
- An event of another app is asked for its own sample and values in `Orchestrator.Event.Preview`, its history is never available, and `Orchestrator.EventSetup.Get` and `Orchestrator.EventSetup.Set` read and write the settings that app defines. New settings turn the line off, so a person turns it on again.
- New objects: codeunits 10035111 `Event Msg Handler ori`, 10035112 `Event List Msg ori`, 10035113 `Event Setup Get Msg ori`, 10035114 `Event Setup Set Msg ori`, 10035115 `Event Preview Msg ori`; message type values 10035112-10035115.
- is-IS: skeytin, lýsingar, synjanir og næsta skref.

## Unreleased — telemetry id of Document Sent (#435, #463)
- When no playbook started for a sent document, telemetry now has the id ORI-ORC-EVT3. It shared ORI-ORC-EVT2 with the documents that are left out of a check before release or posting (#463). ORI-ORC-EVT2 now means only the latter. Text and dimensions are unchanged. No new objects.

## Unreleased — #435 (event Document Sent)
- New choice **Bifröst Playbook** in *Electronic Document* on the Document Sending Profile, and the event **Document Sent** on the Bifrost Playbook Events page with its own setup page (sending profile and optional document; empty means every listed document). A document that is not in the list starts no playbook and the user is told. Customers and vendors, Send and Post and Send, one event per document.
- A profile with this choice and no line that could run is refused before anything is posted or sent, also by `Purchase.Order.Send`, `Sales.Quote.Send` and `Sales.OrderConfirmation.Send`. Other profiles work as before.
- A line that runs at once follows the rule of #462: with Stop, or a **Stop with error** step, the send ends with an error; the document stays posted and can be sent again. With Continue the result is in the notification. A line for another document or sending profile never stops a send, whatever its table filter is. A purchase quote is not taken for a purchase order.
- New objects: table 10035486 `Playbook Event Doc ori`, page 10035486 `Playbook Event Doc ori`, enum 10035486 `Playbook Sent Document ori`, enum extensions 10035486 and 10035487, codeunits 10035515 `Playbook Doc Sent ori` and 10035514 `Playbook Doc Sending ori`.
- is-IS: Bifröst keðja, Skjal sent og uppsetningarsíða fyrir send skjöl.

## Unreleased — #486 (next step of AtomicLimit)
- When a table mapping has more source rows than Atomic Max Rows, `Orchestrator.CopyMapping.Run` and `.Preview` suggest `atomic:false` only where it is accepted. For a mapping with Delete Source After Copy, and for a Run in a Commit After Step group, the next step is only to narrow the source filter. Code, detail and the Data Exchange text are unchanged. No new objects.
- is-IS: Næsta skref leggur ekki lengur til atomic:false þar sem því er hafnað.

## Unreleased — #482 (errors chapter of the Copy message types)
- The help of `Orchestrator.CopyMapping.Run`, `.Enqueue` and `.Preview` now names the refusals of `atomic` (not a boolean) and `AtomicLimit` (more source rows than Atomic Max Rows), and for Run and Preview also `onError:SkipRow` in an atomic operation, each with its cause and next step.
- The next step for `AtomicLimit` says when `atomic:false` is not possible: a mapping that deletes its source, a Commit After Step group and a Data Exchange source.
- Help text only: no runtime change and no new objects.
## Unreleased — #463 (check a document before release or posting)
- Four new playbook events: **Sales Document: Before Release**, **Sales Document: Before Posting**, **Purchase Document: Before Release** and **Purchase Document: Before Posting** (values 10035105 to 10035108 of `Bifrost Event Type ori`). A **Stop with error** step stops the release or the posting; the document is unchanged and no number is used. The table filter of the line chooses the document types.
- These events always run at once, never in the background. When the playbook cannot give an answer, the line decides (#462). Posting an Open document gives Before Posting only, and a posting preview gives none.
- The playbook, and every playbook it starts, may only have message types that declare the effect `read`. It is checked when the line is turned on, and again at each run.
- No check is made when an approval workflow releases the document, or for the document that Business Central makes to cancel or correct a posted invoice or credit memo. Telemetry (ORI-ORC-EVT2) names the event and the exception.
- Help.Orchestrator.Get: new section "Check a document before release or posting", with an example that refuses a due date that is not a working day.
- New objects 10035105 to 10035110; `app.json` has the second ID range 10035105 to 10035134. No new table, page or message type. Tests extend 96414. Details in `docs/playbook-events.md`.
- is-IS: fjórir nýir keðjuatburðir, „Söluskjal: fyrir útgáfu“, „Söluskjal: fyrir bókun“, „Innkaupaskjal: fyrir útgáfu“ og „Innkaupaskjal: fyrir bókun“, sem geta stöðvað útgáfu og bókun skjals.

## Unreleased — #436 (playbook events: posted documents, release and approvals)
- 15 events for the page **Bifrost Playbook Events**: 8 posted sales and purchase documents, sales and purchase documents released and reopened, and approvals requested, approved and rejected. All run in the background. Values are listed in `docs/playbook-events.md`.
- Posted documents are reported from `OnAfterFinalizePostingOnBeforeCommit`, inside the posting transaction. A release that posting makes itself gives no event, except for a linked drop shipment order whose posting date has to move.
- New objects: enum extension 10035508 `Playbook BC Events ori` (values 10035540–10035554); codeunits 10035516–10035527 and 10035530–10035532 (one per event), 10035528 `Playbook Event Values ori`, 10035529 `Playbook BC Event Sources ori` (all subscribers). Test permission sets 96449, 96450 and 96477.
- A user who may not insert or modify `Job Queue Entry` is found by the effective permissions before anything is written, so the posting goes on. The standard check `HasRequiredPermissions` let such a user through on BC 28.5.
- is-IS: atburðirnir og lýsingar gildanna eru þýdd.

## Unreleased — #480 (Excel import refuses a write-restricted column)
- The Excel import of Table Data Management checks the column headers before any row: a sheet with a column for a write-restricted field is refused with the error for that field, also when its cells are blank, and no row is written. This includes a write restriction set for the user in Bifrost Field Accesses. A re-imported export is refused while it holds such a column; remove the column. JSON import is unchanged. No new objects.
- is-IS: Excel-innlestur hafnar nú öllu skjalinu ef það hefur dálk fyrir reit sem ekki má skrifa í, líka þegar dálkurinn er auður.

## Unreleased — #437 (events when a record is inserted, modified, deleted or renamed)
- **Bifrost Playbook Events** has four new events: Record Inserted, Record Modified, Record Deleted and Record Renamed, for any allowed table, with a setup page: table, fields that must have changed (or that are sent for a deleted record) and *Only When It Starts to Match*.
- Several changes to one record by one user while the job waits give one run. The default delay is 60 seconds for Record Modified. The job takes its request before it runs, so a later change gives a new job.
- System, permission, configuration package, log, job queue, Foundation and Orchestrator tables are blocked; ledger entries give a warning. Restricted fields are refused in the setup and never sent.
- A line for a table that was not watched before takes effect in new sessions; the setup page says so. Turning a line off works at once.
- For all events: the request sends the event name without the affix, the settings of an event are checked when the line is turned on and deleted when the event on the line changes, and the table filter copies only the fields it uses.
- New objects: enum extension 10035511 `Record Event Type ori` (values 10035511-10035514), tables 10035511 `Record Event Setup ori` and 10035512 `Record Event Field ori`, pages 10035511 and 10035512, codeunits 10035534 `Record Events ori`, 10035622 `Record Event Watch ori`, 10035533 `Playbook Event Merge ori`, 10035545 `Playbook Event View ori`, interface `Playbook Event Settings ori`. New fields: JQ Parameter 33-35. Test table 96406; tests extend 96414. Details in `docs/playbook-events.md`.
- is-IS: fjórir nýir keðjuatburðir: Færsla stofnuð, Færslu breytt, Færslu eytt og Færsla endurnefnd, með uppsetningarsíðu.

## Unreleased — #462 (a line that runs at once can stop the user)
- A playbook that ends in a **Stop with error** step stops what the user is doing with exactly that text, when its event line runs at once (Sync). Lines that run in the background never stop anyone, as before.
- New field **If the Check Cannot Run** on Bifrost Playbook Events: Stop (default) or Continue, for a playbook that cannot give an answer. Stop gives an error with the line and the reason; Continue gives the notification of #434. A line stored before this change has the value Stop, so a failed run at once changes from a notification to an error.
- All matching lines that run at once run first. If some stop, the user gets one error with all the texts and nothing is queued. The run and its step log are kept.
- With Stop, an open write transaction also stops the user; with Continue the run moves to the background as in #434.
- A line that runs at once is refused when its playbook has no active step or a step that tries again later (#430). Such a step is also refused at run time.
- The limit of 1000 events in an hour does not apply to a line with Stop.
- Telemetry of event lines holds reason codes and the run, no longer error texts.
- This also holds for **Webhook Received** (#441): with Stop, or a **Stop with error** step, the sender of the webhook gets an error instead of `handled` true. With Continue the answer is as before.
- The values of an outer playbook run are kept when one of its steps causes an event whose line runs at once.
- New enum 10035501 `Playbook Event No Answer ori`; new field 12 on `Playbook Event ori`. `BIFROST EventAdm ori` can read playbook steps and execute the checks of a line. Tests extend 96414; test page 96400. Details in `docs/playbook-events.md`.
- is-IS: atburðarlína sem keyrir strax getur stöðvað notandann með villu. Nýr reitur: „Ef athugun er ekki möguleg“ (Stöðva eða Halda áfram).

## Unreleased — #441 (Webhook Received)
- New playbook event **Webhook Received** (value 10035500 of `Bifrost Event Type ori`, enum extension 10035500 `Orch. Event Type ori`): an inbound webhook starts a playbook with `source`, `type`, `headers` and `body`. Headers that carry keys or cookies are left out.
- Settings per line: filters on source and type. New table 10035501 and page 10035503 `Webhook Event Setup ori`, codeunit 10035513 `Webhook Event ori`; `BIFROST EventAdm ori` gets the table and page.
- `Webhook.Inbound.Receive` answers `handled` true when a line was run or queued; without lines the answer is unchanged. Foundation is not changed.
- A setup line that gets another event removes the old event's settings when it is saved. For this event the error text of a failed run is not written to telemetry.
- is-IS: nýr keðjuatburður „Vefkrókur móttekinn“ með síum á uppruna og tegund.

## Unreleased — #472 (Icelandic captions)
- is-IS: reiturinn Step Kind heitir nú „Gerð skrefs“ (Step Type heitir áfram „Tegund skrefs“), aðgerðin „Afrita töflugögn“ er leiðrétt og vikudagar eru ritaðir „mánudögum“ o.s.frv. English captions are unchanged; no new object IDs.
## Unreleased — #410 (atomic imported-row routing between validated target mappings)
- A route condition whose column is not in the line definition, or whose lookup table does not exist, is a `CopyRouteTargetInvalid` finding and stops the run.
- Preview and Run read a column that is repeated on a line the same way: the first value counts.
- An issue raised by a route target carries `targetMapping`, and `targetField` is a field of that target's table. Two targets with the same failure are two issues (`Copy Table Run Issue ori`: new field 10 `Target Details`; the key is unchanged).
- The setup-mode write log names the tables of the route targets that were used, not the router's table.
- Playbook.Verify also checks the routes of a Copy Run step that has Commit After Step on (the default), including routes on a table-source mapping.
- Editing a route target's mapping, field rules or value maps invalidates the router's Preview confirmation. Run and Enqueue refuse an old confirmation with `VersionChanged` before writing or queuing work.
- New setup tables 10035551 `Copy Mapping Route ori`, 10035552 `Copy Mapping Route Target ori` (ordered, non-empty targets per route) and 10035553 `Copy Mapping Route Cond ori` (AND conditions: LookupExists, LookupNotExists, FieldValue Equals/NotEquals/IsBlank on the raw column value); enums 10035549 `Copy Route Rule Type ori`, 10035550 `Copy Route Operator ori`; codeunit 10035496 `Copy Route Mgt ori`; Copy Issue Codes 26 `RouteUnmatched` and 27 `RouteAmbiguous`.
- A mapping with routes is a pure router (Data Exchange Line only). The engine evaluates the routes per imported line; exactly one must match, then its targets run in Sequence order inside the same atomic run. No match or several matches fail the whole run (rolled back); the error names entry and line number and the route numbers, never a value. A mapping without routes behaves as before.
- The router's restriction class is the most restrictive among its targets and its lookup tables. Playbook.Verify adds `CopyRouteTargetInvalid` and `CopyRouteOverlap` (help table rows 22 and 23). Route tables join the authoring permission set and the system-field restriction.
- Every route target passes the same start checks as a mapping that runs on its own (owner, denied tables, permissions, header and field rules) before any row is read. An unreadable lookup table, a route without a target, a blocked or circular target, or routes on a table-source mapping refuse the run. `BIFROST CopyAuth ori` can execute codeunit 10035496. Test permission set 96408 `Copy Route Run ori`.
- A lookup condition compares the raw value as a constant (wildcards, ranges and operators are literal) and may carry a static `Lookup Table View`; a read-protected lookup field, an invalid view, or a view filtering a read-protected field, is a `CopyRouteTargetInvalid` finding and stops the run.
- `RouteUnmatched` / `RouteAmbiguous` issues carry `dataExchEntryNo`, and `RouteAmbiguous` the matching `routes`.
- Tests `AC410_*` in codeunits 96466 and 96476 (no free test codeunit ID). Other repository: bifrost-support Catalogue fixture needs an unknown CatalogueLine and a router mapping.
- A route target now writes with its own Match Strategy, Match Fields and Validate Fields; before, the router's settings were used.

## Unreleased — #465 (Playbook Transform: trim, cut and match text)
- `Transform Operation ori`: new values 25 Trim, 26 Upper Case, 27 Lower Case, 28 Substring, 29 Regex Replace, 30 Regex Extract and 31 Regex Is Match. New codeunit 10035509 `Transform Text ori` (internal); no new fields. Existing playbooks, exports and imports are unchanged, and Copy Plan refuses the new operations.
- Substring: start in Argument 1, optional length in Argument 2. The Regex operations have a .NET pattern in Argument 1, and the replacement or an optional group in Argument 2. Regex Is Match returns true or false.
- A pattern is always a constant: one that starts with `@` is refused. One matching operation is stopped after 1,000 milliseconds; later rows of the step are then refused at once for that mapping.
- Regex Extract refuses a row without a match, unless a later Default mapping reads exactly `@_row.<target>`. No error repeats the text that was searched.
- Verify checks the new operations (`TransformArgumentMissing`, `TransformArgumentInvalid`, new code `TransformPatternInvalid`), and the page refuses invalid values as they are typed.
- Help.Orchestrator.Get: new section "Trim, cut and match text". Tests extend 96468 and 96469.
- is-IS: nýjar aðgerðir í umbreytingarskrefi: Snyrta, Hástafir, Lágstafir, Hlutstrengur, Skipta út með reglulegri segð, Sækja með reglulegri segð og Samsvarar reglulegri segð.

## Unreleased — #466 (playbook help: the recipient of an e-mail step)
- Help.Orchestrator.Get shows `@_who.userSetup.email` (E-Mail on the Business Central User Setup page) as the address of the user, and lists `_who.user.contactEmail`. `_who.salesperson.email` stays, with a note that it can be empty.
- New help section "E-mail recipients": whose address it is, how to write a fixed recipient, the Start condition `_who.userSetup.email` `Exists`, and what happens without it. The notes of Orchestrator.Workspace.Preview name the same path.
- Text only, no change in behaviour. Tests extend 96436 and 96453; no new object IDs, message types, parameters or fields.
## Unreleased — #434 (events that start playbooks)
- New page **Bifrost Playbook Events**: lines that start a playbook when a Foundation event is raised, with table filter, parameters, Sync (where the event allows it) or a background run, preview, job queue entries and log, and Turn All Events Off. No product events yet (#436, #437).
- A failed run at once is shown in a notification; without a user interface its error text goes to telemetry.
- An event never stops a posting. The one exception is a database error while the job queue entry or its stored request is being written, because those writes are in the caller's transaction.
- An event does not stop a user who may not execute the posting preview codeunit (Gen. Jnl.-Post Preview); that user is not in a preview.
- An event does not stop a user who lacks a right that queueing needs, such as execute on `Job Queue - Enqueue`: the rights are checked on a temporary entry before anything is written. A user with only `BIFROST EventUse ori` and ordinary Business Central rights, and none to Orchestrator tables, can now cause events that start playbooks.
- A failed event run leaves its job queue entry in status Error with the same request; Enqueue and scheduled runs are unchanged. Lines are off after a company or environment copy. A playbook used by an enabled line cannot be deleted.
- Loop protection: a playbook is not started again from its own chain, the chain is at most 5 long, and a line is turned off at 1000 events in an hour (approximate).
- New objects: tables 10035499 `Playbook Event ori`, 10035500 `Playbook Event Param ori`; enums 10035499 `Playbook Event Run ori`, 10035500 `Playbook Event Param ori`; codeunits 10035500, 10035502-10035507; pages 10035499 and 10035502; permission sets 10035499 `BIFROST EventAdm ori`, 10035500 `BIFROST EventUse ori` (optional, lets a user's events queue a job). New fields: JQ Parameter 30-32, Playbook Instance 80. Details in `docs/playbook-events.md`.

## Unreleased — #464 (Playbook Transform: divide, min, max, absolute value and dates)
- `Transform Operation ori`: new values 19 Divide, 20 Min, 21 Max, 22 Absolute, 23 Calculate Date and 24 Days Between. New codeunit 10035508 `Transform Date ori` (internal); no new fields. Existing playbooks, exports and imports are unchanged, and Copy Plan refuses the new operations.
- Divide: second value in Argument 1, required precision in Argument 2, direction (=, > or <) in Argument 3. The result equals AL `Round(a / b, precision, direction)`. A zero divisor is refused.
- Calculate Date: language independent formula such as `-7D` or `CM+10D` in Argument 1, or an `@` reference to one. Days Between: second date in Argument 1. Dates are `YYYY-MM-DD`; a date with a time is refused.
- Verify checks the new operations (`TransformArgumentMissing`, `TransformArgumentInvalid`, `TransformPrecisionInvalid`, `TransformDirectionInvalid`, new code `TransformDateFormulaInvalid`), and the page refuses invalid values as they are typed.
- Renumbering a step and Delete Disabled Steps now also follow an `@` reference in Argument 1 of Add, Subtract, Multiply, Default, Join Lists, Lookup and the new operations, and in Argument 2 of Join Lists. Literal text is never changed.
- Help.Orchestrator.Get: new section "Percentages and dates". Tests extend 96468 and 96469.
- is-IS: nýjar aðgerðir í umbreytingarskrefi: Deila, Lægra gildi, Hærra gildi, Tölugildi, Reikna dagsetningu og Dagar á milli.
## Unreleased — #430 (Playbook step: try again until a condition is met)
- A step can be tried again every X minutes, at most Y times, until its new `Done` conditions are true. Between attempts the run is saved with status `Waiting`; the job queue continues it as the same user, in the same language and with the same results. Only the waiting step runs again.
- A dispatch failure, an unresolved reference or an error answer takes the error path at once. Used-up attempts (or 7 days) fail the step with that reason and the last answer; a Done path that no answer had is named.
- Every attempt is claimed and committed before the call. If the session dies during the call, the job already booked by the user of the run repeats only the waiting step, once the claiming session no longer exists. A run that dies after the step had finished becomes Failed. The orchestrator job looks after runs whose job is gone.
- Limits: 1 to 1440 minutes, 2 to 1000 attempts, at most 7 days. Only a single Message step that is safe to repeat (effect read, or idempotent write). Verify reports nine new finding codes (`Retry...`, `DoneConditionWithoutRetry`); the runner refuses the same problems, and a caller who cannot create job queue entries, before step 1.
- Playbook Execution Log and detail: attempts, next attempt and **Stop Waiting Run**. `Orchestrator.Playbook.Run` answers `playbookStatus` `Waiting` with `attempt` and `nextAttemptAt`. No new message type.
- New objects: table 10035510 `Playbook Wait ori` (CustomerContent, shown on no page, deleted when the run ends), enum 10035510 `Playbook Wait Phase ori`, codeunits 10035510 `Playbook Wait Mgt ori`, 10035511 `Playbook Wait Job ori`, 10035512 `Playbook Retry Verify ori`. New fields: `Playbook Step ori` 150-152, `Playbook Instance ori` 80-82. New enum values: `Playbook Cond. Type ori` 3 Done, `Playbook Inst. Status ori` 5 Waiting. Existing playbooks are unchanged.
- Runner: the two `Run` overloads share one step loop. Tests are in codeunit 96414; fixture 96491 can be scripted.

## Unreleased — #461 (Playbook: a Stop with error step)
- New step kind `StopWithError` (**Stop with error** / **Stöðva með villu**), value 2 of `Playbook Step Kind ori`. The run ends at once as Failed with exactly the step's **Error Text** (new field 160 on `Playbook Step ori`), with its `@` references filled in; no later step runs and earlier steps are not undone. A reference that cannot be resolved stays as written and a sentence names it.
- New field 90 **Authored Stop** on `Playbook Instance ori`. `Orchestrator.Playbook.Run` answers `error` and `authoredStop` true only for such a stop; `status` stays Success. Enqueue, schedules and Run Now do not raise. A playbook that runs a stopped playbook fails its step with the same text and follows its failure path; its own workspace is kept.
- Verify: new error codes `StopWithoutErrorText`, `StopSettingNotApplicable` and `StopStepInCommitGroup`; references in Error Text are checked. The table refuses settings that do not apply, including Exclude From Run Status.
- No new message type, object ID or permission. Tests `Stop461_*` in 96430.
- is-IS: ný tegund keðjuskrefs, Stöðva með villu: keyrslan endar strax með villutexta höfundar, óbreyttum, með útfylltum tilvísunum.
## Unreleased — #431 (Playbook Transform: read and write XML)
- `Transform Operation ori`: new values 17 Parse XML and 18 Write XML. New codeunit 10035499 `Playbook XML ori` (internal), which guards Microsoft's `JSON Management`; no new fields. Existing playbooks, exports and imports are unchanged.
- Parse XML: Argument 1 names the paths that are always lists, Argument 2 is empty or `RemovePrefixes`. Write XML: Argument 1 is the outer element. Attributes are in `_attr`, text beside attributes in `_text`, and every value stays text.
- Refused with step, target, row and source: a DTD, invalid or empty text, more than 10,000,000 characters, more than 60 nested levels, mixed content, names that clash or that XML does not allow, and undeclared prefixes. Nothing is fetched.
- Verify checks both operations (`TransformListPathInvalid`, `TransformArgumentMissing`, `TransformArgumentInvalid`, `TransformSourceUnknown`). Copy Plan refuses them.
- Tests extend 96468/96469; the test app has a resource folder with the synthetic UBL invoice FULL-380-BIS30.xml.

## Unreleased — #456 (Copy Table never writes to the ODBC write tables)
- The built-in Copy Table deny list has six new entries by table ID: 73741260 (ODBC write gate), 73741261 (Write Mapping), 73741262 (Write Mapping Field), 73741263 (Write Run), 73741264 (Write Batch) and 73741265 (Write Batch Record). They cannot be a copy target or a source with Delete Source After Copy, with setup mode off or on, and also when Bifrost ODBC is not installed. All other ODBC tables are unchanged.
- No dependency on Bifrost ODBC. Tests extend 96474 and 96475; no new object IDs, message types, permissions or help text.
## Unreleased — #429 (Playbook Transform: Lookup and Filter Text)
- `Transform Operation ori`: new values 15 Lookup and 16 Filter Text. Lookup finds a value of the row in a list from an earlier step and returns one property, without a message call. Filter Text turns one property of a list into one Business Central filter that selects exactly the distinct values; where the database ignores case, records that differ only in upper and lower case are selected too.
- `Playbook Transform ori` (10035625): new field 60 `Argument 3` (Text[250]), also on page 10035626: the property that Lookup returns. Other operations ignore it; older playbook files import with it blank. No new object IDs.
- No match is refused with step, row and value, unless a later Default mapping reads exactly `@_row.<target>`. Several matches with different values, an invalid list, an empty list for Filter Text, and a filter above 40,000 characters or 2,000 terms (about 1,000 values) are refused.
- The list of a Lookup is read once per mapping for all rows of a step.
- Verify checks both operations (`TransformSourceUnknown`, `TransformArgumentMissing`, `TransformArgumentInvalid`, `TransformNotAList`). Copy Plan refuses them.
- Help.Orchestrator.Get: new section "Look up values from another table" with the runnable example `LINE-LOOKUP`. Tests extend 96436, 96468 and 96469; two older tests there now also accept the Icelandic text.
## Unreleased — #454 (playbook log: mask card tokens, Context and Request Sent)
- The list of secret names gets `token_id`, `token_response` and `authentication_token`. The rule is unchanged: a name that contains a marker matches, and case is ignored. `tokenCount`, `tokenReference` and `continuationToken` stay readable.
- `Context` (Playbook Instance ori) and `Request Sent` (Playbook Step Log ori) are masked with the same list before they are stored. The running playbook, a new run after a failure and a queued run still get the real values. Existing log rows are not changed.
- The whole value under a matching name is masked, also an object or an array, and arrays in arrays are walked. An object under an existing name such as `credentials` is therefore masked whole; `null` stays `null`. When nothing matches, the original text is stored unchanged.
- `Response Received`, `Iterator Element` and `Error Text` are not masked; Help.Orchestrator.Get says so. No new message type, parameter, field or object ID. Tests extend codeunit 96456; test fixture 96491 checks a `token_id` when it gets one.

## Unreleased — #445 (Playbook Transform: write a number or a date as text)
- `Transform Operation ori`: new values 13 Format Number and 14 Format Date, through codeunit Type Helper. Argument 1 is a .NET format string, Argument 2 a .NET culture name or an `@` reference to a culture name or a language code. No new fields; existing playbooks, exports and imports are unchanged.
- The culture never comes from the user or the session; empty is neutral. A date with time is written in UTC. Formats that .NET would misread without an error are refused in the run, by Verify (`TransformFormatInvalid`, `TransformLocaleInvalid`) and on the page.
- `Orchestrator.Playbook.Verify` returns the new array `formatSamples`, from fixed test values. Renumbering a step and Delete Disabled Steps follow a culture reference in Argument 2 of these operations.
- New objects: codeunit 10035501 `Transform Format ori`, page 10035500 `Transform Cultures ori` (culture lookup). Tests in 96468 and 96469.
## Unreleased — #442 (a paged step stopped after the first page when the answer has no total)
- A paged playbook step fails when the answer for a page has no whole number in `noOfRecords`. Before, the run was shown as Completed after the first page although records could be missing. The error names the step and the message type, in en-US and is-IS; no downstream step runs for that page and earlier pages keep their work. The check is the same for `"expectedCount": "@preview"`.
- `noOfRecords` = 0 is still an empty result. A total sent as text or as `20.0` is accepted. A playbook that pages a type without a total (for example `Help.Implementation.Get`) now fails: turn Paged off on that step.
- Help.Orchestrator.Get says that a paged message type must return the total. Tests extend 96421 and 96489, fixture 96445; no new object IDs, message types, parameters or fields.

## Unreleased — #359 (ODBC import template / innflutningur úr ODBC-fyrirspurn)
- New sample playbook `app/assets/playbooks/ODBC-IMPORT` (README en-US/is-IS, parameters, four step templates): `ODBC.Query.Run` (output staged, format raw, contentType csv, failOnTruncate true) as its own step, then the FILE-IMPORT commit group on its `stagingId`: import, atomic Copy Run, `DataExchange.Entry.Delete`. A failure in the group rolls back target rows, entry and staging use; the staged result stays until retention. Needs Bifrost ODBC 28.0.0 and Bifrost Attachments 28.3.5 at run time; no new compile dependency.
- Verify rules for a playbook with a Copy Run on a Data Exchange mapping and an `ODBC.Query.Run` (`Playbook Effect Guard ori`): new error codes `CommitGroupOdbcNotStaged`, `CommitGroupOdbcNoTruncationGate` and `CommitGroupOdbcPaged` (en-US and is-IS text with a next step; they also refuse the run before the import group starts), and info `CommitGroupModeUnresolved` for a run-time `output` or `failOnTruncate`. Playbooks without an ODBC step are unchanged. No new app object IDs.
- Tests: scenarios `Odbc359_*` in `Playbook Runner Defects ori` (96485) because the test codeunit range is full; stand-in enum value 96471 in 96463 and ODBC answers in fixture 96462. Docs pointer: businesscentralal/bifrost#495.
- is-IS: ný sýnisverkáætlun ODBC-IMPORT les niðurstöðu ODBC-fyrirspurnar í biðgeymslu og flytur hana inn í einum bókunarhópi. Verify hafnar keðju þar sem ODBC-skref skilar línum í svari, þar sem ekkert stöðvar stytta niðurstöðu eða þar sem ODBC-skref er innan síðaðrar blokkar.

## Unreleased — #428 (Playbook Transform: calculate on JSON, default value and join lists)
- `Transform Operation ori`: new values 5 Add, 6 Subtract, 7 Multiply, 8 Round, 9 Sum, 10 Count, 11 Default, 12 Join Lists. No new object IDs and no new fields; existing playbooks, exports and imports are unchanged.
- A later mapping reads an earlier target with `@_row.<path>`; plain paths still read the input. Verify checks the new operations (`TransformArgumentMissing`, `TransformArgumentInvalid`, `TransformPrecisionInvalid`, `TransformDirectionInvalid`, `TransformNotAList`, `TransformSourceUnknown`).
- Fix: a `null` property on a forEach element no longer stops the whole run with a conversion error; it is listed as null in the iteration summary.
- A calculated whole number is written by Business Central as, for example, `20.0`.
- Copy Plan refuses the new operations. No division and no formulas.
- Amendment: precise results use a validated invariant-text carrier when JSON numbers lose digits; BC 29 arithmetic that can exceed 18 significant digits is refused. Small numeric JSON values remain supported. Verify rejects malformed selectors without changing workspace `@_iter` behavior. Regression tests extend 96468/96469; no new object IDs.
- Older versions: tag 28.0.7 knows only values 0-4. By code inspection (not a runtime test) its playbook file import fails with `The value for field Operation is not valid.` and rolls back that page action.
## Unreleased — #447 (AL0432 warnings at the known references to obsolete objects)
- The 29 app and 7 test references to the Obsolete Pending Copy Plan objects (#286) and `Copy Field Mapping ori` (#301) are each wrapped in a one-line `#pragma warning disable/restore AL0432`, with the reason and the removal issue #332. App and tests compile with 0 AL0432; a new use anywhere else still warns.
- `tools/Test-NoObsolete.ps1` lists the 29 app sites and the moved lines; its logic and self-test are unchanged. No change in behaviour, permissions, captions or public objects. No new object IDs; no docs impact.

## Unreleased — #427 (playbook help: build a list of lines for a later step)
- Help.Orchestrator.Get: new section "Build a list for a later step" (runnable example `LINE-LIST`, `@40.@_iter.unit`, what a Transform cannot do with the current operations and the ways around it), pointers from the decision tree and the Transform guide; Step Kind and Iterate Array Path descriptions and tooltips; catalogue keywords list, array, lines, document. Help, contract texts and tests only; no new object IDs, no behaviour change.
## Unreleased — #405 (Purchase Header key validated against the stored record)
- `Internal Copy Table ori` (10035624, `CopyEntry`): the key pass now only assigns key-field values; their `Validate` runs after the existence check. A new record validates each mapped key value from its initial value in rule order, as before (so InsertOnly with an explicit Purchase Header "No." still needs a number series with Manual Nos.). An existing record validates its stored key value against the stored record, so ModifyOnly/InsertOrModify on an existing Purchase Header no longer fails the number series manual check against a blank record (`Validation (target field 3, source field 0)`). Field validation, insert/modify triggers, atomic rollback and the aggregate-only public result are unchanged.
- Tests: four `AC405_*` tests (InsertOnly blank-key precondition with nothing written, ModifyOnly existing number, InsertOnly manual series, unknown/duplicate edges) run in Data Copy Native Tests ori (96459); shared fixtures remain in Data Copy Tests ori (96476). No new object IDs. No docs impact.
- Tests (amend, AC3; Data Copy Playbook Tests ori, 96455): `AC405_AC3_GroupCommitsPurchaseCreateAndCopy` and `AC405_AC3_GroupWriteFailureRollsBackPurchaseCreate` run a per-file commit group (import stand-in, `Purchase.Document.Create`, ModifyOnly `Orchestrator.CopyMapping.Run` bound to `@30.entryNo` and the created invoice number, entry cleanup, last write member). The complete group commits the invoice with the vendor and copied value; a failing last member leaves the playbook Failed and rolls back the invoice, the entry and the run row, while an invoice committed outside the group is unchanged.

## Unreleased — #409 (Copy Table warns about a shared Sequence No.)
- New `Copy Mapping Check ori`.`GetSequenceWarnings`: raises no error and returns one warning per (mapping, Sequence No.) group when at least two rules share the number and Copy Table validates at least one of them during Run (the mapping's Validate Fields, overridden by the rule's Validate Field, never for AutoIncrement). Every field of the group is listed once, sorted by destination field number; groups are sorted by number and never merged across mappings.
- `Orchestrator.CopyMapping.Preview` (schema, simulate, trial) answers `checks.warnings` for the root and every descendant: `mapping`, `sequenceNo`, `fields` (`fieldNo`, `caption`) and a localized `message` (empty array when none), sorted by mapping code and Sequence No. across the whole tree. Status, issues, counts and Run/Enqueue are unchanged. Help (English, Locked) explains that Sequence No. is the validation order and that the order within a shared number is not a contract.
- No new objects. Tests: `AC409_*` in codeunit 96474. is-IS: ný viðvörun í Preview þegar tvær reglur deila raðnúmeri og Copy Table sannprófar a.m.k. aðra þeirra.

## Unreleased — #426 (playbook caller language)
- Run dispatches every step with the caller language. Enqueue stores that language even without an initial request and restores it for background execution. Recurring and legacy queued jobs use their Job Queue session language, documented in English help.
- Existing runner/commit-guard assertions now follow the actual step language instead of assuming English, including Import361_TrialAggregatesBeforeWrite in codeunit 96466.
- New field 20 Language ID on JQ Parameter ori (10035544); new regression codeunit 96407 Playbook Language Tests ori. No new message types or permission changes.

## Research — #433 (event framework prototype)
- Record the seven design answers, bilingual restrictive-permission results, timing observations, source snapshots and explicit licence/runtime limits in `docs/research/events-433/`. No product AL change and no new product object IDs. The two throwaway tenant apps and their data were removed.
## Unreleased — #425 (two simultaneous runs of one playbook deadlocked)
- The playbook header is no longer written in the run's own transaction: new codeunit 10035497 `Playbook Header Stamp ori` locks the header and writes Last Run Instance ID, Status and At from the newest started instance (highest ID on a tie; Last Run At is its Completed At, or Started At while it runs). Run Now and closing abandoned runs follow the same rule.
- `Orchestrator.Playbook.Run`: a deadlock, lock timeout or record-changed error outside a step is answered with status `Error`, `error`, `instanceId`, `playbookCode`, `playbookStatus` and `anyStepExecuted`, and the instance is closed as Failed. New codeunit 10035498 `Playbook Run Scope ori`. No step is run again.

## Unreleased — #419 (repeatable Orchestrator unit-test fixtures)
- Test-only: codeunit 96411 uses generated template and scheduler keys, exact owned-row cleanup, and restored setup state. Foreign legacy templates and unrelated jobs survive reruns.
- A linked sample job left by an earlier run without its scheduled entry is observed and kept; the test removes only the entry it registers.
- Seven ownership/collision/cleanup regressions retain the original scenario assertions; locale-specific expectations follow the actual test session. No new object IDs; no product or documentation impact.

## Unreleased — #422 (test codeunit 96476 split, so that CI keeps its connection)
- Tests only: the 220 tests of `Data Copy Tests ori` (96476) are split by subject into 96476, 96408, 96424, 96455, 96459, 96470 and 96475; 96476 keeps the shared fixtures and event subscribers. No test is removed, renamed or weakened.
- To free the IDs, the tests of 96407/96408/96455 moved into 96420, 96470/96475 into 96496, 96459 into 96463 and 96424 into 96458. No product object changed.
## Unreleased — #402 (Copy Table: default-closed target fields are restricted)
- `Copy Mapping Check ori`: target and match fields are classified with the public probe `Message Argument ori`.IsFieldWriteRestricted (Foundation 28.0.26.0), which covers default closure; the primary-key fields of an inserting mapping (Conflict Mode not ModifyOnly) are classified too. No new object IDs, no Foundation change.
- Tests: `Scenario_402_AC1_DefaultClosedTargetFieldRestricted`, `Scenario_402_AC2_DefaultClosedPrimaryKeyRestrictedOnInsert` (96474).

## Unreleased — #414 (Copy Table left a database read open per batch)
- A Copy Table run from a Data Exchange entry reads each batch as a window of line numbers to its end, so that no read stays open and large imports with a small batch size no longer use up SQL Server worker threads. Batches, order and row identity are unchanged.
- The table-source batch loader and the field rule loop, which stop early, read in bounded pages (`Find('-')`); `GetRecRefWithFilters` positions with `FindFirst`. No message type contract change, no new object IDs.
## Unreleased — #417 (field restriction tests dispatch Help.Fields.Get)
- Test-only: `Sched Field Restrict Tests ori` (96405) runs `Help.Fields.Get` through Foundation's dispatcher (`Orch Dispatch Helper ori`) instead of calling the implementation directly, which the Foundation licence guard refuses. Assertions unchanged; no product change, no new object IDs.
## Unreleased — #404 (Foundation HTTP requirement)
- Orchestrator registration (codeunit 10035607) uses Foundation's explicit `HttpRequired = true` overload because TelegramSend calls the Telegram Bot API.
- Registry regressions in existing test codeunit 96423 verify `Http Required` in 1033 and 1039. No new object IDs; no docs impact. Foundation dependency already is 28.0.26.0; install and HTTP wizard behavior are unchanged.
- CI now probes core-main build `1.0.23.993`, which contains the `HttpRequired` overload; it replaces `1.0.23.952` from #364.
## Unreleased — #420 Part 1 (test session recovery)
- Recover transport drops with durable completed-codeunit checkpoints and one two-retry budget across both isolation groups and all recovery phases. Preserve genuine partial results and fail on AL failures, unknown progress, exhausted retries or missing/duplicate source tests.
- Guard the adapter against the verified BcContainerHelper 6.1.21 source; preserve caller/helper timeout settings. Port offline recovery tests. No AL object IDs or product behavior changed; the 96476 split remains Part 2.
- A failed or skipped test in the first isolation group no longer stops the second group: a group that ran to its end is reported as not passed, its results are kept, and the remaining recovery budget is withdrawn. A connection drop after a failure, and an unknown or incomplete result, still stop the job.
- Preserve typed timestamps in the genuine-helper test fixture so the recovery assertions also run under Icelandic culture.

## Unreleased — #407 (Copy Table: FlowFields as source fields)
- A FlowField may be a source field of a Copy Table rule (Copy Field Mapping lookup and validation, rule policy `R1-field`); a FlowField as destination is still refused. No new object IDs.
- `Copy Mapping Check ori`: new `PrepareSourceCalc` (called from `SetSourceIsolation`, so every source RecordRef that supplies values gets it before its first read) registers each distinct mapped non-blob FlowField with `SetAutoCalcFields` and applies the saved FlowFilters (language-neutral view). The ID-batch design is unchanged; the Blob `CalcField` is unchanged.
- FlowFilters (for example Date Filter) are stored in the existing Source Table Filter; Preview `checks` lists `calculatedSourceFields` and `sourceFlowFilters`.
- `ValidateView` no longer overwrites a filter just replaced in memory with the stored one (a saved filter could not be replaced by `SetViewAsFilter` + `Modify`).
- The source field lookup of the rule page offers FlowFields (`Copy Tbl. Fields Selection ori`, `SetIncludeFlowFields`); the destination lookup offers Normal fields only. The field chosen in either lookup is now kept; before, the old value was written back (test `AC407_SourceLookupOffersFlowFields`).
- Tests (in 96476, no new IDs): `AC407_AC1`, `AC407_AC2`, `AC407_AC3`, `AC407_AC4` (1 000 rows); test table 96480 gets fields 12-14. Help is English only (Locked); no new translatable text.

## Unreleased — #394 (hermetic Data Exchange import tests)
- Test-only: Import361 Data Exchange tests in codeunit 96466 filter to definition T353X361 and the run's own entry numbers, so leftover Data Exch. rows no longer fail them; new Scenario_AC04_ForeignDataExchRowDoesNotAffectImportChain proves a foreign entry is neither counted nor removed. No new objects, no product change.
- Test-only (amend): the foreign Data Exch. header and field (value F394) are now seeded for both the success and the rollback chain and asserted intact after the run and after the chain cleanup.
## Unreleased — #396 (caller guard on test fixtures)
- Test-app only: Ask Fixture Msg, Condition Response Msg, Posting Audit Ask Msg and Effect Contract Fixture start `ExecuteBifrostTask` with `Argument.AssertIsLicensed()`. No new object IDs; four tests added to Playbook Effect Tests ori (96461). No docs impact.

## Unreleased — #395 (Help.Orchestrator.Get caller guard)
- `Help Get Impl ori` (10035570): `ExecuteBifrostTask` now starts with `Argument.AssertIsLicensed()` (then `AssertVersion1`), so a direct call that did not come through Foundation's dispatcher is refused with the licence error. Licensed callers see no change; the type stays free of charge (audit bifrost-support#86).
- Tests: `HelpGetRefusesUnlicensedDirectCall` (new, 96422) and Help.Orchestrator.Get in `EveryOrchestratorMessageTypeRefusesAnUnlicensedDirectCall`; `HelpGetReturnsNonEmptyMarkdown` (96422) and the 1033/1039 help check in 96401 now dispatch through `Dispatcher ori`. Test helper 96457 gains `ExecuteInLanguage` (message language passed to `EnqueueAndProcess`). No new object IDs; no docs impact.

## Unreleased — #391 (output "staged" for Sales.OrderConfirmation.Pdf, Sales.Quote.Pdf and Purchase.Order.Pdf)
- The three PDF message types accept `output`: `inline` (default, answer unchanged, byte for byte) or `staged` (case-insensitive). Staged saves the PDF through Foundation `Blob Staging ori` (Source = the message type name, owned by the caller and company) and answers `staged`, `stagingId`, `contentType`, `fileName` (`SalesOrderConfirmation-`, `SalesQuote-` or `PurchaseOrder-<systemId>.pdf`) and `byteSize`, with no inline content. Playbooks chain it with `@N.stagingId` through Result Log Paths.
- An unsupported `output` is refused with `InvalidParameter` on `output` before the report runs (No. Printed is not raised); a PDF above 25 MB is `PreconditionFailed` and an empty PDF `BusinessCentralError`, both without a staging row. Contract parts and the Help roster (en) document the parameter, the staged answer, the errors and the example.
- `Report Msg Handler ori`: `ParseOutputMode` is now internal; new internal `StageFile` and `StageDocumentPdf` share the cap and the staged answer with `Orchestrator.Report.SaveAs` (its answers are unchanged); new internal test seam `OnAfterDocumentPdfRendered`. New label `DocumentTooLargeNextStepTok`. No new app object.
- Tests: scenarios `Scenario_AC01`-`AC21` in the existing codeunits 96481, 96471 and 96480; new test permission set 96407 `PDF Denied Probe ori`. No docs impact in this repo; the businesscentralal/bifrost pages get a docs task.
- is-IS: þrjár PDF-skeytagerðirnar taka við `output` (`inline` sjálfgefið eða `staged`). Staged vistar PDF-skjalið í Blob Staging og skilar `stagingId` í stað skjalsins; ógilt `output` er hafnað áður en skýrslan keyrir. is-IS.xlf er endurgerð.

## Unreleased — #384 (posting with Copy Table)
- Added mapping fields 44–45: Delete Source After Copy (off by default) and Source Read Isolation. Atomic Table-source posting reads with UpdLock, freezes the bounded source scope, captures SystemRowVersion, and deletes only copied rows with Delete(true). Missing/changed rows fail with SourceChanged. Weak isolation, non-atomic deletion, Data Exchange, Enqueue, protected tables and missing delete permission refuse before writes.
- Added active Copy Field Rule fields 20–21 (Value Source and Parameter Name), with legacy table fields 29–30 retained. Run and Preview accept case-insensitive scalar parameters, checked through normal transformation and temporary assignment before each mapping writes, including empty source scopes. Refusals name the parameter without its value. ISO dates use yyyy-MM-dd.
- In a playbook group, parent copies precede child copies; all copies finish before reverse-order deletion inside the existing rollback scope. The registry clears after commit or rollback, and deferred failures identify their owning member in the step log. Preview adds wouldDelete and holds no update locks. Existing mappings keep their defaults.
- New objects: codeunits 10035494 Copy Parameters ori and 10035495 Copy Delete Registry ori; enums 10035547 Copy Read Isolation ori and 10035548 Copy Value Source ori. Temporary buffer fields 5–8; issue-code ordinals 21–25; test permission set 96406 Copy Source Edit ori. Tests extend 96476 because the test codeunit range is full. Captions, tooltips, refusals and contract notes are bilingual.
## Unreleased — #362 (folder import sample / innflutningur möppu)
- FOLDER-IMPORT lists one connection folder, then imports, atomically copies, removes the parsed entry and deletes each successful file last, with one commit per file. Failed files remain, later files continue, and any failed item makes the run Failed without logging cell values. Use an OPEN mapping for scheduled imports.
- Listing is capped at 10,000 with `truncated` in its summary. Retained failures are retried first and can fill the cap, delaying later files until an operator fixes or removes them. External deletion is irreversible: a subsequent commit/session failure requires re-import from the producer; there is no compensation.
- Bilingual sample README and JSON; docs pointer: businesscentralal/bifrost#495. No new object IDs. Regression scenarios extend existing import-chain test codeunit 96466 and fixture 96462 (the test codeunit range is full).
- is-IS: FOLDER-IMPORT sækir skráalista einnar geymslumöppu og flytur inn, afritar, hreinsar gagnaskiptafærslu og eyðir hverri heppnaðri skrá síðast. Ein staðfesting er gerð á hverja skrá. Bilaðar skrár haldast og næstu skrár eru samt reyndar; ein bilun gerir keyrsluna Failed. Annálar geyma ekki reitagildi. Notið OPEN-vörpun í áætluðum innflutningi.
- is-IS: Hámarkið er 10.000 skrár og `truncated` sést í samantekt. Bilaðar skrár geta fyllt hámarkið og tafið síðari skrár þar til stjórnandi lagar þær eða fjarlægir. Ytri eyðing er óafturkræf; bregðist staðfesting eða lota eftir hana þarf að sækja skrána aftur frá sendanda. Engin sjálfvirk mótfærsla. Engin ný hlutanúmer; prófanir í 96466/96462.
## Unreleased — #358 (single-file import template / innflutningur einnar skrár)
- New sample playbook `app/assets/playbooks/FILE-IMPORT` (README en-US/is-IS, parameters, three step templates): `DataExchange.Import.Run` (stagingId, process false), atomic `Orchestrator.CopyMapping.Run` on `sourceFilter.dataExchEntryNo = @10.entryNo`, `DataExchange.Entry.Delete`; one commit group, one commit at the end. A failure rolls back target rows and entry; the uploaded file stays staged. The caller uploads in chunks first and passes the `stagingId`.
- Verify rules for a playbook with a Copy Run on a Data Exchange mapping (`Playbook Effect Guard ori`): new finding codes `CommitGroupEntryNotBound`, `CommitGroupImportNotInGroup`, `CommitGroupEntryNotDeleted`, `CommitGroupPreviewEnqueue`, `CommitGroupRowValueRead` (errors, en-US and is-IS text with a next step, they refuse the run), and info `CommitGroupModeUnresolved` for a run-time entry number or table. Entry.Delete need not be last. Help table lists the codes. No new app object IDs.
- Atomic Copy Run inside a commit group: the trial-pass failure text now names up to 20 line numbers per issue (`..., 1 row(s), lines 57`), still no cell values (`Internal Copy Table ori`). is-IS: `, línur 57`.
- Verify (amend): a Copy Run whose `dataExchEntryNo` is bound to a step that is not a `DataExchange.Import.*` member now reports `CommitGroupEntryNotBound`, and the row-value read check also reads the `tableNo` alias (`Data.Records.Get`). Regression scenarios `Import358_BindingToNonImportMember_Refused` and `Import358_RecordsGetByTableNo_Refused`; the #361 Data Exchange fixture chain now uses the import and delete stand-ins.
- Verify (amend 2): a Copy Run on a Data Exchange mapping with no `sourceFilter`, a non-object `sourceFilter` or no `dataExchEntryNo` now reports `CommitGroupEntryNotBound` instead of passing. Regressions `Import358_MissingBinding_Refused` (three shapes) and `Import358_AC2_TrialFailureNamesLine` (group trial failure text ends `, lines 2`, no values).
- Tests: scenarios `Import358_*` in `Playbook Runner Defects ori` (96485) because the test codeunit range 96400-96499 is full and PR #388 edits `Playbook Import Chain ori`; stand-in enum extension 96463 `Import Template Types ori` (values 96469, 96470).
- is-IS: ný sýnisverkáætlun FILE-IMPORT flytur inn eina upphlaðna skrá í einni færslu: innlestur, atomic afritun og eyðing færslunnar í einum bókunarhópi. Við villu afturkallast allt og skráin helst í biðgeymslu. Verify hafnar handsmíðuðum keðjum sem rjúfa þetta og skýrir frá með íslenskum texta og næsta skrefi.

## Unreleased — #368 (Bifröst page: execution log with Request Log, table tools in Tools)
- `Overview Orchestrator ori` (10035538): **Bifrost Orchestrator Setup** and **Bifrost Playbooks** stay under Setup (Playbooks returns to its released place after Orchestrator Setup; actionrefs in `Category_Setup`). New actions `PlaybookExecutionLog` (`addafter(RequestLog)`, actionref in `Category_Messages`), `TableDataTool`, `CopyTablesMappingTool` and the hidden `TableDataWorksheetTool` (`addlast(NavTools)`, actionrefs in `Category_Tools`). AccessByPermission, captions, tooltips and is-IS text are unchanged.
- The released `Tools` group and its actions (`PlaybookInstances`, `TableData`, `TableDataWorksheet`, `CopyTablesMapping`, the inert `CopyPlans`) stay under Setup, all hidden (`Visible = false`), for AppSource compatibility. No new object IDs.
- Table Data Worksheet is hidden on Bifröst; Table Data replaces it and the worksheet still opens from Bifrost Playbooks > Related > Tools (page and permissions unchanged). `Help.Orchestrator.Get` and the Table Data guide name the new locations; is-IS and XLF updated. Tests extend 96467/96463/96449-area navigation tests and the secret-test navigation check.

## Unreleased — #356 (open-table import as a background job, poll from a playbook)
- New field: `Copy Table Run ori` (10035547) 25 `Job Queue Entry ID` (Guid) with key `JobQueueEntry`. `Copy Table Job Queue ori` (10035591) stamps it on the run row it creates (also on the Failed row of a gone Data Exch. entry); `Orchestrator.CopyRun.Get` reports it as `jobQueueEntryId`. No new object IDs.
- `Orchestrator.CopyRun.Get` takes `jobQueueEntryId` (the Enqueue answer), exclusive with `runId` and `code`/`id`/`last` (InvalidParameter). Without a run row the status is derived from the Job Queue Entry: Ready/On Hold/In Process/Waiting = `Queued`; Error = `Failed` with the issue code from the `ORI-COPY-<Code>` prefix of its error (unknown text = `Failed`; the text is never returned). No row and no entry, or another user's entry, = RecordNotFound.
- `waitSeconds` (0-60, default 0) re-reads every 2 s until Completed/Failed/Stopped; `maxWaitMinutes` (1-1440, default 60, from the entry's creation time) bounds a playbook poll. The response adds `runStatus`, `terminal`, `timedOut`, `stopPolling` and `waitDeadline`. Read-only; no sleep inside an open write transaction.
- Playbook: a step the runner enters again (Check step whose failure path returns to itself) no longer fails on the `Playbook Step Log ori` key; the latest execution replaces the step's log row (`Playbook Log Mgt ori`).
- Help: CopyRun.Get and CopyMapping.Enqueue describe the open-table import path, Commit After Step on the Enqueue step, and that execution mode is not prescribed (inline Run stays bounded by the caller timeout).
- Existing objects changed: codeunits 10035591, 10035624, 10035489, 10035487, 10035486, 10035549; table 10035547; tests `AC356_*` in 96476.

## Unreleased — #364 (Bifröst page: Setup and Tools)
- `Overview Orchestrator ori` (10035538): **Bifrost Orchestrator Setup** keeps its place after **Bifrost Setup**, which Foundation now holds in its Setup group, and gets an actionref in `Category_Setup` (menu bar **Setup**). **Bifrost Playbooks** and the app's `Tools` group move to Foundation's `NavTools` group and get actionrefs in `Category_Tools` (menu bar **Tools**). No action or group is renamed or removed; captions, visibility and permissions are unchanged; `CopyPlans` and its actionref stay hidden and disabled.
- Foundation dependency floor 28.0.26.0 in both manifests (core#1878; built from core `main` 49c00a0 per the Architect ruling of 18.12.2026). CI probes the core-main build `1.0.23.952` (`latestBuild`) until core release 28.0.26 is published, per the Architect CI confirmation on #364.
- `Help.Orchestrator.Get` and the README describe the new paths (**Setup > Bifrost Orchestrator Setup**, **Tools > Bifrost Playbooks**). Tests 96467 (`AC364_PromotedSetupAndTools`, metadata parent groups) and 96422. No new object IDs.
## Unreleased — #361 (import chains in one rollback scope)
- A Commit After Step group can now hold an atomic `Orchestrator.CopyMapping.Run`. Under Omit Commit the run joins the caller's transaction: no Commit, no checkpoint, no boolean `Codeunit.Run`; the trial pass runs in-process (a TryFunction per row that writes nothing) and a failing trial raises one error with the aggregate issues (code, field numbers, count, no values) before any target row is written; the write pass runs directly and a trigger or Validate error is logged as its issue code and field numbers, with no copied values, so the group rolls back the run row and the target rows. A non-atomic Copy Run under Omit Commit, Preview and Enqueue are refused as before (`OpenTransaction`). `Orchestrator.CopyMapping.Run` left the commits-on-execute list; in a group `version` and `expectedCount` are optional on `Orchestrator.CopyMapping.Run` (a Data Exchange entry written by the import member in the same group has no version or row count to confirm beforehand): when absent the recomputed row count feeds the `Atomic Max Rows` bound and the trial pass is the check, when sent they are checked as before; a foreground Run and Enqueue still require both (`MissingParameter`). The atomic mode is decided from the request `atomic` (overrides the mapping), the mapping, or a Data Exchange source (always atomic).
- External-effect rule: a `Storage.*` step that acts outside Business Central (matched by name; read-only Storage names are not external, any other `Storage.*` name is; `Storage.Upload.Commit` when `storageCode` is not empty or unresolved) is allowed in a group only as the last member and at most once. New Verify finding codes `CommitGroupExternalNotLast`, `CommitGroupExternalTwice`, `CommitGroupProcessTrue`, `CommitGroupCopyNotAtomic` (errors) and `CommitGroupModeUnresolved` (new severity `info`, never blocking); the runner refuses the same cases before the group runs, and refuses `process` true on the resolved request of a `DataExchange.Import.*` member before the handler runs.
- Guarantee: any failure before the external call, or where the member confirms that no external effect happened, leaves Business Central unchanged and the file in place. A timeout or lost response during the external call, and a failed item commit or session after a successful delete, roll Business Central back while the file is gone; recovery is re-import from the producer, no compensation is built. The non-Omit-Commit copy path is unchanged.
- Tests: new test codeunit 96466 "Playbook Import Chain ori" (`Import361_*`) with a test-only stand-in for external and import types (new enum values 96467/96468). No new object IDs in the app. Whole-run scope stays out of scope.

## Unreleased — #357 and #379 (Data Exchange line samples and copy speed)
- Preview, Run and CopyRun.Get report exact failing-line counts, the first 20 distinct stored line numbers in ascending order, and the source column number and definition name when known. Table-source issue JSON is unchanged. Only the first failing rule per line is reported; no cell values are returned.
- Atomic trial failures preserve all issue samples; a write-pass failure records its known line while all target writes roll back. Flat-file line numbers exclude the definition's header lines; query results use stored 1-based row positions.
- Existing table 10035548 adds fields 6 `Sample Lines` (Text[250]) and 7 `Sample Count` (Integer); no key change or new object IDs. Existing codeunits 10035624/10035488, three response contracts, is-IS translations and tests 96476/fixture table 96479 are updated.
- The Data Exchange source counts its lines (`AtomicSourceCount`, run before every atomic Enqueue, Execute and write) in one ordered pass that reads only `Line No.`. It used one query per line: 2,006 statements for 2,000 lines at 3482aa4.
- A batch of Data Exchange lines is loaded in one ordered pass per batch, not with a `FindFirst` per line. The first row of each line in key order stays its identity, so key maps, checkpoints and issues are unchanged.
- The atomic write stores each line's key map row with one insert first and reads it only when it already exists (resume or a repeated run). The `Get` that missed before every new row slowed each later row of the one atomic transaction: on own local BC 29, 8,000 lines took 69 s to write with Get first and 21 s with insert first.
- No change to the atomic rules, the limit, the trial, error rows or message contracts. Tests in 96476: AC379 read-growth guard (200 and 2,000 lines, 20 columns) and valid/error-file equivalence against the 3482aa4 results. No new object IDs.

## Unreleased — #354 (sourceFilter: one Data Exch. entry per run)
- The sourceFilter and scoped version help descriptions are translated in Icelandic, including the Preview response confirmation.
- `Orchestrator.CopyMapping.Preview`, `.Run` and `.Enqueue` take `sourceFilter` `{"dataExchEntryNo": n}`. It is required for a Data Exchange Line mapping and refused for a table mapping; every other shape (`null`, `{}`, arrays, scalars, other keys, strings, booleans, fractions, 0, negatives, overflow) is `InvalidParameter` with a nextStep (ruling 7806172738 point 4, dedicated reader). The #353 refusal of Data Exchange mappings is gone.
- Order: shape, then the header-only owner and Def Code check, then any `Data Exch. Field` read. A missing, foreign, deleted or other-definition entry answers the same `RecordNotFound`; a foreground refusal writes no run row.
- Preview binds the entry: for a Data Exchange mapping `version` is `((Mapping.Version - 1) * 1000000007 + entry) mod 2147483647 + 1`, and `expectedCount` counts the entry's distinct lines. Run and Enqueue recompute both, so a Preview of another entry is `VersionChanged` and a changed line count is `PreconditionFailed`. Table mappings keep the plain mapping Version.
- Enqueue of a Data Exchange mapping stores `ORI-VERSION=<mapping Version>;ORI-ENTRY=<entry>` (replaces the unreleased `|entry=` part from #355). The job refuses a malformed string with `ORI-COPY-NotFound`, checks version, then entry; an entry gone before the job starts inserts one Failed run row with Issue Code NotFound and the entry number, commits it and raises `ORI-COPY-NotFound`. The atomic write rechecks the entry before every batch, so a deletion mid-run fails the whole run with NotFound and writes nothing.
- New field: `Copy Table Run ori` (10035547) 24 `Data Exch. Entry No.`; `Orchestrator.CopyRun.Get` reports it as `dataExchEntryNo`. No new object IDs. Existing objects changed: codeunits Internal Copy Table (10035624), Copy Table Job Queue (10035591), Copy Msg Common (10035488), Copy Msg Handler and the Preview/Run/Enqueue/Run.Get contracts; test 96476.

## Unreleased — #355 (atomic copy)
- Copy mappings default to all-or-nothing; Run and Enqueue accept an `atomic` override. Data Exchange always remains atomic. Existing table mappings retain batch behaviour through a one-time upgrade tag.
- Atomic runs trial every row without triggers/validation, then write all batches and completion in one transaction. Write errors roll back every target row; atomic runs have no resume checkpoint.
- Scheduler Setup has `Atomic Max Rows` (default 100,000; three BC 29 Enqueue measurements per size qualify at at most ten minutes); Preview reports effective atomicity, the bound and ignored stored SkipRow. Explicit atomic SkipRow is refused.
- No new product objects. Test fixture tables 96404/96405 hold the twenty-field sizing data. New fields: Copy Table Mapping ori (10035632), 43 Atomic; Copy Table Run ori (10035547), 21 Atomic and 22–23 phase durations; Scheduler Setup ori (10035536), 70 Atomic Max Rows. Copy Issue Code ori (10035545) adds 20 AtomicLimit.
- `Orchestrator.CopyRun.Get` declares `atomic`, `trialMilliseconds` and `writeMilliseconds` on each run. The `options` text of Preview, Run, Enqueue and CopyRun.Get names the atomic switch.

## Unreleased — #282 verify-close gaps (Copy Table)
- G2/Z2: the copy engine no longer reads `GetLastErrorText` to learn why an isolated run failed. The raising code stores its coded name in `Copy Msg Common ori` (new `RaiseCode`) before `Error()`, and `RunOp` returns only that stored name or `Failed`.
- §4.4/D4: `Orchestrator.CopyMapping.Run`, `.Enqueue` and every `Orchestrator.CopyRun.Get` run entry now state the effective `options {validation, insertTrigger, modifyTrigger}`, like Preview. `CopyRun.Get` reads them from the run's own snapshot (new fields 18-20 on `Copy Table Run ori`, set at run start), so a later mapping edit or deletion does not change run history (receipt F1).
- §4.5: `Orchestrator.CopyMapping.Preview` answers `checks {schema, permissions, protection, ownership, blocked, setupModeActive, classification}`; contracts declare the new fields.
- Existing objects changed: codeunits 10035565, 10035624 (engine), Copy Msg Common, Copy Msg Handler and the Preview/Run/Enqueue/Run.Get contracts; test 96476. No new object IDs.

## Unreleased — main CI fix (Deploy to Bifrost, run 49944294320)

- Fixed: the #350 upgrade step `App Upgrade ori.ClearClientCredentials` read Foundation's `App Secret ori` (10078304) directly, which the upgrade user on the UAT tenant may not read, so the 28.0.9.199 → 28.0.9.200 upgrade failed with HTTP 422. The CREDENTIAL-* codes are now derived from the app's own Client Credentials rows and field 280 (the removed naming rule) and unregistered through the Foundation secret store; the registry is only scanned for orphan codes when `ReadPermission()` allows it. No new object IDs. Test: `UpgradeClearsCredentialsWithoutRegisteredSecrets` in 96403.

## Unreleased — #369 (Copy Table sensitive fields)
- Copy Table classifies a source field as sensitive when Foundation reports it read-restricted (`IsFieldReadRestricted`) or when it is a Blob, Media or MediaSet field (new internal `IsSensitiveField`; the Orchestrator keeps no field list of its own).
- Z4: a `Source Table View` filter on such a field is refused with `InvalidFilter` at authoring, Preview, Run and Enqueue, before any count.
- Z5: a rule with a sensitive source field may only use Copy, Substring or Trim; Constant (with a source field), ValueMap, Template, Replace, Regex and the other transforms are refused with the `CopyPolicy` code `Z5` (table, field, rule only). Source-free rules are unaffected.
- Preview `sensitive` metadata uses the same classification. A sensitive type does not make a mapping restricted.
- D5 (Gunnar 03.12.2026): trial never writes; regression tests only, no `ExternalEffect` flag. Limit (Architect ruling 7772439811): Masked/Password fields that Foundation does not report are outside this change.
- Existing objects changed: codeunits 10035565 (Copy Mapping Check), Copy Msg Common; test tables 96400 (fields 5-7) and 96401 (field 13); tests 96474/96476. No new object IDs.

## Unreleased — #360 (dispatcher foreground cap)
- `Orchestrator.CopyMapping.Run` skips the 5000-row foreground cap when `GetInvocationSource()` is `Dispatcher` (a playbook step or an MCP call). Queue, Task and Direct calls above 5000 rows still answer `UseEnqueue`. The exemption does not commit and does not enqueue. `batchSize` 1–5000, the caller timeout and the Omit Commit refusal are unchanged.
- A restricted mapping run as a playbook step above 5000 rows still answers `SetupModeRequired`. Preview nextStep stays classification-based.
- Help and the copy contracts, in en-US and is-IS, say the cap applies unless the call comes through the dispatcher, and that an outer timeout still applies.
- No new object IDs. Existing objects changed: codeunits 10035485, 10035486, 10035487, 10035569, 10035489, 10035576; tests 96476.
## Unreleased — #353 (Data Exchange Line as a copy source)
- `Copy Table Mapping ori` has the additive fields `Source Kind` (enum 10035546 `Copy Source Kind ori`: Table = 0, Data Exchange Line = 1), `Data Exch. Def Code` and `Data Exch. Line Def Code`. Table mappings read Table with no upgrade; the Data Exchange Line kind fixes the source table to `Data Exch. Field` (1221) and the rule's source field is a Column No. of the line definition's `Data Exch. Column Def` (an unknown column is an authoring error with a next step). Both codes are required; kind and codes cannot change while the mapping has rules; Source Table View and Filter must be empty; Match Strategy KeyMap is refused (use PrimaryKey or Fields).
- Engine: a Data Exchange mapping reads one entry (internal `SetDataExchEntry`, #354 adds the message parameter), pages whole lines by Line No. and pivots `Column No. > 0` through the temporary, internal buffer table 10035550 `Copy Column Buffer ori` (BLOB aware via `Data Exch. Field.GetValue`; a value over 2048 characters is a Conversion row issue unless the target is a Blob). Column values come through the adapter, not through `SourceRecRef.Field(n)`; for these sources `SourceRecRef` is the line's first `Data Exch. Field` row. The entry must belong to the caller and match the definition, otherwise the answer is NotFound (only the `Data Exch.` header is read first).
- `ParentKey` links a child line to its header by Node ID / Parent Node ID (XML definitions only; flat definitions are refused). `Copy Key Map ori` gets `Data Exch. Entry No.` (key); identity rows are written for every line with a target row and deleted with the entry (`Data Exch.` delete subscriber) or by the next run of the mapping.
- Classification: the source side is table 1221 (`Value`, `Value BLOB`); a Column No. is never used as a field number.
- `Orchestrator.CopyMapping.Preview`, `.Run` and `.Enqueue` refuse a Data Exchange Line mapping with `InvalidParameter` and a next step (entry parameter: #354, Enqueue: #356). Table mappings are unchanged. Their published help (`GetNotes`, en-US and is-IS) now explains the column-buffer adapter: a rule's source is a Column No., values come through the internal column buffer and not `SourceRecRef.Field(n)`, a missing column is empty text, an over-long scalar value is a Conversion issue, and event `SourceRecRef` is the line's first `Data Exch. Field` row (ruling 7781981424 point 1).
- New objects: enum 10035546, table 10035550, test table 96479 `Copy Exch Target ori`. Tests `AC353_*` in 96476 and 96474 (including `AC353_QueryCsvPivot`, a flat entry whose definition carries query column names, and the authoring scenario in 1033 and 1039). AC7 (MCP end-to-end with the playbook template): NOT_RUN, template #358 not built.


## Unreleased — #349 (slice 1, guidance)
- Receipt amendment: the clean 120-row Preview help example points to foreground Run. Run help separates oversized-copy recovery from other preconditions: Enqueue only for open mappings with setup mode off; otherwise use filtered foreground slices of at most 5000 rows. Regression coverage checks the example against runtime Preview and limits queue advice to the oversized refusal. No new object IDs.
- `Orchestrator.CopyMapping.Preview`: a clean preview now points to `Orchestrator.CopyMapping.Run` up to 5000 source rows. Above that it points to `Orchestrator.CopyMapping.Enqueue` for an open mapping, and for a restricted mapping (or while setup mode is on) to a new slice instruction: narrow the source filter to at most 5000 rows, Preview again, then Run in setup mode; repeat per part (ruling 7692003213 point 3).
- `Orchestrator.CopyMapping.Run` above 5000 rows keeps the code `UseEnqueue`; its next step names Enqueue only for an open mapping, otherwise the slice instruction. English and is-IS texts.
- Slice 2 (ruling 7766502249 §5): Preview, Run and CopyRun.Get Related/Workflow guidance names foreground `Orchestrator.CopyMapping.Run` and limits Enqueue to an open mapping while setup mode is off (restricted mappings and setup-mode sessions: slice into foreground Runs). No step says "Start the copy as a job". `Orchestrator.CopyMapping.Enqueue`: effect kind stays `write` with the same parameters; its description lists the three queue outcomes (accepted, `ForegroundOnly` with setup mode on, `SetupModeRequired` for a restricted mapping); examples are labelled setup-off/setup-on. Help overview: take-over line, Step 5 and copy-rules guide route to Run; the Enqueue roster row names `ForegroundOnly`.
- Fix: the Help overview roster and count now include the copy types with IDs below 10035535 (`Orchestrator.CopyMapping.Run`, `.Enqueue`, `Orchestrator.CopyRun.Get`, enum values 10035485-10035487); the app range starts at 10035485 since 03.12.2026.
- Existing objects changed: codeunits 10035485, 10035486, 10035487, 10035488, 10035489, 10035569, 10035576; tests 96476, 96422. No new object IDs.

## Unreleased — #348 (in progress)
- Copy Table uses native AL access with BC permissions and a central config/security target deny-list. Iceland and Treasury gates and stored-secret tables are listed centrally by ID; other extensions can add tables through `Copy Mapping Check ori.OnCollectDeniedCopyTargets`. Treasury Card Token, Card Token Import and DocEx Credential Id remain writable.
- Restricted copies require Setup Mode and foreground execution. While Setup Mode is on, no copy can be queued: run it in the foreground or turn Setup Mode off. With Setup Mode off, open copies can be queued and restricted copies are refused. Queued copies check restrictions again when they start.
- Protection-check failures refuse the copy without exposing the owning app error text. Preflight writes nothing; mappings and batches already committed remain if a later check fails. A protection failure ends the run as failed even when ordinary row errors would be skipped.
- New checkpoints retain identities only; existing values and parent keys are read natively under BC permissions. Public copy results continue to contain aggregate counts and codes only.
- Copy-run audit rows now freeze source/destination table IDs alongside the platform-created user and aggregate counts, so later mapping edits do not rewrite history.
- Existing objects changed: codeunits 10035565, 10035624, 10035591, 10035578; enum 10035545; table 10035547 fields 16/17; tests 96474/96476. No new object IDs.
- Source views retain Foundation validation and refuse filters on protected fields. Restricted page selections fail before writing; use `Orchestrator.CopyMapping.Run` in an approved setup-mode session for restricted mappings.

## [Unreleased] — after 28.0.9



### Added
- Issue #352: new Copy transform **Parse** (value 18) turns a text value into an Integer, BigInteger, Decimal, Date, Time, DateTime, Boolean, Guid or Duration field. `Copy Field Rule ori` (10035541) gains additive fields 13-19 `Parse Format`, `Date Pattern`, `Decimal Separator`, `Thousand Separator`, `Empty Handling`, `True Values`, `False Values`; new enums 10035626 `Copy Parse Format ori` (Invariant, Pattern) and 10035627 `Copy Empty Handling ori` (Blank, Error); new internal codeunit 10035493 `Copy Parse ori`; new issue code `ParseFailed` (19) in `Copy Issue Code ori`, carrying the destination field and a count, never the value. Date Pattern accepts exactly yyyy-MM-dd, d.M.yyyy and dd/MM/yyyy; Decimal, Integer and BigInteger use explicit separators with strict groups of three; Boolean uses token lists (defaults 1,true,yes,já / 0,false,no,nei). Empty Handling = Blank assigns nothing and the row continues. An unusable configuration, text to text and a non-text source are refused with a next step, by the write and by `Orchestrator.CopyMapping.Preview` at level schema. Parse stays out of the Copy/Substring/Trim allowlist for sensitive fields (Z5). Atomic ParseFailed behaviour belongs to #355. Existing rules and mappings are unchanged (additive fields, no upgrade code). Help recipe text and is-IS translation added.
- Release note: a playbook run now knows about the previous run of the same playbook and about its last successful run (status, start and end times), so its steps can work only on what changed since the last successful run. The first run has no previous run to compare with.
- Issue #346: `Playbook Workspace ori` (10035583) seeds `_sys.lastRun` (instanceId, status, startedAt, finishedAt) and `_sys.lastSuccessfulRun` (instanceId, startedAt, finishedAt) in `BeginRun` from `Playbook Instance ori` of the same playbook in the current company (Completed, Failed or Cancelled; Running, Draft and the current instance never count). A block with no matching instance is left out. `Orchestrator.Workspace.Preview` takes an optional `playbookCode` (unknown code: RecordNotFound) and seeds the same blocks. Help.Orchestrator.Get documents both blocks, the `startedAt` cut-off and a worked changed-since example (en-US and is-IS). No new object IDs, no schema change; tests extend `Workspace Test` (96401) because the test range has no free codeunit ID.

### Changed
- Table Data Management marks restricted tables, can hide them, and checks access before viewing, editing, importing or exporting. Restricted fields are omitted from the editor and exports; write restrictions produce per-field errors. Multi-table exports skip restricted tables and name them in a summary (#344).

### Maintenance
- CodeCop on unchanged Table Data and retired Copy Plan objects: temporary records use the Temp prefix (AA0073), declarations are ordered by type (AA0021), and the three hidden Copy Plan actions have an empty OnAction so AA0194 is satisfied. They stay hidden, disabled and inert; generation is not restored (#286). No behavior change.
- New internal codeunit 10035492 `Table Data Restriction ori` centralizes Foundation and BC access checks. No new message types or app dependencies.

## [Unreleased] — Issue #340 Runtime Package workflow sync

### Maintenance
- #340: Runtime Package (`.github/workflows/RuntimePackage.yaml`) synced from core 19d3bfc (core #1832/#1833): majors below app.json application are skipped with a step-summary line, not failed. Workflow file lands through the gated host push.

## [Unreleased] — Issue #338 copy existence check

### Fixed
- Copy Table existence check (`FindExisting` in codeunit 10035624) uses the write policy and records a refusal as `Policy` with target field 0 and source field 0. A destination that Setup Mode leaves write-open and read-restricted for Data.Records no longer fails a PrimaryKey trial as `Conversion` on the last key field. The check still requires Business Central read permission on the destination and returns no row values. No new object IDs. Treasury is unchanged.

### Tests
- Codeunit 96476: a read-restricted write-open target returns a trial insert, a rerun modify, Preview and Run responses without row text, and a Stopped Policy issue at field 0/0 when Business Central read permission is missing. The trial insert and the rerun are repeated under language 1039. No new object IDs.

## [Unreleased] — Issue #335

### Changed
- Copy Mapping help in English and Icelandic explains that Enqueue accepts Setup-Mode-only targets, but its Job Queue session has no Setup Mode and fails with `ORI-COPY-Policy`. Enqueue, Run and the Copy Mapping topic direct callers to `Orchestrator.CopyMapping.Run` in Setup Mode. No behavior change or new object IDs.
## [Unreleased] — Issue #286

- Retire Copy Plan navigation and generation in favour of Copy Table Mapping. Tables 10035577/10035578 and pages 10035580/10035604/10035608 are Pending at 28.0.9.0; existing data and permissions remain. No upgrade or data deletion runs.
- Remove internal generator codeunit 10035622 and its permission grants and feature-specific tests. Keep the three released Copy Plan actions hidden, disabled and inert for AppSource compatibility (Architect ruling 7637610973); the generator is not restored. Keep standalone Transform and Table Data coverage, and add bilingual navigation/help retirement checks in 96467. No new IDs; deleted IDs are not reused.
- Synchronize English and Icelandic help with the replacement recipe and decision tree, preserving the Playbook View role boundary for Table Data pages.

## [Unreleased] — Issue #285 legacy take-over sample

### Added
- Sample playbook `app/assets/playbooks/LEGACY-TAKEOVER/` (issue #285 scope item 7): step templates for Preview (step 10), Enqueue with the previewed `version` and `expectedCount` (step 20, Start condition `10.blocked` Equals `false`) and CopyRun.Get (step 30), each with the Success condition `status` Equals `Success`, with a README for the step settings and the Omit Commit rule. No AL change and no new object IDs.

## [Unreleased] — Issue #285 queued copy

### Fixed
- Copy Mapping Enqueue now inserts its Job Queue Entry On Hold before transitioning to Ready, so the platform creates a scheduled task for the caller. Existing codeunit 10035624; no new object IDs. Scheduling regressions in test codeunit 96476 check both confirmed and empty-source enqueue paths and retain the version guard.
- The card-token help recipe uses pre-split Integer month/year fields with Copy for expiry, matching the supported field types. English and Icelandic are synchronized (ruling 7598864140 §4).

## [Unreleased] — Issue #327

- The Alpaca v2.11 container wait no longer hangs when the Test job reconnects to the container Default already started. A live app-info answer skips the replayed log, which does not contain `Ready for connections!`. Otherwise Test fails after 10 minutes (5 with no new log line) and Default after 20 minutes (10 with no new log line), with a clear message. No new object IDs.

## [Unreleased] — Issue #322

- Recurring Template card (page 10035543): closing a new card on which nothing was entered closes silently and saves nothing. Closing a saved template without a weekday or a Next Run Date Formula asks "This template has no schedule. Close anyway?" (is-IS: "Þetta sniðmát hefur enga tímaáætlun. Loka samt?") instead of a hard error; the template stays saved but unusable.
- Recurring Template (table 10035537) and Scheduled Entry (table 10035535): the schedule check no longer runs in OnModify or in the weekday / Next Run Date Formula OnValidate triggers, so fields can be edited in any order. The Ending/Starting Time range check stays.
- Scheduled Entry card (page 10035544) applies the same close rules: a new empty card closes silently, a saved entry without a schedule asks "This entry has no schedule. Close anyway?".

### Changed
- Use-time refusal: choosing a template without a schedule on a Scheduled Entry (also from Schedule Playbook) and unblocking a Scheduled Entry without a schedule raise an error with a title, the template/entry and the next step (open the template action). `Orchestrator.Playbook.Schedule` refuses such a template with `PreconditionFailed` on `recurringTemplateCode` and a next step; the contract errors chapter lists it.
- New public procedures `HasRecurringSchedule` and `CheckScheduleForUse` on both tables; `ValidateRecurringSchedule` is unchanged. No new object IDs; existing test codeunits 96411, 96415 and 96452 cover the change (1033 and 1039).

## [Unreleased] — Issue #285 acceptance evidence

- Issue #285 AC7 (walkthrough https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/285#issuecomment-7594125232): `Orchestrator.CopyMapping.Run` no longer fails with an uncoded `Failed` when the calling web service or API session is not listed in `Active Session`. The run records the session without its unique ID, and uses the owning server’s session-liveness probe when that row is absent. A competing call between committed batches is refused without changing the original run or checkpoint; a confirmed dead session is recoverable. An unlisted session on another server stays protected because the local probe cannot establish its liveness. No new object IDs.
- Issue #285 AC10 (ruling https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/285#issuecomment-7580774898): `Orchestrator.CopyMapping.Preview` (every level: schema, simulate, trial) and `Orchestrator.CopyMapping.Enqueue` answer the coded `OpenTransaction` refusal under Omit Commit or any open write transaction, before any check runs; they write nothing, queue no job and echo no value. `Orchestrator.CopyRun.Get` keeps working under Omit Commit. Help notes and PreconditionFailed contracts of Preview, Enqueue and CopyRun.Get say so (without Omit Commit Preview and Enqueue stay playbook-safe). Tests `AC285_AC10_OmitCommit_Preview` and `AC285_AC10_OmitCommit_Enqueue` in 96476.
- Issue #285 AC10 help (ruling point 3, worker review AMEND at 548c1c2): the changed notes of `Orchestrator.CopyMapping.Preview`, `Orchestrator.CopyMapping.Enqueue` and `Orchestrator.CopyRun.Get` and the PreconditionFailed contract entries of Preview and Enqueue are translatable labels with is-IS translations, so `get_message_type_help` serves them in Icelandic at 1039.

### Tests
- Issue #285 tests (no new object IDs, existing codeunits 96476 and 96474): AC1 zero exposure across failing rows, Run, CopyRun.Get, Enqueue plus a failing job, run/issue rows, persisted `Message ori` request/response and `Playbook Step Log ori` (no marker, no source SystemId); AC3 page-authored rules with a source-less Constant give the same Preview/Run/Enqueue counts as `Data.Records.Set` authoring; AC5 a caller holding SUPER gets exactly the missing-mapping/missing-run `NotFound` answer from all four types; AC10 Run and Preview trial refuse an open write transaction, CopyRun.Get works under Omit Commit.
## [28.0.9.0] — Unreleased

### Removed
- Issue #350: the Client Credentials feature is removed with the Orchestrator API pages (#331, removal #332). Every Scheduled Entry is now restarted, released and scheduled in-process by `Scheduler Handler ori`, exactly like an entry that never had a Client Credentials Code: codeunit 10035545 `Scheduler API Client ori` is deleted and no scheduling code calls the Orchestrator API, the Entra token endpoint or any HttpClient. The entry is created or restarted in the orchestrator's own session (the Job Queue user that runs the orchestrator, the card or subform user, or the message-type caller), and the scheduler loop recreates a missing Job Queue Entry only when "Earliest Start Date/Time" is reached (the API path forced a future entry). Background execution still runs as the entry's configured Job Queue User ID when it is set, otherwise as the user who enqueued it; that rule is unchanged. Obsolete Pending (tag 28.0.9.0, removal with #332): table 10035538 `Client Credentials ori`, pages 10035546 `Credentials List ori` and 10035545 `Credentials Card ori` (now read-only Code and Description), and field 280 `Client Credentials Code` (its table relation is dropped). Internal credential members of `Secrets ori` are deleted; `RegisterAll` registers only `TELEGRAM-BOT-TOKEN`. New upgrade step `RemoveClientCredentials` (tag `ORI-350-REMOVE-CLIENT-CREDENTIALS-20261215`) unregisters every `CREDENTIAL-*` secret of the app (stored client ids and secrets and their registry rows, never read), blanks field 280 and empties the table. The Client Credentials action leaves Scheduler Setup, field 280 leaves the Scheduled Entry card and subform, help, message-type help, status text and tooltips no longer mention client credentials, and the permission sets drop the grants for deleted and retired objects (the table grant stays once, AL0432-pragma'd, because AS0103 requires one). The removal tests (upgrade cleanup, in-process restart, release and schedule, and restart ownership for a blank and a configured Job Queue User ID) live in the existing codeunit `Orchestr Secret Tests` (96403); the earlier credential tests there stay removed. No new app object IDs.

- Playbook conditions and field transforms now require a saved step for inserts, updates and renames, including generic data writers. Playbook import saves the header and steps before children and rolls back the entire import on a failed row.
- Renumbering a step moves its saved rows and updates branching, iteration, paging and workspace references in the same playbook. Execution history stays unchanged.
- Upgrade tag `ORI-321-OrphanStepRows-20261210` removes legacy conditions and field transforms without a step, with telemetry recording the playbook, step, table and count. Verify reports each group; the card offers **Remove orphaned rows** with confirmation.
- Unsaved steps display empty child parts. Adding a step with legacy saved rows shows one bilingual notification with **Attach them** and **Delete them** choices.
- New codeunits: 10035490 `Playbook Integrity ori`, 10035491 `Playbook Integrity Events ori`. New child-table FlowField 321 `Step Exists`. Bilingual in-app authoring guidance; help-site follow-up is tracked separately after merge (#321).

- Explicit `output: null` is refused as InvalidParameter in both languages, like every unsupported output value. Report staging tests compare all bytes of the same render for PDF, Word, Excel and XML.

- `Orchestrator.Report.SaveAs` takes the optional parameter `output` (`inline` default, `staged`). `staged`, and any file above 1 MiB (1,048,576 bytes) when `output` is left out, saves the rendered file to Blob Staging (source `Orchestrator.Report.SaveAs`) and answers with `staged`, `stagingId`, `contentType`, `byteSize`, `fileName` and `format` instead of `base64`. A file above 25 MB is refused (PreconditionFailed) and nothing is saved. A caller that does not send `output` and stays under 1 MiB sees no change. No new objects. Help roster, decision tree and contract text updated in en-US and is-IS; tests extended in 96464 and 96453.
## [Unreleased] — Issue #331

### Deprecated
- The five Orchestrator API pages (publisher `origo`, group `jobQueueOrchestrator`, v1.0) are `ObsoleteState = Pending` (tag 28.0.9.0): 10035537 `Scheduled Entry API ori`, 10035538 `Entries API ori`, 10035539 `Scheduler Status ori`, 10035540 `Log Entry ori` (the log-entry API) and 10035541 `Categories ori`. Feature Apps expose no API endpoints; use the Orchestrator message types through Bifröst Foundation instead. The pages stay callable (the client-credentials restart path still uses `scheduledEntries`); removal follow-up: #332. No new object IDs.

## [28.0.8.0] — 2026-12-09 — Issue #283

### Changed
- Reworks native Copy Field Rule execution in existing engine codeunit 10035624. Supports validation and trigger options, conflict strategies, ownership checks, batch checkpoints, resume and no-write simulation/trial. Header and rule policy checks run in isolated scopes so named ParentKey mappings can take their required locks without a nested TryFunction.

### Fixed
- Interrupted native copy runs whose owning session has ended can be resumed from the committed checkpoint or replaced by a new run. Active sessions remain protected, including session-number reuse after server restart. Source batch scans now run inside the guarded scope so permission or policy loss stops the run with a coded aggregate.

### Added
- Issue #285: message types `Orchestrator.CopyMapping.Preview` (codeunit 10035569, read, levels schema/simulate/trial), `Orchestrator.CopyMapping.Run` (10035485, foreground up to 5 000 rows, `UseEnqueue` above), `Orchestrator.CopyMapping.Enqueue` (10035486, job runs as the caller and carries the confirmed version) and `Orchestrator.CopyRun.Get` (10035487), with shared codeunits 10035488 `Copy Msg Common ori` and 10035489 `Copy Msg Handler ori`. Responses hold counts, codes and field names only; Run and Enqueue refuse a Blocked mapping and check `version` then `expectedCount`; only the user who saved a mapping or run can use it (same NotFound as for a missing one). Run is on the Omit Commit guard list. Help decision tree "Take over legacy data", is-IS captions, tests `AC285_*` in 96476. Amend: new issue code `ClassificationDowngrade` (enum value 15, is-IS caption) for a copy of a sensitive field into an open field, listed in the PreconditionFailed contracts of Preview, Run and Enqueue (other R1 refusals stay `Policy`); Preview on a root mapping returns `counts.mappings` (and `plan.mappings` for trial) per mapping in the tree, keyed by code, with the issues of the whole tree; `sampleSize` (default 200) now limits `evaluated`, while `sourceMatched` and `expectedCount` count every row; the `ORI-COPY-` code is read by letter codes, so names containing a lower-case 'a' are no longer cut short. Tests `AC285_R1_*`, `AC285_Preview_TreeCounts_And_SampleSize`, `AC285_Run_Above5000Rows_UseEnqueue`.
- Private copy history tables 10035547 `Copy Table Run ori` and 10035548 `Copy Table Run Issue ori`, internal key/checkpoint table 10035549 `Copy Key Map ori`, enums 10035544 `Copy Run Status ori` and 10035545 `Copy Issue Code ori`, and permission set 10035542 `BIFROST CopyExec ori`. Existing test fixture tables 96476–96478 keep their IDs and receive distinct `Test Copy` names. No new test codeunit allocation is assumed.
- Icelandic captions for the new aggregate history, issue codes, status and execution permission set.
- Acceptance coverage in existing test codeunits 96476 and 96474 proves native copy, validation/trigger overrides, sanitized failures, permissions, ownership, generated parent/child keys, checkpoint/resume, no-write previews, empty-rule refusal and equivalent page/API rule authoring. Header, rule, value-map and policy changes are rechecked at batch boundaries.

## [Unreleased] — Issue #301

### Changed
- Copy Fields Mapping (page 10035614) edits Copy Field Rule (table 10035541), shared with Data.Records authoring. Destination-first entry supports source-less constants and all rule columns; Clear Destination Mapping deletes a rule. CopyAuth grants both field pages and OrchMgt includes CopyAuth.
- Field suggestions create matched, policy-allowed Copy rules with one header version increment. The page-path engine reads only rules in sequence/destination order, applies transforms through Copy Mapping Check (10035565), and counts ValueMap SkipRow records as unchanged without writing them. Foundation write guards remain in force; scalar BCRule input uses invariant formatting.
- App Upgrade (10035538) converts legacy field lines once, preserving header Version and SystemModifiedBy. Existing rule sets, orphan lines and destination 0 are skipped; duplicate destinations keep the last source field and emit a metadata-only count. Legacy Copy Field Mapping (10035633) remains stored and becomes Pending at 28.0.8.0.
- English/Icelandic field captions, tooltips, authoring help and README explain the common rules and the page-path limits before #283. No new object IDs; existing test codeunits 96474, 96476 and 96459 cover the change.

All notable changes to Bifrost Orchestrator are documented here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this app uses
Business Central release versioning (`major.minor.build.revision`).

## [Unreleased] — Issue #314

### Fixed
- `96428 Data Records Hint Tests` (`JobQueueEntry_WriteHint`, `_Icelandic`) assert the Foundation 28.0.23 refusal text ("closed for setup writes through this request") and its administrator next step in en-US and is-IS, instead of the old force text. No new object IDs.
- Help keeps its plain factual "even with force" notes on restricted fields (guarded by the #309 tests); nothing suggests using `force`.
- Foundation dependency floor 28.0.23.0 in both manifests.

## [Unreleased] — Issue #309

### Fixed
- Orchestrator help, scheduling workflow and notes direct pause/resume changes to an administrator on the Scheduled Entry Card in Business Central. Removed suggestions to use force or obtain its permission set; retained plain field-restriction facts. English-only technical chapters stay identical in en-US and is-IS; translated Labels and XLF are unchanged. Behavior, permissions and message contracts are unchanged. Regression coverage extends test codeunits 96441 and 96467; no new object IDs.

## [Unreleased] — Issue #302

### Added
- Upgrade re-arms the Orchestrator management Job Queue Entry when it is in Error (codeunit 10035536 `RearmManagementJobAfterUpgrade`, called from App Upgrade 10035538 on every upgrade). Ready, In Process, On Hold and missing entries are untouched; a missing task scheduler, a blank, unknown or disabled Job Queue User ID writes nothing and logs telemetry O4NJQS-0014; success logs O4NJQS-0015; a re-arm that yields no live task or run-as assignment marks the entry Error with a message pointing at Orchestrator.Status.Restart (O4NJQS-0016).
- `Orchestrator.Status.Get` returns `managementJob` (status, errorMessage) and `failedEntries` (Scheduled Entries whose Job Queue Entry is in Error). Additive; the caller needs read permission on Job Queue Entry. is-IS translations added.
- Tests: Status Msg Tests 96419 (AC01-AC30), Status Get Perm Tests 96451, stub 96479, permission sets 96400-96403.

## [Unreleased] — Issue #305

### Added
- `Help.Apps.Get` now receives Orchestrator's own read-only setup status: create Scheduler Setup, then select its Job Queue user. Detailed answers include both steps and their setup-page actions; ready answers point to `Orchestrator.Status.Get`. Notification and client-credential setup remain optional. New codeunit 10035573 `Orchestrator App Status ori`; new test codeunit 96493 `Orch App Status Tests ori` covers both languages through the Dispatcher.
- Foundation dependency floor 28.0.22.0 in both manifests (already on main); application/platform/runtime floors are unchanged.

## [Unreleased] — Issue #287

### Changed
- App ID range extended down to 10035485-10035634 (absorbs the ex-ODBC block 10035485-10035534). Only the lower bound moved, so existing objects and upgrades are unaffected. No AL objects changed.

## [Unreleased] — Issue #294

### Fixed
- Telegram restart notifications display ⚠️, 📋, ❌, 🏢 and 🔴 correctly instead of corrupted text. Message wording and translations are unchanged. Formatter regressions extend test codeunit 96411; no new object IDs.
- Added an optional pre-commit hook that rejects corrupt emoji sequences and invalid UTF-8 in AL files under `app/` and `test/` (setup in README).

### Issues #293 and #295

- `Orchestrator.ReportLayout.Get` now exports an unambiguous extension layout by report ID and name, returning the selected layout's `appId`. Omission still prefers a zero-GUID layout, and ambiguous names require an explicit `appId` from List. Explicit IDs, including zero, still match exactly. No new object IDs.
- `Help.Orchestrator.Get` explains pausing, resuming and retiring scheduled playbooks, the `ID`/`SystemId` distinction, guarded writes and safe step removal. The Scheduled Entry reference now covers all 34 declared fields, their types, enum/option members and read-only FlowFields. Entry.Schedule and Playbook.Verify implementation help matches the overview.
- The retirement heading is translated into Icelandic; technical guidance and API keys remain invariant English. Bilingual lifecycle-help regression tests extend `Overview Navigation Tests ori` (96467). No runtime or permission changes; no new object IDs.

## [Unreleased] — Issue #288

### Added
- `Playbook Step ori` field 140 **Commit After Step** (`CommitAfterStep`, Boolean, `InitValue` true = every step commits after itself as before), on **Playbook Steps** after Stop On Item Error. A Message step with the field off (false) commits together with the next enabled step; a step whose message type's effect is `irreversible` (or that commits on its own or has no effect contract) cannot be turned off (OnValidate, Verify, runner). Existing steps are set to true by the upgrade (`App Upgrade ori`, upgrade tag `ORI-288-COMMIT-AFTER-STEP-20261204`): the runner runs the group row-wise per item (A1 B1, A2 B2, ...) inside one `Codeunit.Run` scope, dispatches every member through `Msg Executor ori` with Omit Commit and commits once after the last member. A member that raises, answers `status` Error or misses its Success conditions rolls the item back; the step log is written after the rollback (failed member Failed, earlier members Cancelled "Rolled back", later members Cancelled "Not run"). The playbook follows the last member's next-step paths; `Stop On Item Error` of the failing member stops the run.
- No new codeunit IDs (Claude Code 04.12.2026: 10035565/10035569 stay reserved for the Copy Table chain). The commit group rules (Verify findings `CommitGroupNotMessage`, `CommitGroupLastStep`, `CommitGroupExplicitNextStep`, `CommitGroupIterationMismatch`, `CommitGroupIrreversible`, `CommitGroupSelfCommitting`, `CommitGroupNoEffectContract`, `CommitGroupPaged`, the same problems refused at run time) are internal procedures of **Playbook Effect Guard ori**; the per-item scope is the `OnRun` trigger of **Playbook Runner ori**, run on a second instance of the runner.
- `Playbook Effect Guard ori.GetOmitCommitRefusal` (non-raising form of `CheckOmitCommitAllowed`).
- `Help.Orchestrator.Get`: new "Commit After Step" section for the agent that builds playbooks (what, when, how to set it with `Data.Records.Set`, an `ADVANIA-11`-shaped example, rules checklist, finding table, how to read the result, known limit); the field table row; the "each step commits independently / no rollback" sentences corrected.
- Groups inside paged blocks are not supported: Verify error `CommitGroupPaged` and a run-time refusal.
- Tests: the commit-group cases are in **Playbook Runner Defects ori** (96485); the write fixture `Test.Orchestrator.CommitGroupWrite` is enum value 96466 in enumextension 96461, implemented by **Effect Contract Fixture ori** (96462) in its commit-group mode. No new test object IDs.
## Unreleased

- Copy Table Mapping authoring through Data.Records.Get/Set (#284): new header options, version and owner checks; field-rule and value-map definitions; author permission set and bilingual recipe. Preserves the released GUID primary key and legacy Copy Fields Mapping page.
- Copy Table Mapping no longer loops forever when ordering a new mapping next to a staged row without a source table, and a mapping with field rules or value maps can be deleted again (#292).
- Objects: codeunit 10035565 `Copy Mapping Check ori`; tables 10035541, 10035545–10035546; enums 10035537, 10035540–10035543; permission set 10035541 `BIFROST CopyAuth ori`; test codeunit 96474 and fixture tables 96474–96478 and test permission sets 96474–96475.
- Test codeunit 96474 runs with `RequiredTestIsolation = Disabled` (runner 130451, ruling on PR #292): a Dispatcher `Data.Records.Set` hangs inside an isolated test transaction. Each test removes its own mappings and restores Change Log coverage, and `AC99_TeardownLeavesNoResidue` runs last.
- `OnBeforeGetCallerUserSecurityId` is a two-user test seam: production defaults to UserSecurityId. `OnResolveKey` lets the engine resolve ParentKey/AutoIncrement without adding a second transform codeunit.

### Changed
- Value-map authoring is internal to the app and uses `Data.Records.Set` for external writes (#292 AC4). External typed AL inserts cannot leave default definitions uncounted; generic writes retain Insert-plus-Modify staging and exactly one version increment.
- Value-map creation through `Data.Records.Set` increments the header once even with nondefault options (#292 AC4). Table 10035545 field 5 marks pending staged writes (existing rows remain complete) and is protected from generic writes; later edits increment once and unchanged writes do not increment. Regression tests extend codeunit 96474; no new objects.
- Foundation staged inserts preserve initial header Version 1 and count completed rule changes once; unchanged writes do not bump. Nonblank codes are unique while released blank codes remain valid by ID. Secret-field policy follows Foundation read restrictions in every mode (04.12 ruling).
- Completing a staged field rule validates the incoming definition before updating its header; header edits still revalidate all stored rules.
- ParentKey validates Foundation field restrictions on the parent's destination, so a restricted parent field cannot feed an open child field; bilingual Dispatcher regression coverage is included.
- Mapping list and card show the caller's definitions only. Legacy field-mapping triggers reject foreign owners. Source/destination tables, fields and filters are checked against Foundation policy without Force.
- Requires Foundation 28.0.22.0 with the public Write Policy ori probes (core#1724).

## [Unreleased] — Issue #289

### Added
- Playbook Steps has **Delete Disabled Steps** / **Eyða óvirkum skrefum**, with delete permission, count and step-number confirmation. `Playbook ori.DeleteDisabledSteps()` resolves disabled success chains for both navigation fields, refuses all remaining output references and loops together, preserves the entry path and refuses new Verify errors in one transaction. Step conditions and Transform mappings cascade; execution history stays.
- Regression tests: codeunit 96483 `Delete Disabled Tests ori` and permission set 96483 `Cleanup ReadOnly ori` (test fixture only); no new product object IDs. English/Icelandic tooltips, labels and Help guidance updated.

## [Unreleased] — Issue #279

### Changed
- `Orchestrator.ReportLayout.Get` (**Report Layout Get Msg ori**) and `Orchestrator.ReportLayout.Set` (**Report Layout Set Msg ori**) notes, and `Help.Orchestrator.Get` (**Help ori**, new "Editing Word layouts" section), describe editing Word layouts with the Dynamics 365 Business Central Word add-in: Get does not run Update and Export Layout, Set imports a user-defined copy, and in version 29 a replaced layout becomes Draft. en-US and is-IS; no new objects.

## [Unreleased] — Issue #277

### Fixed
- `Help.Orchestrator.Get` (**Help ori**, 10035576) now counts and lists only the message types of this app that are enabled for the caller in this company (`IsEnabled()`), as the installed catalogue does: a type that is off (for example `Orchestrator.Telegram.Message` without a Telegram chat, or a document type without read permission) is neither counted nor given a table row. The overview also says that the `Sales.*`, `Purchase.*` and `Help.Orchestrator.Get` types belong to this app, so the count is not compared with the `Orchestrator.*` prefix alone (the UAT sweep's 23 = the `Orchestrator.*` types only).
- `Orchestrator.Report.List` (**Report Msg Handler ori** 10035592, **Report List Msg ori** 10035593) accepts the documented `search` parameter: it keeps the reports whose name or caption contains the text, ignoring case, and combines with `processingOnly`. A `search` that is an object or array is refused with `InvalidParameterFormat`; the contract declares the parameter and the error. English and Icelandic texts.
- Tests: `Report Msg Tests` (96416) +3, `Misc Msg Smoke Tests` (96422) +1 and the #228 roster test now follows `IsEnabled()`, `Orch B2 Contract Tests` (96453) Report.List errors fixture carries the new entry. No object IDs added.

## [Unreleased] — Issue #275

### Fixed
- Deleting a **Playbook ori** (10035539) now deletes its steps, conditions and Transform mappings (new `OnDelete` trigger). Execution history (Playbook Instance and Step Log) is deliberately kept as the audit trail.
- New `Playbook.DeleteOrphanChildren()` and a **Remove Orphan Steps** action on Bifrost Playbooks remove children left behind by earlier deletes; the message counts every removed row (steps, conditions and Transform rows). No product object IDs added (the range is full).
- Test codeunit 96450 `Playbook Delete Tests ori`.
## [28.0.7.0] — Unreleased — Issue #273

### Changed
- Requires Foundation 28.0.20.0. The Bifröst overview page shipped in 28.0.19.0. Foundation 28.0.20.860 (core#1676) gives public `Serializer ori` inherent Execute on its internal data-record codeunits (core#1675), so a table-data reader can export without a wider role.
- Bifröst Related now opens Orchestrator setup immediately after Bifrost Setup, then Playbooks and Tools. The original Setup extension shows only the setup entry; shipped operational controls remain hidden for compatibility. Permissions and target pages are unchanged.
- Runtime help, README and Icelandic translations follow the new navigation. Existing navigation tests use Bifröst.

### Added
- Pageextension 10035538 `Overview Orchestrator ori` and test codeunit 96467 `Overview Navigation Tests ori` for bilingual navigation and setup-only regression checks.

## [Unreleased] — Issue #271

### Fixed
- AppSourceCop AS0139: **Copy Table Mapping ori** (10035632) and **Copy Field Mapping ori** (10035633) now set `AllowInCustomizations = AsReadOnly` on the table, so the 18 Data Copy fields no longer default to ToBeClassified. Per-tenant extensions can read the mappings but not edit them through customization. No object IDs added; no field, page or message contract changed.

## [Unreleased] — Issue #268

### Fixed — #239
- `Orchestrator.Report.SaveAs` now labels Word, Excel and XML output with their real MIME types; PDF remains `application/pdf`. English and Icelandic help lists all four types.
- File-size follow-up (AC02): the rendered BLOB byte length is available through Foundation, but SaveAs returns a binary stream. Adding a `size` field to the MCP reply belongs to the MCP runtime in mcp-stateless#265; no JSON wrapper replaces the binary contract here.
- Added test codeunit 96464 `Report Output 239 Tests ori` for bilingual rendering, byte lengths, omitted/case-insensitive formats and invalid inputs. No product object IDs added.

### Fixed
- **Table Data / Töflugögn** on Bifrost Setup and Bifrost Playbooks now opens Table Data Management (10035627), gated by that page's execute permission. The original worksheet (10035569) remains available beside it as **Table Data Worksheet / Vinnublað töflugagna** with its existing permissions. No page UsageCategory or message contract changed.
- Runtime help (10035576), README and Icelandic translations describe both paths and the read/export access granted by BIFROST TblRead ori.

- The navigation tests retain access to Library Assert under lowered permissions, so the read/export and missing-role checks verify product permissions without failing on the assertion library.
- **BIFROST TblRead ori** (10035540) now grants execute on the Serializer codeunit that the JSON export uses, so a read-only user can export; the AC03 test adds Foundation BIFROST Read ori and change-log fixture permissions.

### Added
- Test codeunit 96463 `Table Data Nav Tests ori`: bilingual TestPage navigation, empty-list navigation, read-only export, missing-permission refusal and help regressions. Existing worksheet tests follow the distinct worksheet action. No new product objects.

## [Unreleased] — Issue #266

### Fixed
- CodeCop warnings from the #261 and #262 ports, without suppressions or ruleset changes: AA0214 in `Copy Table Mapping ori` (10035632) `UpdateIndentationTree` (each child mapping now gets its Indentation set before `Modify`, through the new internal procedure `UpdateChildIndentation`; same results), AA0021 in `Table Data JSON Mgt ori` `GetFileKey` (variable order), and AA0215 file names: `BIFROSTTblDataRd.PermissionSet.al` is now `BIFROSTTblReadori.PermissionSet.al` and test `OrchTblDataTestori.PermissionSet.al` is now `OrchTblDataTori.PermissionSet.al` (object names and IDs unchanged).

### Added
- Test codeunit 96459 `Copy Mapping Indent Tests ori`: linking a mapping that has a child under a root saves Indentation 1 and 2 down the chain.

## [Unreleased] — Issue #262

### Added
- Data Copy: port of the Tools for Power Users data copy (`app/src/Data Copy/`, `app/src/Transformation Rule/` at b3533af), option B (Gunnar 22.11.2026). Same pages, fields, field order, captions (en-US and is-IS), actions and integration events as the original; names carry the `ori` affix, every page has `UsageCategory = None`, and every write goes through Bifrost Foundation's guarded `Data.Records.Set` (record JSON from Foundation's `Serializer ori`). No plain Insert/Modify on the destination, no `Permissions` property, no base-table permissions in the permission sets, no new message types.
- New objects: table 10035632 `Copy Table Mapping ori`, table 10035633 `Copy Field Mapping ori`; page 10035612 `Copy Tables Mapping ori`, 10035613 `Copy Table Mapping Card ori`, 10035614 `Copy Fields Mapping ori`, 10035615 `Copy Tbl. Fields Selection ori`, 10035616 `Copy Table Templates ori`; codeunit 10035577 `Swap Amount Sign ori`, 10035578 `Copy Table Task ori`, 10035580 `Copy Table Progress Dialog ori`, 10035591 `Copy Table Job Queue ori`, 10035623 `Copy Table Events ori`, 10035624 `Internal Copy Table ori`; enum 10035625 and interface `Copy Table Data Transfer ori`; enumextension 10035606 `Swap Amount Sign ori` (Transformation Rule Type value 10035606). Test codeunit 96476 `Data Copy Tests ori`.
- Permission sets `BIFROST PLAYB ADM` and `BIFROST ORCH MGT` grant the new objects (own tables RIMD only).

### Changed
- `Copy Plans ori` (10035580) is `UsageCategory = None`; playbook generation from a copy plan stays as an extra path.

## [Unreleased] — Issue #261

### Added
- Table Data Management, a port of the Tools for Power Users table data pages (option B: same pages, captions in en-US and is-IS, field order and actions; `UsageCategory = None` on every Table Data page, the existing Table Data worksheet included; JSON through Foundation's `Serializer ori`; every write through the Foundation guards). Pages `Table Data Management ori` (10035627, main list with Show Audit Fields, the four date filters, the Permissions fact box and the Edit/View/JSON/Excel actions), `Table Data Editor ori` (10035628, editable multi-record grid with guarded Delete Selected Lines), `Table Data Import ori` (10035629, Excel preview), `Validated Fields ori` (10035630), `Table Data Permissions ori` (10035631); tables `Table Data Edit ori` (10035630, temporary) and `Table Data Access ori` (10035631, access object); codeunits `Table Data Filter Mgt ori` (10035601), `Table Data Edit Mgt ori` (10035602), `Table Data JSON Mgt ori` (10035604), `Table Data Excel Export ori` (10035605), `Table Data Excel Import ori` (10035608); permission set `BIFROST TblRead ori` (10035540, read-only: view and export); `BIFROST PlaybAdm ori` gets the new objects with modify access.
- JSON files use the original's shape `{ "<TableName>": [ { "RecordSystemId", "PrimaryKeyFields", "Fields" } ] }`, so files move between the two tools; an Orchestrator table data file is also read on import.
- Access gating like the original `TableDataManagementAccess`: Read on `Table Data Access ori` exports and views, Modify (insert, modify, delete) is also needed to edit, delete and import.

### Changed
- `Table Data ori` (10035569) is `UsageCategory = None` (was `Tasks`).

### Not ported (recorded in the PR)
- Skip Field and Record Validation / Skip Record Validation (no guarded equivalent in Foundation), the Validated Fields toggle (Foundation validates every field), Isolated Storage Lookup, Update VLE On-Hold and Update ILE Variant.
## [Unreleased] — Issue #260

- #260: On Bifröst Setup, **Bifrost Playbooks / Bifröst keðjur** (pageextension 10035537) is a standalone Navigation action directly before the **Tools / Verkfæri** group, which keeps Playbook Execution Log, Table Data and Copy Plans. Runtime help (codeunit 10035576), README and is-IS translation updated. No new objects.

## [28.0.6.152] - 2026-11-22 (AppSource) — Issue #257

### Changed
- Effect reclassified by Gunnar's rule of 21.11.2026 ("Irreversible should only be posting actions"): `Orchestrator.Email.Send`, `Orchestrator.Telegram.Message`, `Purchase.Order.Send`, `Sales.Quote.Send`, `Sales.OrderConfirmation.Send`, `Orchestrator.Playbook.Run`, `Orchestrator.Workspace.Preview`, `Orchestrator.Entry.Register`, `Orchestrator.Entry.Restart`, `Orchestrator.Entry.Schedule`, `Orchestrator.Status.Restart` and `Orchestrator.Status.RestartIfNeeded` now declare `write`. `Orchestrator.Entry.Run` and `Orchestrator.Report.Run` stay `irreversible` because they run a caller-named job or report that can be a posting batch (Claude Code ruling on the issue).
- The twelve types still accept `expectedCount` (no UnknownParameter for existing callers) and ignore it: no confirmation, also while Require Confirmation for Irreversible Messages is on, and `"expectedCount": "@preview"` runs them once. `Orchestrator.Status.RestartIfNeeded` no longer compares the count (reverts the #254 check).
- Selection help in en-US and is-IS says "Writes." / "Skrifar." instead of "Irreversible." / "Óafturkræft." and drops the count sentence; the Overview texts and the `Help.Orchestrator.Get` sections on Omit Commit, confirm-from-preview and expectedCount are aligned.
- The Omit Commit guard (`Playbook Effect Guard ori`, 10035554) keeps refusing every Orchestrator type that commits on its own execute path through its own list (`CommitsOnExecute`, new label `OmitCommitCommitsErr`), whatever the effect says; foreign `irreversible` types and missing or unknown effects are refused as before, and `IrreversibleWithoutConfirmation` still fires for foreign posting types.
- No new objects. Contract helpers `CommittingEffect` (now `write`), `PostingCapableEffect` and `IgnoredExpectedCountParameter` in `Orch B1/B2 Contract Parts ori`. Test helper `Orch Dispatch Helper ori.ExecuteOnce`.

## [28.0.6.152] - 2026-11-22 (AppSource) — Issue #254

### Fixed
- `Orchestrator.Status.RestartIfNeeded` now compares a sent `expectedCount` with the number of entries the call would affect (1 when the management Job Queue Entry would be restarted, 0 when the orchestrator is already running) and answers `ConfirmationMismatch` without changing anything on a mismatch. Before, any count was accepted when nothing needed a restart. Help, contract text and is-IS translations updated. No new object IDs. Tests added to codeunit 96419 "Status Msg Tests" (1033 and 1039).

## [Unreleased] — Issue #245

### Changed
- Foundation dependency raised from 28.0.12.679 to 28.0.14.778, the Bifrost Foundation 28.0.14 build released on AppSource on 20.11.2026, in the app and test app (only `dependencies[].version`). The top-level version stays 28.0.5.0. No new objects and no AL code change.

## [Unreleased] — Issue #251

### Fixed
- Test-only: the errors-chapter contract tests in `Orch B1 Contract Tests` (96452) and `Orch B2 Contract Tests` (96453) no longer pin the wording of Foundation's shared `Retryable` entry (#1458, core#1497). The entry must still exist; this app's own entries are still compared byte for byte. No app change, no new objects. Passes on Foundation 28.0.14.765 and 28.0.14.777.

## [Unreleased] — Issue #248

### Fixed
- is-IS: the #246 Report parameter errors translated a report object ID as *kennitala* (national ID number). They now use *auðkenni* (the term used for Object ID elsewhere, e.g. "Auðkenni hluts til keyrslu"): `ReportIdExpectedTok`, `ReportNotFoundNextStepTok` and `MissingReportIdNextStepTok` in codeunit 10035592 `Report Msg Handler ori` (label comments and `Bifrost Orchestrator.is-IS.xlf`). Translation-only; no new app objects, no English text or behaviour change.

## [Unreleased] — Issue #244

### Fixed
- #246 amendment: corrected Entry.Register recovery to request the Job Queue Entry primary ID in English and Icelandic; declared Telegram message-format and Report.SaveAs layout/app-ID errors in help. Updated structured-error and contract regressions.
- #244: a missing or unknown parameter of the Entry, JobQueueEntry, Playbook, Email, Telegram and Report types no longer answers the generic `BusinessCentralError`. It answers `MissingParameter` (missing `id`, `jobQueueEntryId`, `playbookCode`, `recurringTemplateCode`, `outboxSystemId`, `message`, `reportId`), `RecordNotFound` (no entry, Job Queue Entry, playbook, recurring template, outbox draft, report or layout with the value received), `InvalidParameter` (unsupported `format`, a processing-only report for SaveAs, an output report for Run) or `InvalidParameterFormat` (non-numeric `reportId`, non-GUID layout `appId`, non-text `message`), with `parameter`, `received`, `expected` and a `nextStep`, all in English and Icelandic. Telegram.Message checks `message` before its setup checks, so a missing message is `MissingParameter` even when HTTP requests or the bot token are not set up. The errors chapters of the contracts declare the same codes.
- No new app objects. Changed codeunits 10035550 `SE Msg Handler ori`, 10035566 `Entry Msg Handler ori`, 10035552 `Playbook Msg Handler ori`, 10035616 `Playbook Verify ori`, 10035582 `Email Send Msg ori`, 10035588 `Telegram Msg ori`, 10035592 `Report Msg Handler ori` and the contract parts 10035609/10035610 `Orch B1/B2 Contract Parts ori` (new internal `AddContractError` overload with an error code). `Bifrost Orchestrator.is-IS.xlf` regenerated.
- Tests: new test codeunit 96447 `Orch Param Error Tests` (missing, unknown and malformed parameters, plus the Icelandic texts in 1039); the errors chapters in 96452/96453 `Orch B1/B2 Contract Tests` now expect the new codes.

## [Unreleased] — Issue #235

### Fixed
- Report layout contracts name `setAsDefault`, the user-defined layout GUID and the no-delete policy in English and Icelandic. List exposes company scope; Get supplies format-specific MIME types. Missing layout names and missing/consumed staging IDs return stable errors with recovery guidance.
- Report.SaveAs help explains document filters, inline output and client timeouts. Its existing application/pdf envelope is preserved for every output format. AC05 response size and AC07 format-specific content types were split to #239 pending the MCP runtime fix (Architect ruling, 19 November 2026).
- Added test codeunit 96499 `Report Contract 235 Tests ori` for bilingual help, metadata, structured refusals and existing binary-output compatibility.

## [Unreleased]

### Fixed — #242

- #242: test only, no new objects, no app change. Codeunit 96446 `Scheduler Wizard Reg Tests ori` (AC02/AC03) no longer snapshots `SystemModifiedAt` of every Job Queue Entry; it compares only the existence (SystemId) of Job Queue Entries that run Orchestrator codeunits, so a running Job Queue on the tenant no longer makes it flaky.

### Fixed — #237

- #237 AC01 / codeunit 10035600 `Report Layout Handler ori`: `Orchestrator.ReportLayout.Set` by name no longer replaces or re-scopes a user-defined layout limited to another company; it is refused with `Layout <name> on report <reportId> is limited to another company and cannot be replaced from company <current>. Use another layout name.` and nothing is changed (is-IS translated).
- #237 AC01 (review): the refusal now answers code `PreconditionFailed`, `parameter` `name`, `received`, `expected` and a `nextStep`, and is listed with that code under errors in the Set contract; two labels (`NameExpectedTok`, `NameNextStepTok`) with is-IS translations, `Bifrost Orchestrator.is-IS.xlf` regenerated.
- #237 AC02: `ReportLayout.Get` and `setAsDefault` for another company's layout keep answering `Layout <name> not found on report <reportId>` (the list only shows the current company's layouts, so the other company is not disclosed); the Set contract help now says so.
- #237 AC03: tests `SetByNameDoesNotReplaceOtherCompanyLayout` and `SetAsDefaultDoesNotSeeOtherCompanyLayout` in codeunit 96494 (no new object IDs).

### Fixed — #209

- #209: no new objects. Codeunit 10035576 `Help ori` (, example 4 POSTING-AUDIT) and test library `Playbook Example Library ori`: the Ask step 30 now sends `subject` `{"table":"Customer","systemId":"@_current.id"}`, the request key `LLM.Prompt.Ask` declares (`record`/`tableName` were refused with `UnknownRequestKey` on tenants with the real Ask), and carries the Success condition `stopReason Equals completed` (no `AskStopReasonUnchecked`). Test fixture `Test.Orchestrator.PostingAudit` (PostingAuditAskMsgori) declares `subject` and answers `stopReason` `completed`, the values the real Ask returns. Decision by Claude Code (acting Architect) 19.11.2026, option A.
- #209 build: fields `Confirmation Note` and `Outcome Note` (table `Playbook Step Log ori`) and `Max Count` (table `Playbook Step ori`) declare `AllowInCustomizations` (AsReadOnly / AsReadWrite), which clears the three AS0139 warnings also present on main.
- #209 tests: `96411 Orchestrator Unit Tests` removes stale Ok Sample Job Queue Entries before the enqueue test; `96419 Status Msg Tests` and `96443 First Schedule Tests ori` create the Orchestrator setup row when the tenant has none (new procedure `EnsureSchedulerSetup` in test library 96413 `Library Orchestrator`). The 96411 category filter and the 96480/96481 Report Selections seeding were delivered in #210. 96456 needs a Disabled-isolation test runner (130451).

### Fixed — #231

- #231: Import Playbook now writes the four playbook tables under the administrator's BC permissions, with field validation and table triggers, even when ChangeLog Write Guard is Blocked and no Change Log coverage exists. The UI import does not change guard settings. Generic table imports, message-type writes and exports retain their guards. Regression tests cover the page import, cancellation, all four tables, guarded imports and malformed/cross-playbook files.

### Fixed — #228

- #228 AC01 / codeunit 10035576 `Help ori`: the Help.Orchestrator.Get overview counts the registered message types from the enum values of this app (no hard-coded 26; the roster is 30) and the table lists `Orchestrator.ReportLayout.Set` too. Tests in codeunit 96422 `Misc Msg Smoke Tests` compare the count and every row with the enum.
- #228 AC02: the overview table has a Required parameters column for every type (`name` for ReportLayout.Get, `reportId` and optional `format` for Report.SaveAs).
- #228 AC02 (review amend): the `Orchestrator.ReportLayout.Set` row now lists the import, select-default (`setAsDefault`) and clear-default (`clearDefault`) alternatives with their conditional parameters; asserted in Misc Msg Smoke Tests.
- #228 AC03: help text only, no behaviour change.

### Added — #223

- #223 AC01 / codeunits 10035558 `Table JSON Export ori` (`ExportPlaybook`) and 10035563 `Table JSON Import ori` (`ImportPlaybook`), page 10035551 `Playbooks ori` actions Export Playbook / Import Playbook: a playbook file (`bifrost-playbook`, version 1) holds the playbook, its steps, conditions and Transform rows; import confirms first and stops at the first failed row.
- #223 AC02: an enum value that is the unnamed ordinal 0 (Message Type on Transform steps) is left out of the export and imported as blank, so files with `"MessageType": "0"` import too.
- #223 AC03: test codeunit 96498 `Playbook Export Tests ori` (round trip verifies and runs identically). is-IS texts are in the label comments.

### Fixed — #217

- #217 AC01 / codeunit 10035618 `Playbook Verify Template ori`: `UnknownRequestKey` names the declared keys in their real casing (`tableName`, `tableNumber`), and the Verify help lists the code (1033/1039 messages).
- #217 AC02 / codeunits 10035618 and 10035616: unknown request keys on read types warn too (aliases a parameter lists, such as `tableNo`, are accepted); new error `CurrentOutsideForEach` (`@_current` in a step that does not iterate); new warning `IteratePathNotInSourceResponse` (Iterate Array Path not declared by the source response); new warning `AskStopReasonUnchecked` (an `LLM.Prompt.Ask` step with Success conditions but none on `stopReason`; documented pattern `stopReason Equals completed`). Existing Ask playbooks with only `status Equals Success` now carry this warning, which blocks Run and Schedule unless `ignoreWarnings` is set.
- #217 AC03: `UnknownFieldReference` for an unknown `@_current.fields.X` is an error, matching its text "the step fails before its message is sent"; primary-key fields and Success condition paths stay warnings.
- #217 AC04 / codeunit 10035616 `Playbook Verify ori`: findings are sorted by step number, then severity (errors first), then code; findings about the playbook as a whole come last.
- Tests: new test codeunit 96497 `Playbook Verify Gaps Tests ori`; is-IS texts are in the label comments (1033 and 1039 tested).

### Fixed — #218

- #218 AC01: every Failed step and instance carries an Error Text for the error-answer, raised-error and condition-failed paths alike (already true for single and paged steps since #183; now also the `error` of a forEach step with failed items in the run summary, which was empty). Tests in codeunit 96495.
- #218 AC02: `Response Received` in the step log is always JSON. A plain-text error answer (for example a raised `Skýrsla ... finnst ekki.`) is stored as `{"status":"Error","error":"..."}`; a plain-text success answer as `{"status":"Success","result":"..."}`. Codeunit 10035549 `Playbook Log Mgt ori` (new `LogStep` overload; no new object IDs).
- #218 AC03: a Check that answers no is no longer written to Error Text. Table 10035543 `Playbook Step Log ori` gets field 90 `Outcome Note` (Text[250], caption `Niðurstaða`), shown on page `Playbook Step Logs Sub. ori`; the run summary `failures` entries of a `checkFailed` item carry `note` instead of `error`. Existing tests updated; is-IS XLF updated.
- #218 AC04: Help (Playbooks chapters) describes Outcome Note and the JSON Response Received.
### Fixed — #215

- #215 AC01: a run whose step graph points at a step that does not exist (Next Step Success or Failure) is now closed as Failed with the error text and Completed At, the playbook header says Failed, and the Job Queue still gets the error. Before, the Commit() ahead of the earlier step's message call had persisted the instance as Running while the error rolled back the step log and the completion, so it stayed Running forever. Codeunit 10035547 `Playbook Runner ori` (new local procedure `FailRunAtMissingStep`).
- #215 AC03: Playbook Execution Log (page 10035550) gets the action **Close Abandoned Runs / Loka yfirgefnum keyrslum**; codeunit 10035549 `Playbook Log Mgt ori` gets `CloseAbandonedInstances`. It marks Running instances in the list that started more than 24 hours ago as Failed with an explanatory error text, corrects a header that still points at them, and deletes nothing. Runtime help documents it. is-IS XLF updated (5 units). No new object IDs.
- #215 AC02: the four instances per attempt came from the Job Queue Entry that `Scheduler Handler ori` created with Maximum No. of Attempts to Run = 3 and Rerun Delay 0: after a deterministic failure the platform reran the playbook dispatcher three more times within seconds, and each rerun started a new instance. Job Queue Entries for the Playbook JQ Dispatcher (codeunit 10035548) now get 0 platform attempts; the Retry Policy of the Scheduled Entry decides about restarts. Other entries keep 3. Existing entries pick it up when the scheduler recreates them.
- Tests: new codeunit 96496 `Playbook Missing Step Tests` (6 scenarios).

### Fixed — #216

- #216: the Workspace Snapshot of a failed Playbook Step Log (field 70) no longer stores personal data. Codeunit 10035549 `Playbook Log Mgt ori` (new internal procedure `RedactWorkspaceSnapshot`, used by `LogStep`) replaces `_who` and `_sys.userId` with `[redacted]` and masks the value of secret-like properties (password, secret, apikey, authorization, bearer, credential, access/refresh token) at any depth. Step results, `_run`, `_initial` and the other `_sys` values stay for debugging. The Playbook Step Log table is already registered for retention (Reten. Pol. Allowed Tables); field 70 stays CustomerContent and the help of `Help ori` states what the snapshot keeps. No new object IDs, no new translated texts. Tests: three new scenarios in codeunit 96456 `Playbook Ask Scrub Tests ori` (redaction and kept step results, nested secret keys, help text).

### Fixed — #212

- #212: a Transform Source Path such as `@50.@_iter.reply` now expands `@_iter` to the current forEach index before the workspace lookup, as request templates already do, so a per-item Transform can read the same item of an earlier forEach step (for example Parse JSON on an LLM reply before `DocumentExchange.UBL.RenderBilling`). Codeunit 10035627 `Playbook Transform Exec ori` only; no new object IDs, no new texts. Verify already accepted the path. Tests: two scenarios in codeunit 96468 (iteration 0/1 read, missing item fails naming the path).

### Added — #193

- Verify warns when a whole-value string response reference feeds an object or array parameter; Parse JSON provides the conversion (#193).
- #193 AC01 / enum 10035624 `Transform Operation ori` (new value 4 `Parse JSON`, caption `Þátta JSON`) and codeunit 10035627 `Playbook Transform Exec ori` (new internal procedure `ParseJson`): a Transform mapping with Parse JSON turns a text value that holds JSON, such as a language model reply (also inside a Markdown code fence), into a JSON object or array. A Transform step ahead of the target step therefore gives a later `@N.result[..]` reference a real object for an object or array parameter such as `documentData` of `DocumentExchange.UBL.RenderBilling`. An object or array source is copied and null stays null; text that is not valid JSON, or is a JSON scalar, fails the step with an actionable en-US/is-IS error and no partial output. Codeunit 10035628 `Playbook Transform Verify ori` accepts the operation; the Transform chapter of `Help ori` documents it. No new object IDs. is-IS XLF updated.
- #193 not yet done: the Verify warning for a string-producing reference that feeds an object parameter, and automatic object insertion for whole-value references (the issue's first option). Parse JSON is the issue's second option.
- Tests: four new scenarios in test codeunit 96468 `Transform Exec Tests ori` (text to object and array, Markdown fence, object and null pass-through, invalid and scalar text, Transform step output holds an object).
### Fixed — #202
- #202 AC01 / AC02 / AC03 / `Bifrost Orchestrator.is-IS.xlf` and the matching `is-IS=` comments in the document-sending objects (`Doc Send Contract ori`, `Doc Send Process ori`, `Doc Send Resolver ori`, `Purch Order Pdf Msg ori`, `Sales Order Conf Pdf Msg ori`, `Sales Quote Pdf Msg ori`): review of the 200 is-IS units for the document-sending, PDF and Report Layout message types added since 28.0.3. 28 targets corrected (e-mail address term aligned with Foundation, one read-permission term, `JSON-strengur`, 'vísa á' for identifiers that name a document, meaningless or garbled sentences). Placeholders, keys and Locked labels unchanged; no en-US file; no new objects.


### Fixed — #209
- Test isolation only, no product change and no new object IDs. Codeunit 96411 `CategoryCodeIsGotFromJobQueueSchedulerEntryIfSpecified` deletes old Ok Sample (96410) Job Queue Entries before it enqueues, so `FindFirst` reads its own entry. Codeunits 96480 and 96481 seed the P.Order / S.Order Report Selections row when the tenant has none and remove it again; the `NoOrderReportIsPreconditionFailed` tests park and restore the tenant rows instead of deleting them.

### Added
- #199: **Tools / Verkfæri** on Bifröst Setup (pageextension 10035537) groups the existing Playbooks and Execution Log actions with permission-aware Table Data and Copy Plans links. The Playbooks list (page 10035551) offers the same two tools; Orchestrator Setup stays under Apps. Existing action names are preserved. Playbook Admin/View (permission sets 10035538/10035539) gain Execute on their already-readable Copy Plan table (10035577), which BC requires for RunObject navigation; data permissions are unchanged. Runtime help (codeunit 10035576) documents the navigation in en-US/is-IS. No new object IDs or message types. — 28.0.4.0

### Fixed — #203
- #207 review amendment: the restricted tool-navigation test now grants only Playbooks parent read/open permissions before asserting that Copy Plans remains unreadable and both tool actions are unavailable. This supplies BC 29's parent-page prerequisite without granting either tool or changing product permissions.
- #203 AC01 / AC02 / AC03 / `Bifrost Orchestrator.is-IS.xlf`: review of the Playbook, Copy Plan and Table Data is-IS texts added since 28.0.3 (about 220 units, non-document-sending). 28 targets corrected (wrong or awkward meaning, `@workspace` left untranslated, "Orchestrator" no longer rendered as "stjórnandi", parent/child plan wording, verify/confirm terms separated, `%n` placeholders and JSON names unchanged). is-IS= comments in the AL source (the authority) carry the same text. No AL object, ID or en-US text changed; no en-US XLF added.
### Added — #197 (decision d-20261116-report-layout-default-delete, option B)
- #197 AC01 / codeunits 10035600 `Report Layout Handler ori` and 10035599 `Report Layout Set Msg ori`: `Orchestrator.ReportLayout.Set` takes `setAsDefault` (boolean). With `layoutBase64` or `stagingId` the imported layout becomes the default of the report in the current company; without a file, `name` (and the new optional `appId` when the name is not unique) selects an existing built-in, extension or user-defined layout and `layoutFormat` is not needed (`action` `DefaultSet`). The handler makes the same writes as the Set Default action of the Report Layouts page (`Report Layouts Impl.` 9660 is still `Access = Internal` in BC 29): the company-wide `Tenant Report Layout Selection` row (empty User ID) and the `Report Layout Selection` type, for the current company only. Layouts limited to another company are refused.
- #197 AC02: `clearDefault` (boolean, with `reportId` only) removes the current company's selection so the report's built-in default applies again (`action` `DefaultCleared`, or `NoChange` when there was none).
- #197 AC01-AC03: the response has `isDefault` (now true when the layout is the default after the call), `appId`, and `previousDefault` / `previousDefaultAppId` so a caller can restore the earlier default in one call. Effect stays `write`; the `changes` text names both selection rows and is translated (en-US and is-IS). Eight new contract error entries are appended before the runtime entry; existing parameters, errors and their order are unchanged. Help, notes, workflow and examples updated; is-IS XLF regenerated.
- #197 / codeunits 10035600 and 10035611 `Report Layout Read Handler ori`: the default lookup (List `isDefault`, Set `previousDefault`, clearDefault) now reads the current-company selection, then the all-companies selection (blank Company Name), then the built-in default. Before, an all-companies selection (as CRONUS has for report 1306) was ignored and List named the built-in layout as default. clearDefault removes only the current company's row; the all-companies row is kept.
- #197 AC01 (review finding at e6a245f): setAsDefault on an existing `Report Layout Selection` row changes only `Type` and keeps a saved `Custom Report Layout Code`, as `SetDefaultReportLayoutSelection` does; a new row still starts with an empty code. The `name`, `layoutBase64` and `stagingId` descriptions say when they are needed (import, select an existing layout, clearDefault); required flags and the pinned `layoutFormat` entry are unchanged. Regression test `SetAsDefaultKeepsSavedCustomLayoutCode` in 96494.
- #197 AC05: no `Orchestrator.ReportLayout.Delete` (out of scope by decision); the notes say deleting stays on the Report Layouts page.
- Tests: new test codeunit 96494 `Report Layout Dflt Tests ori` (import + setAsDefault, select an extension layout by name/appId and by unique name, clearDefault and repeat, invalid combinations, other-company layout, import without setAsDefault, 1033/1039 texts, all-companies fallback). `Orch B2 Contract Tests` (96453) fixtures extended for the appended parameters and errors. No new product object IDs.

### Fixed — #194 review amendments
- Codeunit 10035618 accepts dynamic response children declared with placeholder names such as `<field name>`, preserving valid aggregate and primary-key Success conditions. Fixed field names match the runtime JSON path casing; differently cased paths warn separately. Declared response names are listed once per step.
- Test codeunit 96490 and fixture 96491 cover placeholder array/key children, wildcard scope, and case-sensitive Verify/runtime parity.

### Added — #194
- #194 / codeunit 10035618 `Playbook Verify Template ori`: Verify checks every Success condition path of a message step against the response fields the called message type declares (`GetResponse`). A path whose first segment, or second segment under a field that lists children, is not declared gets the warning `UnknownFieldReference` (once per path, naming the path and the declared fields), so a condition such as `valid` where the type answers under `result` is reported before the first run. `status` and `error` are always accepted; a type that declares no response fields is not judged. en-US and is-IS texts; `Orchestrator.Playbook.Verify` help (notes) lists the check.
- Tests: new test codeunit 96490 `Playbook Condition Path Tests` (declared paths, undeclared path, unknown child, exact result prefix, duplicate/disabled paths, workspace conditions, missing response contract, 1033 and 1039 text and next steps). Test fixture codeunit/enumextension 96491 reproduce result.valid and result.temporary without an Iceland dependency. No new product objects.
### Changed — #191 (core#1365 D1/D2)
- #191 AC01 / AC02: `Orchestrator.Entry.Run` (10035555), `Orchestrator.Entry.Restart` (10035556), `Orchestrator.Entry.Register` (10035579), `Orchestrator.Entry.Schedule` (10035581), `Orchestrator.Status.Restart` (10035560), `Orchestrator.Status.RestartIfNeeded` (10035561), `Orchestrator.Playbook.Run` (10035562), `Orchestrator.Email.Send` (10035582), `Orchestrator.Telegram.Message` (10035588), `Orchestrator.Report.Run` (10035597), `Purchase.Order.Send` (10035632), `Sales.Quote.Send` (10035633) and `Sales.OrderConfirmation.Send` (10035634) and `Orchestrator.Workspace.Preview` (10035596) state in `effect.changes` and on a declared `expectedCount` parameter what the count counts (one entry, one management entry, one playbook run, one draft, one message, one report run, one document, one preview call) and how to read it without a side effect: send the request without `expectedCount` and read `expected`, or `"@preview"` with a Max Count in a playbook step. The selection help carries the same sentence in en-US and is-IS (XLF). New helpers `CountSentence` and `ExpectedCountParameter` in codeunit 10035609 `Orch B1 Contract Parts ori`; `Doc Send Contract ori` (10035631) `Effect` and `Parameters` take the unit. Help overview (`Help ori`) lists the units.
- #191 AC01: `Orchestrator.Workspace.Preview` stays irreversible. The audit read it as a read, but seeding `_who` dispatches `Help.WhoAmI.Get`, which writes and commits a queue entry (#80); declaring it read would be weaker than its real effect. Making it a true read needs a `_who` seed without a committing dispatch and is not part of this change.
- Tests: new test codeunit 96492 `Effect Audit Tests ori` (effect kind, unit in changes and parameter, selection help in 1033 and 1039, write and read types stay weaker). Moved from 96490 to preserve #194's `Playbook Condition Path Tests` when merging main.

### Added — #189 (core#1365 D3)
- #189 AC01 / AC02 / AC04 / new codeunit 10035621 `Playbook Preview Count ori`, table 10035540 `Playbook Step ori` (new field 130 `Max Count`) and `Playbook Runner ori`: a message step may send `"expectedCount": "@preview"`. The runner calls the type without `expectedCount`, reads `expected` of the `ConfirmationRequired` answer and repeats the call with that count only when it is at most Max Count. Above the cap, with no Max Count, or when the preview carries no whole count, the step fails with `ConfirmationRequired` (it names the previewed count and the cap) and nothing irreversible is executed. A type that asks for no confirmation runs once. Single, forEach (per item) and paged steps are covered. Require Confirmation for Irreversible Messages stays on; no playbook is pre-authorised.
- #189 AC04 / table 10035543 `Playbook Step Log ori` (new field 80 `Confirmation Note`, shown on page 10035552 step log list) and codeunit 10035549 `Playbook Log Mgt ori` (`LogStep` overload): the preview count and the confirmed count, or the refusal, are in the run log of every `@preview` call, in 1033 and 1039.
- #189 AC03 / codeunit 10035618 `Playbook Verify Template ori`: new error findings `PreviewWithoutMaxCount` and `MaxCountWithoutPreview`. The `IrreversibleWithoutConfirmation` next step now recommends `@preview` with Max Count instead of turning the setting off. Playbook Steps subpage shows Max Count; help (`Help.Orchestrator.Get`) documents the mode, the findings and the `MaxCount` field.
- Tests: new test codeunit 96489 `Playbook Preview Count Tests` with fixture codeunit 96488 `Preview Count Fixture Msg ori` and enum extension 96488 (`Test.Orchestrator.PreviewCount`): under cap, equal to cap, over cap, missing Max Count, no count, text count, type without confirmation, fixed count unchanged, forEach, Verify, run refusal, 1033/1039. is-IS XLF regenerated. Object ID 10035621 was the last free ID of the app range.
### Fixed — #187
- #187 AC01 / codeunit 10035618 `Playbook Verify Template ori`: `UnknownRequestKey` no longer warns on the envelope keys. A template key is accepted when it is a data parameter, `expectedCount`, `subject`, `strict` or any other option the type's envelope chapter (`GetEnvelope`) describes. The `UnknownRequestKey` row in `Help ori` (10035576) says so.
- #187 AC02 / codeunits 10035547 `Playbook Runner ori`, 10035549 `Playbook Log Mgt ori` and 10035583 `Playbook Workspace ori`: a Failed `Playbook Instance ori` has an `Error Text`: "Step N failed: <that step's Error Text>" for the first step that failed the run (for a forEach step, its first failed iteration), in the run's language (en-US and is-IS labels). A run failed by an Error condition names the step on its own. New internal procedures `GetStepErrorText`, `GetFirstFailedStepNo` and `FirstFailedStepNo`.
- #187 AC03 / codeunit 10035547: the forEach skip text "Skipped: prior step failed for this item." is a translatable label with an is-IS translation (XLF regenerated).
- Tests: new test codeunit 96487 `Playbook Release Items Tests` (Verify with `subject` + an unknown data key, `subject` + `strict` in 1033 and 1039, instance Error Text in 1033 and 1039, forEach first failed iteration, Completed instance without text, skip text in 1033 and 1039). No new product objects.
### Fixed — #183
- #183 AC01 / codeunit 10035546 `Playbook JSON Helper ori`: the `Exists` condition operator is false for a missing path, `null`, an empty string, an empty array and an empty object, so `_who.telegramChatId Exists` no longer passes for a user without a chat id. Numbers and booleans (also `0` and `false`) exist. The Operator tooltip on page 10035602 `Playbook Cond. Subpage ori` and the playbook condition help in `Help ori` (10035576) say so in en-US and is-IS.
- #183 AC02 / codeunit 10035546: a whole-value `@reference` keeps the JSON type of its source. A string, including a digit-only Code such as `No_` = `1001`, stays a string; numbers (`EntryNo_`) and booleans keep their type. Previously digit-only strings were sent as numbers and `Purchase.Document.PreviewPost` refused them.
- #183 AC03 / codeunit 10035546 and `Playbook Runner ori`: a Failed step always has an `Error Text`. A message answered with `status` Error gives `code: error` from the response; a Success condition that does not hold names its type, path, operator, expected and actual value (en-US and is-IS labels). Applies to single, forEach and paged steps. New procedure `DescribeStepFailure`.
- #183 AC04 / table 10035543 `Playbook Step Log ori` and its list part: a Transform step shows a blank message type in the log, not `0` (new internal procedure `GetMessageTypeText`). `_steps.N.messageType` already reads `Transform`. Raw reads of the enum field still return its stored value 0.
- Tests: test codeunit 96485 `Playbook Runner Defects ori` (Exists, reference types, failed-step texts at 1033 and 1039, Transform log). No new product objects.
### Fixed — #182
- Playbook Verify reports run-time refusals before the first run, in codeunit 10035618 `Playbook Verify Template ori`: warning `IrreversibleWithoutConfirmation` (an irreversible type without `expectedCount` while Bifrost Setup requires confirmation), warning `UnknownRequestKey` (a key a non-read type does not declare in its help parameters; names the key and the declared ones) and warning `UnresolvableReference` (a list position written `result.0.id` instead of `result[0].id`). A reference to a step that does not exist or runs later keeps its existing errors `StepReferenceNotFound` / `StepReferenceNotEarlier`. Messages and next steps in en-US and is-IS (XLF regenerated).
- Codeunit 10035547 `Playbook Runner ori`: the step log `Error Text` holds `code: error` for every refusal response (`status = Error`), including `ConfirmationRequired`, for single, forEach and paged steps. The runner already fails a step with an unresolved `@` reference instead of sending it (#118); a test now pins that. New test codeunit 96486 `Playbook Runtime Refusal Tests`, each Verify warning in 1033 and 1039. No new object IDs in the app.

### Tests — #180
- #180 AC06: mock-only playbook shapes that hand a PDF or a picture from one step to an LLM step as an inline file (`LLM.Prompt.Complete` `file` = `{data, mimeType, fileName}` from `@<step>.base64` or a record's base64 picture), plus the error branch for an unreadable file and the edge case that a binary envelope has no `status` (gate it on `contentType`). New test objects: codeunit 96482 `LLM File Fixture Msg ori` (test-only types `Test.Orchestrator.FileSource` / `Test.Orchestrator.FileReader`, enumextension 96483 `LLM File Fixture Type ori`, values 96482 and 96483) and test codeunit 96484 `Playbook LLM File Tests ori`, each scenario in 1033 and 1039. No provider call, no credentials and no product change. The text forEach verdict shape and the Ask error branch stay covered by `Example4_RunRecordsPassFailUnknownAndErrorThenAllPassNotice` (test codeunit 96436). Live Claude evidence is on the issue.

### Fixed
- #176 / codeunit 10035631 `Doc Send Contract ori`: `Sales.Quote.Send` and `Sales.OrderConfirmation.Send` selection text names the live PDF type and no longer says to use it when that type is available. `Sales.Quote.Send` lists `Sales.Quote.Pdf` and `Sales.OrderConfirmation.Send` lists `Sales.OrderConfirmation.Pdf` in the related chapter, the same way `Purchase.Order.Send` lists `Purchase.Order.Pdf`. Catalogue selection stays in en-US and is-IS. Help chapters stay English (Gunnar 16.10.2026 option B; Foundation keeps the public structured contract in English). No new objects. Test codeunit 96472.
- #176 / codeunits 10035629 `Sales Quote Pdf Msg ori`, 10035626 `Sales Order Conf Pdf Msg ori`, 10035625 `Purch Order Pdf Msg ori` and 10035576 `Help ori`: the PDF help states the document-archive side effect. `Sales.Quote.Pdf` stores a Sales Header Archive version when Archive Quotes is Always; that version cannot be removed over MCP. Question and Never do not archive on this call. `Sales.OrderConfirmation.Pdf` stores a Sales Header Archive version when Archive Orders is on. `Purchase.Order.Pdf` does not archive on this call, because the standard report archives only when its request page turns Archive Document on. Catalogue description and selection are in en-US and is-IS. Help chapters stay English. No new objects and no printing change. Tests 96471, 96481 and 96480.
### Fixed — #177
- `Sales.Quote.Pdf` returns the stable `SalesQuote-<SystemId>.pdf` filename through the MIME `name` parameter, matching `Purchase.Order.Pdf` while preserving the binary response. Codeunit 10035629 documents the metadata; test codeunit 96471 checks number/SystemId/subject dispatch, locale-independent filenames and JSON errors. No new object IDs or translated labels.

### Fixed — #159
- Keep shared WhoAmI contract text app-neutral in codeunit 10035585 `WhoAmI Subscriber ori`; retain the caller-specific Telegram field and empty-value behavior. Move installation and playbook wording into Orchestrator help (10035576 `Help ori`).
- Test codeunit 96408 `WhoAmI Contract Tests ori` rejects the app name throughout the real shared contract and retains Telegram field/source assertions.

- #171 / codeunit 10035629: `Sales.Quote.Pdf` effect, overview, notes and en-US/is-IS discovery help disclose interaction log entries when an interaction template is configured. Printing and logging behaviour remain unchanged. Test codeunit 96471 verifies the disclosure in both languages.

- #171 verification / test codeunit 96461: accept the dispatcher's explicit `Success` status in the Omit Commit read test while retaining report-array and exact-count assertions; keep legacy responses without a status and error refusals supported.
- #171 / codeunit 10035625 and codeunit 10035576: `Purchase.Order.Pdf` effect, overview, notes and the en-US/is-IS description and selection help state that the standard report writes an interaction log entry when an interaction template is set up. Printing behaviour is unchanged. Test codeunit 96480 asserts that wording in 1033 and 1039.

- Test codeunit 96469: isolate Transform card-authoring from the optional chat provider and restore the prior setting; retain every mapping assertion after the Playbook Card chat FactBox integration.

- #170 / page 10035548: Playbook Card hosts Foundation page 10077898 `Bifrost Chat FactBox ori` in the FactBox area. The part is visible only when `Bifrost Chat Mgt ori.ShowBifrostChat()` is true, and the current playbook table, SystemId and a caption that includes the playbook code are passed to `SetRecordContext`. No Language Models dependency and no new message type. Test codeunit 96475. The `playbook-card` website topic stays in `businesscentralal/bifrost`.

- #91 / codeunit 10035625: preserve binary purchase-order PDFs and return a stable, safe `PurchaseOrder-<SystemId>.pdf` filename in the response MIME `name` parameter; test codeunit 96480 asserts filename propagation through the public dispatcher.

### Added
- #91 New message type `Purchase.Order.Pdf` (enum value 10035625, codeunit 10035625 `Purch Order Pdf Msg ori`): prints one open purchase order with the report that Report Selections usage P.Order names for its Buy-from Vendor (default 1322 `Standard Purchase - Order`) and answers the PDF. The order is found by No. or SystemId from subject, `orderNo`, `orderId`, `documentNo` or `documentId`; only Document Type Order is found. Refusals answer `PermissionDenied` (read permission on Purchase Header, as `Sales.SalesInvoice.Pdf`), `MissingParameter`, `RecordNotFound`, `ConflictingIdentifiers` or `PreconditionFailed` (no P.Order report) with a `nextStep`, in en-US and is-IS. Effect write (No. Printed), direction Inbound. Help overview (codeunit 10035576) lists the type; the contract envelope helper (codeunit 10035609) gains a subject envelope with a content type. Granted in `BIFROST Orchestr ori`. Tests: new codeunit 96480 `Purch Order Pdf Tests ori`; the contract guard (96441) also checks this type.

### Added
- #93 New message type `Sales.OrderConfirmation.Pdf` (enum value 10035615, codeunit 10035626 `Sales Order Conf Pdf Msg ori`): prints one open sales order with the report that Report Selections usage S.Order names for its Sell-to Customer (default 1305 `Standard Sales - Order Conf.`) and answers the PDF. The order is found by No. or SystemId from subject, `orderNo`, `orderId`, `documentNo` or `documentId`; only Document Type Order is found. Refusals answer `PermissionDenied` (read permission on Sales Header, as `Sales.SalesInvoice.Pdf`), `MissingParameter`, `RecordNotFound`, `ConflictingIdentifiers` or `PreconditionFailed` (no S.Order report) with a `nextStep`, in en-US and is-IS. Effect write (No. Printed, and an interaction log entry when an order confirmation interaction template is set up), direction Inbound. Help overview (codeunit 10035576) lists the type; the contract envelope helper (codeunit 10035609) gains a subject envelope with a content type. Granted in `BIFROST Orchestr ori`. Tests: new codeunit 96481 `Sales Order Conf Pdf Tests ori`; the contract guard (96441) also checks this type.
- #92 `Sales.Quote.Pdf` returns one sales quote as a PDF through Report Selection usage S.Quote (default report 1304). A quote number or SystemId is accepted; an unknown quote is `RecordNotFound`; the read check matches `Sales.SalesInvoice.Pdf` on Sales Header. Object 10035629.
- #59 Omit Commit effect guard. New internal codeunit 10035554 `Playbook Effect Guard ori` allows Omit Commit only when the target type's contract declares effect `read` or `write`. It refuses `irreversible` with a translatable error (is-IS in the XLF), and it refuses a missing contract, a missing `effect` key or any other value with a translatable no-contract error. Both errors name the playbook, the step and the type. `ValidateOmitCommitChain` checks every enabled Message step, including Check steps, because they dispatch. Local Transform steps are skipped: they do not dispatch, and validating Transform clears the message type. Both permission sets grant execute.
- `Msg Executor ori` (10035603) gets `SetOmitCommit(OmitCommit, PlaybookCode, StepNo)`. When this is set, the executor checks the guard before dispatch and passes the signal to Foundation's binary-safe Temp Blob `EnqueueAndProcess` overload. The signal is consumed on every run, refused runs included, and `SetParameters` resets it. Without it, behaviour is unchanged: each playbook step still commits on its own, and no playbook field or UI sets the signal yet.
- Help Execution Model (codeunit 10035576) and the `Orchestrator.Playbook.Run` notes (10035562) describe the rule. The two Omit Commit error labels are translatable, with is-IS trans-units in the XLF; test 96461 asserts in 1033.
- Tests: codeunit 96461 `Playbook Effect Tests ori`, enumextension 96461 `Effect Guard Types ori` (values 96461/96462) and fixture codeunit 96462 `Effect Contract Fixture ori`. The fixture never dispatches.

### Fixed
- Conflict repair for #94: move internal codeunit `Doc Send Resolver ori` from 10035629 to the next free codeunit ID in the declared range, 10035564, preserving main’s `Sales Quote Pdf Msg ori` at 10035629. Move the PR’s test mock from 96471 to the next free test codeunit ID, 96473, preserving main’s PDF tests at 96471.
- #94 `Purchase.Order.Send` names `Purchase.Order.Pdf` in its related chapter now that issue 91 is in this app (codeunit 10035631). `Sales.Quote.Pdf` and `Sales.OrderConfirmation.Pdf` stay in the notes until issues 92 and 93 add those types. The purchase-order selection text no longer says the PDF type is only available later. Test 96472 asserts the three related-name rules.
- #94 Add en-US/is-IS resources for document-send chapter declarations, examples, workflow, overview and notes, preserving Foundation’s canonical English structured contract and profile source wire values (codeunits 10035631–10035634). Test 96472 adds one bilingual chapter/wire-value regression for each send type.
- Test codeunit 96446 keeps the platform-only wizard gate on BC 29 Client Services. `TestPage.OpenView` on page 10035589 raises an uncatchable `FormAbortException`, and `IsEmpty` on scheduler setup does not raise when read permission is already absent. The test now requires the `Orch Meta Excl ori` execute exclusion, Assisted Setup visibility 0, and no scheduler read permission. A permission error on the read still fails the test when the platform raises one.
- #162 A Message Type left on a Transform step can now be cleared: validating Step Kind = Transform on the step clears it (table 10035540, page and `Data.Records.Set`), and the `TransformMessageType` finding (codeunit 10035628) names the step to clear in 1033/1039. Test 96469 covers set, report, clear and clean Verify. No new message types.
- Exclude temporary Table Data row and field buffers (tables 10035564/10035565) from customizations, resolving AppSourceCop AS0139 warnings (#155).

### Added
- #94 `Purchase.Order.Send`, `Sales.Quote.Send` and `Sales.OrderConfirmation.Send` send the document through the Document Sending Profile, the same way `Sales.SalesInvoice.Send` does. The request takes the document number or SystemId and an optional `documentSendingProfile`. Unknown documents, unknown or client-bound profiles, conflicting identifiers and a missing e-mail address are refused with a Bifrost error code and `nextStep` before anything is sent. Tests mock the send and do not transmit e-mail. `Purchase.Order.Pdf` is the related PDF type. `Sales.Quote.Pdf` and `Sales.OrderConfirmation.Pdf` remain issues 92 and 93.
- #155 Phase 5: Table Data viewing, guarded field editing, JSON export/import and `bifrost-table-data` format guidance in the existing runtime help overview (codeunit 10035576). Documents full-filter exports, file-selected destination tables, dry-run confirmation, row identity, and validation/trigger failure behavior. Public website chapters remain tracked in `businesscentralal/bifrost#152`.

### Fixed
- Table Data paging (10035575): advance lookahead once per row so Next Page remains enabled when exactly one row remains after a full page. Added three-row/two-row-page management and page regressions (96426/96448).
- #155 / PR157: Table Data pages (10035569/10035573) are administration-only; removed their PlaybVw grants rather than exposing edit/import actions to viewers. PlaybAdm grants remain, and ordinary table permissions/Foundation guards still apply. This is the reviewed least-privilege option, not a new read-only Table Data role.
- Table Data Fields now marks filled write-once fields read-only and management (10035575) refuses saving them. Added hidden-field, restricted-table/write-once and page import/export dry-run regression tests (96426/96448); test-only restrictive subscribers remain manually bound to owned fixtures.


### Added (2026-11-09) - Table data viewer/editor and JSON export/import (#155, Phases 1 and 2)

- New codeunit 10035558 `Table JSON Export ori` writes the rows of one table as a Bifrost table data file: `{ "format": "bifrost-table-data", "version": 1, "tableNo", "tableName", "rows": [...] }`. Each row is exactly the output of Foundation's public `Serializer ori.SerializeToJson` (primaryKey, id, fields). An optional table view is validated through `ApplyTableView` before it is applied; an empty field list writes every eligible field. A table that Foundation restricts for reading is refused with its restricted-table text and nothing is read.
- New codeunit 10035563 `Table JSON Import ori` applies such a file through `Serializer ori.DeserializeFromJson` and persists with `Insert(true)` or `Modify(true)`. A row is matched by its id (SystemId), then by its primary key; otherwise it is inserted. The Foundation write guard (Force = false) is checked first and the insert guard before each new row. A row the serializer cannot read fails on its own and the other rows continue; `StopOnError` stops with that row's error and writes nothing; `DryRun` checks every row and writes nothing. The result reports inserted, modified, failed and per-row errors.
- New page 10035569 `Table Data ori` (worksheet over temporary table 10035564 `Table Data Row ori`): pick a table by number, filter it with a validated table view and page through its rows (page size 50 by default, 1 to 500) with Previous Page and Next Page. Each row shows its primary key and its first eight fields as Name=Value, read through `Serializer ori`, so restricted fields are not shown and a read-restricted table is refused. Export JSON downloads `TableData.json`; Import JSON uploads a file, runs a dry run, asks for confirmation and imports the rows that passed. No generated column pages.
- New page 10035573 `Table Data Fields ori` (temporary table 10035565 `Table Data Field ori`) shows the readable fields of one record (Open Record). A changed value is saved by codeunit 10035575 `Table Data Mgt ori`: the record is read fresh, the one-key fields object goes through `Serializer ori.DeserializeFromJson` (validation triggers run, the serializer's aggregated error is shown) and `Modify(true)`. Primary key fields, and every field of a table Foundation restricts for writing, are read-only; a value that a field or write-once restriction leaves unchanged is refused.
- Pages and `Table Data Mgt ori` are granted only in `BIFROST PlaybAdm ori` (administration); Table Data editing/import pages are not granted in `BIFROST PlaybVw ori`. Both pages use the existing `playbooks` help page until the Table Data help chapter exists (Phase 5).
- Both codeunits are internal and granted in `BIFROST PlaybAdm ori`. No new message type and no new request key.
- Foundation dependency raised to 28.0.12.679 (the first release with core PR #1275, `Serializer ori` public) in the app and test app (only `dependencies[].version`).
- Tests: new codeunits 96406 `Table JSON Export Tests ori`, 96425 `Table JSON Import Tests ori`, 96426 `Table Data Mgt Tests ori` and 96448 `Table Data Page Tests ori`.

### Added (2026-11-08) - Local Transform steps (#155, Phase 4)

- Step kind and operation enums (10035623–10035624), mapping table/page (10035625–10035626) and executor/verifier (10035627–10035628) add Copy, Constant, Negate and Replace Text without a new message type or a business-table grant.
- Runner 10035547 handles local single/forEach transformations and exposes a transformed result array to later steps. Step definitions/logs (10035540/10035543), log management (10035549), Verify (10035616–10035617) and authoring/log pages identify Transform; existing definitions retain Message ordinal zero.
- Copy Plan fields/generator (10035578/10035608/10035622) insert Get/Transform/Set chains only when an operation is configured. Tests 96468–96470 and extended 96467 cover operations, invalid mappings, generated verification, repeated copying, logging and the legacy default.

- Help overview (10035576) documents Copy Plan generation, field operations, Transform authoring and the unchanged seeded-only Workspace Preview contract.

- Copy Plan verification repair: source views are validated through the public Foundation ApplyTableView API before any generated definition is replaced; unknown or unreadable filter fields fail closed; paged reads retain and record structured Foundation refusals as failures; an unhandled child-step failure stops the paged block, and failed foreach Action conditions fail the run while Check answers retain their routing semantics (codeunit 10035547). Tests cover restricted sources, uncovered destination writes, and normal scratch-table change-log coverage.

### Added (2026-11-06) - Copy Plan generation (#155, Phase 3)

- Copy Plan and field mapping tables (10035577–10035578), list/card/field pages (10035580, 10035604, 10035608) and internal generator (10035622) create paged `Data.Records.Get` and foreach `Data.Records.Set` steps through the existing runner. Parent plans precede children, with siblings ordered by sequence.
- Generation validates field metadata, destination keys, duplicate mappings and source views before replacing only the recorded generated playbook. It does not copy source SystemIds, grant base-table permissions, bypass Foundation guards or add message types.
- Playbook admin/management roles can maintain plans; the view role receives read access. New captions and tooltips include Icelandic translations.
- Test fixtures 96449/96464 and test codeunits 96467–96466 cover generation, repeated copies, ordering, replacement isolation, validation, restricted-source failures and the card action.


### Added (2026-11-03) - ReportLayout.Set accepts a staging row (#129)

- `Orchestrator.ReportLayout.Set` (codeunit 10035599, handler 10035600) accepts `stagingId` (GUID, with or without braces) as an alternative to `layoutBase64`; exactly one of the two is required. The bytes are taken through Foundation's public `Blob Staging ori` façade (`Take`), which reads and deletes the row in the same transaction as the import, so a failed import leaves the row in place. Unknown or already-taken ids, both keys, neither key and a non-GUID id are refused with new bilingual errors; `layoutBase64` calls are unchanged. No Attachments dependency.
- Contract: `layoutBase64` is now optional (conditional with `stagingId`), new parameter `stagingId` (appended, so existing parameter positions are unchanged), four new errors, a staging example, workflow note and overview text; is-IS translations added.
- Foundation dependency raised to 28.0.11.659 in the app and test app (only `dependencies[].version`).
- Tests: new codeunit 96458 `Report Layout Stage Tests ori`; codeunit 96453 fixtures updated for the added errors and the seventh parameter (existing entries and their order unchanged).

### Added
- #135: Help (10035576 `Help ori`) example 4 `POSTING-AUDIT`, a read-only customer posting-setup audit. Step 30 calls `LLM.Prompt.Ask` by the invariant type name looked up at runtime, with no Language Models dependency and no playbook seeded on install. The customer number is `@_current.primaryKey.No_` because a primary key is returned under `primaryKey`, not `fields` (#118); the name is `@_current.fields.Name`. The request key is `record`, an object with `tableName` `Customer` and `systemId` `@_current.id`. The frozen audit question checks sales-invoice posting groups, VAT business posting group, payment terms and populated posting-group accounts. Step 10 sets `take` 25, step 30 sets `responseSchema` and `limits.maxToolCalls` 4, and sets neither `includeTrace` nor `roleCode`. The chapter intro no longer counts the examples. `roleCode` stays optional and must exist when set (`LanguageModelRoleNotFound`). The notice reads `@_steps.30.items` because Summary Paths on a forEach holds only the last item and a zero count is an absent key.
- Test app: codeunit 96438 `Playbook Example Library ori` builds the example and exposes the three templates. Codeunit 96436 verifies it in 1033 and 1039, asserts the #134 Ask warnings stay absent, and runs it through test-only message type `Test.Orchestrator.PostingAudit` (enum extension 96459 `Posting Audit Type ori`, codeunit 96460 `Posting Audit Ask Msg ori`) with canned pass, fail, unknown and Error answers. Regression assertions retain the frozen audit scope and validate each resolved record-context object against its owned Customer SystemId, number and name; the fixture declares `record` as an object.

### Fixed (2026-11-03) - Version and licence assertions in every message type (#148)

- All 23 non-Help Orchestrator message type implementations now call `Argument.AssertVersion1()` and then `Argument.AssertIsLicensed()` at the start of `ExecuteBifrostTask`, before any handler or business work, in this order everywhere (core#1173 follow-up). Affected codeunits: SE Run Msg (10035555), SE Restart Msg (10035556), Status Get Msg (10035559), Status Restart Msg (10035560), Status RestartIf Msg (10035561), Playbook Run Msg (10035562), Entry Restart Msg (10035567), Entry RestartIf Msg (10035568), Playbook Schedule Msg (10035574), SE Register Msg (10035579), SE Schedule Msg (10035581), Email Send Msg (10035582), Playbook Enqueue Msg (10035584), Telegram Msg (10035588), Report List Msg (10035593), Report Get Msg (10035594), Report SaveAs Msg (10035595), Workspace Preview Msg (10035596), Report Run Msg (10035597), Report Layout Set Msg (10035599), Report Layout List Msg (10035612), Report Layout Get Msg (10035613), Playbook Verify Msg (10035615). `Help.Orchestrator.Get` stays version-only. Calls that reach an implementation without going through Foundation's dispatcher are now refused with the licence error.
- Test app: new helper codeunit 96457 `Orch Dispatch Helper ori` runs message types through Foundation's dispatcher (the only path that marks a call as licensed). Tests in codeunits 96409, 96422, 96431, 96454 and 96456 that called an implementation directly now use it; no assertion is weakened. `Set` requests no longer send the undeclared `appId`. New test `EveryOrchestratorMessageTypeRefusesAnUnlicensedDirectCall` in codeunit 96422 covers all 23 types.

### Added
- #134: warn about unbounded `LLM.Prompt.Ask` record iteration, data conditions without a response schema, and discarded traces without a Language Models dependency (codeunits 10035616/10035617/10035618, 10035615; bilingual finding messages and Icelandic XLF).

### Fixed
- #134 / PR #147: run test codeunit 96456 with its declared disabled isolation and retain codeunit isolation for the rest of the full suite. The AL-Go hook combines JUnit results and rejects missing, duplicate or skipped tests without changing assertions.
- #134 / PR #147: move test codeunit `Playbook Ask Scrub Tests ori` from 96444 to 96456 after merging main, preserving main's `Playbook Ref 118 Tests ori` at 96444 and every test scenario and assertion.
- #134 / PR #147: keep Ask schema and trace warning assertions in test codeunit 96439 after main removes the warning helper; call the existing severity-aware assertion with `WarningTok` unchanged.
- #134: remove Ask response traces before Orchestrator logging and response consumers (new internal codeunit 10035620, step executor 10035572; execute permission in sets 10035535/10035538). Preserve other response properties and unchanged response bytes where no scrub is needed.
- #134: clarify external Run timeout versus in-process steps, Run Now and background execution; document Ask schema, counted calls and Foundation message retention in run notes and help (codeunits 10035562/10035576). Regression coverage extends verify tests 96435/96439 and adds scrub and per-warning Run gate tests 96444 with a test-only response type/handler (enum extension 96444, codeunit 96445).

### Fixed (2026-11-02) - First-dispatch test isolation (#143)

- Test codeunit 96443 `First Schedule Tests ori` makes its first-dispatch fixture explicitly due, blocks background Orchestrator pickup, and intercepts task creation before setup. It asserts that the job stays on hold without a platform task around manual dispatch and rebuild, while preserving all existing playbook-instance, successful-log, daily-anchor and rebuild assertions. Production scheduling code is unchanged.

### Fixed (2026-11-02) - Stored-field Verify errors and original casing (#144)

- Codeunit 10035618 `Playbook Verify Template ori` reports missing stored fields in `@N.field`, `@N.@_iter.field` and explicit iteration references as `UnknownFieldReference` Errors. Enabled findings now block Run and Schedule even with `ignoreWarnings=true`; playbooks that previously only warned may be refused until their references are corrected. Other findings, including `@_current.fields` warnings, are unchanged.
- Stored-field diagnostics retain the original Result Log Paths target casing (including unmapped paths), while matching and duplicate detection stay case-insensitive. Verify contract help (10035615) and overview (10035576) explain the severity distinction and compatibility impact.
- Test codeunit 96439 verifies Error severity, bilingual error/warning and blocking counts, original mixed-case field names, case-insensitive matches and duplicate targets, alongside the existing iteration checks.

### Fixed (2026-11-02) - Assisted Setup metadata registration (#139)

- Codeunit 10035589 `Scheduler Wizard Reg. ori` has inherent Execute permissions and entitlements for its metadata-only Guided Experience subscriber. Object identity and both false skip flags remain unchanged; scheduler wizard and business permissions are not broadened.
- Test codeunit 96446 `Scheduler Wizard Reg Tests ori` opens the real Assisted Setup publisher path under the test permission set 96446 `Orch Guided Test ori` (`D365 Basic - Read` plus `Guided Experience - View`, with no Orchestrator business role; test permission set 96447 `Orch Meta Excl ori` subtracts callback and business grants from the platform wildcard) in English and Icelandic, checks repeated-registration uniqueness and no business/setup changes, and proves wizard and scheduler access remain refused.

### Fixed (2026-11-02) - Unresolved-reference Verify guidance (#140)

- Codeunit 10035618 `Playbook Verify Template ori`: the four missing/forward-step and unknown-field findings now explain that the step fails before dispatch and that its Failed run-log entry names the unresolved reference, in English and Icelandic.
- Test codeunit 96439 compares the complete findings in LCIDs 1033 and 1039. Existing email-literal and runner behavior remains unchanged.

### Fixed (2026-11-02) - Test object identity after main integration (#118, PR #119)

- Renumber test codeunit `Playbook Ref 118 Tests ori` from 96442 to the next free ID, 96444; retain main's 96442 `Verify Summary Tests ori` and 96443 `First Schedule Tests ori` with all existing scenarios and assertions.

### Fixed (2026-11-02) - Icelandic playbook terminology (#118, PR #119)
- Use the established Icelandic term "keðjan" in the primary-key next-step guidance (codeunit 10035618), its label comment and is-IS translation.

### Fixed (2026-10-23) - Primary-key references in playbooks (#118)

- Help (10035576 `Help ori`) now uses `@_current.primaryKey.No_` in the credit-control example, including its encoded template, and explains where primary-key and other fields appear. The matching example fixture (96438) and existing field-path test (96439) follow the corrected response shape.
- Verify (10035618 `Playbook Verify Template ori`, 10035619 `Playbook Verify Lookup ori`, contract 10035615 `Playbook Verify Msg ori`) warns with `UnknownFieldReference` when `@_current.fields.X` names a primary-key field and suggests its `primaryKey` path.
- Runner (10035547 `Playbook Runner ori`) checks original template references with 10035546 `Playbook JSON Helper ori` before dispatch in single, forEach and paged steps. A missing reference fails the step with a localized diagnostic instead of sending literal token text; e-mail literals and data returned by an earlier step are not treated as missing template references.
- Regression tests: 96444 `Playbook Ref 118 Tests ori` covers bilingual warnings, correct resolution, missing embedded/nested paths, e-mail/data literals, same-iteration syntax and real single/forEach runner failures. Existing compatibility signatures remain intact.

### Fixed (2026-10-31) - Workspace preview notes (#117)

- Codeunit 10035596 `Workspace Preview Msg ori`: remove the direction claim from the GetNotes sentence in English and Icelandic, following Gunnar's 31 October decision. Direction remains available from the message type's direction field; runtime and other help are unchanged.
- Test codeunit 96453 `Orch B2 Contract Tests` checks that preview notes do not duplicate the direction field while preserving the existing Both direction assertion.

### Fixed (2026-10-31) - Current Foundation test contracts (#117)

- Test codeunit 96430 `Check Step Error Tests` supplies `expectedCount: 1` in the failing-report and missing-report fixtures so the existing domain-error assertions run beyond Foundation's confirmation guard.
- Test codeunits 96452 `Orch B1 Contract Tests` and 96453 `Orch B2 Contract Tests` append Foundation's `Retryable` entry to the six approved error snapshots. Every existing error entry, text, order and full-array equality assertion is preserved, following Gunnar's 31 October H2 decision. Product code and help are unchanged.

### Fixed (2026-10-29) - First recurring dispatch and reference starting time (#130)

- Codeunits 10035544 `Schedule Calc ori`, 10035535 `Scheduler Handler ori`, 10035536 `Scheduler Mgt ori` and table 10035535 `Scheduled Entry ori`: a never-run minutes-based schedule keeps the due slot while inside its allowed window. Administrative Last Ready State is no longer treated as a successful run. A delayed daily success retains the next configured daily start, including the same evening when an execution crosses midnight. Creation, rebuild and Starting Time edits validate the BC field to maintain Reference Starting Time, including clearing it. Applying a recurring template synchronizes the existing job and its reference without deleting it. Explicit rebuilds through codeunit 10035550 `SE Msg Handler ori` or API page 10035537 create the replacement even when its next run is in the future.
- Test codeunit 96443 `First Schedule Tests ori` covers due, future and elapsed windows, successful-run recurrence across midnight, creation inside the allowed window, reference-time synchronization and the full scheduler/dispatcher path. Existing codeunit 96411 starting-time synchronization test also checks the reference anchor.

- Successful execution history determines whether an entry has run; purged successful logs make it follow the never-run path. Existing blank reference times are corrected by a Starting Time edit, template application or explicit rebuild; this change does not perform an automatic upgrade backfill. Scheduling retains the existing session-time-zone behavior.

### Fixed (2026-10-28) - Registration for restricted licence administrators (#127)

- Codeunit 10035607 `Orchestrator Registration ori` declares `InherentPermissions = X` and `InherentEntitlements = X`, allowing Foundation's setup page to invoke the app-registration subscriber without granting the user Orchestrator administration, including the entitlement boundary approved on 2026-10-29.
- Test codeunit 96423 `Orchestr Registration Tests` opens Foundation setup under the exact `BIFROST LicAdm ori` role in English and Icelandic, checks that the page stays read-only and Orchestrator remains registered with its setup page. Test permission set 96423 `Orch Test Plat ori` supplies only the Microsoft platform baseline; it grants no Bifrost or Orchestrator objects. Verification requires Foundation 28.0.10 or later.

### Fixed (2026-10-22) - Distinguish blocking Verify findings (#113)

- Codeunits 10035616 `Playbook Verify ori` and 10035615 `Playbook Verify Msg ori`: add `blockingErrorCount` and `blockingWarningCount` to `Orchestrator.Playbook.Verify`. These exclude informational findings on disabled steps and match the existing Run/Schedule gates (warnings can be accepted with `ignoreWarnings`). Existing `valid`, `errorCount`, `warningCount`, per-step findings and `stepDisabled` remain unchanged for compatibility. Help, examples and bilingual type descriptions explain which counts to read.
- Test codeunit 96442 `Verify Summary Tests ori`: regressions in LCIDs 1033/1039 for disabled-only errors, mixed enabled/disabled findings, enabled blockers, clean summaries and the published help contract. Run/Schedule safety is unchanged.

### Fixed (2026-10-25) - Report.Get selection description (#123)

- Codeunit `Report Get Msg ori` (10035594): the English and Icelandic selection descriptions now state that the call may create an empty preset for the calling user when none exists. Effect, direction and runtime behavior are unchanged.

### Added (2026-10-25) - Playbooks on Bifrost Setup Navigate, and Tell Me for the playbook list

- Page extension `Setup JQ ori` (10035537) on Foundation's `Setup ori` keeps the *Bifrost Orchestrator Setup* action in Apps and adds two Navigate actions: *Bifrost Playbooks* (`Playbooks ori`) and *Playbook Execution Log* (`Playbook Instances ori`). The same two actions remain on `Scheduler Setup ori`.
- Page `Playbooks ori` (10035551) sets `UsageCategory = Lists` so Tell Me can open the list. Caption stays *Bifrost Playbooks* and `ApplicationArea` stays `All`.
- Icelandic captions for the two new Bifrost Setup actions are in `app/Translations/Bifrost Orchestrator.is-IS.xlf`, generated with `tools/Update-IcelandicXlf.ps1`.
- `Orchestr Secret Tests` (96403): `BifrostSetupExposesOrchestratorSetupAndPlaybooks` opens Bifrost Playbooks and the playbook execution log from Bifrost Setup, and still opens Bifrost Orchestrator Setup from Apps.

### Fixed (2026-10-23) - Orchestrator direction and effect declarations (#117)

- Workspace.Preview is offered in both directions; Report.Get declares the preset it may insert as a write (core#1147 C). Codeunits 10035596 `Workspace Preview Msg ori` and 10035594 `Report Get Msg ori`; runtime behavior and the effect changes text are unchanged.
- Workspace.Preview's direction note now says Both in English and Icelandic, matching its metadata (Gunnar's 2026-10-24 exception to contract item 3); the remaining help text is unchanged.
- Test codeunits 96453 `Orch B2 Contract Tests`, 96441 `Contract Complete Tests ori` and 96455 `Msg Direction Tests ori` assert Both for Workspace.Preview and write for Report.Get, following Gunnar's H2 approvals of the existing assertions.

- Reuse the compile-only test hygiene from PR #116: locked format labels and variable ordering in codeunits 96430, 96432, 96433, 96434, 96435, 96437 and 96439; align filenames for 96434 `Playbook Test Library ori`, 96438 `Playbook Example Library ori` and 96440 `Role Lookup Subscriber ori`. Assertions and fixture values are unchanged.

### Changed (2026-10-21) - Message type contract and discovery brought to Foundation parity

No public object, procedure, enum value or message type key changed; only the text and chapters that Help.Implementation.Get and the roster return.

- **Envelope** (codeunit 10035609 `Orch B1 Contract Parts ori`, codeunit 10035610 `Orch B2 Contract Parts ori`): every type now declares the root option `strict` (a translatable description, is-IS added), as Foundation does. The types that never read `subject` (Orchestrator.Status.Get, .Restart, .RestartIfNeeded, Orchestrator.Workspace.Preview, Orchestrator.Telegram.Message, Help.Orchestrator.Get, Orchestrator.Report.List, .Get, .Run, .SaveAs, Orchestrator.ReportLayout.Set, .List, .Get) now say `subject: notUsed` instead of `optional` with a made-up form; the Report types no longer claim the report ID is a subject. Orchestrator.Report.SaveAs states `application/pdf` as its content type, as its response chapter already did. `Orch B2 Contract Parts ori` builds the envelope through `Orch B1 Contract Parts ori` (internal `Envelope` removed there, `NoSubjectEnvelope` added in both).
- **Discovery**: `Orchestrator.ReportLayout.Get` (10035613 `Report Layout Get Msg ori`) and `Orchestrator.ReportLayout.List` (10035612 `Report Layout List Msg ori`) had no selection description of their own and answered their description; each now has a distinct selection label with an is-IS target. `Orchestrator.Entry.Schedule` (10035581 `SE Schedule Msg ori`) no longer says it reschedules "for immediate execution" (it rebuilds the Job Queue schedule from the recurrence settings; description and selection label rewritten, is-IS updated). Typo "a orchestrator entry" fixed in 10035555 `SE Run Msg ori`.
- **Workflow chapters** added where a real sequence exists: 10035555 `SE Run Msg ori`, 10035579 `SE Register Msg ori`, 10035581 `SE Schedule Msg ori`, 10035559 `Status Get Msg ori`, 10035560 `Status Restart Msg ori`, 10035561 `Status RestartIf Msg ori`, 10035584 `Playbook Enqueue Msg ori`, 10035574 `Playbook Schedule Msg ori`, 10035615 `Playbook Verify Msg ori`, 10035596 `Workspace Preview Msg ori`, 10035593 `Report List Msg ori`, 10035597 `Report Run Msg ori`, 10035613, 10035612 and 10035599 (the ReportLayout types); 10035562 `Playbook Run Msg ori` replaces its one-step workflow by Verify then Run.
- **Examples**: 10035613 and 10035612 had none; each now has a request and answer pair taken from the handler (10035611 `Report Layout Read Handler ori`). The Orchestrator.Entry.Schedule example now shows `blocked`, which the answer always carries.
- **Effect**: `idempotent` was wrong on three types. Orchestrator.Playbook.Enqueue (10035584) queues one more run on every call, so it is `false`; Orchestrator.ReportLayout.Get and .List (10035613, 10035612) only read, so they are `true` and their `changes` text says what they read. ReportLayout.List now describes the fields of each layout (`children` of `layouts`).
- **Overview, notes and descriptions**: every overview now says what the type does and when to use it (at least 100 characters). Orchestrator.Playbook.Enqueue says that it does not verify the playbook; Orchestrator.Report.Run notes list the built-in template of report 1316 that its `parameters` text refers to. The sibling lists of `related` for the ReportLayout types now name each other and Orchestrator.ReportLayout.Set.
- **No AL object names in help text**: the parameter, response, effect, overview and notes text no longer names `Scheduled Entry ori`, `Playbook Instance ori`, `Playbook Step Log ori`, `JQ Parameter ori`, `Recurring Template ori`, `Report Preset Card ori`, `Playbook JQ Dispatcher`, `Job Queue - Enqueue` or the runner codeunit; it uses the captions (Job Queue Orchestrator Entry, Bifrost Playbook Instance, Bifrost Playbook Step Log, Job Queue Recurring Template). The errors chapters keep the table names a caller types as `tableName` in Data.Records.Get, and their text is pinned by the `KeepsMainErrors` tests.
- **Translations**: `app/Translations/Bifrost Orchestrator.is-IS.xlf` has an Icelandic unit for the `strict` description, the two new selection labels and the rewritten Entry.Schedule labels, generated with `tools/Update-IcelandicXlf.ps1`.
- **Tests** (test app): new codeunit 96441 `Contract Complete Tests ori` walks every `Orchestrator.*` type and `Help.Orchestrator.Get` and fails when a type lacks a required chapter, declares subject use that the code does not match, has no `strict`, has an error without a Bifrost Error Code (or text), when or fix, has an effect that disagrees with its direction (documented exceptions: Orchestrator.Report.Get, Orchestrator.Workspace.Preview), has an example that is not a JSON request of its own type, names an AL object outside the errors chapter, or has a description, selection description or keywords that are missing, shared with the description or without an is-IS translation.

## [28.0.1.0] - 2026-10-21

### Changed (2026-10-21) - Tests: Verify, Schedule and Run after an uncommitted write, and the role lookup inside a write transaction (#109 follow-up)

- Test codeunit 96437 `Playbook Gate Tests`: the test `VerifyScheduleAndRun_AfterAnUncommittedWrite_StillVerify` makes a real uncommitted write before each of `Orchestrator.Playbook.Verify`, `Orchestrator.Playbook.Schedule` and `Orchestrator.Playbook.Run`, asserts that the write transaction is open, that Verify did not commit, that the findings are intact and that the Schedule gate passed. For Run it proves the gate by a refusal (an error step is added): the runner itself needs a committed transaction, because it seeds the workspace through `Codeunit.Run` before its first commit, so Run is not started inside a write transaction. It replaces `VerifyRunAndSchedule_InsideAWriteTransaction_DoNotError`, which committed before Run.
- Test codeunit 96439 `Playbook Verify Template Tests`: `RoleCode_InsideAWriteTransaction_IsNotDeterminable` asserts that the lookup answers "not determinable" with `Exists` false, that nothing commits, that the role check for an `LLM.*` type name stays silent, and that a role code longer than a code is still judged without a read.
- Limit: the test app has no `LLM.*` message type, so no step can hold one; the role check is exercised with an `LLM.*` type name through `CheckRoleCode` of codeunit 10035618 `Playbook Verify Template ori`, and the entry points with a playbook without an `LLM.*` step. No app object changed.

### Added (2026-10-20) - Safe playbook authoring: workflow, worked examples, Verify checks before run and schedule (#109)

Stacked on #110: it extends `Orchestrator.Playbook.Verify` (added there), it does not add a second message type.

- **Verify and the role lookup**: the language model role lookup of codeunit 10035619 `Playbook Verify Lookup ori` is skipped (answers "not determinable", the check stays silent) inside a transaction that has already written, because Business Central refuses `Codeunit.Run` with a used return value there. The descriptions of 10035615 `Playbook Verify Msg ori` say "Read-only for playbook data; a language model role check leaves a Foundation message log row" (is-IS updated). The refusal answer of 10035616 `Playbook Verify ori` also records the error on the argument (`AddError`), as `RespondWithError` does. Tests: 96439 `Playbook Verify Template Tests` and 96437 `Playbook Gate Tests` run Verify, Schedule and Run inside a write transaction without a subscriber.
- **Orchestrator.Playbook.Verify returns findings, not only warnings** (codeunit 10035616 `Playbook Verify ori`, changed; codeunit 10035615 `Playbook Verify Msg ori`, changed: contract, response, examples, notes). Each finding has `severity` (`error` or `warning`), `stepNo` (0 for the playbook as a whole), `code`, `message` and `nextStep`, in the language of the session (en-US, is-IS); the answer adds `valid`, `errorCount` and `warningCount` and replaces the `warnings` array of #110 with `findings` (`UnsafeForEachWrite` keeps `checkStepNo`). Every step is checked, enabled or not, so a playbook built with all steps disabled can be verified; a finding about a disabled step carries `stepDisabled: true` and never blocks.
- **New checks**, in three new codeunits (all `Access = Internal`, in permission set 10035535 `BIFROST Orchestr ori`):
  - 10035617 `Playbook Verify Step ori`: `MessageTypeUnavailable` (error: unknown or not enabled message type), `CheckWithoutSuccessCondition` (error), `ActionWithoutSuccessCondition` (warning), `NextStepNotFound` (error), `IterateSourceInvalid` (error), `InvalidSkipGate` (error: the gate step is missing, comes later or does not iterate, so every item would be skipped), `ForEachSourceUnguarded` (warning: a record reader that feeds a forEach has no Success condition on `noOfRecords`), and the existing `UnsafeForEachWrite` (warning).
  - 10035618 `Playbook Verify Template ori`: `TemplateNotJson` (error: the engine would send an empty request `{}`), `StepReferenceNotFound` and `StepReferenceNotEarlier` (errors: `@N...`, `@collect:N`, `@10,20`), `LanguageModelRoleNotFound` (error: the `roleCode` of an `LLM.*` step), `UnknownFieldReference` (warning: `@_current.fields.X` against the table the forEach source reads, `@N.field` and `@N.@_iter.field` against the Result Log Paths of step N).
  - 10035619 `Playbook Verify Lookup ori`: reads whether a record exists with `Data.Records.Get` through `Msg Executor ori` (it leaves a Foundation message row, like any step) (no dependency on Bifrost Bragi for the language model roles: table `Bifrost Language Model ori`), reads the field names of a table from the table metadata, and publishes the integration event `OnBeforeCheckLanguageModelRole`. A lookup that cannot be answered (table not readable, Bragi not installed) is "not determinable" and the check stays silent.
  - `ScheduledWithErrors` (error, in 10035616): the playbook is scheduled and an enabled step has an error.
- **Run and schedule refuse a playbook that does not verify.** `Orchestrator.Playbook.Run` (codeunit 10035562 `Playbook Run Msg ori`, via 10035552 `Playbook Msg Handler ori`), `Orchestrator.Playbook.Schedule` (10035574 `Playbook Schedule Msg ori`, via 10035552) and `Playbook ori.CreateOrchestratorEntry` (table 10035539 `Playbook ori`; new overload with `IgnoreWarnings`; the old signature keeps its behaviour for callers except that it now refuses on an error finding, and accepts warnings) verify first. They answer `PreconditionFailed` on `playbookCode`, name the blocking findings in the text and in `findings[]`, and write nothing, when an enabled step has an error, or a warning unless the request sets `ignoreWarnings` to `true`. `ignoreWarnings` never waives an error. The Schedule dialog (page 10035584 `Schedule Playbook ori`) refuses on an error and asks to confirm on a warning. A run started by the Job Queue, and `Orchestrator.Playbook.Enqueue`, are not gated. New parameter `ignoreWarnings` and a `PreconditionFailed` entry in the errors chapter of both contracts.
- **Help.Orchestrator.Get** (codeunit 10035576 `Help ori`): new chapter "Building a playbook safely" (seven numbered steps: design, check that message types and role codes exist with `describe_message_type` and `Data.Records.Get` on `Bifrost Language Model ori`, build with every step disabled, Verify, run read and decision steps only, enable writes one at a time on one test record, then schedule) and the table of finding codes, both right after the Quick Decision Tree; new chapter "Worked Playbook Examples": 1 per-record decision then per-record write (`CREDIT-CTRL`, every line explained), 2 a read-only report (`OVERDUE-REPORT`), 3 the labelled anti-pattern; Rules for AI Agents 1-4 (build disabled, verify before every run and schedule, never write in a forEach without a per-record gate, check that role codes and message types exist; the former rules 18 and 19 are folded into them and the others renumbered); the `roleCode` guidance of the LLM chapter says the code must exist. The help stays English by design.
- **Translations**: `app/Translations/Bifrost Orchestrator.is-IS.xlf` has an Icelandic unit for every new label (the findings and their next steps, the refusal, the Schedule dialog question, the Verify descriptions).
- **Tests** (test app): new codeunits 96435 `Playbook Verify Step Tests`, 96439 `Playbook Verify Template Tests`, 96436 `Playbook Example Tests` (examples 1 and 2 verify with no findings and example 3 with exactly the `UnsafeForEachWrite` warning, in 1033 and 1039; the help carries the base64 of every template), 96437 `Playbook Gate Tests` (Run and Schedule refuse an error and a warning, `ignoreWarnings`, disabled steps, scheduled playbook with errors; in 1033 and 1039), helpers 96438 `Playbook Example Library ori` and 96440 `Role Lookup Subscriber ori`. Changed: 96433 `Playbook Verify Tests` (findings shape), 96434 `Playbook Test Library ori` (condition, edge, Result Log Paths and disabled helpers), 96432 `Playbook Last Run Tests` (its bare playbook runs with `ignoreWarnings`), 96452 `Orch B1 Contract Tests` (errors chapter of Run and Schedule end with the new entry, Schedule has 8 parameters).

### Changed (2026-10-20) - AppSource delivery

- `.AL-Go/settings.json`: `deliverToAppSource` names the Partner Center offer (productId beb3672f-c5f7-44ed-83e7-6f1193560143, main app folder `app`, branch main, no continuous delivery), so the Publish To AppSource workflow can deliver updates.
### Changed (2026-10-19) - AppSource metadata on docs.bifrost.origo.is

- `app.json` `privacyStatement` and `EULA` point at `https://docs.bifrost.origo.is/en-us/licensing/privacy/` and `.../licensing/eula/`, the same pages as Bifrost Foundation and Bifrost Language Models, instead of the old `businesscentralal.github.io/bifrost` addresses.

### Fixed (2026-10-20) - Technical errors in a Check step are failures, not the answer "no" (#106)

- A `Check` step whose message type raises an error, or answers `status` `Error` (also `Refused`, `Failed`, or any other non-`Success` status that carries an `error` text), is now `Failed`. It never reaches its Success conditions, increments `StepsFailed` and fails the run exactly as an `Action` does. Before, the Success condition was evaluated against the error answer, the step was logged `Cancelled` with an empty `ErrorText`, and the run completed with `StepsFailed = 0` (codeunit 10035547 `Playbook Runner ori`, single and forEach paths; new `IsErrorResponse` in codeunit 10035546 `Playbook JSON Helper ori`).
- The step log `ErrorText` and `_steps.<no>.failures[].error` carry the type's `code` and `error` (`<code>: <error>`, still cut to 500 characters in `_steps`).
- A genuine answer of no keeps its meaning (`Cancelled` for a forEach iteration, `Completed` for a single step, run not failed) and is now told apart in the log: `ErrorText` reads "Check answered no." (is-IS "Athugun svaraði nei.").
- `_steps.<no>.items.errored` counts failed Check iterations separately (new `Errored` outcome in codeunit 10035583 `Playbook Workspace ori`); they are also counted in `failed`. `checkFailed` now means only "answered no".
- `Help.Orchestrator.Get` (codeunit 10035576 `Help ori`; Step Type, Execution Semantics, `_steps` example) states the distinction and the `errored` count.
- `Check Step Error Tests` (96430): classifier, `errored` counting, and single and forEach Check steps for error answer, raised error, answer no and answer yes, each in 1033 and 1039, plus an Action that still fails. Helper `Playbook Test Library ori` (96434).

### Fixed (2026-10-20) - Playbook header last-run fields are updated by every run (#107)

- Codeunit 10035547 `Playbook Runner ori` now writes `Last Run Instance ID`, `Last Run Status` and `Last Run At` on `Playbook ori` when a run starts (`Running`) and when it ends (`Completed` or `Failed`). Run Now, `Orchestrator.Playbook.Run`, `Orchestrator.Playbook.Enqueue` and scheduled runs all go through the runner, so all leave the same trace. A run abandoned mid-flight stays `Running` and never leaves the previous `Completed` behind.
- Codeunit 10035548 `Playbook JQ Dispatcher ori` no longer stamps the header itself (it only did so for a run that came back, and only as Completed or Failed).
- `Help.Orchestrator.Get` (codeunit 10035576 `Help ori`) lists `LastRunInstanceID`, `LastRunStatus` and `LastRunAt` in the Playbook ori table and in Execution Semantics, and says when they are written.
- `Playbook Last Run Tests` (96432): Run, Enqueue followed by the Job Queue run, a scheduled run, a failed run, in 1033 and 1039 with the localized `LastRunStatus` caption; a second run, an empty playbook, and the header read mid-run through `Data.Records.Get` (Running).

### Added (2026-10-20) - Orchestrator.Playbook.Verify and per-item forEach guidance (#108)

- New read-only message type `Orchestrator.Playbook.Verify` (codeunits `Playbook Verify Msg ori` 10035615 and `Playbook Verify ori` 10035616, enum value 10035614 in enumextension 10035536 `MsgType.EnumExt ori`; permission set 10035535 `BIFROST Orchestr ori`). It returns localized (en-US and is-IS) warnings. Warning `UnsafeForEachWrite`: an enabled forEach step with a write-type message type (last name segment Set, Post, Delete, Create, Update, Send and similar) iterates the same array as an earlier enabled forEach `Check` step and has `Skip If Step Failed = 0`.
- Not implemented, and why (stated in the type's notes): an operator that is not an AL name cannot be stored (`Operator` is an enum and `Data.Records.Set` refuses a caption that is not an AL name), and a `roleCode` that does not exist cannot be checked because the language model roles belong to Bifrost Bragi, which this app does not depend on.
- `Help.Orchestrator.Get` (codeunit 10035576 `Help ori`) has a section "Per-item decisions in a forEach" (Next Step edges apply once per step, not per item; `Skip If Step Failed = <check step>` is the per-item gate; worked example with the exact field values), Rules for AI Agents 18 (every forEach write step after a forEach Check over the same array must set `Skip If Step Failed` to that Check) and 19 (verify before run), and an Execution Semantics line.
- `Playbook Verify Tests` (96433): warning and its absence for the corrected pattern in 1033 and 1039, two write steps, safe shapes (read, single write, other array, disabled check), write-verb detection, missing and unknown playbook. Contract, effect and direction entries for the new type in test codeunits 96452 `Orch B1 Contract Tests` and 96455 `Msg Direction Tests ori`.

### Changed (2026-10-19) - Help published and guarded (#69)

- The Orchestrator documentation and context-sensitive help are published on https://docs.bifrost.origo.is/ (businesscentralal/bifrost#107). `app.json` `help` now points at `https://docs.bifrost.origo.is/en-us/orchestrator/`.
- The unchanged `tools/Test-HelpLinks.ps1` runs as the `HelpLinks` job in `SourceGuards.yaml` against the documentation site's main branch: every page must link to a help page that exists in en-US and is-IS.

## [28.0.0.0] - 2026-10-19

### Fixed (2026-10-19) - Embedded @path references (#101)

- `Playbook JSON Helper ori` (embedded references) no longer reads a sentence-ending period as part of the path, so `"... date @_sys.today."` resolves instead of staying literal.
- An embedded value is now escaped as JSON string content. A value with a quote, backslash or line break (typical of a language-model reply), or an embedded object such as `@_run`, made the request invalid JSON and stopped the whole run with "The data does not represent a valid JSON token."
- `Resolver Test` (96402): `EmbeddedRefBeforePeriodResolves`, `EmbeddedRefEscapesQuotesAndObjects`.

### Added (2026-10-19) - Bounded report parameters and layout selection (#5)

- Add `Orchestrator.ReportLayout.List` and `.Get` through `Report Layout Read Handler ori` (10035611), message codeunits 10035612/10035613, the message enum/help and permissions. Discovery includes extension and user layouts; export preserves the selected layout bytes.
- `Report Msg Handler ori` (10035592) and Run/SaveAs contracts (10035597/10035595) accept a scalar `parameters` overlay through `Report Parameters ori` (10035614). Caller XML takes precedence over event-registered templates; unknown names, ambiguous aliases, non-scalar values and wrong-report XML fail explicitly. Explicit overlays never read or update saved user settings. Calls without `parameters` retain existing raw XML / preset behavior.
- Supply the BC 28.5 report 1316 template and stable aliases for dates, aging, date choice, balance selection and statement style. `PrintEntriesNotDue` has no platform control and is rejected rather than mapped to different behavior.
- SaveAs accepts temporary `layoutName`/`appId` through the public session-selection API and restores the prior platform/custom selection after rendering success or failure. Persistent `SetDefault` and `setAsDefault` are out of scope; no selection-table writes.
- Native tests 96409/96431 use owned report 96455, imported layout fixtures, observable report parameters and an event template. Cover byte round trips, XML escaping, unknown/malformed input, explicit-input precedence, preset preservation, actual rendering and selection restoration. New error labels have is-IS translations.
- `Orchestrator.ReportLayout.Set` replaces an existing user layout the way the Report Layouts page does (delete and insert under the same key) instead of modifying it, which the platform refused with "The type and content of an existing report layout cannot be modified." A second identical Set now answers `Replaced` (`Report Layout Handler ori`, 10035600; test `SetTwiceReplacesUserLayout` in 96409).

### Changed (2026-10-19) - Context-sensitive help metadata (#69)

- Add unique context-sensitive help slugs to pages 10035535, 10035537–10035541, 10035552–10035556, 10035583 and 10035602. Point the app help URL template at `https://docs.bifrost.origo.is/{0}/help/orchestrator/`. Page behavior, message contracts and translations are unchanged.
- Bilingual help drafts and later publication remain separate acceptance steps in #69; the unchanged HelpLinks guard will be enabled through Architect-owned wiring after documentation publication at AppSource preparation.

### Fixed (2026-10-19) - Workspace.Preview declared a read effect although it commits (#80)

- `Orchestrator.Workspace.Preview` (codeunit `Workspace Preview Msg ori`, 10035596) now declares effect `irreversible`. Seeding `_who` runs `Help.WhoAmI.Get` through `Playbook Step Executor ori` and `Msg Executor ori`, a boolean `Codeunit.Run` whose dispatch commits its queue entry, so Preview cannot run inside an open write transaction or roll back with one. The effect `changes` text, the notes and the selection description (en-US and is-IS) say so. The answer is unchanged and the roster direction stays Outbound, because no business data changes.
- `Orch B2 Contract Tests` (96453) asserts the irreversible effect, the disclosed nested dispatch and the Outbound direction.

### Fixed (2026-10-17) - Executing message types registered as Outbound (#90)

- Message types whose contract effect is write or irreversible now return `GetMessageDirection` Inbound, matching Foundation's roster rule that Outbound is a read and Inbound is a write. MCP clients no longer treat these types as read-only. Pure reads stay Outbound. `Orchestrator.Report.Get` stays Both because it reads and inserts an empty preset. `Orchestrator.Report.SaveAs` stays Outbound because its effect is read.
- Objects: `Codeunit Entry Restart Msg ori` (10035567), `Codeunit Entry RestartIf Msg ori` (10035568), `Codeunit Playbook Enqueue Msg ori` (10035584), `Codeunit Playbook Run Msg ori` (10035562), `Codeunit Playbook Schedule Msg ori` (10035574), `Codeunit Report Run Msg ori` (10035597), `Codeunit SE Register Msg ori` (10035579), `Codeunit SE Restart Msg ori` (10035556), `Codeunit SE Run Msg ori` (10035555), `Codeunit SE Schedule Msg ori` (10035581), `Codeunit Status Restart Msg ori` (10035560), `Codeunit Status RestartIf Msg ori` (10035561).
- `Msg Direction Tests ori` (96455) checks the registered direction of every Orchestrator message type through `Msg Interface ori`.

### Added (2026-10-16) - Report export filter regressions (#85)

- Extend `Report Boundary Tests ori` (codeunit 96454) to reject invalid filter fields for PDF, the default PDF format, Excel and Word alongside XML. Assert JSON error content, `InvalidFilterField`, `tableView`, nonempty recovery guidance, help hints and no report execution, so a validation failure cannot pass as empty binary success.

### Fixed (2026-10-16) - Force-tier refusal regression tests (#88)

- `Data Records Hint Tests` (96428) now expects Foundation's force-openable setup-table refusal for Job Queue Entry (472), while preserving exact permission guidance and the separately discoverable Orchestrator companion hints. Job Queue Entry, Scheduled Task, Report Request Preset and unrelated Customer scenarios run in both en-US (1033) and is-IS (1039). Product behavior and write restrictions are unchanged.

### Security (2026-10-14) - Generic data API field restrictions (#62, core#344)

- `Sched Field Restrict ori` (10035557) blocks generic writes, including forced writes, to Scheduled Entry (10035535) fields 110 Notification Recipient and 140 Job Queue User ID, and Scheduler Setup (10035536) field 40 Job Queue User ID. Reads, neighbouring fields, dedicated scheduling and page edits are unchanged. Field hints name the appropriate BC page and, for recipients, `Orchestrator.Playbook.Schedule`, the dedicated type that sets that value.
- `Sched Field Restrict Tests ori` (96405) checks the public restriction and hint paths, including readable fields, writable neighbours and unchanged table companion hints. `Help ori` (10035576) documents all three restrictions. Existing entry registration and playbook scheduling tests remain enabled; app versions and permission sets are unchanged.

### Changed (2026-10-14) - Contract source guard remediation (#68, #71)

- Declare choice parameter keys literally in `Playbook Schedule Msg ori` (10035574), `Report SaveAs Msg ori` (10035595) and `Report Layout Set Msg ori` (10035599), using entry-taking `WithChoices` helpers in `Orch B1 Contract Parts ori` (10035609) and `Orch B2 Contract Parts ori` (10035610). Preserve all parameter fields and positions.
- Rename the contract-only `AddError` helper to `AddContractError` in both Parts codeunits and its 26 call sites across 11 files. Contract error codes, text and ordering remain unchanged; runtime answers and translations are unchanged.
- Name the paged step's outgoing payload `PageRequestJson` in `Playbook Runner ori` (10035547), keeping `skip`/`take` out of the caller contract. `Orch B1 Contract Tests` (96452), `Orch B2 Contract Tests` (96453) and `Playbook Run Msg Tests` (96421) cover the four choice entries, all 21 error chapters and real outgoing paging-key injection. Guard scripts and CI wiring are unchanged.

### Fixed (2026-10-13) - Headless registration and WhoAmI contract (#10, #63)

- `Scheduled Entry ori` (10035535) honors `HideDialog` for newly registered Job Queue entries. `Entry Registration Tests ori` (96407) checks fresh and repeated headless registration and preserves the interactive confirmation/card flow.
- `WhoAmI Subscriber ori` (10035585) documents the installed `telegramChatId` response field, its caller-specific setup source, empty value and playbook reference. `WhoAmI Contract Tests ori` (96408) checks the real contract builder and retained Foundation chapters.

### Changed (2026-10-13) - PR #67 acceptance reconciliation (#64, #65, #70)

- Pin Foundation to the successful main build `28.0.4.554` in both manifests. `Msg Executor ori` (10035603) exposes its internal binary-envelope builder for the #64 regression tests in `Orchestrator Unit Tests` (96411), covering the Office MIME type and the 100-character boundary without changing the envelope format.
- Keep the documented `User Setup ori` read grant on `Telegram Msg ori` (10035588), following Gunnar's final #65 ruling. `Orchestr Secret Tests` (96403) covers indirect Foundation read through that grant, direct read, denied access, missing token and empty chat ID without sending messages.
- Retain current-main pipeline changes and the strict Force-tier assertions while resolving test/documentation conflicts. Keep the precise XML summaries on `Report Msg Tests` (96416).
- Preserve the job queue log existence assertion in `SE Run Msg Tests` (96427) without loading an unused record. Align the source filenames of `Report Boundary Tests ori` (96454) and report `Test Output Report ori` (96454) with their existing object names so test CodeCop validation is warning-free.
- `Report Msg Handler ori` (10035592) validates both report paths with Foundation `ApplyTableView` and stops on its structured errors before executing a report. Error responses never include call stacks, including debug mode; `Report Run Msg ori` (10035597) documents that response. `Report Boundary Tests ori` (96454), report `Test Output Report ori` (96454) and `Report Run Tests` (96417) cover filter boundaries and error responses.
- Replace repeated/filler Icelandic keywords in `Report Run Msg ori` (10035597) and `Status Get Msg ori` (10035559); restore the four corrupted error/tooltip translations.
- Align the enumerated inherited Icelandic source comments with their existing translations and regenerate XLF; restore the checkmark in `Telegram Notif. ori` (10035587). Objects: `Codeunit Email Notification ori` (10035541), `Codeunit Entry Msg Handler ori` (10035566), `Codeunit Entry Restart Msg ori` (10035567), `Codeunit Entry RestartIf Msg ori` (10035568), `Codeunit Help Get Impl ori` (10035570), `Codeunit Playbook Enqueue Msg ori` (10035584), `Codeunit Playbook Run Msg ori` (10035562), `Codeunit Playbook Schedule Msg ori` (10035574), `Codeunit Report Get Msg ori` (10035594), `Codeunit Report List Msg ori` (10035593), `Codeunit Report Run Msg ori` (10035597), `Codeunit Report SaveAs Msg ori` (10035595), `Codeunit SE Msg Handler ori` (10035550), `Codeunit SE Register Msg ori` (10035579), `Codeunit SE Restart Msg ori` (10035556), `Codeunit SE Run Msg ori` (10035555), `Codeunit SE Schedule Msg ori` (10035581), `Codeunit Scheduler Mgt ori` (10035536), `Codeunit Scheduler Wizard Reg. ori` (10035589), `Codeunit Status Get Msg ori` (10035559), `Codeunit Status Restart Msg ori` (10035560), `Codeunit Status RestartIf Msg ori` (10035561), `Codeunit Telegram Msg ori` (10035588), `Codeunit Telegram Notif. ori` (10035587), `Codeunit Workspace Preview Msg ori` (10035596), `Enum Retry Policy ori` (10035536), `Page Entries API ori` (10035538), `Page Playbook Card ori` (10035548), `Page Playbook Instance Card ori` (10035549), `Page Playbook Instances ori` (10035550), `Page Playbook Last Run FB ori` (10035583), `Page Playbook Step Logs Sub. ori` (10035552), `Page Recurring Template ori` (10035543), `Page Sched. Entry Subform ori` (10035535), `Page Schedule Playbook ori` (10035584), `Page Scheduled Entry API ori` (10035537), `Page Scheduled Entry Card ori` (10035544), `Page Scheduler Setup Wizard ori` (10035589), `Page Scheduler Setup ori` (10035536), `Table JQ Parameter ori` (10035544), `Table Playbook Step Log ori` (10035543), `Table Playbook ori` (10035539), `Table Recurring Template ori` (10035537), `Table Report Request Preset ori` (10035590), `Table Scheduled Entry ori` (10035535), `TableExtension User Setup Ext ori` (10035584).
- Correct the permission fixture in `Orchestr Secret Tests` (96403) to use the existing Foundation Full role for direct User Setup read, and validate the real debug notification alongside known HTTP/EULA setup notices in `Report Boundary Tests ori` (96454); retain permission-state and response assertions.
- Update `Data Records Hint Tests` (96428) and `Report Msg Tests` (96416) to explicitly request ordinary, non-forced write restrictions in the four existing assertions.
- Align `Data Records Hint Tests` (96428) with Foundation's Job Queue Entry Force-tier refusal: assert the unchanged base error and exact permission, protected-field and change-log guidance while preserving ordinary-write denial and direct companion hints.
- `Test-ContractParameterKeys.ps1` accepts pinned Foundation source for the reached `Message Argument ori` ApplyTableView reader, proving actual JSON reads with dependency regression fixtures; pre-existing contract mismatches remain visible.
- Remove the PR-added subscribers from `Scheduler Events ori` (10035539). The separately owned #62 is not implemented by this PR.
- Remove duplicate `Extensible = false` declarations from the existing `Scheduler Status ori` (10035539), `Entries API ori` (10035538) and `Scheduled Entry API ori` (10035537) pages, retaining one declaration in each.
- `.github/workflows/PullRequestHandler.yaml` runs `IcelandicXlfInSync` against the compiled Default Apps artifact and requires it in `StatusCheck` (#70). `.github/workflows/SourceGuards.yaml` runs the passing source guards, pins checkout to a commit, and links the remaining ContractParameterKeys (#68), MixedLanguageLabels (#71) and external HelpLinks (#69) debt. Architect landed the workflow wiring; full-suite and guard evidence is recorded at the exact candidate in the PR.

### Changed (2026-10-12) - Guard the Bifrost pipeline across AL-Go and Alpaca updates

- `.github/workflows/BifrostPipeline.yaml` runs `tools/Test-BifrostPipeline.ps1` and the isolated `tools/Test-SharedAlpacaContainer.ps1` checks to preserve sequential Default/Test builds, filtered container creation, physical container identity, Test production-app republishing, Default internals stripping, signing requests where applicable, deferred cleanup, merged settings before secrets, and Test-only upgrade skipping. Pull request builds remain unsigned.
- `.AL-Go/settings.json` adds `.github/workflows/**` and `tools/Test-BifrostPipeline.ps1` to `fullBuildPatterns`; `tools/Test-SharedAlpacaContainer.ps1` rejects settings that omit either entry, so workflow and guard changes select a full build.
- `AGENTS.md` requires agents to run both guards before opening pipeline PRs, preserve these Bifrost custom blocks during compatible AL-Go and Alpaca updates, and keep repository app IDs, action versions, dependencies and deployment variables.

### Changed (2026-10-11) - CI compiles against BC 28.5

- Current CI/CD and pull request builds compile against sandbox artifact `/sandbox/28.5.54151.55751/w1/latest` (BC 28.5.54151.55751, w1). `.AL-Go/settings.json` sets `artifact`. AL-Go reads that value as storage/type/version/country/select, so the string has one leading slash. A second slash puts `w1` in `select`, and container creation rejects it.
- The Test Current workflow settings (`.github/Test Current.settings.json`) use the same artifact. That file overrides the project setting, so leaving it at `////latest` would build Test Current against whatever sandbox is newest. `.github/Test Current.settings.json` is also a `fullBuildPatterns` entry, so a pull request that only changes it still builds.
- `.github/AL-Go-Settings.json` does not set `artifact`, so it is unchanged. Next Minor and Next Major keep `////nextminor` and `////nextmajor`.
- `app.json` and `test/app.json` already set runtime `17.0` and application and platform `28.0.0.0`. The app version stays `28.0.0.0`. No AL objects change.

### Fixed (2026-10-10) - UAT dependency installation

- UAT feature-app deployment uses the Foundation app already deployed by its own pipeline in Dev scope, avoiding an unauthorized AppSource Foundation installation. `.github/AL-Go-Settings.json`: `DeployToBifrost.DependencyInstallMode = "ignore"`. AppSource delivery is unchanged; no AL objects or IDs change.

### Fixed (2026-10-07) - Foundation Force argument compatibility

- `Data Records Hint Tests` (96428) and `Report Msg Tests` (96416) pass `Force=false` explicitly to `Message Argument ori.IsTableWriteRestrictedForDataRecords` after core #904 added the required parameter. The four existing restriction assertions remain enabled. The Job Queue test keeps direct companion hints exact and checks the current Force-tier base error, full next-step guidance, PermissionDenied code and expected access.

### Changed (2026-10-04) - CI/CD builds only main; every pull request gets a Pull Request Build

- Build policy only, no app change. `CI/CD` runs on pushes to `main` only, and `Pull Request Build` runs for pull requests into any branch. `.github/AL-Go-Settings.json` sets `CICDPushBranches` to `main` and `CICDPullRequestBranches` to `**`, so Update AL-Go System Files keeps the triggers.

### Changed (2026-10-01) - Committing message types declare effect irreversible (#60)

- `Orchestrator.Playbook.Run`, `Orchestrator.Entry.Run`, `Orchestrator.Entry.Register`, `Orchestrator.Entry.Restart`, `Orchestrator.Entry.Schedule`, `Orchestrator.Status.Restart`, `Orchestrator.Status.RestartIfNeeded` and `Orchestrator.Report.Run` commit while they run, so their contracts now declare effect `irreversible` instead of `write`. The `changes` text names the commit and says that the Orchestrator refuses these types in a playbook chain that must roll back together (Omit Commit). Their selection descriptions say "Irreversible." instead of "Write operation.".
- `Orchestrator.Playbook.Schedule`, `Orchestrator.Playbook.Enqueue`, `Orchestrator.JobQueueEntry.Restart`, `Orchestrator.JobQueueEntry.RestartIfNeeded` and `Orchestrator.ReportLayout.Set` stay `write`; the read types stay `read`. Contract tests check every type's effect.

### Removed (2026-10-01) - Markdown help of the message types (#57)

- The message types no longer have a markdown help procedure (`GetMessageHelpAsMarkdownDocument`); Bifrost Foundation stopped calling it. Each type describes itself only through its contract chapters in `Help.Implementation.Get`. `Help.Orchestrator.Get` still returns the same module overview.
- The Bifrost Foundation dependency is 28.0.0.186, the first build without the procedure.

### Changed (2026-10-01) - Contracts carry everything the old help said (#56)

- Facts that were only in the old per-type help are now in the contracts: allowed values and defaults (`notificationType`, `retryPolicy`, `format`, `layoutFormat`), response fields of nested objects (`Report.List` reports, `Report.Get` layouts and preset, `Status.Get` entries, `Workspace.Preview` `_sys`), how each type finds its record, the Email draft-and-send and report preset workflows, and notes on inline playbook runs, `itemsProcessed`, `Report.Run` safety and the Telegram prerequisites.
- Error chapters describe what callers actually receive: every Orchestrator error comes back with code `BusinessCentralError` and its text; the contracts no longer promise `MissingParameter`, `RecordNotFound` or `InvalidParameterFormat`.
- Corrected contract details that did not match the code: `Entry.Register` takes the Job Queue Entry ID (not its SystemId) and re-registering replaces the orchestrator entry; `Playbook.Enqueue` returns the Job Queue Entry ID; `Playbook.Run` returns the instance ID and answers Success with `playbookStatus` Failed when a step fails; `Status.*` `orchestratorStatus` is a translated sentence, not `Ready`; `Report.SaveAs` has no layout parameter and its answer is marked `application/pdf` for every format.

### Changed (2026-09-29) - Message contracts Batch 1 (#56)

- Added Foundation message contracts and bilingual discovery metadata for Entry, Status, Playbook, Job Queue Entry, Help, Email and Telegram message types.
- Contract chapters now describe the actual request keys, responses, errors, effects, related types and examples; the legacy markdown provider is retained only as a compatibility shim.
- Added Batch 1 contract conformance tests and shared contract parts.
- Review fixes: RestartIfNeeded enum implementations use the RestartIf codeunit names, `Help.Orchestrator.Get` returns the overview, decision tree and playbook guide and documents the version 1.0 error, the Bifrost Foundation dependency is 28.0.0.166, `Orch B1 Contract Parts ori` (10035609) is in `BIFROST Orchestr ori`, and the new discovery labels are in the is-IS translation file.

### Changed (2026-09-29) - Message contracts Batch 2 (#56)

- Added Foundation message contracts and bilingual discovery metadata for Report, Workspace and ReportLayout message types.
- Report rendering, processing-only execution and tenant layout import contracts describe their actual JSON and binary response behavior.
- Added Batch 2 contract conformance tests and shared contract parts.
- Review fixes: `Orchestrator.Report.List` documents a non-boolean `processingOnly` error, `Orch B2 Contract Parts ori` (10035610) is in `BIFROST Orchestr ori`, and the new discovery labels are in the is-IS translation file.
### Changed (2026-09-30) - Help examples use a company-form test kennitala (#49)

- The `_who` context example in the help text uses test values: company kennitala `5501011490` (fictitious, legal-entity form), neutral user and salesperson names, and placeholder VAT number and Telegram chat ID.

### Fixed (2026-09-29) - Entry.Run runs headlessly and uses the entry Record ID (#36)

- `Orchestrator.Entry.Run` runs the scheduled entry with no confirmation dialog. It returns `status: Success` only when the dispatcher completes the job, and `status: Error` with that run's error text when the job fails.
- The one-time Job Queue Entry copies `Record ID to Process` from the scheduled entry, so a playbook entry runs that playbook.
- The interactive Run Now action still asks for confirmation and shows the progress and completion messages.
### Fixed (2026-09-29) - Playbook.Enqueue schedules the Job Queue Entry (#37)

- `Playbook ori.EnqueuePlaybook` schedules the one-off Job Queue Entry through `Job Queue - Enqueue`, so the entry gets a System Task ID and runs at its earliest start. `Orchestrator.Playbook.Enqueue` reports Success only after that call returns.
- Tests cover a non-null System Task ID and that the dispatcher creates a Playbook Instance. The existing minimum-delay and parameter-record tests are unchanged.
### Fixed (2026-09-29) - RestartIfNeeded uses the management entry primary key (#35)

- `Orchestrator.Status.RestartIfNeeded` looks up the management Job Queue Entry with `Get` on its primary-key ID. A Ready or In Process entry stays running (`restarted: false`) instead of being cancelled and rescheduled.
- `RestartIfNeededSkipsWhenAlreadyRunning` and `RestartIfNeededSkipsWhenInProcess` assert a Ready or In Process management entry is left alone (`restarted: false`, same SystemId and status). `RestartIfNeededRestartsWhenInError` asserts an Error entry is rescheduled (`restarted: true`, new SystemId, status no longer Error).
### Changed (2026-09-29) - Telegram Chat ID in General group (#42)

- Telegram Chat ID has moved to the General group on User Setup, and the NoChatIdErr Icelandic comment encoding is fixed (#42).
- Requires Bifrost Foundation 28.0.0.152 or later (User Setup General group, core#159).
### Fixed (2026-09-28) - A failed restart notification no longer aborts the scheduler (#46)

- Setup lookup, body build and each e-mail recipient send for the restart notification now run behind `TryFunction` boundaries inside `Email Notification ori`, so a failure is logged as `O4NJQS-0008` "Error Sending Restart Notification" and the job is still restarted.
- No `Commit()` is introduced in the restart-notification path, so the scheduler keeps its existing lock/transaction behavior while isolating notification failures from the restart flow.
- Test: `RestartNotificationFailure_DoesNotAbortScheduler_JobStillRestarted`.

### Fixed (2026-09-28) - Default build never ships internalsVisibleTo; CI check fails it if it does (core#129)

- **The Default build compiles the app without the `internalsVisibleTo` grant for
  `Bifrost Orchestrator - Tests`, through the standard AL-Go hook.** COSMO Alpaca's `PreCompileApp` override
  keeps `.AL-Go/PreCompileApp.ps1` in `$AlGoPreCompileApp` but never calls it. `.AL-Go/PipelineInitialize.ps1`
  now chains the two (Alpaca's override first, then `$AlGoPreCompileApp` with the same `appType` and
  compilation parameters). All Alpaca logic is unchanged. The new `.AL-Go/PreCompileApp.ps1` strips
  `internalsVisibleTo` and the AS0081 suppression in every build mode except `Test`. It replaces the interim
  strip at the top of `PipelineInitialize.ps1`.
- **New CI check (`.AL-Go/PostCompileApp.ps1`).** After the app compiles, a build in any mode except `Test`
  fails if the `app.json` it compiled from or the compiled `.app` (`NavxManifest.xml`) still grants
  `internalsVisibleTo` to an app outside an explicit allow-list. The allow-list is empty. The `Test` build
  keeps its grant and only logs it. The script then restores the original `app.json`.
- `.AL-Go/settings.json`: `fullBuildPatterns` gains `.AL-Go/*.ps1`, so a change to an AL-Go hook script triggers
  a full build. Before, AL-Go treated such a change as touching no project and skipped the build.
- Build configuration only: no AL code, `app.json` or version change. Same fix as bc-origo-bifrost-core#129.

### Changed (2026-09-27) - Report.Get direction Both (#43)

- `Orchestrator.Report.Get` is registered as direction Both, because it inserts a Report Request Preset row when the caller has none. Behaviour is unchanged. Companion-hint tests and help read the dedicated types from `nextStep`, where Foundation puts them.

### Changed (2026-09-25) - build against latest Foundation CI

- The app builds against the latest Foundation CI build. AL-Go `appDependencyProbingPaths` for bc-origo-bifrost-core keeps `release_status: latestBuild` and sets `version: latest`, so GetArtifacts uses the last successful CICD run.
- Foundation dependency floor is `28.0.0.0` in app and test `app.json`. App version stays `28.0.0.0`.
- `.AL-Go/settings.json` is listed in `fullBuildPatterns` so a probe-only change triggers a full build.
### Security

- Default (release) builds no longer ship the test app's internalsVisibleTo grant; the strip moved to PipelineInitialize.ps1 because Alpaca never ran PreCompileApp.ps1 (core#129).

### Fixed (2026-09-25) - main build AL0132 on GetRequestDebugMode (#33)

- CI/CD run [36066665137](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/actions/runs/36066665137) on `85d2e3c` failed both builds with AL0132: `Record "Setup ori"` does not contain `GetRequestDebugMode` (ReportMsgHandler, PlaybookStepExecutor).
- Cause: `.AL-Go/settings.json` `appDependencyProbingPaths` for bc-origo-bifrost-core pinned `version: 1.0.0.100`, so builds compiled against core build 1.0.0.100, which predates `GetRequestDebugMode` (added in core build 1.0.0.124).
- Fix: probing version raised to `1.0.0.132`, the core build that is live on the Bifrost sandbox as Foundation 28.0.0.132 (includes core#107 and core#114). App/test app.json unchanged.

### Changed (2026-09-24) - AppSource URLs and Application Insights

- `app.json` `help` and `contextSensitiveHelpUrl` now use the orchestrator docs routes, `privacyStatement` and `EULA` use the Foundation privacy and EULA pages, `url` stays `https://www.origo.is/`, and the Application Insights connection string points at the shared telemetry resource.
### Changed (2026-09-24) - page help links use renamed docs routes

- Page help links (`ContextSensitiveHelpPage`) now use the renamed docs routes (`nornir-setup` → `orchestrator-setup`).

### Changed (2026-09-21) - Bifröst logo refresh

- App logo: new Bifröst wordmark with "Powered by origo." tagline; app-name line unchanged.

### Changed (2026-09-17) - Bifrost Foundation Exact pin 28.0.0.100 (no float)

- App/test Bifrost Foundation dependency set to Exact `28.0.0.100`.
- AL-Go `appDependencyProbingPaths` for bc-origo-bifrost-core: `release_status: latestBuild`, `version: 1.0.0.100`.
- `nuGetFeedSelectMode: Exact` so NuGet does not resolve `[28.0.0.100,)` upward to colliding `.107`.

### Changed (2026-09-15) - permission-tolerant legacy take-over probe (#21)

- **`App Takeover ori` probes legacy tabledata before copy** (`TryProbeTakeOverPermissions` /
  `TryRunTakeOverAtInstall`), mirroring Foundation core#43 / attachments#8. Sources remain only
  Cloud Events tables 10076035–10076040, 10076044, 10076090, 10076099 and field-copy source
  10075509; Access Control write is probed when CE Orchestrator role pairs would move. First
  denial skips the whole take-over with one telemetry event (`ORI-BIF-0003`), never `Error`.
  Ambiguity A1: telemetry only + idempotent re-run (no pending flag on Scheduler Setup ori).
  Ambiguity A2: Telegram Bot Token ID (legacy field 60) stays dropped — no counterpart.
- **`App Takeover State ori` (10035608)** — SingleInstance probe-denial / last-skip seam for
  unit tests (same role as Foundation `Take-Over State ori`).
- **`App Install ori`** calls `TryRunTakeOverAtInstall` instead of bare `TakeOverAll`
  (probe → direct `TakeOverAll`; no nested `Codeunit.Run` isolation on install).
- **Tests** `App Takeover Probe Tests` (96426) cover AC01 probe-denied, AC02 probe-OK, AC03
  legacy absent via the State seam. Existing Access Control mapping tests (96425) unchanged.
  Unused empty permission set `Test No Source Read` (96427) removed.

### Added (2026-09-15) - Data.Records companion hints for Orchestrator-owned tables (#19)

- **`Report Data Restriction ori`** subscribes to Foundation `Message Argument ori` companion
  events (`OnGetDedicatedMessageTypeHintForRead` / `…ForWrite` / `…ForField`) so blocked
  `Data.Records.Get` / `Data.Records.Set` name the dedicated Orchestrator message types:
  - **Job Queue Entry** (write) → `Orchestrator.Entry.Register` / `Orchestrator.Entry.Schedule` /
    `Orchestrator.JobQueueEntry.Restart`
  - **Scheduled Task** (write) → `Orchestrator.Status.Restart` (no generic write)
  - **Report Request Preset ori** (read/write) → `Orchestrator.Report.Get` /
    `Orchestrator.Report.Run` / `Orchestrator.Report.SaveAs`
- **Tests** `Data Records Hint Tests` (96428) — one test per table via Foundation public
  `Message Argument ori` hint APIs + `RespondWithRestrictedTableError` (same shared path as
  Data.Records; Message Task is Foundation-internal / not visible to this test app).
- **Help.Orchestrator.Get** Data Reference documents the restricted-table hint table.
- **Foundation dependency pin** raised to **28.0.0.100** (core#20 / PR #45 APIs; never 28.0.0.87).
  `.AL-Go` core probing `release_status` → **latestBuild**. App version stays **28.0.0.0**.

### Fixed (2026-09-11) - Playbook.Schedule returns SystemId as orchestratorEntryId (#15)

- `Orchestrator.Playbook.Schedule` now returns `orchestratorEntryId` as the Scheduled Entry's
  SystemId so `Entry.Run` / `Entry.Restart` resolve it, plus `orchestratorEntryPkId` carrying
  the primary-key ID for backward reference.
- `FindEntry` falls back to a primary-key lookup when the SystemId lookup fails. Unknown or
  garbage GUIDs still return the existing not-found error; callers already passing a SystemId
  are unchanged.
- Unit tests in `Schedule Playbook Tests` (96415) cover SystemId round-trip, PK fallback, and
  unknown GUID.

### Fixed (2026-09-11) - Access Control take-over grant for customer tenants

- **`App Takeover ori` grants `tabledata "Access Control" = RI`.** Install/upgrade on a tenant
  still running Origo Cloud Events Orchestrator re-grants matching `BIFROST ... ori` roles by
  inserting into Access Control; without the grant the whole publish rolls back. No delete of
  legacy rows, so R+I is sufficient. The grant lives on the codeunit `Permissions` property
  (not a user-assignable permission set).
- **Take-over unit tests TC001–TC003** (`App Takeover Tests`, 96425) seed Access Control via
  `RecordRef.Open(2000000053)` and cover grant, idempotent re-run, and empty-legacy exit.
  `TakeOverAccessControl` is no longer local so the tests can call it directly.

### Fixed (2026-09-11) - `_sys.lastMonthEnd` off-by-one (#11)

- `Playbook Workspace ori.SeedSystemConstants` computed `lastMonthEnd` with `CalcDate('<CM-1M>', Today)`,
  which is "closing of the current month minus one month" (e.g. 2026-09-30 → 2026-08-30) and silently
  missed the last calendar day of 31-day months. It now uses `CalcDate('<-CM-1D>', Today)` via
  `GetLastDayOfPreviousMonth` (start of this month minus one day). `lastMonthStart` / `thisMonthStart`
  formulas are unchanged. Unit tests TC001–TC005 cover September, leap February, January cross-year,
  and May 31 → April 30.

### Setup notifications and wizard (2026-09-07)

Setup notifications are no longer raised by this app. Every setup banner in the Bifröst family now
lives on Foundation's **Bifrost Setup** page, which aggregates the HTTP client status and the
missing credentials of all installed Bifröst applications into one banner per topic, each carrying
the single action *Start setup wizard*.

- **Added** codeunit 10035607 `Orchestrator Registration ori` (`Access = Internal`). Its only
  subscriber answers Foundation's `App Registry ori.OnRegisterApps` and registers this application
  with its module id, its name and page `Scheduler Setup ori` as its setup page. That registration
  is what lets Bifrost Setup name Bifrost Orchestrator in the aggregated banners and what lets the
  Bifrost Setup Wizard enable outbound HTTP and walk through the credentials of this app.
- **Removed** the two notifications on `Scheduler Setup ori`: the HTTP-blocked / job-queue-not-running
  banner with its *Run Setup Wizard* action, and the "secrets missing" banner with its
  *Open App Secrets* action, together with their labels and their `OnOpenPage` calls. The page still
  registers its secrets on open and still reports the Telegram bot token as *Set* / *Not set*.
- **Removed** the "client id and client secret must be entered once" banner on
  `Credentials Card ori`. The two status fields already report the same thing without a banner.
- **Removed** the procedures that existed only to serve those banners:
  `Scheduler Wizard Reg. ori.OpenSetupWizard` and `Secrets ori.OpenAppSecrets`. The assisted-setup
  registration in `Scheduler Wizard Reg. ori` is untouched, so the wizard is still discoverable
  through Assisted Setup and from Bifrost Setup.
- The `Notifications/` feature of this app - Email, Telegram and None notification implementations
  used to report job queue outcomes - is a business feature and is untouched.
- **Added** test codeunit 96423 `Orchestr Registration Tests`, asserting that Bifrost Orchestrator
  appears in `App Registry ori.GetApps` under its own module id and points at page
  `Scheduler Setup ori`. `Orchestr Secret Tests` no longer declares a notification handler for the
  application setup page, which raises none any more.
- **Added** action *Setup Wizard* to `Scheduler Setup ori`, promoted next to *App Secrets*. Unlike the
  removed banners above, this is a plain navigation action to Foundation's `Setup Wizard ori` - always
  available, no notification involved - so an administrator can open the wizard from this app's own
  setup page instead of only from Bifrost Setup or Assisted Setup.

### Changed (2026-09-07) - tests run on Foundation's public API

- The test app no longer depends on Bifröst Foundation's internals: Bifrost Orchestrator - Tests has been removed
  from Foundation's `internalsVisibleTo`, and the test suite compiles and runs against a Foundation
  package that does not grant it. No test code had to change - the suite never touched a Foundation internal.

### App name: Bifrost Nornir -> Bifrost Orchestrator (2026-09-06, before first release)

The app was migrated under the working name *Bifrost Nornir*. Bifröst apps are named after
what they do, not after Norse mythology, so it ships as **Bifrost Orchestrator** - which is
also what the predecessor was called and what the message-type keys already say.

- `app.json` name `Bifrost Nornir` -> **Bifrost Orchestrator**; test app **Bifrost Orchestrator - Tests**.
  Icelandic brand form: **Bifröst stjórnandi** (genitive *Bifröst stjórnanda*).
- Namespace `Origo.Bifrost.Nornir` -> `Origo.Bifrost.Orchestrator` (tests `.Test`).
- Permission sets `BIFROST Nornir ori` -> `BIFROST Orchestr ori`, `BIFROST NrnSetup ori` ->
  `BIFROST OrchSet ori`, `BIFROST NrnMgt ori` -> `BIFROST OrchMgt ori`. The take-over role
  mapping in `App Takeover ori` was updated with them. `BIFROST OrchSetup ori` would have been
  21 characters; permission-set object names are `Code[20]`, hence `BIFROST OrchSet ori`.
- Page caption *Bifrost Nornir Setup* -> *Bifrost Orchestrator Setup*; the `Setup ori` action,
  the Job Queue Entry page actions and every Icelandic caption follow.
- Request-log type enum value `Nornir Playbook` -> `Orchestrator Playbook`.
- Test codeunit `Nornir Secret Tests` -> `Orchestr Secret Tests`.
- **Message-type keys are unchanged** (`Orchestrator.*`, `Help.Orchestrator.Get`) - they never
  carried the working name.
- Repository renamed `bc-origo-bifrost-nornir` -> `bc-origo-bifrost-orchestrator`.
- **The documentation slug stays `nornir`** for now: `help`, `contextSensitiveHelpUrl` and
  `ContextSensitiveHelpPage = 'nornir-setup'` still point at
  `businesscentralal.github.io/bifrost/.../nornir/`. The folders in the site repository are
  renamed in a separate change; moving the slugs first would 404 the published help.

### Review follow-ups (2026-09-06)

- `Locked = true` added to all 20 `Orchestrator.*` message-type enum captions, matching
  Foundation's `Message Type ori`. The keys are the wire contract and must never be translated.
- `BIFROST Orchestr ori` is no longer a four-table read stub: it now grants every table, page
  and codeunit the app owns, so it is a usable assignable role. `BIFROST OrchSet ori` and
  `BIFROST OrchMgt ori` gained the pages and codeunits their data grants imply. All three still
  require a Bifröst Foundation permission set for the message loop, the request log and the
  secret store - documented in README.md and in the permission sets' XML docs.
- The test app no longer deletes and rebuilds the shared `DEFAULT` AL Test Suite (it wiped the
  suites of the ~15 apps co-installed on bc28-is). `Test Install` now owns the `ORCHESTRAT`
  suite over its own range `96400..96499`, and a new `Test Upgrade` (96404) refreshes it on
  republish so a renamed test codeunit is picked up without an uninstall.

### Review follow-ups (2026-09-07)

- **BLOCKER resolved**: `BIFROST PlaybAdm ori` and `BIFROST PlaybVw ori` granted only `tabledata`
  and were not usable roles - opening any playbook page or running a playbook required a
  different permission set entirely. Both now grant the full set of playbook pages (list, card,
  instance card, subpages, FactBoxes, template editor); `BIFROST PlaybAdm ori` additionally
  grants execute on every codeunit that runs or dispatches a playbook (`Playbook Runner ori`,
  `Playbook Step Executor ori`, `Msg Executor ori`, `Playbook JQ Dispatcher ori`) and on
  `Playbook Log Mgt ori` (writes instance/step log records during a run). `BIFROST PlaybVw ori`
  withholds all of those codeunits and also withholds the `Schedule Playbook ori` wizard page
  (a run-only entry point with no "view" use) so scheduling stays blocked at the platform's
  page-permission check. See the XML doc comments on both permission sets for the full reasoning,
  including a documented residual risk around the "Run Now" action on `Playbook Card ori`.
- Fixed four stale/incorrect Icelandic translations found in PR review: the AI overview help text
  still said "Job Queue +" instead of a proper Icelandic phrase; the `Playbook Condition Operator`
  enum caption said *Virkja* (verb, "activate") instead of *Virkni* (noun, "function of"); the
  `BIFROST PlaybAdm ori` and `BIFROST PlaybVw ori` captions used Title Case ("Bifröst Keðja
  Stjórnandi" / "Bifröst Keðja Skoðun") instead of Icelandic sentence case ("Bifröst
  keðjustjórnandi" / "Bifröst keðjuskoðun"). Fixed in the `is-IS=` source comments and hand-aligned
  in `Bifrost Orchestrator.is-IS.xlf`; the gitignored `.g.xlf` regenerates from source on compile.

### Rebrand: Origo Cloud Events Orchestrator -> Bifrost Orchestrator

- New AppSource app identity: app id `7da3f512-5c19-47cd-bbe4-4c2bc713f1db`, test app id `194ecd04-5688-4af6-94bc-732c714251fc`, version reset to 28.0.0.0. The predecessor stays published and installed side by side.
- App name `Origo Cloud Events Orchestrator` -> **Bifrost Orchestrator**; test app `Bifrost Orchestrator - Tests`. Icelandic captions use "Bifröst".
- New object ID range 10035535-10035634 (offset -40500 from the legacy range 10076035-10076134; object numbers keep their relative order). Test app range 96400-96499 so the test app can be installed next to the legacy one; the range originally proposed for this app (96300-96399, offset +3300 from 93000-93099) collided with `Cloud Events Gagnatorg - Tests`, which occupies that exact block on bc28-is/bc28-w1 but was not yet registered in the object range workbook, so every test object was shifted +100 before publishing.
- Namespace `Origo.APP.CloudEvents.Orchestrator` -> `Origo.Bifrost.Orchestrator`; tests `Origo.Bifrost.Orchestrator.Test`.
- Dependency retargeted from *Origo Cloud Events Core* to **Bifrost Foundation** (`7505e808-6e52-4b96-a328-82573391297a`, 28.0.0.0).
- Object names: the `CE` prefix was dropped from every object and every object now carries the mandatory `ori` suffix. The scheduling objects were renamed after what they do rather than after the old product: `CE Orchestrator Entry ori` -> `Scheduled Entry ori`, `CE Orchestrator Setup ori` -> `Scheduler Setup ori`, `CE Orchestrator Handler ori` -> `Scheduler Handler ori`, `CE Orchestrator Mgt ori` -> `Scheduler Mgt ori`, `CE Orchestrator Events ori` -> `Scheduler Events ori`, `CE Orchestrator API Client ori` -> `Scheduler API Client ori`, `CE Orch. Setup Wizard ori` -> `Scheduler Setup Wizard ori`, `CE Playbook ori` -> `Playbook ori`.
- Permission sets renamed: `CE Orchestrator ori` -> `BIFROST Orchestr ori`, `CE Orch. Setup ori` -> `BIFROST OrchSet ori`, `CE Orch. Mgt ori` -> `BIFROST OrchMgt ori`, `CE PlaybookAdmin ori` -> `BIFROST PlaybAdm ori`, `CE Playbook View ori` -> `BIFROST PlaybVw ori`.
- Message type keys are **unchanged**: the 20 types keep their `Orchestrator.*` prefix (and `Help.Orchestrator.Get` as the help directory) because they are the external API contract and contain no brand word.
- New Bifrost logo (`app/assets/Logo250x250.png`) for the app and the test app; the app name was
  later added under the Bifröst wordmark.

  (An earlier step of this migration moved the help to blob storage with HTML sources under
  `app/Help/`. That was superseded before release - see *Changed* below: the documentation now
  lives in `businesscentralal/bifrost` and this repository carries no `Help/` or `docs/` folder.)

### Added

First release of Bifrost Orchestrator as an app in its own right. It succeeds *Origo Cloud Events
Orchestrator*, which stays published and installed side by side until it is deprecated.

- **Scheduling.** `Scheduled Entry ori` wraps a Job Queue Entry with orchestration settings:
  recurrence, allowed time range, time zone, retry policy (Always / Three Times / Never) and a
  notification channel. `Scheduler Handler ori` walks the enabled entries every cycle, restarts
  failed ones within their policy and reports through `Scheduler Status ori`.
  `Recurring Template ori` holds reusable schedules; `Scheduler Setup Wizard ori` gets a new
  tenant from nothing to a running job queue.
- **Playbooks.** A declarative runner that chains Bifrost message types: `Playbook ori` /
  `Playbook Step ori` define the sequence, `Playbook Runner ori` executes it,
  `Playbook Workspace ori` carries a shared JSON document between steps with dot-notation
  bindings, `Playbook Condition ori` gates and branches on response values, and steps can iterate
  over an array returned by an earlier step. `Playbook Instance ori` and `Playbook Step Log ori`
  record every run with request, response and workspace snapshot.
- **20 message types** under the `Orchestrator.*` key space plus `Help.Orchestrator.Get`, each with
  help text served through the Foundation help directory - entry run/restart/register/schedule,
  status get/restart, playbook run/schedule/enqueue, job queue entry restart, report
  list/get/run/save-as, workspace preview, email send and Telegram message.
- **Notifications** by email or Telegram through the `Notification ori` interface, with the Telegram
  chat id kept on `User Setup ori`.
- **Five assignable permission sets**: `BIFROST Orchestr ori` (everything the app owns),
  `BIFROST OrchSet ori` (setup), `BIFROST OrchMgt ori` (operations), `BIFROST PlaybAdm ori` and
  `BIFROST PlaybVw ori` (playbook authoring and read-only).
- **Data take-over** on first install: `App Takeover ori` copies the configuration of the published
  Cloud Events app - execution logs and secret values are deliberately not copied.

### Changed

- **Bifröst Setup is no longer the Orchestrator setup page.** The page extension `Setup JQ ori` (10035537) on
  Foundation's `Setup ori` is reduced to the single entry point every Bifröst application is allowed to
  add: one action **Bifrost Orchestrator Setup** in `group(Apps)` plus its actionref in `Category_Apps`. The
  `Orchestrator` action group with its four actions, the HTTP/job-queue setup notification and the
  `ContextSensitiveHelpPage = 'setup-jq'` override (which wrongly replaced Foundation's own help page)
  were all removed from it.
- **`Scheduler Setup ori` (page 10035536) is now the Bifrost Orchestrator setup page.** It is captioned
  *Bifrost Orchestrator Setup*, uses the help slug `nornir-setup`, and carries what moved off Bifröst Setup:
  the navigation actions *Bifrost Playbooks*, *Client Credentials* and *Playbook Execution Log*, a new
  *App Secrets* action that opens Foundation's `App Secrets ori` list filtered to this application, and
  the HTTP-blocked / job-queue-not-running notification in its own `OnOpenPage`. Actions are promoted
  into three categories (Process, Setup, Playbooks).
- **Secrets moved into the Bifröst Foundation secret store.** Bifrost Orchestrator no longer keeps its own
  GUID-keyed IsolatedStorage entries. The new internal codeunit `Secrets ori` (10035606) composes the
  codes and wraps `Secret Store ori`. All secrets use scope **Company**:
  - `TELEGRAM-BOT-TOKEN` - the Telegram bot token, previously field 60 `Telegram Bot Token ID` on
    `Scheduler Setup ori`.
  - `CREDENTIAL-<Code>-CLIENT-ID` and `CREDENTIAL-<Code>-CLIENT-SECRET` - the OAuth 2.0 client id and
    client secret of a `Client Credentials ori` record, previously fields 30 and 40 of that table.
    `<Code>` is the record code uppercased. The composed code has to fit `Code[50]`, which leaves 25
    characters for the record code; a longer code is shortened deterministically to its first 16
    characters, a hyphen and the first 8 hexadecimal digits of the SHA256 hash of the full uppercased
    code, so two long codes sharing a prefix never collapse onto one secret.
- The secrets are registered by `App Install ori` and by `App Upgrade ori` (`Secrets.RegisterAll()`),
  and again whenever a `Client Credentials ori` record is inserted, renamed or the setup page is opened.
  `Register` is idempotent. Renaming a credential record moves both stored values onto the new codes and
  clears the old ones; deleting a record clears both values but keeps the registrations visible.
- The masked editable fields and the `'***'` sentinel are gone. `Scheduler Setup ori` and
  `Credentials Card ori` now show a non-editable **Set** / **Not set** status with a Favorable or
  Unfavorable style, and offer *Set …* / *Clear …* actions that go through Foundation's shared masked
  dialog (`Secret Store ori.SetFromDialog`). `Credentials List ori` gained the same status as a
  **Secrets** column.
- `Scheduler API Client ori` reads both halves of a credential through `Secrets.TryGetClientId` /
  `TryGetClientSecret` (which stamp `MarkUsed` on the registry row). Because every `OAuth2` overload
  types the client id as `Text` while a stored secret is only available as `SecretText` - and
  `SecretText.Unwrap` is not allowed in Cloud extensions - the client credentials grant is now issued
  directly against the Microsoft Entra token endpoint with a form body composed by `SecretStrSubstNo`,
  so neither the client id nor the client secret is ever materialised as `Text`.
- Help and documentation moved to https://businesscentralal.github.io/bifrost - the shared Bifröst site (repository
  `businesscentralal/bifrost`) now carries the product documentation and the in-product help for every
  Bifröst app. The `app/docs/` and `app/Help/` folders were removed from this repository together with
  the blob-storage sync workflow. `app.json` now points `help` at https://businesscentralal.github.io/bifrost/en-us/nornir/
  and `contextSensitiveHelpUrl` at `https://businesscentralal.github.io/bifrost/{0}/help/nornir/`.
- Context-sensitive help pages are addressed by slug instead of by file name: the `.html` extension was
  dropped from `ContextSensitiveHelpPage` on all 16 pages and page extensions (for example
  `playbooks.html` -> `playbooks`), because the site serves Docusaurus page slugs.
- The playbook step executor no longer calls the MCP Tool Server (that server moved to **Bifrost Bragi**). Steps now dispatch through the new internal codeunit `Msg Executor ori` (10035603), which wraps the Bifrost Foundation `Dispatcher ori` in a `Codeunit.Run` scope so a message type that commits or fails is isolated from the surrounding playbook run. Binary responses (any non-text content type) come back base64-encoded inside a JSON envelope (`contentType`, `size`, `base64`) instead of an in-memory blob reference.

### Fixed

- Renamed the data take-over codeunit from `Nornir Takeover ori` to `App Takeover ori` so no
  object name carries the "Nornir" brand, consistent with `App Install ori` / `App Upgrade ori`
  and with `bc-origo-bifrost-hnitbjorg`'s `Storage Takeover ori`.
- Every `TakeOver<Table>` procedure in `App Takeover ori` now checks `RecordRef.FieldExist`
  before adding a field to the `DataTransfer`, instead of assuming every field number from the
  source app definition exists on every target environment. `Origo Cloud Events Orchestrator`
  reports the same version (28.0.0.0) on bc28-is and bc28-w1 but has a different `packageId` on
  each container, so a hard-coded field list is not safe to assume everywhere.
- `SchedulerMgt.Codeunit.al`'s `GetManagementJobQueueId()` was returning the exact same Guid as
  the predecessor app's management Job Queue Entry. Both apps are installed side by side and
  share the base-application Job Queue Entry table, so Bifrost Orchestrator was finding and reusing
  the legacy app's entry (pointing at the legacy handler codeunit) instead of ever scheduling
  its own - confirmed via two failing unit tests and via `Orchestrator.Status.Get` reporting
  "Job Queue has not been configured". Generated a fresh Guid for this app's own entry.
- Wired `ContextSensitiveHelpPage` on every page and page extension that was missing it, and wrote
  the matching help pages in both languages. (The pages were first written as HTML under
  `app/Help/`; they were moved to `businesscentralal/bifrost` before release - see *Changed*.)
- Renamed field `Orchestrator Enabled ori` to `Scheduler Enabled ori` and action
  `AddToJobQueueOrchestrator ori` to `AddToScheduler ori` on the Job Queue Entry card/list
  extensions, with captions/tooltips referring to Bifrost Orchestrator instead of the legacy
  "Job Queue Orchestrator" name.

### Removed

- **Chat integration.** Bifrost Foundation no longer contains the chat module - it moved to the separate app **Bifrost Bragi** - so the "Bifrost Chat" actions and the chat FactBoxes were removed from `Playbooks ori`, `Playbook Card ori`, `Playbook Instances ori`, `Playbook Instance Card ori` and `Scheduled Entry Card ori`. Bifrost Orchestrator does not depend on Bragi.
- The obsolete field `Max Iterations` (field 71 on `Playbook Step ori`) was not migrated.
- Field 60 `Telegram Bot Token ID` on `Scheduler Setup ori` and fields 30 `Client ID` / 40
  `Client Secret` on `Client Credentials ori` were dropped outright. They only held the IsolatedStorage
  key of a value this application wrote itself, and Bifrost Orchestrator is not released yet, so no
  obsoletion period was needed. The take-over from `Origo Cloud Events Orchestrator` no longer copies
  those three fields either - a key is worthless without the other extension's storage.

### Security (2026-09-07, PR gateway review)

- The recipient email address is no longer a telemetry dimension on the "Error Sending Email"
  message in `Email Notification ori`. It is end-user identifiable information and the message is
  emitted with `TelemetryScope::All`, so it reached Origo's Application Insights as well as the
  customer's. The Telegram chat id was removed from the equivalent message in
  `Telegram Notif. ori` for the same reason.
- `Orchestrator.Report.Run` no longer returns `callstack` in its error response unless the
  administrator has switched on Request Debug Mode. The call stack names objects, procedures and
  line numbers of the base application and of every extension on the stack.
- `App Upgrade ori` no longer sets `"Allow HttpClient Requests"` on upgrade. That flag is the
  administrator's consent switch for outbound HTTP; re-enabling it silently on every upgrade undid
  a deliberate decision with no dialog and no trace. The setup page and the setup wizard both
  detect the disabled state and offer to turn it on, and every outbound caller checks it first.
- Data classification corrected where the table-level `SystemMetadata` did not hold: the payload
  blobs `Playbook Step Log ori`."Request Sent" / "Response Received" / "Iterator Element" /
  "Workspace Snapshot", `Playbook Instance ori`.Context and `JQ Parameter ori`."Request Data" are
  now `CustomerContent`, and `Scheduled Entry ori`."Notification Recipient" - which holds an email
  address and is published on `Scheduled Entry API ori` - is now
  `EndUserIdentifiableInformation`.

### Fixed (2026-09-07, PR gateway review)

- Deleting or renaming a `Client Credentials ori` record left its two secret registrations behind
  in the Bifröst secret store with no value. `Secrets ori.CountMissingSecrets` counts registered
  secrets that have no value, so the Bifrost Orchestrator Setup page raised a "secrets missing"
  notification for a credential nobody could enter a value for, for ever. `Secrets ori` gained
  `UnregisterCredential`, and `OnDelete` and `RenameCredential` now use it - which is what
  Foundation's `Secret Store ori.Unregister` documents as the call belonging in the owning
  record's `OnDelete`.
- `Orchestrator.Playbook.Run` returned the localised caption of the playbook status
  (`"Lokið"` on an is-IS tenant) instead of the invariant enum name, because it used `Format()` on
  an enum. It now uses the `StatusToText` helper the rest of the app already uses. The request log
  written by `Playbook Step Executor ori` had the same problem for the message type name and now
  uses `MessageTypeToText`.
- A playbook path with a non-numeric array index (`items[x]`) raised a hard error out of
  `Playbook JSON Helper ori` instead of failing the path like every other bad segment.

### Changed (2026-09-07, PR gateway review)

- `SetLoadFields` added to nine record reads and `ReadIsolation = ReadCommitted` to five read-only
  scans, across the scheduler, the playbook runner, the secret store facade and the Telegram
  message type.
- XML documentation added to 29 non-local procedures that had none.
- `Notif. Type ori` value `Telegram` marked `Locked = true` - it is a brand name, and its two
  sibling values already declared their translation.
- The dead `AS0084` suppression was removed from `app.json`; only `AS0081` (the
  `internalsVisibleTo` advisory) actually fires.
- Local page procedure `TryPopulateTelegramChatId` renamed to `PopulateTelegramChatId` - the `Try`
  prefix is reserved for `[TryFunction]`.

### Upgrade Notes

- **Secret values do not migrate.** IsolatedStorage belongs to the extension that wrote it, so the
  Telegram bot token, the client ids and the client secrets stored by `Origo Cloud Events Orchestrator`
  cannot be read from Bifrost Orchestrator. After installing, an administrator must enter each value once on
  **Bifrost Orchestrator Setup** (Telegram bot token) and on the **Client Credentials** card (client id and
  client secret). Both pages show a *Not set* status and a notification listing how many secrets are
  still empty; *App Secrets* lists all of them.
- `App Upgrade ori.DropLegacySecretKeys` deletes the values earlier pre-release builds of *this*
  application wrote under a random GUID key, on a best-effort basis: it reads the three removed fields
  through `RecordRef` and skips a field the platform no longer exposes. Once schema synchronisation has
  dropped the columns the keys are unreachable, so a pre-release build's own IsolatedStorage entries may
  survive in a developer container until the app version's data is deleted. No released environment is
  affected.

### Known Issues

- `Orchestrator.Entry.Register` fails via the API/message-type pipeline when registering a
  Job Queue Entry that is not yet an orchestrator entry (`Scheduled Entry ori.
  InsertFromJobQueueEntry` opens a card page unconditionally for new entries, which BC's Data
  Services layer rejects as a client callback). Pre-existing in the predecessor app too - see
  `test/reports/Bifrost_Orchestrator_MessageType_TestReport_2026-09-05.md` for the full analysis and
  suggested fix. Not addressed in this PR; tracked as a follow-up.
- `Orchestrator.Entry.Run` reports success over the API without running anything. It delegates to
  `Scheduler Mgt ori.RunJobQueueEntryOnce`, which opens with
  `ConfirmManagement.GetResponseOrDefault(RunOnceQst, false)`. `Confirm Management` returns the
  default button when the session has no GUI, so in a web-service session the answer is `false`
  and the procedure exits before it creates the throwaway Job Queue Entry - while
  `SE Msg Handler ori.ExecuteRun` still responds with `ExecutedMsg`. The same procedure then calls
  `Window.Open`, a client callback the Data Services layer rejects, so simply defaulting the
  confirm to `true` is not enough. Found by the PR gateway review of 2026-09-07 (the message-type
  test run of 2026-09-05 recorded "Success" because it read the response envelope rather than
  checking that the job had run). Same family as `Orchestrator.Entry.Register` above. Fix needs a
  GUI-free path through `RunJobQueueEntryOnce` - not addressed in this PR.
- **Solved by #536.** The email draft addressed by `Orchestrator.Email.Send` is not checked for ownership, so a caller
  who learns another user's outbox SystemId can have that user's draft sent. The System
  Application exposes no supported way to read the owner (`"Email Outbox"."User Security Id"` and
  query `Outbox Emails` are both `Access = Internal`, and the only public accessors are
  `GetMessageId` / `GetAccountId` / `GetConnector`), so closing it needs a design decision - see
  the PR gateway report of 2026-09-07.
