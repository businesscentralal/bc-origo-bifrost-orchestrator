# CARD-CHARGE-MONTH — select this month's card invoices and start the charge

This playbook takes **one new selection** of open invoices of customers with an active card, and starts charging them. [CARD-CHARGE-DAILY](../CARD-CHARGE-DAILY/README.md) carries on with the batches on the following days. Set up both. It needs Bifrost Iceland Treasury.

## Before you start

- **Permissions** of the user the playbook runs as: `BIFROST TCharge ori` (charging), the ordinary Bifrost Iceland Treasury permission set, and the permission sets that let the user run playbooks. Read access to customers and customer ledger entries is needed too.
- **Selection.** `tableView` in [parameters.json](parameters.json) is the filter on customer ledger entries. The playbook has no fixed month and no fixed payment method. **Change the due date before every run, or have it changed for you.** A blank `tableView` selects every open invoice of customers with an active card.
- **Keep the fallback payment method out**, as the sample does with `Payment Method Code=FILTER(<>FALLBACK)`. Replace `FALLBACK` with the code CARD-CHARGE-DAILY moves unpaid invoices to. An invoice the daily playbook has released is still open. Without this filter the next selection picks it up and charges the card again, although the customer has been moved to another way of paying.
- **Release first.** CARD-CHARGE-DAILY must have released the Failed lines before a new selection. A line that is not released keeps its invoice in the old batch, so the invoice is not in the new selection.

## Steps

1. Create a playbook with the steps below. Paste each JSON file into that step's Request Template, **on one line**.
2. Set the Initial Request Template to [parameters.json](parameters.json) with your own values.
3. Every message step (10, 20, 40) has the Success condition `status` **Equals** `Success`.

| Step | Description (en-US / is-IS) | Message type / kind | Template | Iterate source / array | Next success / failure |
|---|---|---|---|---|---|
| 10 | Select the invoices / Velja reikninga | `IcelandTreasury.CardCharge.Export` | [step10.json](step10.json) | 0 / blank | 20 / 0 |
| 20 | Start the charge / Hefja skuldfærslu | `IcelandTreasury.CardCharge.Run` | [step20.json](step20.json) | 0 / blank | 30 / 0 |
| 30 | Batches with lines left / Bunkar með eftirstandandi línur | Transform, Step Type **Check** | – | 20 / `batches` | 40 / 0 |
| 40 | Start the other batches / Hefja aðra bunka | `IcelandTreasury.CardCharge.Run` | [step40.json](step40.json) | 30 / `result` | 0 / 0 |

Other settings:

| Step | Setting |
|---|---|
| 10 | Result Log Paths `staged,stagingId` |
| 20, 30, 40 | Start condition `10.staged` **Equals** `true` |
| 30 | Transform lines: `batchId` Copy `batchId`; `remaining` Copy `remaining`. Success condition `remaining` **GreaterThan** `0` |
| 40 | **Stop On Item Error** on |

Leave Commit After Step on in every step. The export makes one batch for each store. One call to Run charges at most 100 customers over all its batches, so step 40 starts the batches that step 20 did not finish. A batch with more than 200 customers is started here and finished by CARD-CHARGE-DAILY.

## What happens

- **Nothing to charge:** the export answers `staged` false, steps 20–40 are skipped and the run ends **Completed**. No batch is made.
- **No permission to charge:** the run ends at once as **Failed**, with the reason in the step log. It is not tried again in the same run.
- **The export runs once.** Never set the step to retry.
- **Interrupted before step 20 or 40:** batches that nobody has started stay as they are. CARD-CHARGE-DAILY reports them but never starts them. Start such a batch by hand; from then on the daily playbook continues it.

## Schedule

Schedule it once a month with `Orchestrator.Playbook.Schedule` and `retryPolicy` **Never**, after a CARD-CHARGE-DAILY run has ended. It must not run at the same time as CARD-CHARGE-DAILY.

## Who reads the result

The person responsible for receivables. Open the run in the playbook run log. The step log holds batch IDs, counts and reasons. It holds no card number and no card token. The playbook sends no e-mail and no message to customers.

Real charges are tested only against a mock of the card provider.

