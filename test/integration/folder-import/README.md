# Folder-import acceptance fixture (#362)

```sh
python3 test/integration/folder-import/prepare.py /workspace/private/folder-import-test
# Compile that project with alc and downloaded symbols for Foundation, Orchestrator,
# Attachments 28.3.5.0 and Attachments - Tests 28.3.5.0, plus Microsoft test libraries.
# Publish your own builds on your own tenant only. Run codeunit 96466 with
# testIsolation Disabled and testFunction Folder362_*.
```

The normal test app keeps its existing dependency boundary. The optional blocks live in non-AL `*.fragment.txt` files so the normal CI inventory counts only compiled tests. `prepare.py` restores them at their source markers in its private project copy. The optional full-test-app variant enables `FOLDER_IMPORT_INTEGRATION` and adds the two Attachments dependencies. It uses the same extension ID as the normal test app and replaces it on the owned tenant. No CI settings change. Existing tests remain compiled in both variants. There are no free test codeunit IDs, so #362 extends import-chain codeunit 96466 and its existing fixture 96462.

The preparation script embeds the shipped five JSON requests. Tests build the steps and conditions from the README, then execute the real runner and real Import, Copy, Entry.Delete and Storage.Delete handlers. Attachments #282's External 282 connector holds file state in memory across database rollbacks. The test-only table-event fixture configures its refusal immediately after file 2's target write, then restores it for file 3. No live provider runs. Both languages are explicit test entry points; global language and the fixture switch are restored after every successful scenario. A failing test requires running Folder362_Cleanup before leaving the tenant.

Assertions cover successful files and untouched .txt; invalid cell and delete refusal with later-file continuation; exact escaped folder paths in import/delete requests; root, one folder and empty result; pre-existing Data Exchange and staging rows; no leaked cell values in instance, logs or workspace. OPEN is used for scheduled imports. Full 10,000-item and live Azure runs are NOT_RUN per the ruling.
