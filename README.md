# Bifrost Orchestrator

**App name:** Bifrost Orchestrator (display form *Bifröst stjórnandi*)  
**Publisher:** Origo — **Version:** 28.0.0.0 — **Target:** Cloud (BC 28, runtime 17.0)  
**App ID:** `7da3f512-5c19-47cd-bbe4-4c2bc713f1db` — **Test app ID:** `194ecd04-5688-4af6-94bc-732c714251fc`  
**Object ID range:** 10035535–10035634 (tests 96400–96499) — **Namespace:** `Origo.Bifrost.Orchestrator`  
**Environments:** Business Central online (SaaS) and the COSMO Alpaca development containers `bc28-is` (CRONUS IS) and `bc28-w1` (CRONUS International Ltd.)

---

## Overview

Bifrost Orchestrator is the scheduling and automation module of the Bifröst platform. It does two
things.

**It runs a scheduler.** A single management Job Queue Entry fires every five minutes and walks the
`Scheduled Entry ori` table: each row is a Job Queue Entry the orchestrator watches. Rows are
created, re-enqueued and restarted according to a retry policy, weekday/time windows or a recurring
template, and a failure can raise a notification by email or Telegram.

**It runs playbooks.** A playbook is a declarative, reusable sequence of Bifröst message types. Steps
pass data to each other through a shared JSON workspace with `@path` references, iterate over arrays
returned by an earlier step, page through large result sets, and branch on conditions. The step
executor isolates every dispatch in its own `Codeunit.Run` scope, so a message type that commits or
fails cannot take the surrounding run down with it.

Everything the app does is also a message type on Foundation's queue API route
(`origo/bifrost/v1.0`), so an external system or an AI agent drives a playbook exactly the way a
scheduled Job Queue Entry does. It is the successor of *Origo Cloud Events Orchestrator*.

---

## Functional Flow

1. **Set the app up.** An administrator opens **Bifrost Orchestrator Setup** (`Scheduler Setup ori`),
   runs the setup wizard, enables *Allow HttpClient Requests* for the extension and starts the
   management job queue. **Bifröst Setup** raises the notification while either is missing — setup
   notifications live there for the whole Bifröst family, never on an app's own setup page.
2. **Register what should be watched.** A Job Queue Entry becomes a scheduled entry either from the
   *Job Queue Entries* page (action *Add to Bifrost Orchestrator*) or through
   `Orchestrator.Entry.Register`. The row carries the schedule, the retry policy and the
   notification settings.
3. **The scheduler works the list.** `Scheduler Handler ori` runs every five minutes. For every
   non-blocked entry it either creates and enqueues the next Job Queue Entry, restarts a failed one,
   or leaves it alone because the retry policy says so. Successful runs reset the error counter.
4. **Failures are reported.** The entry's `Notif. Type ori` selects a `Notification ori`
   implementation — none, email, or Telegram — and the restart notification goes out through it.
5. **Author a playbook.** `Playbooks ori` / `Playbook Card ori` define the header, the steps
   (`Playbook Step ori`) and their conditions (`Playbook Condition ori`). Each step names one
   Bifröst message type and a JSON request template.
6. **Run it.** A playbook runs immediately (`Orchestrator.Playbook.Run`), once through the job queue
   after a delay (`Orchestrator.Playbook.Enqueue`), or on a schedule
   (`Orchestrator.Playbook.Schedule`, which creates a scheduled entry from a recurring template).
7. **Read the result.** Every run writes a `Playbook Instance ori` header and one
   `Playbook Step Log ori` row per dispatch — request, response, duration and workspace snapshot —
   readable from the **Playbook Execution Log** or as the message-type response.

---

## Move a playbook between companies

On **Bifrost Playbooks**, choose **Related > Export Playbook** to download a JSON file,
then **Import Playbook** in the destination company and confirm. The file includes the playbook,
steps, conditions and Transform mappings. Existing rows with matching keys are updated; rows
absent from the file are kept.

Import Playbook uses your Business Central permissions and field validation. It works with the
default **Blocked** ChangeLog Write Guard without adding Change Log coverage. It does not change
the guard setup. Export, generic table imports and writes through Bifröst message types retain
their existing guards.

---

## Keep a playbook's saved rows attached

Save a step before adding its conditions or field transforms. Writers, including `Data.Records.Set`,
receive `PreconditionFailed` with a next step when the selected step does not exist.
`Data.Records.Set` targets one table per call; separate calls do not form one transaction.
For an atomic header/step/condition/transform change, use one playbook import. Import processes the
header, then steps, then conditions and field transforms, regardless of the order of tables in the
file. Any failing row rolls back the whole playbook import.

Changing a step number moves its saved rows and updates references in the same playbook. **Verify**
reports any legacy saved rows without a step, and **Remove orphaned rows** removes them after
confirmation. The upgrade removes those legacy rows once per company and logs their counts.
Adding a step that still has legacy saved rows shows **Attach them** and **Delete them**; deleting
from that notification affects only the rows it described. Execution history is preserved.

## Benefits

- **One place to watch the job queue.** Restart policy, failure counter, weekday windows and
  notifications live on the scheduled entry instead of being spread over ad-hoc Job Queue Entries.
- **Automation without AL code.** A playbook chains existing message types with data flow,
  iteration, paging and branching, so a new routine is a data change, not a deployment.
- **A failing step cannot break the run.** `Msg Executor ori` dispatches inside `Codeunit.Run`, so a
  message type that commits or errors is isolated and the playbook decides what happens next.
- **Every run is auditable.** Instance and step logs keep the request sent, the response received
  and the workspace at that point, under retention policies registered on install.
- **Same contract for people and machines.** The message types serve the BC client, the Bifröst
  MCP server and any external caller, and each one documents itself at runtime.
- **No secrets in this app.** The Telegram bot token and the OAuth client credentials live in the
  Foundation secret store; pages only show *Set* or *Not set*.
- **Bilingual and AppSource-ready.** Every caption ships in en-US and is-IS; every object carries the
  registered ` ori` affix.
- **Safe succession.** On first install per company the app takes its data over from the published
  *Origo Cloud Events Orchestrator* app.

---

## Logic Flow

**Scheduling**

```
Job Queue Entry (management, fixed id, every 5 min)
        │  runs
        ▼
"Scheduler Handler ori".OnRun
        │  ScheduleJobs — loops "Scheduled Entry ori" where not Blocked
        ▼
   for each entry ──► JobQueueEntryFound?
        │                 │
        │  no ────────────┘──► ScheduleNextJobQueueEntry
        │                        ("Schedule Calc ori" computes the next run)
        │
        └─ yes ──► ShouldSkipRestartByPolicy?  ("Retry Policy ori")
                     │  no  ──► RestartJobQueueEntryWithCounter
                     │            ├─ directly, or
                     │            └─ via "Scheduler API Client ori" (OAuth 2.0 client credentials)
                     │          ──► Interface "Notification ori"
                     │                ├─ "None Notification ori"
                     │                ├─ "Email Notification ori"  ──► "Email Send ori"
                     │                └─ "Telegram Notif. ori"     ──► "Telegram Send ori"
                     └─ yes ──► telemetry only
```

**Playbooks**

```
caller ─► Bifröst Foundation (Queue → Task → Data)
             │
             ▼
        Message Type ori  (extended by "MsgType.EnumExt ori")
             │  binds to
             ▼
        "<Area> <Verb> Msg ori" : Msg Interface ori
             │  delegates to "<Area> Msg Handler ori"
             ▼
        "Playbook Runner ori".Run(playbookCode, initialRequest)
             │  Workspace.Reset()  — seeds _sys (dates, company, user) and _who (Help.WhoAmI.Get)
             │  LogMgt.CreateInstance() ──► "Playbook Instance ori"
             ▼
        step loop, while NextStepNo > 0
             ├─ Disabled?                  ──► follow Next Step No. (Success)
             ├─ Start conditions hold?     ──► no: record Cancelled, follow the success branch
             ├─ Paged?                     ──► ExecutePagedBlock (Page Size, Page Through Step No.)
             ├─ Iterate Array Path set?    ──► ExecuteForEachStep, one dispatch per array element
             └─ otherwise                  ──► ExecuteSingleStep
                        │
                        ▼
             "Playbook Step Executor ori".Execute
                        │
                        ▼
             "Msg Executor ori"  (Access = Internal, SingleInstance)
                        │  Codeunit.Run scope; non-text responses base64 in a JSON envelope
                        ▼
             Bifröst Foundation "Dispatcher ori"
                        │
                        ▼
             "Playbook Workspace ori"  (WriteFromResponse, RecordStep, RollUpRun)
             "Playbook Log Mgt ori"    ──► "Playbook Step Log ori"
             │
             └─ Success conditions ──► Next Step No. (Success) / (Failure)
```

