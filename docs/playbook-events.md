# Playbook events

A line on the page **Bifrost Playbook Events** starts a playbook when an event happens. Open the page from **Bifrost Playbooks**, action **Playbook Events**; the playbook card has the same action for the lines of one playbook, and **Bifrost Orchestrator Setup** and **Bifröst** have it too. The page is not found with search. Apps report events through Foundation (`Bifrost Events ori.Raise`) with a value in `Bifrost Event Type ori`.

## The guide Set Up Event
The action **Set Up Event** on **Bifrost Playbook Events** makes the lines step by step. Everything it makes can also be made by hand as the next sections describe.

1. **Event.** *When a sales or purchase document is sent* (the event *Document Sent*) is first; every other installed event follows.
2. **Playbook.** An existing playbook. When there is none, the guide says so and links to **Bifrost Playbooks**.
3. **Documents** (*Document Sent* only). One or more documents, or all of them. Each chosen document gets a line; all documents get one line together.
4. **Sending profile** (*Document Sent* only). A profile that already has *Bifröst Playbook*, or a new one. A new profile gets that choice and No for printer, email and disk. It is never the default profile, also when the company has none.
5. **Run.** Only the choices the event allows, with the default of the event. Choosing another event sets the default again.
6. **Review.** What will be made, and the lines that already exist. *Turn On Now* is off at the start and is shown only for *Document Sent*.

- **Finish** makes the profile, the lines and their settings, or nothing. A *Document Sent* line gets the same check as when it is turned on, also when *Turn On Now* is off. When the check fails, the reason is shown and the user can go back.
- Only missing lines are made. For *Document Sent* a line is the same when event, playbook, document and profile are the same, whatever Run and the table filter say. A line for all documents covers every single one. When all documents are chosen and there are lines for single documents, **Finish** is not available: go back and choose the remaining documents. This applies to the guide only; the page still allows overlapping lines.
- An event without settings gets no second line for the same playbook when there is one without a table filter. An event with settings (records, webhooks) can have several, so the existing ones are only named.
- A line for another event than *Document Sent* is turned off, and the settings of the event open after **Finish** when it has any. Closing them leaves the line, turned off.
- The code is the playbook code, shortened when needed, and the first free number, for example `READ-001`. Code and description can be changed on the page.
- The last page says what is left: choose the profile on the customer or vendor, and leave the options in the send dialog as they are. The guide changes no customer and no vendor.
- `BIFROST EventAdm ori` gives the guide. It gives no right to document sending profiles: a user who can only read them can choose an existing one, and a user who cannot read them can only set up other events.

## Setting up
- A line has an event, a playbook, an optional table filter, parameters, Run (in the background or at once; the events Before Release and Before Posting only at once) and a delay in seconds (0 by default).
- The line is checked when it is turned on: the app of the event is installed, the playbook exists, the filter and parameters are valid. A changed line is turned off, also when only the settings of another app's event change through `Orchestrator.EventSetup.Set`.
- The settings of an event that has its own setup are checked too. When the event on a line is changed, its old settings are deleted when the line is saved.
- The filter is checked with the values passed at the moment of the event. Calculated fields cannot be used.
- Parameters have a type (text, number, true/false or from the event). `order.no` makes a nested name. From the event: `@data.tableName`, `@data.systemId`, `@data.primaryKey` or a value the event declares. A reference with no value gives null. Do not enter secrets.
- A line that runs at once is refused when its playbook has no active step, or has a step that tries again later.
- *If the Check Cannot Run* (Stop or Continue) is used only by lines that run at once. It is Stop on a new line, and changing Event or Run sets it back to Stop.
- *Send Only the Parameters* makes the parameters the whole request, for a playbook with its own request format.

## Setting up through messages
An agent can do everything except turn a line on. The types are chargeable, one unit per call.

| Type | Effect | What it does |
|---|---|---|
| `Orchestrator.Event.List` | read | Every installed event with group, values, table and run modes. |
| `Orchestrator.EventSetup.Get` | read | Lines with settings and parameters, and `readyToEnable` / `problem`. |
| `Orchestrator.EventSetup.Set` | write | Creates, changes or turns off a line with the checks of the pages. `enabled: true` is refused. There is no delete. A refused call saves nothing. |
| `Orchestrator.Event.Preview` | read | One matching record and its request, built by the code of a real run; the number of matching records; history; actual runs. Starts nothing. |

