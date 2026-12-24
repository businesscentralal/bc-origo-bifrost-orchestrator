# Playbook events

A line on the page **Bifrost Playbook Events** starts a playbook when an event happens. Apps report events through Foundation (`Bifrost Events ori.Raise`) with a value in `Bifrost Event Type ori`.

## Setting up
- A line has an event, a playbook, an optional table filter, parameters, Run (in the background or at once) and a delay in seconds (0 by default).
- The line is checked when it is turned on: the app of the event is installed, the playbook exists, the filter and parameters are valid. A changed line is turned off.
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

## Standard Business Central events

All run in the background. `data` holds the values below besides `tableName`, `systemId` and `primaryKey`; an empty number, or no ledger entry, is null. The filter works on the main record.

| Event | Main record | Values |
|---|---|---|
| Sales Invoice / Sales Credit Memo Posted | the posted document | `orderNo` or `returnOrderNo`, `customerNo`, `customerLedgerEntryNo` |
| Sales Shipment / Sales Return Receipt Posted | the posted document | `orderNo` or `returnOrderNo`, `customerNo` |
| Purchase Invoice, Credit Memo, Receipt, Return Shipment Posted | the posted document | `orderNo` or `returnOrderNo`, `vendorNo` |
| Sales Document Released / Reopened | Sales Header | `customerNo` |
| Purchase Document Released / Reopened | Purchase Header | `vendorNo` |
| Approval Requested / Approved / Rejected | Approval Entry | `document` (`tableId`, `documentType`, `no`, `systemId`), `approver`, `sender`, `amount`, `currencyCode`; Approved: `pendingApprovals`, `isFinal`; Rejected: `comment` |

`customerNo` is the sell-to customer and `vendorNo` the buy-from vendor.

**Posted documents**
- One event per posted document, so a posting that ships and invoices gives two. A preview gives none, and a rollback leaves nothing.
- Raised from `OnAfterFinalizePostingOnBeforeCommit` in Sales-Post and Purch.-Post, inside the posting transaction. The `OnAfterPost...` events are not used: they come after the commit.
- With suppressed commit the events are in the caller's transaction. A batch gives events for the documents that were posted.
- Prepayment invoices and credit memos, and the shipment or receipt made on the other side of a drop shipment, give no event.

**Released and reopened**
- A release that posting makes itself gives no event, including the linked drop shipment order. A release made before posting is a normal release: a document queued for background posting (Post via Job Queue, batch posting) gives Released, and stays released if the job fails.
- Exception: when a drop shipment posting has to move the posting date of the linked order, Business Central reopens and releases that order, and both events are raised.
- A release that ends in Pending Prepayment gives no event. The order gives one when it is released later.

**Approvals**
- Requested: once for each approval entry, when it becomes Open. Delegation keeps it Open and gives none.
- Approved: once for each entry that changes to Approved. Entries the workflow closes by itself give none. The sender's own entry is reported after the other entries exist.
- `isFinal` means that no entry was waiting at the moment of the event. A workflow can approve the remaining entries itself, and then no event has `isFinal` true: a playbook that needs the released document uses the Released event.
- Rejected: once, for the entry the approver rejected. `comment` is that approver's newest comment, or null.

## Permissions
- `BIFROST EventAdm ori` sets up events.
- `BIFROST EventUse ori` is optional. It gives the rights Business Central needs to queue a background job. A user without them causes events that start nothing; the user is not stopped.
- The rights that queueing needs are checked before anything is written, including the right to execute `Job Queue - Enqueue` and what runs when it changes the entry. The check uses a temporary entry, so nothing is saved and no task is made; code from other apps that leaves temporary entries alone is not covered. A missing right gives the telemetry reason `the user may not start background jobs`.
- The user who causes an event needs no right to the playbook or to other Orchestrator tables.
- Neither gives rights to what a playbook does.
