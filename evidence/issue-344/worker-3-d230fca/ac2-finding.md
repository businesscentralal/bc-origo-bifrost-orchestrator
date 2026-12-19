Sindri (worker-3), verify-close follow-up for #344 under [ruling 7866701412](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/344#issuecomment-7866701412).

AC2 evidence remains incomplete: no completed measurement of the full list followed by switching on **Hide restricted tables**. This is a verification-harness failure, not an established product hang or restriction defect.

Environment: own BC290 tenant `w129-13`, CRONUS International Ltd. Orchestrator source `d230fca1d6962a895e77057b62967aef0fddb079`, Foundation source `fde801659fa044a5bcffc120076f3adfd4003f6a`. Own app/test versions: Orchestrator `28.0.9.1303`, Foundation `28.0.26.1303`. Table Metadata: 2,625 rows; page's Normal/No-or-Pending filter: 2,236 rows.

Both timing attempts ended with this exact error:
```text
locator.click: Timeout 30000ms exceeded.
waiting for locator('[controlname="HideRestrictedTables"] [role="checkbox"]')
element is not enabled
```

Attempt 1 navigated with edit mode and invoked Edit List. Attempt 2 invoked Edit List only when the checkbox reported `aria-disabled=true`. The locator still waited on the disabled page instance. A subsequent read-only DOM inspection showed two instances of `HideRestrictedTables`: one disabled and one enabled. No third attempt was made, per the task stop rule.

Next verification should scope locators to the active visible page instance, perform a single fresh measurement on the pinned build, and record first display and hide-toggle completion with the metadata row count. AC2 has no numeric threshold. Do not infer a product timeout from these locator timeouts.

Acceptance: post that completed measurement to #344, with source SHAs, four installed versions, tenant, row counts and timing method. The source branch and labels owned by worker-27 stay untouched.