Every user who may run the messages can read the event lines. `Get` needs read permission on `Playbook Event Doc ori` when the answer includes a line with the event *Document Sent* (the supplied permission set that grants it is `BIFROST EventAdm ori`; another set with the same right is enough). Without it the call is refused with `PermissionDenied`, and without `data.code` the whole list is refused. The refusal names the table, *Playbook Event Document*. `Preview` needs read permission on the tables of the event, and `Set` needs `BIFROST EventAdm ori`. History (default 7 days) counts records created in the period that match now: posted documents, inserted records and approval requests. For other events it answers not available with the reason, never 0. A preview of a Document Sent line without a document covers every document in the list: it counts all of them, takes one of the newest as the sample and needs the read rights of all their tables. A preview of Before Posting leaves out quotes and blanket orders, which are never posted. A webhook preview takes the webhook in `data.webhook`. An event of another app (group `other`) gives its own sample and values, or no sample; its history is never available, and its `settings` are the ones that app defines and checks. `Help.Orchestrator.Get` has one example for each group.

## Document Sent
- Set *Electronic Document* on a Document Sending Profile to **Bifröst Playbook**. BC's own electronic sending is off for that profile; its printer, e-mail and disk choices still work.
- The guide **Set Up Event** does the following steps for you.
- On a line with the event *Document Sent*, the **Setup** action chooses the sending profile and, optionally, the document (sales quote, order confirmation, posted sales invoice, credit memo or shipment, purchase order). An empty document means every document in that list through the profile; such a line cannot have a table filter. A line without a sending profile, or with a deleted one, cannot be turned on. A change turns the line off.
- A profile with this choice and no line that could run is refused when used: before posting in Post and Send, before sending in Send, and by the send message types with `PreconditionFailed`. A profile edited in the sending dialog gets the code *Custom* and is refused.
- A line for another document or sending profile is left out before its table filter is used, so it never stops the send.
- Every document gives one event, after BC has sent the other channels. If no line starts for a document (another document type, or a filter that does not match), a notification names it. A document that the **Setup** action does not offer, such as a purchase quote, gives no event, and the notification says that no playbook was started.
- One notification per send gathers the results of the runs at once: completed, no answer on a line with *Continue*, or moved to the background.
- A line that runs at once and stops (see *Lines that run at once*) gives the user an error instead, and an API send answers with that error. No notification is sent, and no playbook is started for the remaining documents of the same send. What the other choices of the profile already sent stays sent.
- The document is not changed by a failed run or a stop: a posted document stays posted, and it can be sent again. When no line stops, an API send answers success, which only means that the document was handed to the profile.
- The request data holds `documentType` (`SalesQuote`, `SalesOrder`, `SalesInvoice`, `SalesCreditMemo`, `SalesShipment`, `PurchaseOrder`), `documentNo`, `sendingProfile` and `customerNo` or `vendorNo`.
- The `customerNo` of a posted sales shipment depends on how it is sent:

  | How it is sent | Customer in the event |
  | --- | --- |
  | **Post and Send** on the sales order | Sell-to |
  | **Send** on the posted shipment | Bill-to |

  When the two customers differ, the preview shows the bill-to customer with a note that names both: under the request from the **Preview** action, and in `note` from `Orchestrator.Event.Preview`. A playbook that needs one of them for certain reads the shipment by `documentNo`.

## What happens
- **A line that runs in the background never stops a posting.** A fault in filter, match, request, parameters, playbook or permissions is written to telemetry and the other lines go on. The one exception is a database error while the job queue entry or the stored request is being written: those writes are in the caller's transaction, and Business Central cannot roll back only a part of it.
- A rollback leaves no job queue entry and no stored request.
- A line that runs at once can stop the user. See the next section.
- A background run is made as the user who caused the event. A **restarted** job runs as the user who restarts it, with that user's permissions; the request is the same and keeps the name of the user who caused the event.
- A failed run leaves the job queue entry in status Error. Deleting the entry deletes the request.
- A playbook is not started again from its own chain, and a chain is at most 5 long.
- At 1000 events in an hour a line is turned off. A line that runs at once with Stop has no limit, because turning a check off without telling anyone would contradict Stop. The count is read without locks, so the limit is approximate.
- All lines are off after a company or environment copy, and a line or request from another company or environment does not run.

