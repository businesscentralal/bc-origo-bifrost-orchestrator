# FOLDER-IMPORT — import every file in one storage folder

1. Create a playbook with the steps below. Paste each JSON file into that step's Request Template.
2. Set its Initial Request Template to [parameters.json](parameters.json). Replace the connection, Data Exchange definition and Copy mapping codes with your own.
3. Use a **Generic Import** definition and an **OPEN** Data Exchange Line mapping for that definition. Use OPEN for scheduled imports. RESTRICTED needs setup mode and a foreground run; unattended execution refuses that file and reports the class.
4. Set every step's Success condition to `status` **Equals** `Success`. Keep every member enabled and **Stop On Item Error** off.

| Step | Description (en-US / is-IS) | Message type | Template | Iterate source / array | Commit After Step | Result Log Paths | Next success / failure |
|---|---|---|---|---|---|---|---|
| 10 | List folder files / Sækja skráalista möppu | `Storage.File.List` | [step10.json](step10.json) | 0 / blank | Yes | `data.truncated>truncated` | 20 / 0 |
| 20 | Import this file / Flytja inn þessa skrá | `DataExchange.Import.Run` | [step20.json](step20.json) | 10 / `data.entries` | No | `data.entryNo>entryNo,data.lineCount>lineCount,data.fieldCount>fieldCount` | 0 / 0 |
| 30 | Copy this entry / Afrita þessa færslu | `Orchestrator.CopyMapping.Run` | [step30.json](step30.json) | 10 / `data.entries` | No | `counts.inserted>inserted,counts.modified>modified,counts.skipped>skipped,counts.failed>failed` | 0 / 0 |
| 40 | Remove parsed entry / Eyða innlesinni færslu | `DataExchange.Entry.Delete` | [step40.json](step40.json) | 10 / `data.entries` | No | `data.entryNo>entryNo` | 0 / 0 |
| 50 | Delete imported file / Eyða innfluttri skrá | `Storage.File.Delete` | [step50.json](step50.json) | 10 / `data.entries` | Yes | `data.path>path` | 0 / 0 |

Steps 20–50 are one commit group per listed file, with external deletion last. Leave both Next Step fields at 0 on members 20–40: a member with Commit After Step off continues by step number. Do not add Preview, a human gate, Entry.Get or Data.Records.Get inside the group. The atomic copy's trial checks every row before writing. The source filter binds only the entry created for this file. Attachments returns its payload inside `data`, so the iterator uses `data.entries` and the import result mapping removes that envelope. `@20.@_iter.entryNo` selects this iteration's imported entry. Set step 10's Summary Paths to `data.truncated>truncated` as well, so truncation appears in the step summary. `@_current.path` preserves the exact listed path, including folder prefixes and JSON escapes; `@_iter` is an index and cannot identify a file.

A blank `path` lists the connection's base path, not a container above it. A nonblank path selects that folder only, without recursion. Blank `nameFilter` selects all files; `*.csv` leaves other extensions untouched. An empty list completes with zero items and no deletes.

A failure before a successful external delete rolls back this file's BC work and leaves the file. A refused delete also rolls back the target rows. The next file is still attempted. Any failed file makes the run Failed; its path appears in the failed iteration's Iterator Element and workspace failure item. Logs retain counts and names, not cell values. Only entries and Blob Staging rows created by the run are removed; pre-existing rows stay.

**Recovery limit:** external deletion cannot be rolled back. If deletion succeeds (including a timeout after the provider deleted the file) and the item commit or session then fails, BC may contain no imported rows while the source file is gone. Re-import from the producer. There is no compensation.

**Best-effort drain:** list sends `maxEntries: 10000`. Result Log Paths exposes the list's `truncated` flag; all attempted files succeeding means Completed even when truncated. The next run lists again, retries retained failures first and sees deleted files disappear. If failures occupy the first 10,000 sorted names, later files wait until an operator fixes or removes them. There is no continuation cursor or skip list. A full 10,000-item run is NOT_RUN (cost); live Azure is NOT_RUN. The acceptance fixture uses Attachments #282's non-transactional connector on an owned tenant in 1033 and 1039.

Docs: [businesscentralal/bifrost#495](https://github.com/businesscentralal/bifrost/issues/495), folder-import section when that story is built. Public help uses business terms. The uploaded-file template with its human gate belongs to #358 and stays separate.

## is-IS — flytja inn allar skrár í geymslumöppu

1. Búðu til keðju með skrefunum í töflunni og settu JSON-sniðmátið í hvert skref. Settu parameters.json í upphafsbeiðni og veldu eigin geymslutengingu, gagnaskiptaskilgreiningu og afritunarvörpun.
2. Notaðu almenna innflutningsskilgreiningu og OPEN-vörpun fyrir áætlaðan innflutning. RESTRICTED krefst uppsetningarhams og keyrslu í forgrunni; sjálfvirk keyrsla hafnar þeirri skrá og tilgreinir flokkinn.
3. Öll skref þurfa árangursskilyrðið `status` Equals `Success`. Slökktu á Stop On Item Error í öllum meðlimum. Skref 20–50 mynda eina færslu á hverja skrá; aðeins síðasta skref staðfestir hana. Eyðing geymsluskrár er alltaf síðust.

Auð slóð velur grunnmöppu tengingarinnar. Önnur slóð velur aðeins þá möppu, ekki undirmöppur. Auð nafnsía velur allar skrár; `*.csv` skilur aðrar skrár eftir. Tómur listi lýkur með núll atriðum og engri eyðingu. Innflutningur og eyðing nota nákvæma slóð úr listanum.

Mistök áður en ytri eyðing tekst afturkalla breytingar þessarar skrár í BC og skráin verður eftir. Hafni geymslan eyðingu eru afritaðar línur einnig afturkallaðar. Næsta skrá er samt reynd. Ein biluð skrá gerir keyrsluna Failed; slóðin sést í atriði ítrunar og villuatriði vinnusvæðis. Annálar geyma fjölda og nöfn, ekki gildi úr reitum. Gagnaskipta- og biðgeymslufærslur keyrslunnar eru hreinsaðar en eldri færslur haldast.

**Endurheimt:** ytri eyðing er ekki afturkræf. Takist hún en staðfesting færslu eða lotan bregst á eftir getur skráin verið horfin án þess að innflutningurinn hafi varðveist í BC. Þetta á einnig við um tímamörk eftir eyðingu hjá þjónustunni. Sæktu skrána aftur frá sendanda og flyttu hana inn á ný. Engin sjálfvirk mótfærsla er byggð.

**Tæming eftir bestu getu:** mest 10.000 skrár eru reyndar í hverri keyrslu. `truncated` í samantekt listaskrefs sýnir styttingu. Takist allar reyndar skrár er staðan Completed þótt listinn sé styttur. Næsta keyrsla sækir nýjan lista og reynir bilaðar skrár aftur. Fylli þær fyrstu 10.000 nöfnin bíða síðari skrár þar til stjórnandi lagar eða fjarlægir hinar. Enginn framhaldsvísir er notaður. Heil 10.000 atriða keyrsla og lifandi Azure-prófun eru NOT_RUN. Prófun notar ófærslubundna próftengingu Attachments #282 á eigin leigjanda á ensku og íslensku.

Dæmi í opinberum leiðbeiningum fylgir bifrost#495 síðar. Sniðmát #358 fyrir eina upphlaðna skrá með samþykkt notanda helst aðskilið.
