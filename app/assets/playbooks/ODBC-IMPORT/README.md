# ODBC-IMPORT — import the result of one ODBC query in one transaction

Needs Bifrost ODBC **28.0.0** or later and Bifrost Attachments **28.3.5** or later on the same environment, with the Bifrost Foundation version their manifests ask for. Bifrost Orchestrator has no compile dependency on either app. The templates do not page and need only 28.0.0; [reading a large result page by page](#reading-a-large-result-page-by-page) needs Bifrost ODBC **28.0.1** or later.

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

- **Step 10 fails** (query refused, no rows, or a truncated result): the run ends **Failed** and the import never starts. With `failOnTruncate` true a truncated result is refused with `LimitExceeded` and nothing is staged. A paged read is complete or refused; see [reading a large result page by page](#reading-a-large-result-page-by-page).
- **Steps 20 to 40 are one commit group.** Nothing in it commits before step 40 ends. A parse error in the import, a row the atomic copy refuses, or a failing delete rolls back the target rows, the parsed entry and the use of the staged result. The run ends **Failed**; the step log carries the error code, never cell values.
- **The staged result of a failed run stays** in Blob Staging and is removed by the Foundation retention policy. A new run does not reuse it: it runs the SQL again and stages a new result.

There is no Preview, no human gate and no clean-up step for failures: the atomic run checks every row before it writes, and the rollback removes the entry.

## The document the query produces

- The template ships `format` `raw` with `contentType` `csv`. The SELECT must return **exactly one text column**. ODBC joins the values in result order and adds nothing between them, so the SQL must produce the complete CSV text **including the line endings**, for example `... + CHAR(13) + CHAR(10)` at the end of each row. `rowCount` then counts the joined pieces, not CSV records.
- For an XML or JSON document (`FOR XML`, `FOR JSON`) keep `format` `raw` and set `contentType` to `xml` or `json`.
- To let ODBC write the CSV from an ordinary SELECT, set `format` to `csv` and **remove `contentType`**; ODBC accepts it only with `raw`.
- The Data Exchange definition must match the document that is produced: separator, encoding, and the number of header lines.
- Without `pageKey` the limits apply to the whole call: `maxRows` or the source **Row Cap**, about 4 MiB of rows from the agent, and 25 MB staged. A large result can be read page by page instead.

## Reading a large result page by page

Paging needs Bifrost ODBC **28.0.1** or later. There is no next-page request: **one** `ODBC.Query.Run` call with `pageKey` `{column, parameter}` reads every page. ODBC binds the last key of a page for the next page itself and stops after the last page. The result is one `stagingId`, complete or refused.

- `maxRows` is the size of each page. `maxRows`, the source **Row Cap** and the agent limit of about 4 MiB apply to **each page**, not to the total.
- The staged file may be at most **25 MB in total**. Above that the call is refused and nothing is staged: select fewer columns, split the read into several runs with an upper limit on the key, or use Origo Data Migration.

The templates in this folder do not page (`format` `raw`, no `pageKey`). To page, change step 10 like this; the JSON files here are not changed:

```json
{
  "source": "@_initial.source",
  "sql": "@_initial.sql",
  "output": "staged",
  "format": "csv",
  "parameters": [0],
  "pageKey": { "column": "Id", "parameter": 1 },
  "maxRows": 2500,
  "failOnTruncate": true
}
```

and send an ordinary SELECT as `sql` (`Items` and its columns are placeholders):

```sql
SELECT Id, Name FROM Items WHERE Id > ? ORDER BY Id
```

- `format` is `csv` and `contentType` is removed. XML and JSON documents (`format` `raw`) cannot be paged.
- `parameters` holds the start value, below the first key. `pageKey.parameter` is its position, counted from 1, and `pageKey.column` is the key column as named in the result.
- Sort ascending by the key, and do not use `TOP`, `LIMIT` or `FETCH`: they end the read early.
- `maxRows` is optional and may not be larger than the source Row Cap (the call is refused); without it each page holds up to Row Cap rows.
- The CSV has **one header row**, so the Data Exchange definition must skip one line.
- The key must be unique, never empty and never changed. A whole-number key is the safe choice: the order of a text key (GUID included) is not checked, and a wrong sort can leave rows out without an error.
- The pages are **not one snapshot**: rows that change, arrive or disappear during the read can make figures disagree. Read closed data, or put an upper limit on the key.
- ODBC ignores `failOnTruncate` in a paged read, but keep it `true` (and the output `staged`): Verify still requires it, or the Success condition `truncated` **Equals** `false`.

**With Bifrost ODBC 28.0.0** do not send `pageKey`: narrow the SELECT, or split it into several runs by key range. Keep `failOnTruncate` `true`; 28.0.0 would probably ignore the unknown `pageKey` and read only the first part, and `failOnTruncate` then refuses the cut result.

## What Verify checks

`Orchestrator.Playbook.Verify` applies these rules to every playbook that has both a Copy Run on a Data Exchange mapping and an `ODBC.Query.Run`, also one built by hand. The errors also refuse the run when the import group is about to start; an earlier read-only ODBC step has then already run.

| Code | Finding |
|---|---|
| `CommitGroupOdbcNotStaged` | `output` of an ODBC step is missing or is not `staged`, so the response would return the rows |
| `CommitGroupOdbcNoTruncationGate` | An import reads the `stagingId` of the ODBC step, but the step has neither `failOnTruncate` true nor the Success condition `truncated` **Equals** `false` in every condition group |
| `CommitGroupOdbcPaged` | An ODBC step is inside a paged block |
| `CommitGroupModeUnresolved` (information only) | `output` or `failOnTruncate` is an `@` reference, so Verify cannot tell its value |

A **paged block** of a playbook is something else than `pageKey`: the block sends `skip` and `take`, which ODBC does not read. Page with `pageKey` in one ODBC step outside a block.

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

Stóra niðurstöðu má lesa síðu fyrir síðu með Bifrost ODBC **28.0.1** eða nýrra: eitt kall með `pageKey` `{column, parameter}` les allar síðurnar og skilar einu `stagingId`, annaðhvort heilu eða engu. `maxRows`, Row Cap og um 4 MiB hámark miðlarans gilda um hverja síðu; skráin í biðgeymslu má mest vera 25 MB alls. Sniðmátin hér síða ekki; [enski kaflinn](#reading-a-large-result-page-by-page) sýnir hverju þarf að breyta. CSV-skráin hefur eina hauslínu, lykillinn verður að vera einkvæmur og aldrei tómur, röð textalykla er ekki sannreynd og síðurnar eru ekki ein augnabliksmynd. Með ODBC 28.0.0 á ekki að senda `pageKey`: þrengdu SELECT-setninguna eða skiptu henni í fleiri keyrslur eftir lyklabili og hafðu `failOnTruncate` áfram `true`.

Verify hafnar handsmíðaðri útgáfu þar sem ODBC-skref er án `output` `staged`, þar sem ekkert stöðvar stytta niðurstöðu eða þar sem ODBC-skref er innan síðaðrar blokkar.