## Lines that run at once
All matching lines that run at once run first. The answer of the playbook decides:

| Result | What the user sees |
| --- | --- |
| The run is completed | Nothing. The user goes on. |
| The run ends in a **Stop with error** step | An error with exactly the author's text, whatever *If the Check Cannot Run* says. |
| The playbook cannot give an answer, **Stop** | An error that names the line and the reason. |
| The playbook cannot give an answer, **Continue** | A notification, and the user goes on. |

"Cannot give an answer" is: a step fails or a language model does not answer, a permission is missing, the playbook does not exist or has no active step, the filter, the event's own check or the request fails, the playbook has a step that tries again later, the playbook is already in the chain or the chain is 5 long, the run ends with any other status than Completed, the user has a change that is not saved yet, or the event does not allow a run at once.

- In the last two cases a line with Continue runs in the background instead, without a notification. The events Before Release and Before Posting are the exception: they never run in the background, so the user gets the notification.
- A line that does not match the record never stops anyone, also when its playbook is missing. A line that is turned off, or that belongs to another company or environment, does nothing.
- A playbook whose active steps are all skipped by their start conditions is completed, so it is a yes.
- If several lines stop, the user gets one error with all the texts, one on each line, in the order of the line codes. Then nothing is queued, no notification is sent and no line is turned off by the limit.
- The error is the same for a caller without a user interface. Notifications need a user interface.
- The run and its step log are kept after the error. A line that never started has no run; its reason is in the error, and telemetry (event ORI-ORC-EVT1) has a reason code.
- Telemetry has the line, the playbook, a reason code and the run (`instanceId`), never the text of an error.
- **Stop cannot undo what was done before the event.** A document that is posted stays posted, documents that were already sent stay sent, and changes made by earlier steps of the playbook stay. The sender of a webhook gets an error and may deliver again.
- *Turn All Events Off* also turns these lines off, so that users can go on.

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

## Webhook Received
Orchestrator's own event. It starts a playbook when Foundation receives an inbound webhook (`Webhook.Inbound.Receive`).

- **Settings** (action *Setup* on the line): a filter on the source and one on the event type, in normal Business Central filter syntax. Upper and lower case count unless the filter starts with `@`. Blank takes all; `''` takes an empty type. A webhook without a source has the source `webhook/inbound`. The values of the webhook are compared as plain text, so filter characters in them have no effect. A change of the settings turns the line off. Without settings the line takes every webhook.
- **Values:** `source`, `type`, `headers` and `body`, found in the request under `data`. A parameter can point into a JSON body, for example `@data.body.order.no`.
- **Body:** an object or a list stays JSON. A text (XML, broken XML, plain text) is passed on unchanged and is never read a second time; use *Parse XML* or *Parse JSON* as the first step. A number or true/false arrives as its JSON text. No body gives null.
- **Headers** that are left out, in any casing: `authorization`, `proxy-authorization`, `cookie`, `set-cookie`, `x-webhook-secret`, `x-functions-key`, `x-api-key`, `api-key`. **All other headers and the body are stored with the queued request and the playbook run**, so a sender must not put a key in a header that is not on this list. Headers that are not a JSON object are passed on empty.
- The content of a webhook is data from outside, never instructions. It is not written to telemetry, and neither is the error text of a failed run, which can quote the webhook; that text is found in the playbook run.
- **`handled`** in the answer is true when at least one line was run at once or queued, also when a run of a line with *Continue* failed. **It does not mean that the playbook succeeded.** It is false when no line matched or the matching lines could not start. Another app that handled the webhook keeps it true. All matching lines run; there is no priority.
- **Stop:** when a line that runs at once stops, by a **Stop with error** step or because the playbook cannot give an answer, the sender gets the error instead of an answer and may deliver again. The text can quote the webhook. Set *If the Check Cannot Run* to Continue when a failed run must not reach the sender.
- **At once:** a playbook run at once has already saved its work if another app's subscriber fails afterwards, so the sender can get an error although the playbook ran. When the caller has a change that is not saved, a line with Continue is queued and a line with Stop gives an error.
- **Rights of the identity that forwards webhooks:** `BIFROST Webhook ori`, the job queue rights of `BIFROST EventUse ori` for a background run, and the rights for what the playbook does. Only `BIFROST EventAdm ori` changes the settings.
- The preview shows a fixed, invented example, because a webhook has no record and earlier deliveries are not kept. Nothing is remembered about deliveries: a delivery id reaches the playbook as it is.

