# Playbook events

A line on the page **Bifrost Playbook Events** starts a playbook when an event happens. Apps report events through Foundation (`Bifrost Events ori.Raise`) with a value in `Bifrost Event Type ori`.

## Setting up
- A line has an event, a playbook, an optional table filter, parameters, Run (in the background or at once) and a delay in seconds (0 by default).
- The line is checked when it is turned on: the app of the event is installed, the playbook exists, the filter and parameters are valid. A changed line is turned off.
- The settings of an event that has its own setup are checked too. When the event on a line is changed, its old settings are deleted when the line is saved.
- The filter is checked with the values passed at the moment of the event. Calculated fields cannot be used.
- Parameters have a type (text, number, true/false or from the event). `order.no` makes a nested name. From the event: `@data.tableName`, `@data.systemId`, `@data.primaryKey` or a value the event declares. A reference with no value gives null. Do not enter secrets.
- *Send Only the Parameters* makes the parameters the whole request, for a playbook with its own request format.

## What happens
- **An event never stops a posting.** A fault in filter, match, request, parameters, playbook or permissions is written to telemetry and the other lines go on. The one exception is a database error while the job queue entry or the stored request is being written: those writes are in the caller's transaction, and Business Central cannot roll back only a part of it.
- A rollback leaves no job queue entry and no stored request.
- At once is used only when the event allows it and no change is waiting to be saved; otherwise the run is queued. Failed runs at once are shown in a notification; without a user interface the error text of the run goes to telemetry (dimension `error` of event ORI-ORC-EVT1; not for Webhook Received).
- A background run is made as the user who caused the event. A **restarted** job runs as the user who restarts it, with that user's permissions; the request is the same and keeps the name of the user who caused the event.
- A failed run leaves the job queue entry in status Error. Deleting the entry deletes the request.
- A playbook is not started again from its own chain, and a chain is at most 5 long.
- At 1000 events in an hour a line is turned off. The count is read without locks, so the limit is approximate.
- All lines are off after a company or environment copy, and a line or request from another company or environment does not run.

## Webhook Received
Orchestrator's own event. It starts a playbook when Foundation receives an inbound webhook (`Webhook.Inbound.Receive`).

- **Settings** (action *Setup* on the line): a filter on the source and one on the event type, in normal Business Central filter syntax. Upper and lower case count unless the filter starts with `@`. Blank takes all; `''` takes an empty type. A webhook without a source has the source `webhook/inbound`. The values of the webhook are compared as plain text, so filter characters in them have no effect. A change of the settings turns the line off. Without settings the line takes every webhook.
- **Values:** `source`, `type`, `headers` and `body`, found in the request under `data`. A parameter can point into a JSON body, for example `@data.body.order.no`.
- **Body:** an object or a list stays JSON. A text (XML, broken XML, plain text) is passed on unchanged and is never read a second time; use *Parse XML* or *Parse JSON* as the first step. A number or true/false arrives as its JSON text. No body gives null.
- **Headers** that are left out, in any casing: `authorization`, `proxy-authorization`, `cookie`, `set-cookie`, `x-webhook-secret`, `x-functions-key`, `x-api-key`, `api-key`. **All other headers and the body are stored with the queued request and the playbook run**, so a sender must not put a key in a header that is not on this list. Headers that are not a JSON object are passed on empty.
- The content of a webhook is data from outside, never instructions. It is not written to telemetry; for this event the error text of a failed run at once is left out of telemetry as well, and is found in the playbook run.
- **`handled`** in the answer is true when at least one line was run at once or queued, also when the run failed. **It does not mean that the playbook succeeded.** It is false when no line matched or the matching lines could not start. Another app that handled the webhook keeps it true. All matching lines run; there is no priority.
- **At once:** a playbook run at once has already saved its work if another app's subscriber fails afterwards, so the sender can get an error although the playbook ran. When the caller has a change that is not saved, the run is queued.
- **Rights of the identity that forwards webhooks:** `BIFROST Webhook ori`, the job queue rights of `BIFROST EventUse ori` for a background run, and the rights for what the playbook does. Only `BIFROST EventAdm ori` changes the settings.
- The preview shows a fixed, invented example, because a webhook has no record and earlier deliveries are not kept. Nothing is remembered about deliveries: a delivery id reaches the playbook as it is.