Supporting paths:

- **Workspace and references** — `Playbook Workspace ori` is a SingleInstance JSON document
  addressed by dot-notation paths. `Playbook JSON Helper ori` resolves `@path` references inside a
  request template, evaluates conditions and extracts arrays. `_run`, `_steps` and `_tail` hold the
  run report; `_sys` and `_who` are seeded before step 1.
  A step that runs another playbook gets the document of its own run back after the call, whatever the
  outcome (#589); a called run that ends Failed fails the calling run, unless the step is excluded from
  the run status.
- **Conditions** — `Playbook Condition ori` lines are evaluated in disjunctive normal form: all lines
  in a group must hold, and any group holding is enough. `Playbook Cond. Type ori` says whether a
  condition gates the start of a step, decides its success, or only escalates the run to failed.
- **Enqueued runs** — `Playbook ori.EnqueuePlaybook` parks the initial request in `JQ Parameter ori`
  under the new Job Queue Entry id; `Playbook JQ Dispatcher ori` picks it up when the job fires.
- **Reports** — `Report Msg Handler ori` backs the four `Orchestrator.Report.*` types;
  `Report Run Exec ori` runs a processing-only report in its own transaction scope so a report error
  is returned instead of failing the message. Presets live in `Report Request Preset ori`, which
  `Report Data Restriction ori` keeps read-restricted. `Data.Records.Set` can write presets, including request page XML as Base64 and presets for other users, while the calling source is approved in the active setup window. Successful writes return keys only. Business Central permissions and explicit Field Access restrictions still apply.
- **Secrets** — `Secrets ori` is the only place that composes secret codes and calls Foundation's
  `Secret Store ori`. It registers its codes from `App Install ori`, `App Upgrade ori` and the setup
  page's `OnOpenPage`; registration is idempotent.
- **Help** — every message type describes itself through its contract chapters (`Msg Contract ori`,
  shared parts in `Orch B1/B2 Contract Parts ori`). `Help ori` builds the Markdown module overview;
  `Help Get Impl ori` serves it as `Help.Orchestrator.Get` and `Overview Subscriber ori` registers the module in
  Foundation's message-type overview.
- **Lifecycle** — `App Install ori` initialises the setup record, lets subscribers register their job
  queue codeunits and registers the retention policies; `App Takeover ori` copies data over from the
  published Cloud Events Orchestrator app on first install per company.

---

## Setup & Configuration

| Step | Where | What |
| --- | --- | --- |
| 1 | Extension Management (page 2500) | Enable **Allow HttpClient Requests** for Bifrost Orchestrator. Needed by Telegram and by the OAuth restart client. **Bifröst Setup** shows an aggregated notification with a *Start setup wizard* action while it is off. |
| 2 | **Bifröst Setup** → *Apps* → **Bifrost Orchestrator** | Open `Scheduler Setup ori` (page 10035536), where this module is configured. *Navigate* on the same page opens `Playbooks ori` and the playbook execution log; those actions also stay on the setup page. |
| 3 | **Set up Bifrost Orchestrator** (assisted setup) | `Scheduler Setup Wizard ori` walks through HTTP client requests, the management job queue and the scheduling defaults. Also reachable from the *Start setup wizard* action on Bifröst Setup. |
| 4 | *Restart Job Queue* action | Creates and enqueues the management Job Queue Entry — recurring, every 5 minutes, all seven days, running codeunit `Scheduler Handler ori`. A new entry has no starting or ending time and runs around the clock; a restart keeps the hours that are on the entry. The status field on the setup page reports whether it is running. |
| 5 | *Client Credentials* action | One `Client Credentials ori` row per Entra app registration used to restart entries through the API. |
| 6 | *App Secrets* action | The Bifröst secret list, filtered to this app. |

`Scheduler Setup ori` (table 10035536) fields:

| Field | Purpose |
| --- | --- |
| `Job Queue Category Code` | Category the management Job Queue Entry is created under. |
| `Job Queue User ID` | User the management entry runs as (on-premises only). |
| `Log Job Queue Activity` | Whether the handler writes Activity Log entries. |
| `Emit Telemetry` | Whether the handler emits heartbeat telemetry on every pass. |

Secrets are held in the **Bifröst Foundation secret store**, never in this app's own
IsolatedStorage. Codeunit `Secrets ori` composes the codes; all use scope *Company*:

| Code | Value |
| --- | --- |
| `TELEGRAM-BOT-TOKEN` | The Telegram bot token. Set and cleared from the setup page. |
| `CREDENTIAL-<CODE>-CLIENT-ID` | OAuth 2.0 client id of a `Client Credentials ori` record. |
| `CREDENTIAL-<CODE>-CLIENT-SECRET` | OAuth 2.0 client secret of that record. |

`<CODE>` is the record code uppercased. A code too long for `Code[50]` is shortened to its first 16
characters plus a hash suffix, so long codes sharing a prefix stay distinct. Pages never show or
edit a secret — they show **Set** / **Not set** and offer *Set …* / *Clear …* actions.

Telegram notifications additionally need a **Telegram Chat ID** on the recipient's
`User Setup ori` record (Bifröst User Setup), added by this app's table and page extensions.

`Orchestrator.Telegram.Message` refuses missing setup with `PreconditionFailed` and a translated
`nextStep` naming who changes the setting and how to retry. This covers disabled HTTP requests,
a missing bot token, and an empty Telegram Chat ID or absent Bifrost User Setup record.
The error texts are unchanged; a caller who may not read Bifrost User Setup gets `PermissionDenied`. The help errors chapter lists these setup
refusals in English in both call languages. A valid request is refused before any Telegram request.

---

## Example Scenario

Finance wants the nightly *Aged Accounts Receivable* report generated every working morning at
07:00 and the result announced in the controller's Telegram chat.

1. **Author the playbook** `AR-NIGHTLY` on `Playbooks ori`, three steps:

   | Step | Message type | Request template | Notes |
   | --- | --- | --- | --- |
   | 10 | `Orchestrator.Report.List` | `{ "processingOnly": false }` | Finds the report id once during authoring; disabled afterwards. |
   | 20 | `Orchestrator.Report.SaveAs` | `{ "reportId": 120, "format": "PDF" }` | *Result Log Paths* keeps `size` and `fileName` in the workspace. |
   | 30 | `Orchestrator.Telegram.Message` | `{ "message": "AR report ready for @_sys.workDate — @20.fileName (@20.size bytes)" }` | `@` references resolve out of the workspace before dispatch. |

   Step 20's *Next Step No. (Failure)* points at a fourth step that sends a different Telegram text,
   so a failed generation is reported rather than silently skipped.

2. **Schedule it** with `Orchestrator.Playbook.Schedule`:

   ```json
   { "type": "Orchestrator.Playbook.Schedule",
     "data": { "playbookCode": "AR-NIGHTLY", "recurringTemplateCode": "WORKDAYS-0700",
               "notificationType": "Telegram", "retryPolicy": "ThreeTimes" } }
   ```

   The response returns the new `orchestratorEntryId`. `Scheduler Handler ori` picks the row up on
   its next pass and creates the Job Queue Entry from the recurring template — no manual job queue
   work.

3. **Every workday at 07:00** the job fires. `Playbook Runner ori` resets the workspace, seeds
   `_sys` and `_who`, creates a `Playbook Instance ori`, and walks steps 20 and 30. Step 20's
   response is written into the workspace under key `20`; step 30 reads it back through the `@`
   references.

4. **The controller gets the Telegram message.** `Telegram Send ori` posts it with the bot token
   substituted into a secret request URI, so the token never reaches telemetry or an error text.

5. **If something goes wrong** — report id gone, HTTP client requests switched off, Telegram
   unreachable — the failing step is recorded as `Failed` on the instance with the error text and
   the response body, the playbook follows the failure branch, and after three consecutive failures
   the *ThreeTimes* retry policy stops re-enqueuing the entry instead of retrying forever. Nothing
   escapes to the API as an exception: message types answer with `status = Error` and a message.

---

## Objects

112 objects, all inside range 10035535–10035634. Highest id in use: 10035607. Free ids:
10035557–10035558, 10035563–10035565, 10035569, 10035573, 10035575, 10035577–10035578, 10035580 and
10035608–10035634. Every object carries the mandatory ` ori` affix.

### Tables

| ID | Name | Purpose |
| --- | --- | --- |
| 10035535 | `Scheduled Entry ori` | Stores the orchestrator configuration for each monitored Job Queue Entry. |
| 10035536 | `Scheduler Setup ori` | Singleton setup table for the Job Queue Orchestrator configuration. |
| 10035537 | `Recurring Template ori` | Reusable recurring schedule templates for scheduled entries. |
| 10035538 | `Client Credentials ori` | Names the OAuth 2.0 client credential pairs used by scheduled entries; the values live in the Foundation secret store. |
| 10035539 | `Playbook ori` | Playbook definition header — a named, reusable sequence of message-type calls. |
| 10035540 | `Playbook Step ori` | A single step within a playbook: one message type, its request template, iteration and branching. |
| 10035542 | `Playbook Instance ori` | Runtime execution log for one playbook run. |
| 10035543 | `Playbook Step Log ori` | Per-step, per-iteration execution detail within a playbook instance. |
| 10035544 | `JQ Parameter ori` | Parks the initial request of an enqueued playbook under its Job Queue Entry id until the job fires. |
| 10035590 | `Report Request Preset ori` | Saved report request page XML per report and user (`Access = Internal`). |
| 10035599 | `Playbook Condition ori` | One condition line for a playbook step, evaluated in disjunctive normal form. |

### Table extensions

| ID | Name | Extends | Purpose |
| --- | --- | --- | --- |
| 10035535 | `JobQueueEntry.TableExt ori` | Job Queue Entry | Adds the Bifrost Orchestrator scheduling flag to the Job Queue Entry table. |
| 10035584 | `User Setup Ext ori` | `User Setup ori` (Foundation) | Adds the Telegram Chat ID field used to address Telegram notifications. |

### Pages

| ID | Name | Purpose |
| --- | --- | --- |
| 10035535 | `Sched. Entry Subform ori` | List part page displaying scheduled entries as a subform. |
| 10035536 | `Scheduler Setup ori` | The module's own setup page — where it is configured. |
| 10035537 | `Scheduled Entry API ori` | **Deprecated (Obsolete Pending, removal: #332).** API page exposing scheduled entries for external integrations. |
| 10035538 | `Entries API ori` | **Deprecated (Obsolete Pending, removal: #332).** API page exposing Job Queue Entries with an action to add entries to the orchestrator. |
| 10035539 | `Scheduler Status ori` | **Deprecated (Obsolete Pending, removal: #332).** API page exposing the orchestrator status and restart actions. |
| 10035540 | `Log Entry ori` | **Deprecated (Obsolete Pending, removal: #332).** API page exposing Job Queue Log Entries for external integrations. |
| 10035541 | `Categories ori` | **Deprecated (Obsolete Pending, removal: #332).** API page exposing Job Queue Categories for external integrations. |
| 10035542 | `Recurring Templates ori` | List page for browsing and selecting recurring templates. |
| 10035543 | `Recurring Template ori` | Card page for viewing and editing a recurring template. |
| 10035544 | `Scheduled Entry Card ori` | Card page for a single scheduled entry. |
| 10035545 | `Credentials Card ori` | Card page for one Client Credentials record; the id and secret are only reported as set or not set. |
| 10035546 | `Credentials List ori` | List page for Client Credentials records, with a Secrets status column. |
| 10035548 | `Playbook Card ori` | Card page for a playbook: header fields, steps and schedule. |
| 10035549 | `Playbook Instance Card ori` | Card page for a single playbook execution instance, with step log detail. |
| 10035550 | `Playbook Instances ori` | List page for playbook execution instances (the execution log). FactBoxes show the confirmation and the prepared files of a selected run that waits for confirmation. |
| 10035111 | `Playbook Confirm Details ori` | FactBox with the title, the text and the expiry of the confirmation the selected run waits for. |
| 10035551 | `Playbooks ori` | List page for playbook definitions. |
| 10035552 | `Playbook Step Logs Sub. ori` | Subpage showing step-level execution log within an instance. |
| 10035553 | `Playbook Steps Subpage ori` | Subpage for inline editing of playbook step definitions. |
| 10035554 | `Playbook Step Template FB ori` | Factbox for editing the JSON request template of the selected step. |
| 10035555 | `Playbook Step Log Dtl. FB ori` | Factbox showing the request sent and response received for the selected step log entry. |
| 10035556 | `Playbook Template Editor ori` | Full-page editor for a step's JSON request template, hosting the Bifröst text editor control add-in. |
| 10035583 | `Playbook Last Run FB ori` | Factbox showing status and figures of the playbook's last execution. |
| 10035584 | `Schedule Playbook ori` | Request page wizard for scheduling a playbook as a scheduled entry. |
| 10035589 | `Scheduler Setup Wizard ori` | Assisted setup: HTTP client requests, management job queue, scheduling defaults. |
| 10035591 | `Report Preset Card ori` | Card for a saved report request page preset. |
| 10035602 | `Playbook Cond. Subpage ori` | Conditions for every step in a playbook, in one grid. |

### Page extensions

| ID | Name | Extends | Purpose |
| --- | --- | --- | --- |
| 10035535 | `JobQueueEntryCard.PageExt ori` | Job Queue Entry Card | Adds the orchestrator scheduling actions to the Job Queue Entry Card. |
| 10035536 | `JobQueueEntries.PageExt ori` | Job Queue Entries | Adds the orchestrator scheduling actions to the Job Queue Entries list. |
| 10035537 | `Setup JQ ori` | `Setup ori` (Foundation) | Adds the *Apps* action pointing at `Scheduler Setup ori`, and Navigate actions opening `Playbooks ori` and `Playbook Instances ori`. |
| 10035584 | `User Setup Ext ori` | `User Setup Editor ori` (Foundation) | Shows the Telegram Chat ID field on the Bifröst User Setup editor. |

### Enums

| ID | Name | Purpose |
| --- | --- | --- |
| 10035535 | `Notif. Type ori` | Notification type — `None`, `EMail`, `Telegram`; implements `Notification ori`. |
| 10035536 | `Retry Policy ori` | Whether and how many times a failed Job Queue Entry is automatically restarted. |
| 10035538 | `Playbook Cond. Operator ori` | Operators used when evaluating a condition against a JSON value. |
| 10035539 | `Playbook Inst. Status ori` | Status of a playbook execution instance. |
| 10035600 | `Playbook Cond. Type ori` | What a playbook condition governs — `Start`, `Success` or `Error`. |
| 10035601 | `Playbook Step Type ori` | Whether a false Success condition means the step failed (`Action`) or is simply the answer to a question (`Check`). |

### Enum extensions

| ID | Name | Extends | Purpose |
| --- | --- | --- | --- |
| 10035535 | `EmailScenario.EnumExt ori` | Email Scenario | Adds the orchestrator email scenario. |
| 10035536 | `MsgType.EnumExt ori` | `Message Type ori` (Foundation) | The 20 message types this app publishes. Captions are `Locked = true` — they are the public wire contract. |
| 10035605 | `RequestLogType.EnumExt ori` | `Request Log Type ori` (Foundation) | Adds the playbook request-log type so playbook steps are classified separately from the Foundation log types. |

### Interface

| Name | Purpose |
| --- | --- |
| `Notification ori` | Abstraction over one notification channel: heartbeat, restart and execution-completed notifications. |

### Codeunits

| ID | Name | Purpose |
| --- | --- | --- |
| 10035535 | `Scheduler Handler ori` | Main handler: processes and reschedules the scheduled entries on every management job queue pass. |
| 10035536 | `Scheduler Mgt ori` | Management: schedules and cancels the management Job Queue Entry, reports status, runs an entry once. |
| 10035537 | `App Install ori` | Fresh install: data take-over, setup record, job queue registration, retention policies. |
| 10035538 | `App Upgrade ori` | Data upgrades for the extension. |
| 10035539 | `Scheduler Events ori` | Event subscribers for Job Queue Entry lifecycle events. |
| 10035540 | `None Notification ori` | No-op `Notification ori` implementation used when notifications are disabled. |
| 10035541 | `Email Notification ori` | Email `Notification ori` implementation. |
| 10035542 | `Scheduler Manual Evt ori` | Manual event subscribers for Job Queue Entry deletion prompts. |
| 10035543 | `Email Send ori` | Sends an email item using the orchestrator email scenario. |
| 10035544 | `Schedule Calc ori` | Calculates the next run date/time from a date formula or from weekday and minute settings. |
| 10035545 | `Scheduler API Client ori` | HTTP client that calls the orchestrator API as an Entra application using the OAuth 2.0 client credentials flow. |
| 10035546 | `Playbook JSON Helper ori` | Stateless JSON utilities: `@path` reference resolution, condition evaluation, array extraction, dot-notation paths. |
| 10035547 | `Playbook Runner ori` | Reads a playbook, executes steps in sequence, handles iteration, paging, branching and logging. |
| 10035548 | `Playbook JQ Dispatcher ori` | Job Queue entry point for playbook execution. |
| 10035549 | `Playbook Log Mgt ori` | CRUD helpers for playbook instance and step log records. |
| 10035550 | `SE Msg Handler ori` | Shared handler behind the `Orchestrator.Entry.*` message types. |
| 10035551 | `Status Msg Handler ori` | Shared handler behind the `Orchestrator.Status.*` message types. |
| 10035552 | `Playbook Msg Handler ori` | Shared handler behind the `Orchestrator.Playbook.*` message types. |
| 10035555 | `SE Run Msg ori` | `Orchestrator.Entry.Run` |
| 10035556 | `SE Restart Msg ori` | `Orchestrator.Entry.Restart` |
| 10035559 | `Status Get Msg ori` | `Orchestrator.Status.Get` |
| 10035560 | `Status Restart Msg ori` | `Orchestrator.Status.Restart` |
| 10035561 | `Status RestartIf Msg ori` | `Orchestrator.Status.RestartIfNeeded` |
| 10035562 | `Playbook Run Msg ori` | `Orchestrator.Playbook.Run` |
| 10035566 | `Entry Msg Handler ori` | Shared handler behind the `Orchestrator.JobQueueEntry.*` message types. |
| 10035567 | `Entry Restart Msg ori` | `Orchestrator.JobQueueEntry.Restart` |
| 10035568 | `Entry RestartIf Msg ori` | `Orchestrator.JobQueueEntry.RestartIfNeeded` |
| 10035570 | `Help Get Impl ori` | `Help.Orchestrator.Get` — the module directory. |
| 10035571 | `Overview Subscriber ori` | Registers the module in Foundation's message-type overview. |
| 10035572 | `Playbook Step Executor ori` | Executes one step through `Msg Executor ori` and writes its step log entry. |
| 10035574 | `Playbook Schedule Msg ori` | `Orchestrator.Playbook.Schedule` |
| 10035576 | `Help ori` | Builds the Markdown module overview returned by `Help.Orchestrator.Get`. |
| 10035579 | `SE Register Msg ori` | `Orchestrator.Entry.Register` |
| 10035581 | `SE Schedule Msg ori` | `Orchestrator.Entry.Schedule` |
| 10035582 | `Email Send Msg ori` | `Orchestrator.Email.Send` |
| 10035583 | `Playbook Workspace ori` | SingleInstance JSON workspace steps read from and write to, addressed by dot-notation paths. |
| 10035584 | `Playbook Enqueue Msg ori` | `Orchestrator.Playbook.Enqueue` |
| 10035585 | `WhoAmI Subscriber ori` | Adds the caller's Telegram chat id to the `Help.WhoAmI.Get` response so playbooks can address it as `@_who.telegramChatId`. |
| 10035586 | `Telegram Send ori` | Posts one HTML message to the Telegram sendMessage endpoint; the bot token goes in as a secret request URI. |
| 10035587 | `Telegram Notif. ori` | Telegram `Notification ori` implementation. |
| 10035588 | `Telegram Msg ori` | `Orchestrator.Telegram.Message` |
| 10035589 | `Scheduler Wizard Reg. ori` | Registers the setup wizard as an assisted setup. |
| 10035590 | `Report Data Restriction ori` | Keeps report preset reads restricted; opens preset writes for an approved source in setup mode. Run state, logs and mapping system fields remain closed. |
| 10035592 | `Report Msg Handler ori` | Shared handler behind the `Orchestrator.Report.*` message types. |
| 10035593 | `Report List Msg ori` | `Orchestrator.Report.List` |
| 10035594 | `Report Get Msg ori` | `Orchestrator.Report.Get` |
| 10035595 | `Report SaveAs Msg ori` | `Orchestrator.Report.SaveAs` |
| 10035596 | `Workspace Preview Msg ori` | `Orchestrator.Workspace.Preview` |
| 10035597 | `Report Run Msg ori` | `Orchestrator.Report.Run` |
| 10035598 | `Report Run Exec ori` | Runs a processing-only report in its own transaction scope so the caller can catch the error. |
| 10035603 | `Msg Executor ori` | The only path from playbook code to Foundation's `Dispatcher ori`; wraps every dispatch in a `Codeunit.Run` scope. |
| 10035604 | `App Takeover ori` | One-time data take-over from the published *Origo Cloud Events Orchestrator* app. |
| 10035606 | `Secrets ori` | Single access point for every secret this app keeps in the Foundation secret store. |
| 10035607 | `Orchestrator Registration ori` | Registers the app in Foundation's `App Registry ori` so Bifröst Setup can name it in the aggregated setup notifications. |
| 10035615 | `Playbook Verify Msg ori` | `Orchestrator.Playbook.Verify` |
| 10035616 | `Playbook Verify ori` | Reads a playbook and returns localized findings (errors, warnings and information that never blocks), for example a per-item forEach write that no `Skip If Step Failed` gates. `Orchestrator.Playbook.Run` and the schedule refuse a playbook that does not verify. |
| 10035617 | `Playbook Verify Step ori` | The step-level checks of Verify: message type, Success condition, Next Step edges, forEach source, per-item gate. |
| 10035618 | `Playbook Verify Template ori` | The template-level checks of Verify: JSON, `@` references, language model `roleCode`, field references. |
| 10035619 | `Playbook Verify Lookup ori` | The lookups behind Verify: whether a record exists (through Data.Records.Get) and the field names of a table. |

### Permission sets

| ID | Name | Purpose |
| --- | --- | --- |
| 10035535 | `BIFROST Orchestr ori` | Full scheduling and playbook role, including inspection, confirmation and rejection of the starter's own prepared runs. Copy mapping, events, Table Data and answering other users' runs have separate sets. |
| 10035536 | `BIFROST OrchSet ori` | Setup role: scheduler setup, client credentials, recurring templates and the setup wizard. |
| 10035537 | `BIFROST OrchMgt ori` | Operations role: monitor, run and restart scheduled entries; read-only on setup and credentials. |
| 10035109 | `BIFROST EmailSnd ori` | Send an e-mail draft that another user created; no other set includes it. |
| 10035538 | `BIFROST PlaybAdm ori` | Playbook administration: every playbook page, full CRUD on playbook data, and execute on every codeunit that runs or dispatches a playbook. |
| 10035539 | `BIFROST PlaybVw ori` | Playbook viewer: the same playbook pages except the run-only Schedule wizard, read-only on playbook data, no execute on any playbook codeunit. |
| 10035541 | `BIFROST CopyAuth ori` | Author copy mappings, field rules, value maps and routes; no access to run history. |
| 10035542 | `BIFROST CopyExec ori` | Run copy mappings and read private run history; source and target data rights are given separately. |
| 10035499 | `BIFROST EventAdm ori` | Set up playbook events; read-only on playbooks, steps and runs. |
| 10035500 | `BIFROST EventUse ori` | Optional rights Business Central needs to queue a background run; no Orchestrator object rights. |
| 10035106 | `BIFROST PlaybRej ori` | View runs and reject another user's prepared run on the run pages; no right to confirm it. |
| 10035107 | `BIFROST PlaybCnf ori` | View runs, confirm or reject another user's prepared run and change its prepared lines on the run pages; no rights to the data the steps use. |
| 10035108 | `BIFROST PlaybLog ori` | View runs and read the stored requests and answers of every run. |
| 10035540 | `BIFROST TblRead ori` | View table data and export JSON and Excel; no edit, delete or import. |

---

## Dependencies

| App | ID | Purpose |
| --- | --- | --- |
| Bifrost Foundation | `7505e808-6e52-4b96-a328-82573391297a` | Origo 28.0.20.0 or later — the Bifröst overview page, `Serializer ori` inherent Execute (core#1675) and the message-type kernel (`Message Type ori`, `Msg Interface ori`, `Message Argument ori`, `Dispatcher ori`, `Secret Store ori`, `User Setup ori`, the Queue → Task → Data API route). |

This is the only AL dependency. Bifrost Orchestrator does **not** depend on Bifrost Bragi (chat,
language models, MCP Tool Server).

The test app additionally depends on Bifrost Orchestrator itself and on Microsoft's
Tests-TestLibraries, Library Assert, Test Runner, Any and Library Variable Storage.

At runtime the base application's own Job Queue permissions are needed for scheduling, and outgoing
HTTP calls must be allowed for the Telegram and OAuth paths.

---

## Permissions

These permission sets ship with the app. **Each one has to be combined with a Bifröst
Foundation permission set** (`BIFROST Full ori` or `BIFROST Read ori`): the message loop, the request
log, `User Setup ori` and the secret store live in Foundation, and job queue scheduling additionally
needs the base application's own Job Queue permissions.

| Permission set | Role | Grants |
| --- | --- | --- |
| `BIFROST Orchestr ori` | Full | Scheduling and playbooks, including the starter's own confirmations; copy mapping, events, Table Data and answering other users' runs have separate sets |
| `BIFROST OrchSet ori` | Setup | Scheduler setup, client credentials, recurring templates and the setup wizard |
| `BIFROST OrchMgt ori` | Operations | Monitor, run and restart scheduled entries; read-only on setup and credentials |
| `BIFROST EmailSnd ori` | Send others' drafts | Send an e-mail draft that another user created (`Orchestrator.Email.Send`); no other set includes it |
| `BIFROST PlaybAdm ori` | Playbook admin | All playbook pages (list, card, instances, subpages, FactBoxes, template editor, the Schedule wizard); full CRUD on playbook, step, condition, instance, step log and `JQ Parameter ori`/`Report Request Preset ori`; execute on `Playbook Runner ori`, `Playbook Step Executor ori`, `Msg Executor ori`, `Playbook JQ Dispatcher ori` and `Playbook Log Mgt ori` |
| `BIFROST PlaybLog ori` | Read all run content | `BIFROST PlaybVw ori` plus the right to read the stored requests and answers of every run |
| `BIFROST PlaybVw ori` | Playbook viewer | The same playbook pages as PlaybAdm **except** the Schedule wizard (a run-only entry point); read-only on the same tables; **no codeunit execute permission at all** — viewing works entirely through the table Read grants, so nothing that runs or writes a playbook is reachable through this role |
| `BIFROST CopyAuth ori` | Copy mapping author | Create and change copy mappings, field rules, value maps and routes; no access to the run history. Included in `BIFROST PlaybAdm ori` and `BIFROST OrchMgt ori` |
| `BIFROST CopyExec ori` | Copy mapping execution | Run copy mappings and read the private run history; rights to the source and target data are given separately |
| `BIFROST EventAdm ori` | Event admin | Set up playbook events, including record and webhook events; read-only on playbooks, steps and runs |
| `BIFROST EventUse ori` | Event causer (optional) | Optional: the Job Queue and error message table rights that Business Central needs to queue a background run; no right to Orchestrator objects. Not needed by a user who has these rights from another set. An event caused by a user without the rights starts no background run, and the user is not stopped |
| `BIFROST PlaybRej ori` | Reject others' runs | `BIFROST PlaybVw ori` plus the right to reject another user's prepared run on the run pages; no right to confirm it |
| `BIFROST PlaybCnf ori` | Confirm others' runs | `BIFROST PlaybVw ori` plus the right to confirm or reject another user's prepared run and to change its prepared lines on the run pages; the rest of the run uses the rights of the user who confirms, and the set gives no rights to the data of the steps |
| `BIFROST TblRead ori` | Table Data reader | Open **Table Data Management**, view table data and export it as JSON and Excel; no edit, delete or import |

The permission-set object names have a hard 20-character ceiling because `Role ID` is `Code[20]` —
that is why the setup role is `BIFROST OrchSet ori` and not `BIFROST OrchSetup ori`.

### Who can send an e-mail draft

`Orchestrator.Email.Send` sends an Email Outbox draft for the user who created it, for users who are assigned
`BIFROST EmailSnd ori` and for SUPER. Everyone else is refused and the draft stays unchanged. The set itself
must be assigned, to the user or to a security group of the user: a set of your own that includes it does not
count. An assignment for one company counts in that company only. A person who confirms a playbook run that
sends an e-mail needs `BIFROST EmailSnd ori` when another user created the draft.

### Who can read the stored requests and answers

The stored content of a run — the request, answer, iterated element and workspace snapshot of each step, and the
run's start request — is read by the user who started the run (run card, downloads, and
`Orchestrator.Playbook.GetRun` with include `stepLog`) and, for every run, by users with `BIFROST PlaybLog ori`.
No other set includes it; SUPER has it. `Data.Records.Get` and the other record tools leave the fields out for
everyone without it. Status, step number, message type, duration, error text, outcome and confirmation notes stay
visible to viewers.

The content stays in `Playbook Step Log ori` and `Playbook Instance ori`, which viewers can read in the database
sense: code of **another installed app** that runs as a viewer can still read it.

### Playbook admin vs. viewer — design notes

`BIFROST PlaybAdm ori` and `BIFROST PlaybVw ori` originally granted only `tabledata` and were not
usable roles — every playbook page and codeunit was unreachable through either set. Both now carry
the full page/codeunit grants described above; see the XML doc comments on the two permission set
objects (`app/src/BIFROSTPlaybAdm.PermissionSet.al`, `app/src/BIFROSTPlaybVw.PermissionSet.al`) for
the complete reasoning, including:

- Why `Schedule Playbook ori` is the only playbook page withheld from the viewer role (it is a
  run-only wizard with no "view" use, and Business Central checks page permission whenever a page
  is opened, so withholding it concretely blocks scheduling for a viewer).
- Why the viewer role gets **no** codeunit grant, not even `Playbook Log Mgt ori` — that codeunit
  only exposes write procedures and elevates its own permission to `RIMD` on the instance/step log
  tables, so granting it would let a "view" role write log data through the codeunit's own
  elevated permission.
- A documented, **not yet fixed** residual risk: the "Run Now" action on `Playbook Card ori` calls
  `Playbook Runner ori` through a plain procedure call rather than `Codeunit.Run`/`PAGE.Run`, so
  Business Central's codeunit execute-permission gate — which only fires on those two call shapes —
  does not stop a viewer who has page access to `Playbook Card ori` from triggering it in practice,
  even without codeunit execute permission on `Playbook Runner ori`. A real UI-level fix (hiding or
  disabling Run Now / Schedule for non-admins, or an explicit permission check inside the action)
  is out of scope for this fix.
- **No automated test** exists in this repository for "a PlaybVw-only user cannot run or schedule a
  playbook." Verify manually until such a test is added.

---

## Known issues

- **`Orchestrator.Entry.Register`** fails when it is called over the message-type API for a Job Queue
  Entry that is not yet a scheduled entry. `Scheduled Entry ori.InsertFromJobQueueEntry` opens a card
  page unconditionally for new entries, and Business Central's Data Services layer rejects that as a
  client callback. The defect is pre-existing — the identical code is in the predecessor app — and is
  **not** fixed in this release. Workaround: register the entry from the *Job Queue Entries* page
  (action *Add to Bifrost Orchestrator*), then use `Orchestrator.Entry.Schedule` /
  `Orchestrator.Entry.Run` over the API. Full analysis and the suggested fix are in
  `test/reports/Bifrost_Orchestrator_MessageType_TestReport_2026-09-05.md`.

---

## Repository layout

| Folder | Content |
| --- | --- |
| `app/` | The AppSource app (`Bifrost Orchestrator`) |
| `app/src/JobQueue/` | Scheduled entries, scheduler setup and wizard, recurring templates, notifications, secrets, Job Queue extension objects, API pages |
| `app/src/Playbook/` | Playbook, step and condition tables, runner, step executor, workspace, message executor and JSON helper |
| `app/src/Log/` | Playbook instance and step log tables, log management |
| `app/src/Pages/` | Playbook, instance and template editor pages |
| `app/src/MessageTypes/` | Message type enum extension, implementations and their contracts, shared handlers, contract parts and the overview codeunit `Help ori` |
| `app/src/Install/` | `App Takeover ori` — data take-over from the published legacy app |
| `app/assets/playbooks/` | Sample playbook step templates (`CARD-CHARGE-DAILY`, `CARD-CHARGE-MONTH`, `CARD-CHARGE-RELEASE`, `CONFIRM-FILES`, `CUST-KT-SYNC`, `FILE-IMPORT`, `FOLDER-IMPORT`, `LEGACY-TAKEOVER`, `ODBC-IMPORT`, `PLATE-QUESTION`) |
| `test/` | Test app (`Bifrost Orchestrator - Tests`, range 96400–96499) |
| `test/reports/` | End-to-end message-type test reports (internal, not published) |
| `.AL-Go/`, `.github/` | AL-Go for GitHub / COSMO Alpaca pipeline configuration |

---

## Development

- Open `al.code-workspace` in VS Code.
- Development containers: COSMO Alpaca `bc28-is` (CRONUS IS) and `bc28-w1` (CRONUS International
  Ltd.), both defined in `app/.vscode/launch.json` — git-ignored and the authority for the instance
  ids. Publish and run the unit tests on **both**; select the target with
  `-LaunchConfiguration 'launch: bc28-w1'`.
- Compile locally with `alc.exe` plus CodeCop, UICop and AppSourceCop. Symbols live in
  `app/.alpackages`; test symbols in `test/.alpackages`, including the Bifrost Foundation `.app`.
  Zero errors and zero warnings is the bar.

  ```
  alc.exe /project:app /packagecachepath:app/.alpackages /out:app/output/orchestrator.app ^
          /analyzer:<CodeCop.dll> /analyzer:<UICop.dll> /analyzer:<AppSourceCop.dll>
  ```

- Publish and run tests without VS Code (pwsh 7, credential from the user-level env vars
  `BC28IS_USER` / `BC28IS_PASSWORD`, never from files):
  `bc-origo-bifrost-core/tools/Publish-BifrostApp.ps1 -AppFile <.app>` and
  `bc-origo-bifrost-core/tools/Run-BifrostTests.ps1`.
- `AppSourceCop.json` sets the mandatory affix to `ori` and the supported countries. Command-line
  `alc` does not raise AS0011 (mandatory affix); AL-Go CI is the gate, so check the ` ori` suffix
  yourself before pushing.
- `app.json` suppresses **AS0081** only — the advisory that `internalsVisibleTo` exposes internal
  objects, which is required so the test app can reach them. No other warning is suppressed.
- Standards: [Origo BC Development Standards](https://github.com/OrigoSoftwareSolutions/bc-dev-standards).
  Project rules are in `.claude/CLAUDE.md`; agent context is in [AGENTS.md](AGENTS.md).
- Every object carries the mandatory ` ori` suffix; the brand name is carried by the namespace, the
  app name and the captions, never by an object-name prefix.

---

## Documentation

All public documentation lives in the [businesscentralal/bifrost](https://github.com/businesscentralal/bifrost)
site repository and is published at <https://businesscentralal.github.io/bifrost>. There are no
`docs/` or `Help/` folders in this repository — an approved deviation from Origo PR gateway check 8.

| What | Where |
| --- | --- |
| Product documentation (overview, message types, AppSource listing) | <https://businesscentralal.github.io/bifrost/en-us/nornir/> |
| In-product help (context-sensitive help pages, en-US and is-IS) | <https://businesscentralal.github.io/bifrost/en-us/help/nornir/> |
| Building on Bifröst (extensibility guide) | <https://businesscentralal.github.io/bifrost/en-us/extensibility/> |
| Release notes | [CHANGELOG.md](CHANGELOG.md) |

The `nornir` path segment is the current site slug, not the app name. Do not change the slugs before
the folders in the site repository are renamed — the published help pages would 404.

Message-type contracts are also served by the app itself at runtime: `Help.Orchestrator.Get` returns
the module directory, and every message type answers its contract chapters through
`get_message_type_help` / `Help.Implementation.Get`.

### Context-Sensitive Help

`app.json` declares `contextSensitiveHelpUrl` =
`https://businesscentralal.github.io/bifrost/{0}/help/nornir/` and `supportedLocales`
`["en-US", "is-IS"]`, so every help page must exist in both locales on the site.

| Slug | Page that uses it |
| --- | --- |
| `nornir-setup` | `Scheduler Setup ori` |
| `scheduler-setup-wizard` | `Scheduler Setup Wizard ori` |
| `scheduled-entry-card` | `Scheduled Entry Card ori` |
| `job-queue-entries` | `JobQueueEntries.PageExt ori` |
| `job-queue-entry-card` | `JobQueueEntryCard.PageExt ori` |
| `recurring-templates` | `Recurring Templates ori` |
| `recurring-template` | `Recurring Template ori` |
| `credentials-list` | `Credentials List ori` |
| `credentials-card` | `Credentials Card ori` |
| `playbooks` | `Playbooks ori` |
| `playbook-card` | `Playbook Card ori` |
| `playbook-instances` | `Playbook Instances ori`, `Playbook Confirm Details ori` |
| `playbook-instance-card` | `Playbook Instance Card ori` |
| `schedule-playbook` | `Schedule Playbook ori` |
| `report-preset-card` | `Report Preset Card ori` |

---

© 2026 Origo ehf.

<!-- AUTO-UPDATE-START -->
# COSMO Alpaca AL-Go AppSource App Template

[![Use this template](https://github.com/microsoft/AL-Go/assets/10775043/ca1ecc85-2fd3-4ab5-a866-bd2e7e80259d)](https://github.com/new?template_name=Alpaca-AppSource-Template&template_owner=cosmoconsult)

This template repository can be used for managing AppSource Apps for Business Central.

It is a customized version of the [AL-Go-AppSource](https://github.com/microsoft/AL-Go-AppSource) template and is designed to be used with [COSMO Alpaca](https://cosmoconsult.com/cosmo-alpaca).

> [!NOTE]
> If you created this repository using the GitHub web UI (for example by clicking **Use this template** on GitHub.com) instead of creating it from the COSMO Alpaca VS Code extension, you must initialize it using the [COSMO Alpaca VS Code extension](https://marketplace.visualstudio.com/items?itemName=cosmoconsult.cosmo-alpaca). To do this, simply right-click on the repository in VS Code and select _Initialize_.

Please go to https://aka.ms/AL-Go and [COSMO Docs](https://docs.cosmoconsult.com/en-us/cloud-service/alpaca) to learn more.
<!-- AUTO-UPDATE-END -->

## Explicit report parameters and layouts

`Orchestrator.Report.Run` (processing-only) and `Orchestrator.Report.SaveAs`
(output reports) accept an optional `parameters` object. It overlays named options
in a base request-page XML. A nonempty caller `requestPageXml` is the base; otherwise
`Report Parameters ori.OnGetRequestPageTemplate` lets extensions register a
headless template for their reports. A built-in template covers Standard Statement
(report 1316). Templates must contain `ReportParameters` with the matching `id`,
`Options/Field` elements with unique `name` attributes, and any required `DataItems`.
No interactive request page or saved connection-user settings supply this base.

Values must be non-null scalars. Names must exist in the selected base (or be one
of the report 1316 aliases below); unknown names fail with
`Unknown request page parameter {name} on report {reportId}.`
Without a base or registered template, the error asks for `requestPageXml`.
XML values are escaped and data-item views and unspecified options are preserved.
Caller XML wins over templates, even when it omits a requested option.
Calls without `parameters` retain the existing raw XML / saved-preset behavior.

For report 1316 the aliases are `StartDate` and `EndDate` (ISO dates), `DateChoice`
(`Due Date` or `Posting Date`), `PrintAging` (boolean), `AgingBandPeriodLength`
(an invariant date formula such as `<30D>`), `PrintAllHavingBalance` (boolean),
and `StatementStyle` (`Balance` or `Open Item`). Serialized XML field names (report global variables, not UI control names)
also work when present in the base; supplying both an alias and its control name
is rejected. Dates must be supplied for a real statement; the report validates them.
`PrintEntriesNotDue` has no request control in BC 28.5 report 1316 and is rejected.
It is not an alias for the unrelated `ShowOverdueEntries` option.

```json
{
  "reportId": 1316,
  "format": "PDF",
  "tableView": "WHERE(No.=CONST(YOUR-CUSTOMER))",
  "parameters": {
    "StartDate": "2026-01-01",
    "EndDate": "2026-12-31",
    "DateChoice": "Due Date",
    "PrintAging": true,
    "AgingBandPeriodLength": "<30D>",
    "PrintAllHavingBalance": true,
    "StatementStyle": "Balance"
  }
}
```

Use `Orchestrator.ReportLayout.List` / `.Get` to discover/export layouts. SaveAs
accepts `layoutName` and `appId` for a per-run selection; session selection and
stored defaults are preserved, including on rendering failure. Existing
`ReportLayout.Set` imports a user layout. Persistent `ReportLayout.SetDefault`
and `setAsDefault` are non-goals for #5 because no supported public platform API
is available; revisit only when Microsoft exposes one.

## Data copy (Copy Tables Mapping)

Data Exchange failures in `Orchestrator.CopyMapping.Preview` (trial), `.Run` and
`Orchestrator.CopyRun.Get` include `sourceColumn: {columnNo, name}`, an exact `count`,
and up to 20 distinct ascending `sampleLines`. For example, three bad lines return
`sampleLines: [4, 9, 250]` and `count: 3`, without cell values. Only the first failing
rule of each line is reported. Stored line numbers exclude a flat-file definition's
header lines; query entries use their stored 1-based row positions. Table-source
issues retain their existing aggregate shape.

A port of the Tools for Power Users data copy (#262). In the Web Client, **Bifröst > Tools > Tools**
(or **Bifrost Playbooks > Related > Tools**) opens **Copy Tables Mapping**. Each row maps a source table to a
destination table; the list is an indented parent/child tree with root and parent rows in bold, sorted by
presentation order (**Recalculate** rebuilds the tree).

- **Source Table Filter** opens the filter dialog; the filter is stored as request-page parameters, and
  **Show Filter as View** shows it as a table view.
- Setting the source and destination table creates one **Copy Field Rule** for each matching, policy-allowed
  source field. Unmatched or refused fields are omitted. **Field Mapping** opens **Copy Fields Mapping**:
  enter the destination field first, then a source field or a source-less **Constant**, **GenerateGuid** or
  another transform. Set arguments, value maps, BC transformation rules and processing sequence there.
  **Clear Destination Mapping** deletes the selected rule. **BCRule** with **Swap Amount Sign** turns 100 into -100
  and back, including Decimal fields. The page and Data.Records share the same rules and owner checks.
- **Data Template** applies a configuration template (Copy Table Templates) when a record is inserted.
- **Copy Table Data** copies typed values natively inside Business Central. Choose primary-key, named-field or
  internal key-map matching and an explicit conflict mode: insert only, insert or modify, modify only, or skip existing.
  A new record receives its template and ordered field rules. Existing rows are written only when mapped values change.
- The header's validation default and each rule's Yes/No override control field validation. Insert and modify triggers
  run only when their header options are enabled. These choices also work outside Setup Mode.
- Execution checks the mapping's last-saving user, Business Central data permissions and Foundation table/field policy
  before copying and at every batch boundary. **Blocked** and configuration Version changes stop a running copy after
  its last committed batch. **Blocked**, **Description** and **Last Copy Time** do not change Version, so a run in batches
  that **Blocked** stopped can be resumed when the mapping is open again. After any other change it cannot be resumed. The execution role **BIFROST CopyExec ori**
  grants private history access and execution; users must obtain source/target data permissions separately.
- New mappings are **Atomic** by default: a full trial checks every row, then one transaction writes every batch and
  completion. A failed trial writes nothing; a trigger or Validate failure in the write pass rolls back every target row.
  Trial itself does not execute triggers or validation. Atomic runs have no resume checkpoint. Data Exchange is always atomic.
- **Atomic Max Rows** on Orchestrator Setup bounds the filtered source count before any write, including queued runs.
  Preview returns `atomic`, `atomicMaxRows` and `onErrorIgnored`. Run and Enqueue accept a per-run `atomic` boolean;
  stored SkipRow is ignored for atomic runs and an explicit `onError:SkipRow` is refused.
- For a table source, `atomic:false` retains per-batch commits, SkipRow and resume after the last committed checkpoint.
  Existing table mappings retain that behaviour after upgrade. Batches use source SystemId ordering internally.
  Public history contains only aggregate counts, stable issue codes and field numbers; row values and source/target
  SystemIds are never public results.
- Simulation counts candidate outcomes and does not compare values. Trial also assigns converted values into temporary
  records and counts an existing row without a changed value as skipped. Both modes avoid
  durable writes, validation and insert/modify triggers. KeyMap supports generated keys and ParentKey child rules.
- **Copy Method** remains an extensible enum and interface (`Copy Table Data Transfer ori`); **Internal** is the native
  engine. Existing integration events remain available.
- Job Queue codeunit **Copy Table Job Queue ori** (10035591) copies its owned mapping, or all non-manual mappings
  last saved by the caller, parents before children. A job running under another caller is refused.

Release gate for #283: do not release until parent decision D10 is answered and the platform-telemetry finding Z9
has been recorded. Message-type integration is delivered separately in #285.

### Author mappings with Data.Records

`Data.Records.Set` writes the Copy Table Mapping, Copy Field Rule, Copy Value Map and Copy Value Map Entry
configuration tables; `Data.Records.Get` reads their definitions. See `Help.Orchestrator.Get` for the bilingual
six-step recipe and eight-rule card-token example. Authoring never sends source-row values or executes a copy.

Only the user in a header's `SystemModifiedBy` may change it or its children. The list and card show that user's
mappings, while `Data.Records.Get` may list other users' configuration. The author role is **BIFROST CopyAuth ori**,
included in Playbook Admin; the caller also needs read permission on the source and write permission on the target.
Foundation table and field restrictions apply even in Setup Mode. Secret fields follow Foundation read restrictions.

Headers start at Version 1. Completed configuration changes invalidate earlier versions; unchanged writes and
presentation maintenance do not. Set **Blocked** to stop using a definition; there is no Bifröst delete path.
Nonblank codes must be unique; released blank-code mappings remain addressable by ID. Validation and insert/modify
trigger options belong to each mapping. **Copy Fields Mapping** edits the same destination-keyed rules as
`Data.Records.Set`. Upgrades convert legacy lines once without changing header Version or ownership;
existing rule sets are retained. Duplicate destinations keep the last legacy source field, while destination 0
and orphan lines are omitted. Legacy rows remain stored in their Pending table but are ignored by the copy.
The native engine reads these rules on every entry point. A mapping without rules is refused with `NoFieldRules`
before any target write. **AutoIncrement** and **ParentKey** use the private key map for generated parent/child keys.

## Copy plans

Open **Copy Plans**, create a plan, choose source and destination tables, and add field mappings.
Map every destination primary-key field: these keys identify rows to insert or update. Source
SystemIds are not copied. Mark a mapping **Skip** to exclude it. A source table view limits the
selected rows; page size is 1–500 (default 50).

Choose **Generate Playbook**, then **Open Playbook** to inspect, verify, run or schedule it using
the existing playbook actions. Generation uses the plan code for its first playbook and refuses
an unrelated playbook with that code. Later generation replaces only the steps of the playbook
recorded in **Generated Playbook Code**. Edit the plan rather than its generated steps if those
edits must survive regeneration.

To copy related tables in order, assign child plans to a parent and set their sequence numbers.
Generate from the root: each parent runs before its children, and siblings follow sequence order.
Each plan keeps its own source view and mappings; parent/child ordering does not infer foreign keys.
Foundation permissions, table restrictions and write-once rules still apply at execution, with
refusals visible in the execution log. Copy plans add no base-table permissions.


### Transform copy fields

Choose an operation on a Copy Plan field: **Copy** preserves its JSON value, **Constant** uses
Argument 1 as literal text, **Negate** swaps an amount's sign, and **Replace Text** replaces
Argument 1 with Argument 2 (case-sensitive). Negate uses a dot as the decimal separator in text,
regardless of the session language, and leaves nonnumeric text unchanged.

When a mapping uses an operation other than Copy, generation inserts a local Transform step
between the paged Get and Set. All mappings in the plan produce the destination `primaryKey`
and `fields` envelope. The Set step consumes the transformed array. Each page finishes its
Transform and Set before the next page is read. Foundation remains responsible for all destination
validation, permissions and write restrictions.

### Author a Transform step

Set **Step Kind** to **Transform**, leave **Message Type** empty, and enter rows in **Transform
Fields**. Target Path is a dot-separated property path in a new output object; targets must not
overlap. Source Path reads the input object (for example `fields.Amount`) or an existing `@workspace`
reference. Constant needs no source. Single steps use the resolved request template as input;
forEach steps use the current row from **Iterate Source Step No.** and **Iterate Array Path**.

To add a value from another table to every row, read that table once and use **Lookup**: Source Path is
the value to find, Argument 1 the list, Argument 2 the property to match and Argument 3 the property to
return. **Filter Text** turns the codes of the rows into one filter for that read. See
[docs/transform-429-lookup-filter.md](docs/transform-429-lookup-filter.md).

Transform steps perform no message dispatch and no business-record writes. A successful forEach
Transform produces a `result` array for later forEach steps and stores it at `<stepNo>.result` in
the workspace. Step logs identify the kind and retain each output row. Missing source paths,
invalid targets, overlapping mappings and unsupported operations fail visibly. **Stop On Item
Error** stops at the first failed item. Existing message steps retain kind Message (ordinal zero).

**Divide** needs a second value (Argument 1) and a precision (Argument 2); Argument 3 is the rounding
direction. **Min**, **Max** and **Absolute** compare numbers and drop the sign. **Calculate Date** moves a
`YYYY-MM-DD` date by a language independent formula such as `-7D` or `CM+10D`, and **Days Between**
counts calendar days. For a percentage, multiply by 100 first and divide last.

**Trim**, **Upper Case**, **Lower Case** and **Substring** (Argument 1 = start from 1, Argument 2 = optional
length) change and cut text, independent of the user's language. **Regex Replace**, **Regex Extract**,
**Regex Is Match** and **Regex Extract All** use the .NET regular expression in Argument 1. The pattern is always a constant, never an
`@` reference, and one matching operation is stopped after 1,000 milliseconds. Regex Extract refuses a row
without a match, unless a later **Default** reads its target. **Regex Extract All** gives every match, or the
joined groups in Argument 2, as a list of objects with the property `value`; no match gives an empty list. See
[docs/transform-465-text-patterns.md](docs/transform-465-text-patterns.md).

**Transform XML** converts XML with an XSLT 1.0 stylesheet into XML, text or HTML. The stylesheet is on the
row (**Edit Stylesheet**, **Import Stylesheet**, **Export Stylesheet**), or Argument 1 points to a staging id, XML
text or base64 from an earlier step. A row that has both is refused. A stylesheet that could run without end is refused before it runs, because it
would stop the whole service. See [docs/transform-555-xslt.md](docs/transform-555-xslt.md).

**Format Number** and **Format Date** write a number or a date as text. Argument 1 is a .NET format
string, such as `0.00` or `dd.MM.yyyy`; it is not a Business Central format such as
`<Day,2>.<Month,2>.<Year4>`. Argument 2 is a .NET culture name, such as `is-IS`, with a lookup, or an
`@` reference to a culture name or a language code (`ISL`). Empty gives neutral text. The user's
language and region never matter, and a date with time is written in UTC. `Help.Orchestrator.Get`
holds tested recipes, and Verify returns a sample of each line in `formatSamples`.

**Verify** checks Transform definitions before Run or Schedule. `Orchestrator.Workspace.Preview`
continues to preview the seeded workspace only: it does not execute either kind of step. Inspect
Transform execution in the run response and the step log. No message type or public request
parameter has been added.

JSON file export/import and the Table Data editor are separate phases of issue #155; they require
a released Foundation version containing public `Serializer ori` and are not included in this phase.

### Playbook runs on the Bifröst page

The **Playbook Runs** part on **Bifröst** shows **Runs to Confirm** and four figures about the playbook runs (#574). Each one opens **Playbook Execution Log** with the runs it counted, newest first.

| Figure | Counts |
| --- | --- |
| **Runs (24 h)** | Runs started in the last 24 hours, every status except Draft. |
| **Failed Runs (24 h)** | Runs started in the last 24 hours with the status Failed. Highlighted when above zero. Rejected and cancelled runs are not failed runs. |
| **Running Now** | Runs with the status Running. |
| **Waiting** | Runs that wait for their next attempt. Runs that wait for confirmation are not included. |

The 24 hours are counted back from the moment the figures were read, on **Started At**: a run that started earlier and failed within the last 24 hours is not counted. The status of a run can change between the count and the click; the list shows the present status. The figures count the runs you may see in the log, including security filters on the run table. The part is shown to users who may open it (**BIFROST PlaybVw ori**, **BIFROST PlaybAdm ori** or **BIFROST Orchestr ori**).

### Tools navigation

On **Bifröst**, **Bifrost Orchestrator Setup** is under **Setup**, after **Bifrost Setup**, and **Bifrost Playbooks** stands directly after **Dashboards**. **Playbook Execution Log** sits next to **Request Log** (and on the **Messages** button of the menu bar). **Table Data** and **Copy Tables Mapping** are in Foundation's **Tools** group, with Company Memory, User Memory, Translations and Integrations (#368). **Table Data Worksheet** is hidden on Bifröst because **Table Data** replaces it; it opens from **Bifrost Playbooks > Related > Tools**, which also has **Table Data**, **Copy Tables Mapping** and **Copy Plans**. **Bifrost Setup > Apps** retains the Orchestrator setup entry. Actions follow the target page permissions: **Table Data** opens **Table Data Management** (10035627), with Show Audit Fields, four date filters and the Permissions FactBox. **BIFROST TblRead ori** grants view and export within the user's table and field permissions; **BIFROST PlaybAdm ori** also grants edit and import. **Table Data Worksheet / Vinnublað töflugagna** keeps the original single-table worksheet (10035569) reachable with Playbook Admin access; Copy Plans is also readable by Playbook View. Both roles include Execute on the Copy Plan table for navigation, with their existing data access unchanged. `Help.Orchestrator.Get` includes this navigation guide in English and Icelandic.

## AL source encoding check

Run `node tools/check-al-encoding.cjs` from the repository root to check all AL files
under `app/` and `test/` for invalid UTF-8 and the corrupted emoji prefixes from #294.
Enable the repository pre-commit hook once per clone with
`git config core.hooksPath .githooks` (requires Node.js). The hook checks the entire
staged AL source, including partially staged files, and rejects corrupt text before
commit. Run its regression tests with `node --test tools/check-al-encoding.test.cjs`.

### Posting with Copy Table

An atomic Table mapping can copy and then delete its source rows. Set **Delete Source After Copy** and leave **Source Read Isolation** at Default (UpdLock for posting), or choose UpdLock explicitly. Run and Preview accept named scalar parameters through field rules whose Value Source is Parameter. Dates use ISO `yyyy-MM-dd`; missing, unused or wrongly typed parameters refuse before that mapping writes, naming the parameter without its value.

For multiple tables, put parent mappings before child mappings in one Commit After Step group. Every copy finishes before source deletion runs in reverse member order and the group commits once. A failure rolls the group back. A Commit in another app subscriber is outside that guarantee: rows written before that commit remain if a later operation fails. Preview reports `wouldDelete` without deleting or holding update locks. Enqueue and Data Exchange sources cannot delete. Native delete permissions and the existing protected-table checks still apply.

### Setup mode and generic writes (#530)

`Data.Records.Set` can change **Notification Recipient** on Scheduled Entry while its calling source is approved in the active setup window. **Job Queue User ID** stays closed on both Scheduled Entry and Scheduler Setup, including with force. Ordinary fields of the seven copy mapping tables remain writable; Version, Version Pending and system fields stay closed. Playbook run state, confirmation files and copy run logs stay closed. Job Queue Entry and Scheduled Task follow Foundation. Without setup mode, after expiry or for an unapproved source, existing refusals and hints apply. Explicit Field Access restrictions and Business Central permissions still apply.
