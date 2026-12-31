# CARD-CHARGE-RELEASE — release one invoice line

[CARD-CHARGE-DAILY](../CARD-CHARGE-DAILY/README.md) calls this playbook once for each invoice line it may release. It reads the line again and then releases it. It is **never scheduled**, never selects and never charges, and it handles one line in each call. It needs Bifrost Iceland Treasury.

**Create it before CARD-CHARGE-DAILY**, with the playbook code `CARD-CHARGE-RELEASE`. The user needs the same permissions as CARD-CHARGE-DAILY.

## Steps

Paste each JSON file into the step's Request Template, **on one line**. Both steps have the Success condition `status` **Equals** `Success`.

| Step | Description (en-US / is-IS) | Message type | Template | Next success / failure |
|---|---|---|---|---|
| 10 | Read the line again / Lesa línuna aftur | `IcelandTreasury.CardCharge.List` | [step10.json](step10.json) | 0 / 0 |
| 20 | Release the invoice / Losa reikninginn | `IcelandTreasury.CardCharge.Cancel` | [step20.json](step20.json) | 0 / 0 |

Step 10 needs **Result Log Paths** `total,lines`: the conditions of step 20 read them.

Turn **Commit After Step** off on step 10 and leave it on on step 20. Leave both next-step fields at 0 on both steps: the commit group continues by step number from 10 to 20. The reread and release then run in one transaction for this invoice line, with one commit after the group succeeds; a failed release rolls the group back. Keep this group in the helper, outside DAILY's paged blocks.

Step 20 has two groups of Start conditions. It runs when all conditions of one group hold:

| Group | Conditions |
|---|---|
| 1 | `10.total` **Equals** `1`; `_initial.lineStatus` **Equals** `Failed` |
| 2 | `10.total` **Equals** `1`; `10.lines[0].statusReason` **Equals** `CARD_RETRY_DENIED`; `10.lines[0].attemptCount` **GreaterOrEqual** `4` |

A line that is already released is no longer listed. Step 20 is then skipped and the playbook ends Completed. A refused release ends it as Failed.

## is-IS — losa eina reikningslínu

[CARD-CHARGE-DAILY](../CARD-CHARGE-DAILY/README.md) kallar á þessa keðju einu sinni fyrir hverja reikningslínu sem má losa. Keðjan les línuna aftur og losar hana svo. Hún er **aldrei tímasett**, velur aldrei og skuldfærir aldrei, og hún meðhöndlar eina línu í hverju kalli. Bifrost Iceland Treasury þarf að vera uppsett.

**Búðu hana til á undan CARD-CHARGE-DAILY** með keðjukóðann `CARD-CHARGE-RELEASE`. Notandinn þarf sömu heimildir og fyrir CARD-CHARGE-DAILY.

**Skref.** Skref 10 (Lesa línuna aftur) og skref 20 (Losa reikninginn) eru í töflunni að ofan. Skref 10 þarf **Result Log Paths** `total,lines`, því skilyrði skrefs 20 lesa þau. Límdu JSON-skrárnar í sniðmátin **í einni línu**. Upphafsskilyrði skrefs 20 eru í tveimur skilyrðahópum; skrefið keyrir þegar öll skilyrði annars hópsins standast.

Slökktu á **Bóka eftir skref** (**Commit After Step**) í skrefi 10 og hafðu kveikt á því í skrefi 20. Hafðu báða reitina fyrir næsta skref 0 í báðum skrefum: hópurinn heldur áfram eftir skrefnúmeri úr 10 í 20. Endurlestur og losun fara þá fram í einni færslu fyrir þessa reikningslínu og breytingar eru bókaðar einu sinni þegar hópurinn tekst. Mistakist losun er breytingum hópsins bakkað. Hafðu hópinn í hjálparkeðjunni, utan síðuskiptra hluta DAILY.

Lína sem þegar hefur verið losuð er ekki lengur á listanum. Skrefi 20 er þá sleppt og keðjan endar sem Completed. Sé losun hafnað endar hún sem Failed.
