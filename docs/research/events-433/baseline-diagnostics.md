# Unchanged main: local compiler diagnostics

The research apps compile with 0 errors and 0 warnings. An additional compile of the unchanged repository app/test projects used the exact mandated compiler, downloaded BC 29 symbols, CodeCop/UICop (plus AppSourceCop for the product only). The product has the pre-existing diagnostics below. No suppression, AL source, permission set or manifest change was made. These are not presented as a clean product build. The Architect [accepted these 36 enumerated AL0432 warnings for PR #444](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/pull/444#issuecomment-7954903991) and [directed handover with the same evidence](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/pull/444#issuecomment-7954905115). That PR subsequently merged; the acceptance is scoped to PR #444 and does not extend to later product changes.

```json
{
  "app": {
    "errors": 0,
    "warnings": 29,
    "diagnostics": [
      {
        "code": "AL0432",
        "file": "app/src/BIFROSTPlaybAdm.PermissionSet.al",
        "line": 34,
        "column": 15,
        "object": "BIFROST PlaybAdm ori",
        "message": "Table 'Copy Plan ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/BIFROSTPlaybAdm.PermissionSet.al",
        "line": 35,
        "column": 14,
        "object": "BIFROST PlaybAdm ori",
        "message": "Page 'Copy Plans ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/BIFROSTPlaybAdm.PermissionSet.al",
        "line": 36,
        "column": 14,
        "object": "BIFROST PlaybAdm ori",
        "message": "Page 'Copy Plan Card ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/BIFROSTPlaybAdm.PermissionSet.al",
        "line": 37,
        "column": 14,
        "object": "BIFROST PlaybAdm ori",
        "message": "Page 'Copy Plan Fields ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/BIFROSTPlaybAdm.PermissionSet.al",
        "line": 38,
        "column": 19,
        "object": "BIFROST PlaybAdm ori",
        "message": "Table 'Copy Plan ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/BIFROSTPlaybAdm.PermissionSet.al",
        "line": 39,
        "column": 19,
        "object": "BIFROST PlaybAdm ori",
        "message": "Table 'Copy Plan Field ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/BIFROSTPlaybAdm.PermissionSet.al",
        "line": 41,
        "column": 15,
        "object": "BIFROST PlaybAdm ori",
        "message": "Table 'Copy Field Mapping ori' is marked for removal. Reason: Use Copy Field Rule ori; legacy lines are converted by the upgrade for issue #301.. Tag: 28.0.8.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/BIFROSTPlaybAdm.PermissionSet.al",
        "line": 43,
        "column": 19,
        "object": "BIFROST PlaybAdm ori",
        "message": "Table 'Copy Field Mapping ori' is marked for removal. Reason: Use Copy Field Rule ori; legacy lines are converted by the upgrade for issue #301.. Tag: 28.0.8.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/BIFROSTPlaybVw.PermissionSet.al",
        "line": 42,
        "column": 15,
        "object": "BIFROST PlaybVw ori",
        "message": "Table 'Copy Plan ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/BIFROSTPlaybVw.PermissionSet.al",
        "line": 43,
        "column": 14,
        "object": "BIFROST PlaybVw ori",
        "message": "Page 'Copy Plans ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/BIFROSTPlaybVw.PermissionSet.al",
        "line": 44,
        "column": 14,
        "object": "BIFROST PlaybVw ori",
        "message": "Page 'Copy Plan Card ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/BIFROSTPlaybVw.PermissionSet.al",
        "line": 45,
        "column": 14,
        "object": "BIFROST PlaybVw ori",
        "message": "Page 'Copy Plan Fields ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/BIFROSTPlaybVw.PermissionSet.al",
        "line": 46,
        "column": 19,
        "object": "BIFROST PlaybVw ori",
        "message": "Table 'Copy Plan ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/BIFROSTPlaybVw.PermissionSet.al",
        "line": 47,
        "column": 19,
        "object": "BIFROST PlaybVw ori",
        "message": "Table 'Copy Plan Field ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/DataCopy/CopyTableMapping.Table.al",
        "line": 860,
        "column": 160,
        "object": "Copy Table Mapping ori",
        "message": "Table 'Copy Field Mapping ori' is marked for removal. Reason: Use Copy Field Rule ori; legacy lines are converted by the upgrade for issue #301.. Tag: 28.0.8.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/DataCopy/CopyTableMapping.Table.al",
        "line": 866,
        "column": 139,
        "object": "Copy Table Mapping ori",
        "message": "Table 'Copy Field Mapping ori' is marked for removal. Reason: Use Copy Field Rule ori; legacy lines are converted by the upgrade for issue #301.. Tag: 28.0.8.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/DataCopy/CopyTableMapping.Table.al",
        "line": 322,
        "column": 30,
        "object": "Copy Table Mapping ori",
        "message": "Table 'Copy Field Mapping ori' is marked for removal. Reason: Use Copy Field Rule ori; legacy lines are converted by the upgrade for issue #301.. Tag: 28.0.8.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/JobQueue/BIFROSTOrchestr.PermissionSet.al",
        "line": 24,
        "column": 14,
        "object": "BIFROST Orchestr ori",
        "message": "Page 'Copy Plans ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/JobQueue/BIFROSTOrchestr.PermissionSet.al",
        "line": 25,
        "column": 14,
        "object": "BIFROST Orchestr ori",
        "message": "Page 'Copy Plan Card ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/JobQueue/BIFROSTOrchestr.PermissionSet.al",
        "line": 26,
        "column": 14,
        "object": "BIFROST Orchestr ori",
        "message": "Page 'Copy Plan Fields ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/JobQueue/BIFROSTOrchestr.PermissionSet.al",
        "line": 27,
        "column": 19,
        "object": "BIFROST Orchestr ori",
        "message": "Table 'Copy Plan ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/JobQueue/BIFROSTOrchestr.PermissionSet.al",
        "line": 28,
        "column": 19,
        "object": "BIFROST Orchestr ori",
        "message": "Table 'Copy Plan Field ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/JobQueue/BIFROSTOrchMgt.PermissionSet.al",
        "line": 22,
        "column": 14,
        "object": "BIFROST OrchMgt ori",
        "message": "Page 'Copy Plans ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/JobQueue/BIFROSTOrchMgt.PermissionSet.al",
        "line": 23,
        "column": 14,
        "object": "BIFROST OrchMgt ori",
        "message": "Page 'Copy Plan Card ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/JobQueue/BIFROSTOrchMgt.PermissionSet.al",
        "line": 24,
        "column": 14,
        "object": "BIFROST OrchMgt ori",
        "message": "Page 'Copy Plan Fields ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/JobQueue/BIFROSTOrchMgt.PermissionSet.al",
        "line": 25,
        "column": 19,
        "object": "BIFROST OrchMgt ori",
        "message": "Table 'Copy Plan ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/JobQueue/BIFROSTOrchMgt.PermissionSet.al",
        "line": 26,
        "column": 19,
        "object": "BIFROST OrchMgt ori",
        "message": "Table 'Copy Plan Field ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/JobQueue/BIFROSTOrchMgt.PermissionSet.al",
        "line": 28,
        "column": 15,
        "object": "BIFROST OrchMgt ori",
        "message": "Table 'Copy Field Mapping ori' is marked for removal. Reason: Use Copy Field Rule ori; legacy lines are converted by the upgrade for issue #301.. Tag: 28.0.8.0."
      },
      {
        "code": "AL0432",
        "file": "app/src/JobQueue/BIFROSTOrchMgt.PermissionSet.al",
        "line": 30,
        "column": 19,
        "object": "BIFROST OrchMgt ori",
        "message": "Table 'Copy Field Mapping ori' is marked for removal. Reason: Use Copy Field Rule ori; legacy lines are converted by the upgrade for issue #301.. Tag: 28.0.8.0."
      }
    ]
  },
  "testApp": {
    "errors": 0,
    "warnings": 7,
    "diagnostics": [
      {
        "code": "AL0432",
        "file": "test/test/CopyMappingAuthorTestsori.Codeunit.al",
        "line": 272,
        "column": 30,
        "object": "Copy Mapping Author Tests ori",
        "message": "Table 'Copy Field Mapping ori' is marked for removal. Reason: Use Copy Field Rule ori; legacy lines are converted by the upgrade for issue #301.. Tag: 28.0.8.0."
      },
      {
        "code": "AL0432",
        "file": "test/test/DataCopyReadTestsori.Codeunit.al",
        "line": 243,
        "column": 24,
        "object": "Data Copy Read Tests ori",
        "message": "Table 'Copy Field Mapping ori' is marked for removal. Reason: Use Copy Field Rule ori; legacy lines are converted by the upgrade for issue #301.. Tag: 28.0.8.0."
      },
      {
        "code": "AL0432",
        "file": "test/test/DataCopyReadTestsori.Codeunit.al",
        "line": 400,
        "column": 24,
        "object": "Data Copy Read Tests ori",
        "message": "Table 'Copy Field Mapping ori' is marked for removal. Reason: Use Copy Field Rule ori; legacy lines are converted by the upgrade for issue #301.. Tag: 28.0.8.0."
      },
      {
        "code": "AL0432",
        "file": "test/test/DataCopyReadTestsori.Codeunit.al",
        "line": 466,
        "column": 24,
        "object": "Data Copy Read Tests ori",
        "message": "Table 'Copy Field Mapping ori' is marked for removal. Reason: Use Copy Field Rule ori; legacy lines are converted by the upgrade for issue #301.. Tag: 28.0.8.0."
      },
      {
        "code": "AL0432",
        "file": "test/test/DataCopyTestsori.Codeunit.al",
        "line": 66,
        "column": 24,
        "object": "Data Copy Tests ori",
        "message": "Table 'Copy Field Mapping ori' is marked for removal. Reason: Use Copy Field Rule ori; legacy lines are converted by the upgrade for issue #301.. Tag: 28.0.8.0."
      },
      {
        "code": "AL0432",
        "file": "test/test/OverviewNavigationTestsori.Codeunit.al",
        "line": 312,
        "column": 32,
        "object": "Overview Navigation Tests ori",
        "message": "Page 'Copy Plan Card ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      },
      {
        "code": "AL0432",
        "file": "test/test/OverviewNavigationTestsori.Codeunit.al",
        "line": 421,
        "column": 78,
        "object": "Overview Navigation Tests ori",
        "message": "Page 'Copy Plan Card ori' is marked for removal. Reason: Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.. Tag: 28.0.9.0."
      }
    ]
  }
}
```
