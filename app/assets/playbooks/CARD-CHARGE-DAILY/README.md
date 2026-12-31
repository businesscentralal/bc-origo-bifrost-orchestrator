# CARD-CHARGE-DAILY — continue card charges, release unpaid invoices and report

This playbook carries on with card batches that have been started. It charges the lines that are due for another try, moves invoices the card cannot pay to another payment method, and lists what a person must look at. It **never makes a new selection**; [CARD-CHARGE-MONTH](../CARD-CHARGE-MONTH/README.md) does that. It needs Bifrost Iceland Treasury.

## Before you start

- **Permissions** of the user the playbook runs as: `BIFROST TCharge ori` (charging), `BIFROST TToken ori` (reading the card list), the ordinary Bifrost Iceland Treasury permission set, and the permission sets that let the user run playbooks. Releasing changes the payment method on customer ledger entries.
- **The first run releases old lines too.** Every line that is Failed is released, also from batches made before you set up the playbook. Go through them with `IcelandTreasury.CardCharge.List` first.
- **A batch a person started by hand is continued.** The playbook continues every started batch, whoever started it. A batch nobody has started is reported and never started.

[parameters.json](parameters.json):

| Parameter | Meaning |
|---|---|
| `paymentMethodCode` | **Required.** The payment method that released invoices get. Keep this code out of the `tableView` of CARD-CHARGE-MONTH. When it is missing, the run stops as Failed before anything is read or charged. |
| `dueDate` | New due date (`YYYY-MM-DD`) for released invoices. Blank keeps the due date on the invoice. |
| `expiringFrom`, `expiringTo` | Months `YYYY-MM`, both included, for the list of cards that expire. **You change them yourself**, for example once a month; the playbook does not calculate them. Without `expiringTo` the list of expiring cards is skipped, and the log of step 40 shows it as skipped. Without `expiringFrom` the list starts at the earliest month. A wrong value is refused by Iceland Treasury; the refusal is in the log of step 40, the charges continue and the run ends Failed. |

## Steps

1. Create [CARD-CHARGE-RELEASE](../CARD-CHARGE-RELEASE/README.md) first; steps 80 and 120 call it.
2. Create a playbook with the steps below. Paste each JSON file into that step's Request Template, **on one line**.
3. Set the Initial Request Template to [parameters.json](parameters.json) with your own values.
4. Every message step has the Success condition `status` **Equals** `Success`.

| Step | Description (en-US / is-IS) | Message type / kind | Template | Iterate source / array | Next success / failure |
|---|---|---|---|---|---|
| 10 | Read the settings / Lesa stillingar | Transform | – | 0 / blank | 20 / 0 |
| 20 | Stop without a payment method / Stöðva ef greiðsluhátt vantar | Stop with error | – | 0 / blank | 30 / 0 |
| 30 | Check access to the cards / Kanna aðgang að kortum | `IcelandTreasury.CardToken.List` | [step30.json](step30.json) | 0 / blank | 40 / 0 |
| 40 | Cards that expire / Kort sem renna út | `IcelandTreasury.CardToken.List` | [step40.json](step40.json) | 0 / blank | 50 / 50 |
| 50 | Started batches / Ræstir bunkar | `IcelandTreasury.CardCharge.List` | [step50.json](step50.json) | 0 / blank | 60 / 0 |
| 60 | Continue the batch / Halda áfram með bunka | `IcelandTreasury.CardCharge.Run` | [step60.json](step60.json) | 50 / `batches` | 70 / 0 |
| 70 | Failed lines / Línur sem mistókust | `IcelandTreasury.CardCharge.List` | [step70.json](step70.json) | 0 / blank | 80 / 0 |
| 80 | Release the invoice / Losa reikninginn | `Orchestrator.Playbook.Run` (CARD-CHARGE-RELEASE) | [step80.json](step80.json) | 70 / `lines` | 90 / 90 |
| 90 | The time of this run / Tími keyrslunnar | `IcelandTreasury.CardCharge.List` | [step90.json](step90.json) | 0 / blank | 100 / 0 |
| 100 | Lines waiting for a new try / Línur sem bíða nýrrar tilraunar | `IcelandTreasury.CardCharge.List` | [step100.json](step100.json) | 0 / blank | 110 / 0 |
| 110 | Lines with no tries left / Línur án fleiri tilrauna | Transform, Step Type **Check** | – | 100 / `lines` | 120 / 0 |
| 120 | Release the invoice / Losa reikninginn | `Orchestrator.Playbook.Run` (CARD-CHARGE-RELEASE) | [step120.json](step120.json) | 110 / `result` | 140 / 140 |
| 140 | Unknown outcome / Óþekkt niðurstaða | `IcelandTreasury.CardCharge.List` | [step140.json](step140.json) | 0 / blank | 150 / 0 |
| 150 | Batches nobody has started / Bunkar sem enginn hefur ræst | `IcelandTreasury.CardCharge.List` | [step150.json](step150.json) | 0 / blank | 160 / 0 |
| 160 | Lines still open / Línur sem eru enn opnar | `IcelandTreasury.CardCharge.List` | [step160.json](step160.json) | 0 / blank | 0 / 0 |