## is-IS — velja kortareikninga mánaðarins og hefja skuldfærslu

Keðjan tekur **eitt nýtt val** opinna reikninga viðskiptamanna með virkt kort og byrjar að skuldfæra þá. [CARD-CHARGE-DAILY](../CARD-CHARGE-DAILY/README.md) heldur áfram með bunkana næstu daga. Settu báðar upp. Bifrost Iceland Treasury þarf að vera uppsett.

**Áður en þú byrjar**

- **Heimildir** notandans sem keðjan keyrir á: `BIFROST TCharge ori` (skuldfærsla), almennt heimildasett Bifrost Iceland Treasury og heimildasett til að keyra keðjur. Notandinn þarf líka að geta lesið viðskiptamenn og viðskiptamannafærslur.
- **Val.** `tableView` í [parameters.json](parameters.json) er afmörkun á viðskiptamannafærslur. Í keðjunni er hvorki fastur mánuður né fastur greiðsluháttur. **Breyttu gjalddaganum fyrir hverja keyrslu.** Autt `tableView` velur alla opna reikninga viðskiptamanna með virkt kort.
- **Undanskildu varagreiðsluháttinn** eins og sýnishornið gerir með `Payment Method Code=FILTER(<>FALLBACK)`. Settu í stað `FALLBACK` kóðann sem CARD-CHARGE-DAILY færir ógreidda reikninga á. Reikningur sem daglega keðjan hefur losað er enn opinn. Án afmörkunarinnar lendir hann í næsta vali og kortið er skuldfært aftur, þótt viðskiptamaðurinn hafi verið færður á annan greiðsluhátt.
- **Losaðu fyrst.** CARD-CHARGE-DAILY þarf að hafa losað línur með stöðuna Failed áður en nýtt val er tekið. Lína sem er ekki losuð heldur reikningnum í gamla bunkanum og hann kemst ekki í nýja valið.

**Uppsetning.** Búðu til skrefin í töflunni að ofan, límdu JSON-skrárnar í sniðmátin **í einni línu** og settu parameters.json í upphafsbeiðnina. Skref 10, 20 og 40 hafa árangursskilyrðið `status` Equals `Success`. Skref 20, 30 og 40 hafa upphafsskilyrðið `10.staged` Equals `true`. Skref 30 er umbreyting af gerðinni Check sem afritar `batchId` og `remaining` og heldur aðeins bunkum þar sem `remaining` er stærra en 0. Kveikt er á Stop On Item Error í skrefi 40. Eitt kall á Run skuldfærir mest 100 viðskiptamenn, svo skref 40 ræsir þá bunka sem skref 20 lauk ekki við og daglega keðjan klárar afganginn.

**Hvað gerist**

- **Ekkert að skuldfæra:** skrefum 20–40 er sleppt og keyrslan endar sem **Completed**. Enginn bunki verður til.
- **Heimild til skuldfærslu vantar:** keyrslan endar strax sem **Failed** og ástæðan er í skrefaannálnum. Ekki er reynt aftur í sömu keyrslu.
- **Valið er tekið einu sinni.** Láttu skrefið aldrei reyna aftur.
- **Keyrsla rofnar fyrir skref 20 eða 40:** bunkar sem enginn hefur ræst haldast óbreyttir. CARD-CHARGE-DAILY segir frá þeim en ræsir þá aldrei. Ræstu slíkan bunka handvirkt; eftir það heldur daglega keðjan áfram með hann.

**Tímasetning.** Einu sinni í mánuði með `Orchestrator.Playbook.Schedule` og `retryPolicy` **Never**, eftir að keyrslu CARD-CHARGE-DAILY er lokið. Keðjurnar mega ekki keyra samtímis.

**Hver les niðurstöðuna.** Sá sem ber ábyrgð á viðskiptakröfum opnar keyrsluna í keyrsluannál keðja. Þar eru auðkenni bunka, fjöldi og ástæður en hvorki kortanúmer né kortatóki. Keðjan sendir hvorki tölvupóst né skilaboð til viðskiptamanna.

Skuldfærsla er aðeins prófuð á móti hermi af kortaþjónustunni.
