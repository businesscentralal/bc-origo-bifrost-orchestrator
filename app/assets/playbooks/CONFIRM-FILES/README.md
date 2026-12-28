# CONFIRM-FILES — review a prepared file, then count its rows

| Step | Kind / message | Template | Result Log Paths | Next step on success |
|---|---|---|---|---|
| 10 | Message: Data.Records.Get | step10.json | result | 20 |
| 20 | Message: Data.Content.Convert | step20.json | stagingId | 30 |
| 30 | Wait for Confirmation | none | none | 40 |
| 40 | Message: Data.Content.Convert | step40.json | text | 50 |
| 50 | Transform | step50.json | rows | 60 |
| 60 | Transform | step60.json | none | 0 |

Use demo-company customers only. Step 10 reads three customers. Step 20 stages the JSON row list. Step 30 has title **Review demo customers**, text **Inspect the prepared file before continuing**, Confirmation Files **20.stagingId** and Confirmation Hours **24**. Keep Commit After Step on and every failure edge at 0.

For each of steps **10**, **20** and **40**, add a **Success** condition: Response Path `status`, Operator **Equals**, Value `Success`. These message steps must verify successfully before the playbook can run.

Store each step's request template on **one line**. The JSON files are formatted for reading; compact their JSON before saving it as a step template (for example, `jq -c . step10.json`). The stored-template reader reads the first line only.

For step 50 add transform line 10: Source Path `rows`, Target Path `rows`, Operation **Parse JSON**. For step 60 add line 10: Source Path `rows`, Target Path `count`, Operation **Count**. The final count is 3 when the demo company has at least three customers.

Run with Orchestrator.Playbook.Run. Inspect its instanceId through Orchestrator.Playbook.GetRun; request stagingId from files with skip 0 and take 100 for the rows. The BC run log shows metadata only. Confirm through the run log or call Orchestrator.Playbook.Resume directly as the starter with decision confirm. The next steps read the restored file, parse its rows and count them. Nothing is sent or posted. Reject runs no later step.

The leading space before @10.result intentionally requests text interpolation, so the row list becomes UTF-8 JSON text. Named files belong to the run while waiting; Confirm gives them fresh staging IDs. MCP blob references are not kept alive.

## Íslenska

Keyrið aðeins í sýnifyrirtæki. Skref 10 les þrjá sýniviðskiptamenn og skref 20 vistar JSON-listann. Skref 30 bíður eftir staðfestingu með skránni `20.stagingId`. Skoðið raðir með Orchestrator.Playbook.GetRun sem upphafsnotandi. Staðfestið eða hafnið á keyrsluskránni eða kallið beint á Resume sem sami notandi. Eftir staðfestingu er skráin lesin, JSON-gögnin þáttuð og raðir taldar. Ekkert er sent eða bókað.

Fyrir skref **10**, **20** og **40** skal bæta við **Success**-skilyrði: Response Path `status`, Operator **Equals**, Value `Success`. Vistið hvert beiðnisnið á **einni línu**; þjappið JSON-skránni áður en hún er vistuð sem snið, því aðeins fyrsta línan er lesin.
