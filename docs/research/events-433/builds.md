# Compiler records — #433

The research/source snapshots are compiled as disposable apps only. Product and per-tenant test app builds are additional unchanged-main checks, not clean warning-free builds. The initial wrong analyzer-directory attempt and the attempt to apply AppSourceCop to a non-AppSource test fixture were corrected; neither is presented as passing validation. No compiler diagnostic was suppressed.

## compile.log

```text
Microsoft (R) AL Compiler version 30.0.42.60748
Copyright (C) Microsoft Corporation. All rights reserved

Compilation started for project 'X433 Research Worker5' containing '26' files at '14:07:59.081'.


Compilation ended at '14:08:12.319'.
```

## provider-compile.log

```text
Microsoft (R) AL Compiler version 30.0.42.60748
Copyright (C) Microsoft Corporation. All rights reserved

Compilation started for project 'X433 Provider Worker5' containing '2' files at '14:08:42.062'.


Compilation ended at '14:08:55.076'.
```

Product/test warnings and their containing objects are listed in [baseline-diagnostics.md](baseline-diagnostics.md). All paths identify local project inputs, not deployment targets.