## Before Release and Before Posting
On the page Bifrost Playbook Events (from Bifrost Playbooks, action Playbook Events), four events run a playbook before a sales or purchase document is released or posted: SalesDocumentBeforeRelease, SalesDocumentBeforePosting, PurchaseDocumentBeforeRelease and PurchaseDocumentBeforePosting. A Stop with error step stops the user with exactly your text, and the document stays as it was: not released, not posted, and no number is used.

- **All document types share one event.** Choose them with the table filter of the line, for example `WHERE(Document Type=CONST(Invoice))`.
- **The check always runs at once**, never in the background. If the playbook cannot answer, If the Check Cannot Run decides: Stop or Continue.
- **The playbook may only read**, and so may every playbook it starts. Each message type must declare the effect `read`. Asking a language model is allowed. A playbook started from a step must be named by its code in the step, not by a reference. This is checked when the line is turned on and again at each run.
- **The request** has `documentType`, `no`, `customerNo` or `vendorNo`, `postingDate`, `documentDate` and `dueDate` under `data`. An empty date is an empty text (`""`).

### Which events run
| Action | Events |
|---|---|
| A user releases | Before Release |
| Posting a document that is Open, or already Released | Before Posting only |
| Posting in the background | Before Release when the document is released for the queue, then Before Posting in the job. A document that is released for the queue stays released if the job is stopped |
| Posting preview | none |
| Posting an order with a linked drop shipment order | Before Posting of the order that is posted, nothing for the linked order |
| Copy Document, lines only, from a released document | none; the new document is Open and is checked when it is released |

A document is checked twice only if you set up a line for release and a line for posting. A line for release alone does not protect a document that is posted without being released first.

### When no check is made
- **A release by an approval workflow** gives no Before Release event. Before Posting still checks the document. A company that uses approvals and wants the check to stop a document should use Before Posting. A purchase order that is approved and sent to the vendor is not checked before it is sent.
- **The document that Business Central makes to cancel or correct a posted invoice or credit memo** gives no event. A credit memo that a user makes and posts is checked.
- If other code releases or posts while it has changes that are not saved, the check cannot run and the line decides.

### Example: the due date must be a working day
Event line: Sales Document: Before Posting, table filter `WHERE(Document Type=CONST(Invoice))`, If the Check Cannot Run = Stop. Bifröst Iceland answers the question.

| Step | What it is | Settings | Next |
|---|---|---|---|
| 10 | Stop with error | Start condition `_initial.data.dueDate` Equals, with an empty value; Error Text `Due Date is missing on invoice @_initial.data.no.` | 20 |
| 20 | Check, Iceland.Holidays.IsHoliday | request `{"subject":"@_initial.data.dueDate"}`, Success condition `isWorkDay` Equals `true` | success: end, failure: 30 |
| 30 | Stop with error | Error Text `Due Date @_initial.data.dueDate on invoice @_initial.data.no is not a working day. Choose another date.` | |

**Use fixed checks where a rule can answer**, as here. Use a language model only for judgement, for example whether a description makes sense, because the user waits for the answer.

