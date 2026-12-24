# Playbook events

A line on the page **Bifrost Playbook Events** starts a playbook when an event happens. Apps report events through Foundation (`Bifrost Events ori.Raise`) with a value in `Bifrost Event Type ori`.

## Setting up
- A line has an event, a playbook, an optional table filter, parameters, Run (in the background or at once) and a delay in seconds (0 by default).
- The line is checked when it is turned on: the app of the event is installed, the playbook exists, the filter and parameters are valid. A changed line is turned off.
- The filter is checked with the values passed at the moment of the event. Calculated fields cannot be used.
- Parameters have a type (text, number, true/false or from the event). `order.no` makes a nested name. From the event: `@data.tableName`, `@data.systemId`, `@data.primaryKey` or a value the event declares. A reference with no value gives null. Do not enter secrets.
- *Send Only the Parameters* makes the parameters the whole request, for a playbook with its own request format.

## Document Sent
- Set *Electronic Document* on a Document Sending Profile to **Bifröst Playbook**. BC's own electronic sending is off for that profile; its printer, e-mail and disk choices still work.
- On a line with the event *Document Sent*, the **Setup** action chooses the document (sales quote, order confirmation, posted sales invoice, credit memo or shipment, purchase order) and the sending profile. A line without both, or with a deleted profile, cannot be turned on. A change turns the line off.
- A profile with this choice and no line that could run is refused when used: before posting in Post and Send, before sending in Send, and by the send message types with `PreconditionFailed`. A profile edited in the sending dialog gets the code *Custom* and is refused.
- Every document gives one event, after BC has sent the other channels. If no line starts for a document (another document type, or a filter that does not match), a notification names it.
- One notification per send gathers the results of the runs at once. A failed run leaves the document as it is, and it can be sent again. API send responses report only the hand-over.
- The request data holds `documentType` (`SalesQuote`, `SalesOrder`, `SalesInvoice`, `SalesCreditMemo`, `SalesShipment`, `PurchaseOrder`), `documentNo`, `sendingProfile` and `customerNo` or `vendorNo`.

## What happens
- **An event never stops a posting.** A fault in filter, match, request, parameters, playbook or permissions is written to telemetry and the other lines go on. The one exception is a database error while the job queue entry or the stored request is being written: those writes are in the caller's transaction, and Business Central cannot roll back only a part of it.
- A rollback leaves no job queue entry and no stored request.
- At once is used only when the event allows it and no change is waiting to be saved; otherwise the run is queued. Failed runs at once are shown in a notification; without a user interface the error text of the run goes to telemetry (dimension `error` of event ORI-ORC-EVT1).
- A background run is made as the user who caused the event. A **restarted** job runs as the user who restarts it, with that user's permissions; the request is the same and keeps the name of the user who caused the event.
- A failed run leaves the job queue entry in status Error. Deleting the entry deletes the request.
- A playbook is not started again from its own chain, and a chain is at most 5 long.
- At 1000 events in an hour a line is turned off. The count is read without locks, so the limit is approximate.
- All lines are off after a company or environment copy, and a line or request from another company or environment does not run.

## Permissions
- `BIFROST EventAdm ori` sets up events.
- `BIFROST EventUse ori` is optional. It gives the rights Business Central needs to queue a background job. A user without them causes events that start nothing; the user is not stopped.
- The rights that queueing needs are checked before anything is written, including the right to execute `Job Queue - Enqueue` and what runs when it changes the entry. The check uses a temporary entry, so nothing is saved and no task is made; code from other apps that leaves temporary entries alone is not covered. A missing right gives the telemetry reason `the user may not start background jobs`.
- The user who causes an event needs no right to the playbook or to other Orchestrator tables.
- Neither gives rights to what a playbook does.
