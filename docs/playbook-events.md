# Playbook events

A line on the page **Bifrost Playbook Events** starts a playbook when an event happens. Apps report events through Foundation (`Bifrost Events ori.Raise`) with a value in `Bifrost Event Type ori`.

## Setting up
- A line has an event, a playbook, an optional table filter, parameters, Run (in the background or at once) and a delay in seconds (0 by default).
- The line is checked when it is turned on: the app of the event is installed, the playbook exists, the filter and parameters are valid. A changed line is turned off.
- The filter is checked with the values passed at the moment of the event. Calculated fields cannot be used.
- Parameters have a type (text, number, true/false or from the event). `order.no` makes a nested name. From the event: `@data.tableName`, `@data.systemId`, `@data.primaryKey` or a value the event declares. A reference with no value gives null. Do not enter secrets.
- A line that runs at once is refused when its playbook has no active step, or has a step that tries again later.
- *If the Check Cannot Run* (Stop or Continue) is used only by lines that run at once. It is Stop on a new line, and changing Event or Run sets it back to Stop.
- *Send Only the Parameters* makes the parameters the whole request, for a playbook with its own request format.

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

- In the last two cases a line with Continue runs in the background instead, without a notification.
- A line that does not match the record never stops anyone, also when its playbook is missing. A line that is turned off, or that belongs to another company or environment, does nothing.
- A playbook whose active steps are all skipped by their start conditions is completed, so it is a yes.
- If several lines stop, the user gets one error with all the texts, one on each line, in the order of the line codes. Then nothing is queued, no notification is sent and no line is turned off by the limit.
- The error is the same for a caller without a user interface. Notifications need a user interface.
- The run and its step log are kept after the error. A line that never started has no run; its reason is in the error, and telemetry (event ORI-ORC-EVT1) has a reason code.
- Telemetry has the line, the playbook, a reason code and the run (`instanceId`), never the text of an error.
- **Stop cannot undo what was done before the event.** A document that is posted stays posted, documents that were already sent stay sent, and changes made by earlier steps of the playbook stay. The sender of a webhook gets an error and may deliver again.
- *Turn All Events Off* also turns these lines off, so that users can go on.

## Permissions
- `BIFROST EventAdm ori` sets up events.
- `BIFROST EventUse ori` is optional. It gives the rights Business Central needs to queue a background job. A user without them causes events that start no background run; the user is not stopped.
- The rights that queueing needs are checked before anything is written, including the right to execute `Job Queue - Enqueue` and what runs when it changes the entry. The check uses a temporary entry, so nothing is saved and no task is made; code from other apps that leaves temporary entries alone is not covered. A missing right gives the telemetry reason `the user may not start background jobs`.
- The user who causes an event needs no right to the playbook or to other Orchestrator tables for a background run to be queued. A run at once is made with the rights of the user, so a user who may not run the playbook gets no answer from it, and the line decides.
- Neither gives rights to what a playbook does.
