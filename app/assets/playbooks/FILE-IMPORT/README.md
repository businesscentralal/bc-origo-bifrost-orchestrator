# FILE-IMPORT — import one uploaded file in one transaction

1. Upload the file first, outside the playbook, in chunks: `Storage.Upload.Begin`, `Storage.Upload.Append`, then `Storage.Upload.CommitToStaging`. Keep the `stagingId` it returns.
2. Create a playbook with the three steps below. Paste each JSON file into that step's Request Template.
3. Set its Initial Request Template to [parameters.json](parameters.json): your `stagingId`, a Data Exchange definition and an **OPEN** Copy mapping on a Data Exchange source. Set every step's Success condition to `status` **Equals** `Success`.
4. Switch **Commit After Step** off on steps 10 and 20 and leave it on for step 30. Leave both Next Step fields at 0 on all three. Set the Result Log Paths as in the table: Attachments answers inside `data`, so the import step maps `data.entryNo>entryNo`.
5. Start it with `Orchestrator.Playbook.Run`, or `Orchestrator.Playbook.Enqueue` / `.Schedule` for a long import (up to Atomic Max Rows, default 100,000).

| Step | Description (en-US / is-IS) | Message type | Template | Commit After Step | Result Log Paths | Next success / failure |
|---|---|---|---|---|---|---|
| 10 | Import the staged file / Flytja inn skrá úr biðgeymslu | `DataExchange.Import.Run` | [step10.json](step10.json) | No | `data.entryNo>entryNo,data.lineCount>lineCount,data.fieldCount>fieldCount` | 20 / 0 |
| 20 | Copy the entry atomically / Afrita færsluna í einu lagi | `Orchestrator.CopyMapping.Run` | [step20.json](step20.json) | No | `counts.inserted>inserted,counts.modified>modified,counts.skipped>skipped,counts.failed>failed` | 30 / 0 |
| 30 | Remove the parsed entry / Eyða innlesinni færslu | `DataExchange.Entry.Delete` | [step30.json](step30.json) | Yes (group end, the only commit) | none | 0 / 0 |

The three steps are one commit group. Nothing commits before step 30 ends, so any failure rolls back the target rows and the parsed entry, and the uploaded file stays staged: fix the file or the mapping and run again. A failed run ends **Failed**; the step log, written after the rollback, carries the error code, target field, source column and up to 20 line numbers, never cell values.

Verify rejects a hand-built version that breaks the guarantees: the Copy Run is not in the same group as the import (`CommitGroupImportNotInGroup`), `dataExchEntryNo` is a literal (`CommitGroupEntryNotBound`), no later member deletes the same entry (`CommitGroupEntryNotDeleted`), Preview or Enqueue is in the group (`CommitGroupPreviewEnqueue`), `process` is true (`CommitGroupProcessTrue`), or a step reads row values with `DataExchange.Entry.Get` or `Data.Records.Get` of `Data Exch. Field` (`CommitGroupRowValueRead`). The delete does not have to be the last member; one external-effect member may follow it as the last member.

There is no Preview and no human gate in the group: Preview refuses an open write transaction, and the atomic run's trial pass over all rows is the check. Open tables only. Restricted tables, setup mode and `process: true` are refused. For a whole folder see FOLDER-IMPORT (#362).

Docs: [businesscentralal/bifrost#495](https://github.com/businesscentralal/bifrost/issues/495).

## is-IS — flytja inn eina upphlaðna skrá í einni færslu

1. Hladdu skránni fyrst upp utan keðjunnar í bútum (`Storage.Upload.Begin`, `Append`, `CommitToStaging`) og geymdu `stagingId`.
2. Búðu til keðju með skrefunum þremur og settu JSON-sniðmátið í hvert skref. Settu parameters.json í upphafsbeiðni með þínu `stagingId`, gagnaskiptaskilgreiningu og OPEN afritunarvörpun. Árangursskilyrði hvers skrefs er `status` Equals `Success`.
3. Slökktu á Bóka eftir skref í skrefum 10 og 20 en hafðu það á í skrefi 30. Næsta skref (árangur/mistök) er 0 í öllum skrefum.

Skrefin þrjú eru einn bókunarhópur. Ekkert er bókað fyrr en skrefi 30 lýkur: við villu afturkallast afrituðu línurnar og innlesna færslan, og skráin helst í biðgeymslu svo hægt sé að laga hana og keyra aftur. Keyrslan fær stöðuna Failed; skrefaskráin geymir villukóða, markreit, dálk og allt að 20 línunúmer en aldrei gildi úr reitum.

Verify hafnar handsmíðaðri útgáfu sem rýfur þetta: Copy Run í öðrum hópi en innlesturinn, fast `dataExchEntryNo`, enga eyðingu sömu færslu síðar í hópnum, Preview eða Enqueue í hópnum, `process` true eða skref sem les línugildi (`DataExchange.Entry.Get`, `Data.Records.Get` á `Data Exch. Field`). Aðeins opnar töflur eru leyfðar. Engin forskoðun eða mannleg staðfesting er í hópnum: atomic keyrslan athugar allar línur áður en hún skrifar.
