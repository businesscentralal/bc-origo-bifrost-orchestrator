# ODBC-IMPORT — import the result of one ODBC query in one transaction

Needs Bifrost ODBC **28.0.0** or later and Bifrost Attachments **28.3.5** or later on the same environment, with the Bifrost Foundation version their manifests ask for. Bifrost Orchestrator has no compile dependency on either app.

1. Create a playbook with the four steps below. Paste each JSON file into that step's Request Template.
2. Set its Initial Request Template to [parameters.json](parameters.json). All four values are required and none has a working default: `source` (the ODBC source code), `sql` (one read-only SELECT), `dataExchDefCode` (the Data Exchange definition) and `copyMappingCode` (an **OPEN** Copy mapping on a Data Exchange source).
3. Set the Success conditions. Step 10 has two in the same condition group: `status` **Equals** `Success` and `rowCount` **GreaterThan** `0`. Steps 20, 30 and 40 have `status` **Equals** `Success`.
4. Leave **Commit After Step** on for step 10, switch it off on steps 20 and 30, and leave it on for step 40. Set Next Step (Success) of step 10 to 20. Every other Next Step field is 0. Set the Result Log Paths as in the table: ODBC answers `stagingId` at the top level, Attachments answers inside `data`.
5. Run `Orchestrator.Playbook.Verify`, then start it with `Orchestrator.Playbook.Run`, or `Orchestrator.Playbook.Enqueue` / `.Schedule` for a long import.