Other settings:

| Step | Setting |
|---|---|
| 10 | Result Log Paths `paymentMethodCode,expiringFrom,expiringTo,newDueDate` |
| 20 | Start condition `10.paymentMethodCode` **Equals** `(none)`. Error Text: `paymentMethodCode is missing in the playbook parameters. No card was charged and no invoice was released.` |
| 30, 60 | Start condition `10.paymentMethodCode` **NotEquals** `(none)`. Keep it: a user without the permission set of the step then gets a Failed run with the reason in the log. Without it the run is refused before it starts, and there is no log to read |
| 40 | Start condition `10.expiringTo` **NotEquals** `(none)` |
| 60 | **Stop On Item Error** on |
| 80, 120 | Success condition `playbookStatus` **Equals** `Completed` beside `status`. Leave **Exclude From Run Status** off, so a refused release makes the run Failed |
| 40, 50, 70, 100, 140, 150, 160 | **Paged** on, **Page Size** `100` (Iceland Treasury refuses more; do not keep the default 500) |
| 40, 140, 150, 160 | **Page Through Step No.** is the step itself |
| 50 / 70 / 100 | **Page Through Step No.** `60` / `80` / `120` |
| 90 | Result Log Paths `asOf`. Step 110 compares `retryAfter` with this time |
| 110 | Success conditions `statusReason` **Equals** `CARD_RETRY_DENIED`; `countedCode` **Equals** `true`; `attemptCount` **GreaterOrEqual** `4`; `pastDue` **GreaterThan** `0` |

All Success conditions of a step are in the same condition group, so all of them must hold.

Transform lines, in this order:

| Step | Target | Source | Operation | Argument 1 | Argument 2 |
|---|---|---|---|---|---|
| 10 | `paymentMethodCode` | `@_initial.paymentMethodCode` | Default | `(none)` | |
| 10 | `expiringFrom` | `@_initial.expiringFrom` | Default | `0001-01` | |
| 10 | `expiringTo` | `@_initial.expiringTo` | Default | `(none)` | |
| 10 | `dueDate` | `@_initial.dueDate` | Default | `keep` | |
| 10 | `newDueDate` | `@_row.dueDate` | Regex Replace | `^keep$` | blank |
| 110 | `batchId`, `lineNo`, `customerLedgerEntryNo`, `statusReason`, `attemptCount` (one line each) | the same name | Copy | | |
| 110 | `countedCode` | `refusalCode` | Regex Is Match | `^(05\|51)` (type a plain vertical bar, without the backslash) | |
| 110 | `now` | `@90.asOf` | Regex Replace | `^(\d{4})-(\d\d)-(\d\d)T(\d\d):(\d\d):(\d\d).*$` | `$1$2$3$4$5$6` |
| 110 | `retryDigits` | `retryAfter` | Regex Replace | the same as `now` | `$1$2$3$4$5$6` |
| 110 | `retryAt` | `@_row.retryDigits` | Default | `99999999999999` | |
| 110 | `pastDue` | `@_row.now` | Subtract | `@_row.retryAt` | |

Conditions compare numbers and text, not dates. That is why step 110 turns the two times into numbers.

## Which lines are charged, released or only reported

