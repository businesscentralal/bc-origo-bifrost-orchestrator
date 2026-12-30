# PLATE-QUESTION — ask for a license plate when the invoice does not give exactly one

| Step | Kind / message | Template | Result Log Paths | Next step on success | Next step on failure |
|---|---|---|---|---|---|
| 50 | Transform | step50.json | result,count | 60 | 0 |
| 60 | Wait for Confirmation | none | none | 70 | 0 |
| 70 | Transform | step70.json | plate | 80 | 0 |
| 80 | Check, Message: Data.Records.Get | step80.json | none | 90 | 100 |
| 90 | Transform | step90.json | known | 0 | 0 |
| 100 | Transform | step100.json | unknown | 0 | 0 |

The plates are the values of the dimension **PLATE**. Create it with the values AB123, CD456 and EF789 in a demo company. Start with `Orchestrator.Playbook.Run` and `initialRequest` `{"plates":[{"value":"AB123"},{"value":"CD456"}]}`; in your own playbook an earlier step finds the plates.

**Step 60** has title **Which license plate?** and these settings:

| Setting | Value |
|---|---|
| Answer Name | plate |
| Answer Label | License plate |
| Choices From | @50.result |
| Choice Property | value |
| Allow Another Value | on |
| Answer Required | on |
| Answer Pattern | [A-Z]{2}[A-Z0-9][0-9]{2} |

Add a **Start** condition to step 60: Path `50.count`, Operator **NotEquals**, Value `1`. With exactly one plate the step is skipped and nobody is asked.

Add two **Success** conditions to step 80: `status` **Equals** `Success`, and `noOfRecords` **Equals** `1`.

Transform lines:

| Step | Line | Source Path | Target Path | Operation | Argument 1 |
|---|---|---|---|---|---|
| 50 | 10 | plates | result | Copy | |
| 50 | 20 | plates | count | Count | |
| 70 | 10 | @60.answer.plate | plate | Default | @50.result[0].value |
| 90 | 10 | plate | known | Copy | |
| 100 | 10 | plate | unknown | Copy | |

Step 70 takes the answer, or the only plate when step 60 was skipped.

Store each request template on **one line** (for example, `jq -c . step80.json`). The stored-template reader reads the first line only.

The user answers with **Confirm** on the run, or the starter calls `Orchestrator.Playbook.Resume` with decision confirm and answer `{"plate":"CD456"}`. `question` in `Orchestrator.Playbook.GetRun` gives the choices and the rules. A typed plate that is not a dimension value takes step 100. Nothing is posted or sent.

## Íslenska

Keyrið aðeins í sýnifyrirtæki. Stofnið víddina **PLATE** með gildunum AB123, CD456 og EF789. Skref 50 les bílnúmerin og telur þau. Skref 60 spyr notandann ef bílnúmerin eru ekki nákvæmlega eitt; notandinn velur númer úr listanum eða skrifar annað. Skref 70 tekur svarið, eða eina númerið ef ekki var spurt. Skref 80 flettir númerinu upp: skref 90 tekur við þekktu númeri en skref 100 óþekktu. Ekkert er bókað eða sent.

Vistið hvert beiðnisnið á **einni línu**, því aðeins fyrsta línan er lesin.
