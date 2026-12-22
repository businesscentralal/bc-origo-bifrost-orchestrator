# Events prototype: decisions for #432

Andvari (worker-5), 22 December 2026. Answers [#433](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/433), applying the [binding licence/permission ruling](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/433#issuecomment-7951769756). All runtime work used **w129-15, BC 29.0.54011.55407**, Foundation 28.0.26.0. The target product remains Orchestrator 28.0.9. No product AL change or product object allocation is proposed.

The [measurement transcript](measurements.md) and [complete throwaway source](prototype-source.md), including source hashes, make the results reviewable. Measurements are observations of this prototype on a shared host, not production capacity promises. The delivery head SHA is in the PR body and Current state comment.

## Binding rulings applied (newest first)

1. [22 December licence, identity and stop-rule ruling](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/433#issuecomment-7951769756): use existing identities, prove the restrictive control, distinguish code/documentation from runtime, disclose approved NOT_RUN cells, and clean up.
2. [22 December start-now ruling](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/433#issuecomment-7950669541): questions 1–6 proceed independently of core#1997; use a small copied enum/interface contract in the disposable apps and exercise question 7 after the initial other probes. No released interface change is requested.

## Answers and plan impact

| Question | Answer and evidence class | How it was measured | Change to #432 |
|---|---|---|---|
| 1. Already-open sessions | **Measured:** Web, API and a background Job Queue session each read the watch mask once. Enabling a previously unwatched table after its first access gave no callback in that same session. A subsequent API request started with a fresh mask and observed changes. **Documentation/code:** no supported mask-refresh procedure was found. | `cache`: disabled first access, enable configuration, modify again; all three session types report `setup=1`, callbacks 0 before/after. `old` in a new API request observes the enabled table. Microsoft Change Log guidance also requires a restarted session. | Explain that adding a table takes effect in new sessions; existing Web sessions reconnect, long API/background sessions restart. Do not promise immediate activation in an already-open session. A design that always watches every allowed table is a different cost tradeoff and is not established by these measurements. |
| 2. Cost | **Measured:** real 1,000-line sales order posting and `ModifyAll` over 5,000 synthetic rows, under all four line configurations. Raw milliseconds are below. | Actual `Sales-Post`, not a simulated posting loop. Fixture creation is outside the timed interval; posting commits are suppressed and the complete transaction is deliberately rolled back. `ModifyAll(Value, 1, false)` uses the database callback, even with RunTrigger false. | Keep the enabled-table cache and early exit. An unmatched filter is not free: callbacks and filter work still happen. Do not set a release performance threshold from these variable single-worker timings. |
| 3. Old values | **Measured:** two modifications 10→20→30 without a commit reread stored values **10,20** inside the database Modify callbacks. **Code:** Change Log uses the same stored-record lookup with ReadCommitted isolation. | `old`, `X433 Watch ori.Modified`; independent RecordRef.Get(RecordId), same transaction. BaseApp `Change Log Management.LogModification` opens the table, sets ReadCommitted, then gets RecordId. | The stored-record comparison in the catalogue is valid specifically inside the **database** Modify callback, before the write. It must not be moved to an ordinary after-table-modify handler or delayed job. Capture chosen old fields there. |
| 4. Permission/licence/session | **Measured/code/documentation/NOT_RUN** as separately identified below. A developer login is not licence evidence. | Restrictive control plus 15 permission tests in each LCID; actual record-change callbacks caused enqueues from API and Web, and both executed as the original test login. | “Every user, without a permission set of ours” is conditional. Preserve §13: refuse enqueue safely, emit telemetry, never stop posting. Do not elevate execution or switch to an administrator. |
| 5. Rollback | **Measured:** after enqueue then Error, both the Job Queue Entry and its platform scheduled-task ID were absent. | `rollback`: entry description lookup empty and `TaskScheduler.TaskExists(savedTaskId)=false` after error. No commit occurs between enqueue and error. | The same-transaction Async approach is supported. Payload storage must share this transaction; do not introduce a commit or use a successful Boolean Codeunit.Run boundary to enqueue. |
| 6. Shipment sending | **Measured:** `Document Sending Profile.OnBeforeSend` sees the selected electronic choice before shipment processing clears it; its sender is available. Send, a two-shipment selection, and real Post and Send reached it. | Public `Sales Shipment Header.SendProfile` for one row and **SendRecords** for a two-row temporary selection (profile/selection UI mocked); real `Sales-Post and Send` for a one-line invoice. Three pre/post events; selection counts **1,2,1**; shipment electronic choice present before and No after. Provider output is mocked off. | Subscribe to **OnBeforeSend with IncludeSender**, preserve the profile there, and enumerate the selected record view. One callback can represent multiple documents: it must not become one arbitrary-document run. The electronic export implementation is too late for shipments. |
| 7. Interfaces/uninstall | **Measured:** all twelve procedures dispatched through both enum interfaces for values with default setup and explicit setup, and through both unknown-value implementations after the owning app was uninstalled. No error. Unknown ordinal 0 is harmless too. | Separate provider extension with values 50200/50201, then uninstall/delete data and invoke both saved ordinals again. Before/after JSON is retained. | No interface signature change is needed. **Check that the ordinal exists before allowing a run.** Unknown fallback leaves CheckMatch=true and only forbids Sync; those facts do not by themselves prevent Async execution. |

## Timing observations

Times exclude order/row creation. Each cell below is a recorded duration in milliseconds; no speedup or statistical significance is inferred. The first posting pass for the nonmatching filter was a control-flow-only pilot and is excluded; its replacement evaluates an actual impossible primary-key filter on an independent RecordRef. The earlier table-50151 pilot was also excluded because its callback mutated the incoming reference.

| Configuration | Posting 1,000 G/L-account order lines, ms | ModifyAll 5,000 rows, ms | Bulk callbacks / matches |
|---|---:|---:|---|
| No configured line | 22,755; 23,816 | 378; 21 | 0 / 0 |
| Line for another table (Customer) | 19,479; 16,515 | 24; 27 | 0 / 0 |
| Line for the changed table | 31,865; 14,957 | 4,021; 2,016 | 5,000 / 5,000 |
| Same table, filter does not match | 16,290; 19,380 | 11,100; 3,469 | 5,000 / 0 |

Microsoft's installed `Backup Management` test-library subscriber unconditionally enables all four database callbacks for table IDs 1..99999. It would mask the session-cache result and distort the bulk baseline. The selective-watch experiment therefore uses temporary research table **100433**, outside that library's ranges. Nothing in the Microsoft libraries was changed, disabled or uninstalled. Sales Line (37) remains covered by that installed subscriber in **every** posting configuration: the posting figures include that common instrumentation and 3,000 callbacks. There are 2,000 matching Modify callbacks in the same-table case, and zero matches in the other cases. The clean, library-free posting baseline was not measured. The synthetic matching filter is not a complete future Orchestrator implementation; these figures establish the cost direction, not a final latency budget.

## Question 4: separate permission, entitlement and identity evidence

The restrictive control passed on **w129-15**. After `Library - Lower Permissions`, Permissions Mock and `TestPermissions=Restrictive`, `Job Queue Entry.WritePermission()` was false, and insertion by a codeunit without a Permissions property was refused. The IS fallback was unnecessary. Cleanup runs after mocked permissions are restored; cleanup permissions are not silently included in the enqueue set.

| Cell | Classification and result | Source / limit |
|---|---|---|
| No Job Queue writes, plain caller | **Measured:** refused. | Restrictive control and `A_NoAppHelp`. |
| Same user, calling codeunit Permissions property alone | **Measured:** refused. | `B_PropertyNoIndirect`; a property is not a grant of rights the user does not have. |
| Indirect RIMD on all four checked tables, plain caller | **Measured:** refused at Error Message Register. | Exploratory exact line: “You are not allowed to schedule background tasks. Ask your system administrator to give you permission to do so. Specifically, you need Insert, Modify and Delete Permissions for the Error Message Register table.” Final explicit refusal regression `C_IndirectPlainRefused`. |
| Indirect RIMD on all four, calling codeunit Permissions property on all four | **Measured:** still refused at Error Message Register. | `D_IndirectPropertyRefused`. An outer property did not carry the rights through the BaseApp check. |
| Direct RIMD on all four | **Measured:** enqueue succeeds. | `E_DirectPlain`; restore permissions before cancelling/deleting the task. The exploratory cleanup error concerning Scheduled Task Read was a cleanup-rights problem, not an enqueue refusal. |
| Indirect RIMD on Job Queue Entry and Job Queue Log Entry; direct RIMD on Error Message Register and Error Message | **Measured:** enqueue succeeds without an app Permissions property. Removing any one of these four table grants fails. | `Mixed_MIX`, `Mixed_DROP0`..`Mixed_DROP3`. This is the smallest **table set tested**, not proof that every individual operation bit is minimal. BaseApp's Job Queue Entry table carries its own indirect rights for the two Job Queue tables. |
| Team Member entitlement | **Code:** `Dynamics365BusinessCentralTeamMemberBaseApp` includes D365 TEAM MEMBER. In the downloaded BC 29 code that set grants **RIMD on all four** checked tables. **Documentation:** effective access is the intersection of entitlement and assigned permissions. | Enqueue tables appear allowed by the entitlement. This does not entitle a playbook to arbitrary writes: its steps must independently fit both the licence and the user's permissions. **Runtime: NOT_RUN (Team Member entitlement is not available on the local on-premises tenant).** |
| Integration session using the existing test login | **Measured:** an API record modification raised the database event, enqueued a job, and executed with `origin=Api`, background client type and `sameUser=true`. Web did the same with `origin=Web`. | This proves session type and identity only. The test login has broad permissions and proves no restricted licence limit. |
| Genuine Entra application | **Code:** Azure AD Application Api BaseApp includes D365 FULL ACCESS; it grants the four enqueue tables. **Documentation:** Microsoft explicitly permits scheduled tasks from an S2S integration session. | **Runtime: NOT_RUN (genuine Entra application entitlement is not available on the local username-authenticated tenant).** No app registration or sign-in identity was created. |
| Background execution as a restricted user | **NOT_RUN:** lowered test permissions apply to the foreground test session and do not establish the background session's permissions. | Actual Web/API task identity was measured using the existing login, not a restricted sign-in identity. |

All 15 restrictive tests passed in **1033 and 1039**: 30 passed, 0 failed, 0 skipped. Assertions do not compare English error text. The exploratory run and its unexpected results remain in the transcript; they are not presented as passing tests.

Microsoft states: “When you use S2S authentication, you can now use the integration session to create scheduled tasks.” [S2S authentication](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/administration/automation-apis-using-s2s-authentication).

See also [licensing and service-plan entitlements](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/deployment/licensing), [entitlements and permission sets](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/devenv-entitlements-and-permissionsets-overview), and [Change Log session restart guidance](https://learn.microsoft.com/en-us/dynamics365/business-central/across-log-changes). Code facts above were checked against the downloaded BC **29** Base Application, not claimed as a BC 28 runtime measurement.

## Plan statements that need correction or qualification

1. §8 / catalogue Record events: a newly watched table does not immediately affect an already-open session. Add reconnect/restart guidance and make the activation boundary visible.
2. §8: a line with a nonmatching filter still incurs callback/filter cost. Other-table lines must preserve the cheap early exit. Posting timings are not evidence of a fixed overhead percentage.
3. Catalogue §10: old stored values are available specifically during the database Modify callback, including preceding uncommitted changes in the same transaction. Later after-events cannot reuse that assumption.
4. §§13–14: every user cannot necessarily enqueue “without a permission set of ours.” The app caller's Permissions property alone did not bridge the Error Message rights. Use a deliberately assigned permission set where needed; otherwise telemetry/no job/no interruption remains the supported outcome.
5. §4: transactional rollback is supported only if enqueue and its payload remain inside the transaction. A new commit would invalidate the result.
6. Catalogue Document Sent: the pre-send hook carries a **selection** and the original profile. Enumerate all selected documents before the electronic choice is cleared.
7. §2: unknown enum fallback alone does not implement “the app is missing and does not run.” Check ordinal membership explicitly; `CheckMatch=true` is intentionally harmless, and IsSyncAllowed=false still leaves Async.

## Not verified at runtime

- **Team Member entitlement.** If an authentic Team Member run refuses despite the code conclusion, preserve the safe non-start path and document that Async is unavailable for that licence; never bypass the entitlement.
- **Genuine Entra application.** If an assigned application cannot schedule despite the documented capability, retain synchronous-only operation where allowed, otherwise no start with telemetry. Do not substitute a different execution identity.
- **Restricted background execution.** If its steps fail under the user's real effective permissions, the job queue records the failure; do not grant background-only elevation or change the user.
- **BC 28 runtime and clean posting instrumentation.** The mandated local runtime is BC 29, and installed Microsoft test instrumentation watches Sales Line. Recheck those platform-specific boundaries during implementation/release validation; adjust activation guidance and the performance budget if different.

The first three gaps are explicitly permitted by the binding ruling and do not block #434. No licence class, user licence, application registration, EULA, provider credential or licence counter was changed.

## Verification and cleanup

- An extra compile of the unchanged repository projects found existing product warnings; see [the full diagnostic list](baseline-diagnostics.md). Those warnings have not been accepted or suppressed; formal handoff is pending that verification ruling.
- Throwaway primary app and provider compile with alc: **0 errors, 0 warnings**. The complete research permission suite passes in both languages as stated above.
- API and UI triggered actual database callbacks and background executions; both ran as the existing test login (`sameUser=true`). The API tool was the Origo MCP server.
- No product message type was touched: message-type MCP tests **n/a**. Screenshots **n/a (research/documentation only; no product page/action change)**. The disposable Web console was exercised, not proposed as product UI.
- Sales posting fixtures were rolled back with commits suppressed. The Send probe used CommitBehavior Ignore only for fixture containment, followed by an intentional rollback; its counts establish hook ordering, not provider delivery or transaction-boundary equivalence.
- Own queued entries and their logs were removed. Both throwaway apps were uninstalled with **deleteExtensionData** and unpublished from **w129-15**. No IS tenant deployment was needed; no gate-package lock was acquired.
- Published tenant apps: primary `723db9a8-3ab1-4c51-b6df-ff3d637b4335`, provider `7bb0fad8-3182-41ee-989f-fad6a74f4335`. Both are absent after cleanup. No product objects were added or removed.