| Line | What the playbook does |
|---|---|
| Not charged yet, in a started batch | Charged |
| Refused, may be tried again, and the waiting time has passed | Charged. Iceland Treasury decides when; the playbook does not calculate it |
| Refused, waiting time not over | Left alone, reported in step 160 |
| **Failed** | Released to `paymentMethodCode` |
| May be tried again, and **all** of these hold: `statusReason` is `CARD_RETRY_DENIED`, `refusalCode` is 05 or 51, `attemptCount` is 4 or more, `retryAfter` is in the past | Released. The tries the card network allows are used up |
| Only some of these hold | Reported in step 160, never released |
| **Unknown** outcome | **Never charged again** and never released. Reported in step 140. Find out from the card provider whether the money was taken |
| Batch nobody has started | Reported in step 150, never started |

A release does not collect any money. The invoice stays open with the new payment method, and it leaves the batch. Release is done line by line: CARD-CHARGE-RELEASE reads the line again right before, and one failed release does not undo the others.

**A customer with several invoices in a batch** is charged once for all of them, and releasing one line releases all of them. The next line of that customer then finds nothing to release: CARD-CHARGE-RELEASE skips step 20, never reaches the release at step 30, and ends Completed.

## When something is wrong

- **The user may not read cards or may not charge:** the run ends at once as **Failed**, with the reason in the step log. There is no new try in the same run. The next scheduled run starts as usual. The card list is read first, so a missing `BIFROST TToken ori` stops the run before anything is charged.
- **A release is refused:** the line stays as it was, the other lines are still released, and the run ends Failed.
- **More than 100 rows:** the lists are read page by page to the end. Run still charges at most 100 customers for each batch in one run. A release shortens the list it came from, so a run can pass over as many rows as it released; the next run takes them.

## Schedule

Schedule it once a day with `Orchestrator.Playbook.Schedule` and `retryPolicy` **Never**. The next day's run is the retry. Let a daily run end before CARD-CHARGE-MONTH starts.

## Who reads the report

**The person responsible for receivables**, every day the playbook runs. The report is the run itself: open the run in the playbook run log and go through the logs of these steps.

| Step | Question |
|---|---|
| 40 | Which cards expire soon? |
| 80, 120 | Which invoices were moved to the other payment method? Open the CARD-CHARGE-RELEASE runs |
| 140 | Which charges have an unknown outcome? |
| 150 | Which batches has nobody started? |
| 160 | Which lines are still waiting, and why? |

Cards are shown only by `tokenReference`, the ID of the card record in Business Central. The log holds no card number and no card token. The playbook sends no e-mail and no message to customers.

Real charges are tested only against a mock of the card provider.

## is-IS — halda áfram með kortaskuldfærslur, losa ógreidda reikninga og gefa skýrslu

Keðjan heldur áfram með kortabunka sem hafa verið ræstir. Hún skuldfærir línur sem komið er að því að reyna aftur, færir reikninga sem kortið getur ekki greitt á annan greiðsluhátt og telur upp það sem fólk þarf að skoða. Hún **tekur aldrei nýtt val**; það gerir [CARD-CHARGE-MONTH](../CARD-CHARGE-MONTH/README.md). Bifrost Iceland Treasury þarf að vera uppsett.

**Áður en þú byrjar**

- **Heimildir** notandans sem keðjan keyrir á: `BIFROST TCharge ori` (skuldfærsla), `BIFROST TToken ori` (lestur kortalista), almennt heimildasett Bifrost Iceland Treasury og heimildasett til að keyra keðjur. Losun breytir greiðsluhætti á viðskiptamannafærslum.
- **Fyrsta keyrslan losar líka gamlar línur.** Allar línur með stöðuna Failed eru losaðar, einnig úr bunkum sem urðu til áður en keðjan var sett upp. Farðu fyrst yfir þær með `IcelandTreasury.CardCharge.List`.
- **Haldið er áfram með bunka sem ræstur var handvirkt**, sama hver ræsti hann. Sagt er frá bunka sem enginn hefur ræst en hann er aldrei ræstur.

**Færibreytur**

- `paymentMethodCode`: **nauðsynleg.** Greiðsluhátturinn sem losaðir reikningar fá. Undanskildu hann í `tableView` í CARD-CHARGE-MONTH. Vanti hann stöðvast keyrslan sem Failed áður en nokkuð er lesið eða skuldfært.
- `dueDate`: nýr gjalddagi (`YYYY-MM-DD`) losaðra reikninga. Autt gildi heldur gjalddaga reikningsins.
- `expiringFrom` og `expiringTo`: mánuðir á sniðinu `YYYY-MM`, báðir meðtaldir, fyrir lista yfir kort sem renna út. **Þú þarft að breyta þeim**, til dæmis mánaðarlega; keðjan reiknar þá ekki. Án `expiringTo` er listanum sleppt og það sést í annál skrefs 40. Án `expiringFrom` byrjar listinn á elsta mánuði. Iceland Treasury hafnar röngu gildi; höfnunin er í annál skrefs 40, skuldfærslur halda áfram og keyrslan endar sem Failed.