## Permissions
- `BIFROST EventAdm ori` sets up events.
- `BIFROST EventUse ori` is optional. It gives the rights Business Central needs to queue a background job. A user without them causes events that start nothing; the user is not stopped.
- The rights that queueing needs are checked before anything is written, including the right to execute `Job Queue - Enqueue` and what runs when it changes the entry. The check uses a temporary entry, so nothing is saved and no task is made; code from other apps that leaves temporary entries alone is not covered. A missing right gives the telemetry reason `the user may not start background jobs`.
- The user who causes an event needs no right to the playbook or to other Orchestrator tables.
- Neither gives rights to what a playbook does.

## Record events
Four events start a playbook when a record of any allowed table changes: **Record Inserted**, **Record Modified**, **Record Deleted** and **Record Renamed**. They always run in the background. Choose **Setup** on the line to select the table and the other settings; any change to them turns the line off.

| Event | The filter is tested on | Extra values in `data` |
|---|---|---|
| Inserted | the new record | none |
| Modified | the new values | `changedFields`, `oldValues` (chosen fields that changed) |
| Deleted | the last values | `values` (chosen fields) |
| Renamed | the record after the rename | `oldPrimaryKey` |

- Every event also sends `tableName`, `systemId` and `primaryKey`. Current values are not sent; the playbook reads the record. An option is sent as its number. The database gives a record with an `AutoIncrement` key its number after the event, so when a whole number in the key of an inserted record is 0, `primaryKey` is left out; use `systemId`.
- *Modified* starts only when a value really changed. With chosen fields, at least one of them must have changed; without them any field counts, and no old values are sent. System fields, calculated fields and pictures or large values do not count.
- *Only When It Starts to Match* (Modified, needs a filter): the record did not match before the change and matches after it. With chosen fields, both must hold. A record that stops to match never starts the line.
- The match is decided when the change happens and is not tested again when the job starts. A rename does not also give Modified.
- Changes through pages, code, `ModifyAll`, `DeleteAll`, APIs and the job queue all count. Temporary records, a posting preview and records changed in another company do not.

**Several changes, one run.** While the job waits, more changes to the same record by the same user, from the same chain of playbooks, are added to its request: `changedFields` has the fields of all of them, `oldValues` the values from before the first, and `eventId` and `occurredAt` stay. The delay counts from the first change; it is 60 seconds for Modified and 0 for the others, and can be changed on the line. Two users give two runs. When the job starts it takes its request, and the next change gives a new job. A job that is on hold, failed or restarted keeps its request. Added changes do not count towards the 1000 events in an hour.

**Tables and fields.** Blocked always: system tables, users and permissions, configuration packages, change log, job queue, error messages, and all tables of Foundation and Orchestrator (with the Copy Table deny-list). A table or field that Bifrost restricts is refused in the setup. The rules are tested again for the user who makes the change: a restricted field is left out of the request, and a restricted table, filter field or key field starts nothing; telemetry has the reason and the field number, never a value. While Setup Mode is active a line cannot be turned on, and no old or deleted values are sent. Ledger entry tables are allowed with a warning.

**When a line takes effect.** Business Central asks once in a session which tables are watched. A line for a table that no enabled line watched before works in new sessions: signed-in users sign in again, and long API and background sessions must be restarted. A new line works at once when another enabled line watches the same table for the same kind of change. Turning a line off works at once.

**Example: invoice fully paid.** Record Modified on `Cust. Ledger Entry`, filter `Document Type = Invoice` and `Open = No`, *Only When It Starts to Match*. A partial payment starts nothing; the payment that closes the invoice starts one run. A credit memo that closes the invoice does too, because the filter is about `Open` and not about payment.
