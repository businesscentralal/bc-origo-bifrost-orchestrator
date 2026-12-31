# CARD-CHARGE-RELEASE — release one invoice line

[CARD-CHARGE-DAILY](../CARD-CHARGE-DAILY/README.md) calls this playbook once for each invoice line it may release. It finds the line, then reads it again and releases it in one transaction. It is **never scheduled**, never selects and never charges, and it handles one line in each call. It needs Bifrost Iceland Treasury.

**Create it before CARD-CHARGE-DAILY**, with the playbook code `CARD-CHARGE-RELEASE`. The user needs the same permissions as CARD-CHARGE-DAILY.

## Steps

Paste each JSON file into the step's Request Template, **on one line**.

| Step | Description (en-US / is-IS) | Message type | Template | Commit After Step | Next success / failure |
|---|---|---|---|---|---|
| 10 | Find the line / Finna línuna | `IcelandTreasury.CardCharge.List` | [step10.json](step10.json) | on | 20 / 0 |
| 20 | Read the line again / Lesa línuna aftur | `IcelandTreasury.CardCharge.List` | [step20.json](step20.json) | **off** | 0 / 0 |
| 30 | Release the invoice / Losa reikninginn | `IcelandTreasury.CardCharge.Cancel` | [step30.json](step30.json) | on | 0 / 0 |

Steps 10 and 20 need **Result Log Paths** `total,lines`. Steps 10 and 30 have the Success condition `status` **Equals** `Success`. Step 20 has the Success conditions below instead.

Steps 20 and 30 form one commit group, in step-number order. The reread and release run in one transaction for this invoice line, with one commit after the group succeeds; a failed release rolls the group back. Keep this group in the helper, outside DAILY's paged blocks.

Step 20 has two groups of **Start conditions**. The group runs when all conditions of one alternative hold:

| Group | Conditions |
|---|---|
| 1 | `10.total` **Equals** `1`; `_initial.lineStatus` **Equals** `Failed` |
| 2 | `10.total` **Equals** `1`; `10.lines[0].statusReason` **Equals** `CARD_RETRY_DENIED`; `10.lines[0].attemptCount` **GreaterOrEqual** `4` |

Start conditions belong on step 20, the first member of the commit group: only that member's Start conditions are read. Step 30 has no Start conditions. A line that is already released is no longer listed by step 10. Step 20 is then skipped, step 30 is not reached, and the playbook ends Completed.

Step 20 has these two groups of **Success conditions**, reading its own response without a step-number prefix:

| Group | Conditions |
|---|---|
| 1 | `status` **Equals** `Success`; `total` **Equals** `1`; `lines[0].status` **Equals** `Failed` |
| 2 | `status` **Equals** `Success`; `total` **Equals** `1`; `lines[0].statusReason` **Equals** `CARD_RETRY_DENIED`; `lines[0].attemptCount` **GreaterOrEqual** `4` |

Do not add a separate group containing only `status` Equals `Success`: either group is enough to pass. If the line changes between steps 10 and 20 so it no longer meets either rule, step 20 fails, nothing is released, the helper and DAILY end Failed, other lines still run, and the next DAILY run reads the list again. A refused release at step 30 also ends the helper and DAILY as Failed.

## is-IS — losa eina reikningslínu

[CARD-CHARGE-DAILY](../CARD-CHARGE-DAILY/README.md) kallar á þessa keðju einu sinni fyrir hverja reikningslínu sem má losa. Keðjan finnur línuna, les hana síðan aftur og losar hana í einni færslu. Hún er **aldrei tímasett**, velur aldrei og skuldfærir aldrei, og hún meðhöndlar eina línu í hverju kalli. Bifrost Iceland Treasury þarf að vera uppsett.

**Búðu hana til á undan CARD-CHARGE-DAILY** með keðjukóðann `CARD-CHARGE-RELEASE`. Notandinn þarf sömu heimildir og fyrir CARD-CHARGE-DAILY.

**Skref.** Búðu til skref 10 (Finna línuna), 20 (Lesa línuna aftur) og 30 (Losa reikninginn) samkvæmt töflunni að ofan. Límdu JSON-skrárnar í sniðmátin **í einni línu**. Skref 10 og 20 þurfa **Result Log Paths** `total,lines`. Árangursskilyrði skrefa 10 og 30 er `status` **Equals** `Success`; skref 20 hefur þess í stað tvo hópa árangursskilyrða samkvæmt seinni skilyrðatöflunni.

Hafðu **Bóka eftir skref** (**Commit After Step**) virkt í skrefum 10 og 30 en óvirkt í skrefi 20. Næsta skref við árangur er 20 í skrefi 10; allir aðrir reitir fyrir næsta skref eru 0. Skref 20 og 30 mynda einn hóp í skrefnúmeraröð. Endurlestur og losun fara fram í einni færslu fyrir þessa reikningslínu og breytingar eru bókaðar einu sinni þegar hópurinn tekst. Mistakist losun er breytingum hópsins bakkað. Hafðu hópinn í hjálparkeðjunni, utan síðuskiptra hluta DAILY.

Upphafsskilyrði skrefs 20 eru í fyrri skilyrðatöflunni; hópurinn keyrir þegar öll skilyrði annars hópsins standast. Þau verða að vera á skrefi 20, fyrsta skrefi hópsins, því aðeins upphafsskilyrði þess eru lesin. Skref 30 hefur engin upphafsskilyrði. Lína sem þegar hefur verið losuð er ekki lengur á lista skrefs 10. Skrefi 20 er þá sleppt, skref 30 keyrir ekki og keðjan endar sem Completed.

Árangursskilyrði skrefs 20 lesa svar skrefsins sjálfs, án skrefnúmers í slóð, samkvæmt seinni skilyrðatöflunni. Ekki bæta við sérstökum hópi sem inniheldur aðeins `status` Equals `Success`: nóg er að annar hópurinn standist. Breytist línan milli skrefa 10 og 20 þannig að hún uppfylli hvoruga regluna mistekst skref 20, ekkert er losað, hjálparkeðjan og DAILY enda sem Failed, aðrar línur keyra áfram og næsta DAILY-keyrsla les listann aftur. Sé losun hafnað í skrefi 30 enda hjálparkeðjan og DAILY einnig sem Failed.