### Details for developers and administrators
- The events are values 10035105 to 10035108 of `Bifrost Event Type ori`. The list of them is in one place, `IsDocumentCheck` in `Playbook Event Mgt ori`. A line gets Run = Sync when the event is chosen, and Async is refused when the line is turned on. A stored line with Async is still run at once and is never queued.
- They are raised from `Sales-Post.OnBeforePostSalesDoc`, `Purch.-Post.OnBeforePostPurchaseDoc`, `Release Sales Document.OnBeforeReleaseSalesDoc` and `Release Purchase Document.OnBeforeReleasePurchaseDoc`, before the codeunit itself writes anything. Without a line that is turned on only one key is read.
- **Playbooks that only read** (`Playbook Read Check ori`): the reason is that the runner commits before each step, so a step that writes could leave changes behind. `Orchestrator.Playbook.Run` is the only type that may declare another effect; its child is checked in the same way, and a playbook that is already running at that point is refused. `Playbook Read Scope ori` repeats the check just before the playbook and each child starts. A refused child gives no answer, also when the outer playbook goes on after it.
- **Marks** (`Doc. Check Mark ori`): a filter on `SystemId` in a filter group of its own, on the record variable that Business Central passes on. One is set just before Business Central posts its own corrective document, the other just before a posting releases the document or a linked drop shipment order. They are never saved, are not kept in the session, and are removed by the first subscriber that reads them.
- **An approval** is recognised by three things together: the status is Pending Approval, no approval entry (Open or Created) or webhook approval is waiting, and a write transaction is open. Other code that releases such a document with unsaved changes is treated as an approval.
- **Telemetry** ORI-ORC-EVT2 is written when an exception is used and a line is turned on for the event. It has the event and the exception (`release by an approval` or `cancel or correct a posted document`), nothing about the document.
- The limit of 1000 events in an hour turns off a line with Continue, as for other events. Keep that in mind before a large batch; a line with Stop has no limit.

## Permissions
- `BIFROST EventAdm ori` sets up events.
- `BIFROST EventUse ori` is optional. It gives the rights Business Central needs to queue a background job. A user without them causes events that start no background run; the user is not stopped.
- The rights that queueing needs are checked before anything is written, including the right to execute `Job Queue - Enqueue` and what runs when it changes the entry. The check uses a temporary entry, so nothing is saved and no task is made; code from other apps that leaves temporary entries alone is not covered. A missing right gives the telemetry reason `the user may not start background jobs`.
- The user who causes an event needs no right to the playbook or to other Orchestrator tables for a background run to be queued. A run at once is made with the rights of the user, so a user who may not run the playbook gets no answer from it, and the line decides.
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
- *Only When It Starts to Match* (Modified, needs a filter): the record did not match before the change and matches after it. With chosen fields, both must hold. A record that stops matching never starts the line.
- The match is decided when the change happens and is not tested again when the job starts. A rename does not also give Modified.
- Changes through pages, code, `ModifyAll`, `DeleteAll`, APIs and the job queue all count. Temporary records, a posting preview and records changed in another company do not.

**Several changes, one run.** While the job waits, more changes to the same record by the same user, from the same chain of playbooks, are added to its request: `changedFields` has the fields of all of them, `oldValues` the values from before the first, and `eventId` and `occurredAt` stay. The delay counts from the first change; it is 60 seconds for Modified and 0 for the others, and can be changed on the line. Two users give two runs. When the job starts it takes its request, and the next change gives a new job. A job that is on hold, failed or restarted keeps its request. Added changes do not count towards the 1000 events in an hour.

**Tables and fields.** Blocked always: system tables, users and permissions, configuration packages, change log, job queue, error messages, and all tables of Foundation and Orchestrator (with the Copy Table deny-list). A table or field that Bifrost restricts is refused in the setup. The rules are tested again for the user who makes the change: a restricted field is left out of the request, and a restricted table, filter field or key field starts nothing; telemetry has the reason and the field number, never a value. While Setup Mode is active a line cannot be turned on, and no old or deleted values are sent. Ledger entry tables are allowed with a warning.

**When a line takes effect.** Business Central asks once in a session which tables are watched. A line for a table that no enabled line watched before works in new sessions: signed-in users sign in again, and long API and background sessions must be restarted. A new line works at once when another enabled line watches the same table for the same kind of change. Turning a line off works at once.

**Example: invoice fully paid.** Record Modified on `Cust. Ledger Entry`, filter `Document Type = Invoice` and `Open = No`, *Only When It Starts to Match*. A partial payment starts nothing; the payment that closes the invoice starts one run. A credit memo that closes the invoice does too, because the filter is about `Open` and not about payment.