| Step | Description (en-US / is-IS) | Message type | Template | Commit After Step | Result Log Paths | Next success / failure |
|---|---|---|---|---|---|---|
| 10 | Read through ODBC to staging / Lesa með ODBC í biðgeymslu | `ODBC.Query.Run` | [step10.json](step10.json) | Yes (its own step, outside the group) | `stagingId>stagingId,rowCount>rowCount,truncated>truncated,byteSize>byteSize` | 20 / 0 |
| 20 | Import the staged result / Flytja inn niðurstöðuna úr biðgeymslu | `DataExchange.Import.Run` | [step20.json](step20.json) | No | `data.entryNo>entryNo,data.lineCount>lineCount,data.fieldCount>fieldCount` | 0 / 0 |
| 30 | Copy the entry atomically / Afrita færsluna í einu lagi | `Orchestrator.CopyMapping.Run` | [step30.json](step30.json) | No | `counts.inserted>inserted,counts.modified>modified,counts.skipped>skipped,counts.failed>failed` | 0 / 0 |
| 40 | Remove the parsed entry / Eyða innlesinni færslu | `DataExchange.Entry.Delete` | [step40.json](step40.json) | Yes (group end, the group's only commit) | none | 0 / 0 |

## What happens on failure

- **Step 10 fails** (query refused, no rows, or a truncated result): the run ends **Failed** and the import never starts. With `failOnTruncate` true a truncated result is refused with `LimitExceeded` and nothing is staged.
- **Steps 20 to 40 are one commit group.** Nothing in it commits before step 40 ends. A parse error in the import, a row the atomic copy refuses, or a failing delete rolls back the target rows, the parsed entry and the use of the staged result. The run ends **Failed**; the step log carries the error code, never cell values.
- **The staged result of a failed run stays** in Blob Staging and is removed by the Foundation retention policy. A new run does not reuse it: it runs the SQL again and stages a new result.

There is no Preview, no human gate and no clean-up step for failures: the atomic run checks every row before it writes, and the rollback removes the entry.

## The document the query produces

- The template ships `format` `raw` with `contentType` `csv`. The SELECT must return **exactly one text column**. ODBC joins the values in result order and adds nothing between them, so the SQL must produce the complete CSV text **including the line endings**, for example `... + CHAR(13) + CHAR(10)` at the end of each row. `rowCount` then counts the joined pieces, not CSV records.
- For an XML or JSON document (`FOR XML`, `FOR JSON`) keep `format` `raw` and set `contentType` to `xml` or `json`.
- To let ODBC write the CSV from an ordinary SELECT, set `format` to `csv` and **remove `contentType`**; ODBC accepts it only with `raw`.
- The Data Exchange definition must match the document that is produced: separator, encoding, and the number of header lines.
- The size limits are per call and there is no paging: narrow the SELECT when the result is too large.

## What Verify checks

`Orchestrator.Playbook.Verify` applies these rules to every playbook that has both a Copy Run on a Data Exchange mapping and an `ODBC.Query.Run`, also one built by hand. The errors also refuse the run when the import group is about to start; an earlier read-only ODBC step has then already run.

| Code | Finding |
|---|---|
| `CommitGroupOdbcNotStaged` | `output` of an ODBC step is missing or is not `staged`, so the response would return the rows |
| `CommitGroupOdbcNoTruncationGate` | An import reads the `stagingId` of the ODBC step, but the step has neither `failOnTruncate` true nor the Success condition `truncated` **Equals** `false` in every condition group |
| `CommitGroupOdbcPaged` | An ODBC step is inside a paged block |
| `CommitGroupModeUnresolved` (information only) | `output` or `failOnTruncate` is an `@` reference, so Verify cannot tell its value |

With the condition instead of `failOnTruncate`, a truncated result can already be staged when the step fails. It is not imported and stays until retention removes it. Verify follows a direct `@N.stagingId` reference from the import to the ODBC step.

The rules of FILE-IMPORT apply too: `CommitGroupImportNotInGroup`, `CommitGroupEntryNotBound`, `CommitGroupEntryNotDeleted`, `CommitGroupPreviewEnqueue`, `CommitGroupRowValueRead` and `CommitGroupProcessTrue`.

Docs: [businesscentralal/bifrost#495](https://github.com/businesscentralal/bifrost/issues/495).

## is-IS — flytja inn niðurstöðu einnar ODBC-fyrirspurnar í einni færslu

Þarf Bifrost ODBC **28.0.0** eða nýrra og Bifrost Attachments **28.3.5** eða nýrra.

1. Búðu til keðju með skrefunum fjórum og settu JSON-sniðmátið í hvert skref.
2. Settu parameters.json í upphafsbeiðni. Öll gildin fjögur eru skylda: `source` (kóði ODBC-uppsprettu), `sql` (ein SELECT-setning), `dataExchDefCode` (gagnaskiptaskilgreining) og `copyMappingCode` (OPEN afritunarvörpun).
3. Árangursskilyrði skrefs 10 eru tvö í sama hópi: `status` Equals `Success` og `rowCount` GreaterThan `0`. Skref 20, 30 og 40 hafa `status` Equals `Success`.
4. Hafðu kveikt á Bóka eftir skref í skrefum 10 og 40 en slökkt í skrefum 20 og 30. Næsta skref (árangur) í skrefi 10 er 20; öll önnur næstu skref eru 0.

Skref 10 les gögnin í biðgeymslu og stendur utan bókunarhópsins. Stytt niðurstaða eða engar línur stöðva keyrsluna áður en innlestur hefst. Skref 20 til 40 eru einn bókunarhópur: við villu afturkallast afrituðu línurnar, innlesna færslan og notkun biðgeymslunnar, og keyrslan fær stöðuna Failed. Niðurstaðan í biðgeymslu helst þar til varðveislustefna eyðir henni. Ný keyrsla keyrir SQL-setninguna aftur og vistar nýja niðurstöðu.

SELECT-setningin skilar nákvæmlega einum textadálki með fullbúnum CSV-texta, líka línuskilunum. Fyrir XML eða JSON er `contentType` breytt í `xml` eða `json`. Ef `format` er sett á `csv` þarf að fjarlægja `contentType`. Gagnaskiptaskilgreiningin þarf að passa við skjalið.

Verify hafnar handsmíðaðri útgáfu þar sem ODBC-skref er án `output` `staged`, þar sem ekkert stöðvar stytta niðurstöðu eða þar sem ODBC-skref er innan síðaðrar blokkar.