**Uppsetning.** Búðu fyrst til [CARD-CHARGE-RELEASE](../CARD-CHARGE-RELEASE/README.md); skref 80 og 120 kalla á hana. Búðu til skrefin í töflunum að ofan, límdu JSON-skrárnar í sniðmátin **í einni línu** og settu parameters.json í upphafsbeiðnina. Skilyrði, umbreytingarlínur, síðuskipting og aðrar stillingar eru í töflunum. Öll árangursskilyrði skrefs eru í sama skilyrðahópi.

**Hvað er skuldfært, losað eða aðeins tilkynnt**

- **Skuldfært:** línur í ræstum bunkum sem ekki hafa verið skuldfærðar, og línur sem má reyna aftur þegar biðtíminn er liðinn. Iceland Treasury ákveður hvenær það er.
- **Losað:** línur með stöðuna **Failed**, og línur sem má reyna aftur ef **allt** þetta á við: `statusReason` er `CARD_RETRY_DENIED`, `refusalCode` er 05 eða 51, `attemptCount` er 4 eða hærra og `retryAfter` er liðinn. Eigi aðeins sumt við er línan bara tilkynnt í skrefi 160.
- **Óþekkt niðurstaða (Unknown):** **aldrei skuldfært aftur** og aldrei losað. Tilkynnt í skrefi 140. Fáðu staðfest hjá kortaþjónustunni hvort greiðslan var tekin.
- **Bunki sem enginn hefur ræst:** tilkynntur í skrefi 150, aldrei ræstur.

Losun innheimtir ekkert. Reikningurinn er áfram opinn með nýja greiðsluhættinum og fer úr bunkanum. Viðskiptamaður með nokkra reikninga í bunka er skuldfærður einu sinni fyrir þá alla og losun einnar línu losar þá alla. Næsta lína hans finnur þá ekkert til að losa: CARD-CHARGE-RELEASE sleppir skrefi 20, keyrir ekki losun í skrefi 30 og endar sem Completed.

**Þegar eitthvað er að**

- **Notandinn má ekki lesa kort eða skuldfæra:** keyrslan endar strax sem **Failed** og ástæðan er í skrefaannálnum. Ekki er reynt aftur í sömu keyrslu. Næsta tímasetta keyrsla fer af stað eins og venjulega. Kortalistinn er lesinn fyrst, svo vanti `BIFROST TToken ori` stöðvast keyrslan áður en nokkuð er skuldfært.
- **Losun er hafnað:** línan helst óbreytt, aðrar línur eru samt losaðar og keyrslan endar sem Failed.
- **Fleiri en 100 atriði:** listarnir eru lesnir síðu fyrir síðu til enda. Run skuldfærir áfram mest 100 viðskiptamenn í hverjum bunka í einni keyrslu. Losun styttir listann sem línan kom úr, svo keyrsla getur hlaupið yfir jafnmargar línur og hún losaði; næsta keyrsla tekur þær.

**Tímasetning.** Einu sinni á dag með `Orchestrator.Playbook.Schedule` og `retryPolicy` **Never**. Keyrsla næsta dags er endurtekningin. Láttu daglegri keyrslu ljúka áður en CARD-CHARGE-MONTH byrjar.

**Hver les skýrsluna.** **Sá sem ber ábyrgð á viðskiptakröfum**, alla daga sem keðjan keyrir. Skýrslan er keyrslan sjálf: opnaðu hana í keyrsluannál keðja og farðu yfir skref 40 (kort sem renna út), 80 og 120 (losaðir reikningar, sjá keyrslur CARD-CHARGE-RELEASE), 140 (óþekkt niðurstaða), 150 (bunkar sem enginn hefur ræst) og 160 (línur sem bíða). Kort sjást aðeins sem `tokenReference`, auðkenni kortafærslunnar í Business Central. Í annálnum er hvorki kortanúmer né kortatóki. Keðjan sendir hvorki tölvupóst né skilaboð til viðskiptamanna.

Skuldfærsla er aðeins prófuð á móti hermi af kortaþjónustunni.
