# LEGACY-TAKEOVER: sample playbook for taking over legacy data

Three steps that preview a Copy Table Mapping you own, start it as a Job Queue job running as you, and read the run back (issue #285, scope item 7).
Replace `LEGACY1` with the code of your own mapping. Author the mapping and its `Copy Field Rule ori` rows first, with `Data.Records.Set` or on the Copy Fields Mapping page.
No step sends or stores row values: Preview, Enqueue and CopyRun.Get answer with counts, codes, field names and the mapping version only.

| Step | Message Type | Request Template | Result Log Paths | Start condition | Success condition | Next (Success / Failure) |
|---|---|---|---|---|---|---|
| 10 | `Orchestrator.CopyMapping.Preview` | `step10.json` | `version,expectedCount,blocked` | — | `status` Equals `Success` | 20 / 0 |
| 20 | `Orchestrator.CopyMapping.Enqueue` | `step20.json` | `jobQueueEntryId,version` | `10.blocked` Equals `false` | `status` Equals `Success` | 30 / 0 |
| 30 | `Orchestrator.CopyRun.Get` | `step30.json` | `runs` | — | `status` Equals `Success` | 0 / 0 |

Rules:
- Keep **Commit After Step** on (the default) for steps 10 and 20, and do not put these steps in a commit group. Preview and Enqueue need their own transaction; under Omit Commit they answer `OpenTransaction` and do nothing.
- Step 20 sends the `version` and `expectedCount` that step 10 returned. If the mapping (a rule, a value map entry or an option) was edited between the two steps, Enqueue answers `VersionChanged` and enqueues nothing; run the playbook again. `Blocked` and `Description` do not change the version; a mapping that was blocked between the steps is refused with `Blocked`.
- Every step needs the Success condition; without it `Orchestrator.Playbook.Run` refuses to start the playbook (`ActionWithoutSuccessCondition` warnings).
- For a `Blocked` mapping the Start condition skips step 20, so nothing is enqueued (Enqueue would refuse it with `Blocked` as well); step 30 still shows the earlier runs. To stop a job that is already running, set `Blocked = true` with `Data.Records.Set`; the job stops at the next batch.
- Step 30 shows the latest run of the mapping. The Job Queue job may not have started yet when step 30 runs; call `Orchestrator.CopyRun.Get` again later for the progress and the final counts.
- Use `level = trial` in step 10 only when you need the field plan. It also needs its own transaction.
