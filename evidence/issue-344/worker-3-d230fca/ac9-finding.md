Sindri (worker-3), verify-close follow-up for #344 under [ruling 7866701412, answer 2](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/344#issuecomment-7866701412).

AC9's documentation requirement is met per the ruling. Fresh English list-marks and refused-open footage was captured on own tenant `w129-13`. The fresh Icelandic footage remains outstanding.

Pinned Orchestrator `d230fca1d6962a895e77057b62967aef0fddb079`, Foundation `fde801659fa044a5bcffc120076f3adfd4003f6a`; own Orchestrator app/tests `28.0.9.1303`, Foundation app/tests `28.0.26.1303`.

The English list showed open test table 96450 and restricted Foundation Setup table 10077901. Opening the latter in the worksheet was refused before rows were displayed. Capture started only after the test login completed; credentials and sign-in were not recorded.

The attempted language change reused an English browser context and navigated with `language=is-IS`. The list still had English captions; the harness stopped with:
```text
List language mismatch 1039
```
This does not establish a product translation defect: the checked-in is-IS XLF contains the expected translated labels. No Icelandic clip was accepted or fabricated. Work stopped after the separate AC2 timing command hit the same disabled-control timeout twice. A prepared fresh Icelandic-context step was never executed.

Next verification should establish and assert session language 1039 before recording, then capture the list marks and one refused open on the same pinned build. Restore any changed test-user language setting afterwards. Attach both-language clips to #344; the English partial clip from this run is retained with its verify-close evidence.

Acceptance: fresh 1039 list/refusal footage with visibly Icelandic captions and refusal text, plus the 1033 clip, attached to the verify-close comment. No dependency on the separate docs promotion issue #439 is introduced.
