<#
.SYNOPSIS
    Fails when the app declares anything obsolete, or hides a warning about obsolete base-app code.

.DESCRIPTION
    Foundation goes to AppSource with no obsolete object, field, control or procedure of its own (Gunnar, 01.10.2026:
    "there should not be any Obsolete object, field or control in the app we are working on for appsource"). That rule is
    about OUR declarations. A thing that is no longer wanted is deleted in one step. This guard keeps it that way.

    It reads every .al file under the app folder and fails on any line that

      - declares ObsoleteState, ObsoleteReason or ObsoleteTag (property syntax, "ObsoleteState = Pending;"),
      - carries an [Obsolete( ... )] attribute, or
      - disables the warning AL0432 (obsolete pending) or AL0667 (obsolete removed) with #pragma warning disable,
        except for the allowed pragmas below.

    The allowed VAT pragma (the allow-list $AllowedPragmas, below): a "#pragma warning disable AL0432" that wraps ONLY the
    declaration of a variable of type Record "VAT Amount Line" temporary, in a file listed in the allow-list, closed on
    the next line by "#pragma warning restore AL0432". Gunnar, 01.10.2026: "the Obsolete on VAT Amount Line is because
    Microsoft is changing the table to temporary. We still use it." The pragma is kept as a defensive guard: table 290 is
    already TableType = Temporary in BC 28.5 and has no ObsoleteState, so the pragma suppresses nothing today. Any other
    AL0432/AL0667 pragma that is not in $AllowedGrantPragmas fails, and so does a second VAT
    pragma in a listed file, a pragma that wraps more than that one declaration, and a pragma with another warning number
    in the same list.

    Two exact allow-lists cover declarations that Gunnar and the Architect approved (see the source links at each list):
    $AllowedDeclarations pins each approved ObsoleteState/ObsoleteReason/ObsoleteTag or [Obsolete] line by app-relative
    path, line and complete trimmed text (#301, #286, the five #331 API pages and #350), and $AllowedGrantPragmas pins each
    approved single-line triple "#pragma warning disable AL0432" / one existing line / "#pragma warning restore AL0432" by
    path, closing line and complete text (#331, #350 and #447: permission grants, one variable and two event signatures).
    A changed, moved, duplicate or unlisted line fails, and so does a triple that encloses more than its one line or names
    another warning (AL0667, or a combined list).

    The allow-list must stay honest: an entry whose file is missing, or whose file no longer holds the allowed pragma,
    is stale and fails. Remove the entry together with the pragma, at the next application version bump in app/app.json, or
    earlier if a compile without the pragma is identical.

    These are not declarations and are not reported: the runtime filters on the system tables, such as
    TableField.SetRange(ObsoleteState, TableField.ObsoleteState::No) or TableMetadata.SetFilter(ObsoleteState, ...), because
    the property name is not at the start of the statement. Comment lines and text inside string literals are ignored.

.PARAMETER AppFolder
    The AL app folder (default: ../app next to this script).

.PARAMETER SelfTest
    Runs the guard against a small synthetic app and checks that it reports every kind of declaration and pragma, accepts
    the allowed VAT Amount Line pragma, rejects every other AL0432 pragma, reports a stale allow-list entry, and reports
    nothing for the runtime filters. It then rebuilds the real $AllowedDeclarations and $AllowedGrantPragmas entries in a
    synthetic app, checks that they pass, and checks that changed text/path/line, missing entries/files, an extra enclosed
    grant, duplicate or unlisted triples, AL0667 and a combined warning list fail. Exits 1 when it does not.

.EXAMPLE
    ./tools/Test-NoObsolete.ps1
#>
param(
    [string]$AppFolder = (Join-Path $PSScriptRoot '..\app'),
    [switch]$SelfTest
)

$ErrorActionPreference = 'Stop'

# The allow-list. File is relative to the app folder, with forward slashes. Each entry allows exactly ONE pragma pair
# around a "Record "VAT Amount Line" temporary" variable declaration. Delete the entry together with the pragma.
$AllowedPragmas = @()

# Exactly the five #301 declarations and fifteen #286 declarations approved by Gunnar and the Architect:
# Architect ruling 7565917781: released Internal tables 10035577/10035578 stay Pending under the schema rule;
# public released pages 10035580/10035604/10035608 stay Pending too (PR #337 CI confirmation 7640934015).
# Match path, line and full text; changed or missing declarations fail as stale entries.
$AllowedDeclarations = @(
    @{ File = 'src/DataCopy/CopyFieldMapping.Table.al'; Line = 16; Text = 'ObsoleteState = Pending;' }
    @{ File = 'src/DataCopy/CopyFieldMapping.Table.al'; Line = 17; Text = "ObsoleteReason = 'Use Copy Field Rule ori; legacy lines are converted by the upgrade for issue #301.';" }
    @{ File = 'src/DataCopy/CopyFieldMapping.Table.al'; Line = 18; Text = "ObsoleteTag = '28.0.8.0';" }
    @{ File = 'src/DataCopy/CopyTableMapping.Table.al'; Line = 861; Text = "[Obsolete('Use the Copy Field Rule ori replacement event (#301).', '28.0.8.0')]" }
    @{ File = 'src/DataCopy/CopyTableMapping.Table.al'; Line = 870; Text = "[Obsolete('Use the Copy Field Rule ori replacement event (#301).', '28.0.8.0')]" }
    # Exactly the fifteen #331 declarations (five API pages x lines 23-25), bounded by the Architect CI confirmation for
    # PR #333 / issue #331: https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/pull/333#issuecomment-7630311053
    # If main's version changes before merge, align the five tags and these five tag texts with #331 AC1; nothing broader.
    @{ File = 'src/JobQueue/API/Categories.Page.al'; Line = 23; Text = 'ObsoleteState = Pending;' }
    @{ File = 'src/JobQueue/API/Categories.Page.al'; Line = 24; Text = "ObsoleteReason = 'Feature Apps expose no API endpoints. Use the Orchestrator message types through Bifröst Foundation instead. Removal follow-up: businesscentralal/bc-origo-bifrost-orchestrator#332.';" }
    @{ File = 'src/JobQueue/API/Categories.Page.al'; Line = 25; Text = "ObsoleteTag = '28.0.9.0';" }
    @{ File = 'src/JobQueue/API/EntriesAPI.Page.al'; Line = 23; Text = 'ObsoleteState = Pending;' }
    @{ File = 'src/JobQueue/API/EntriesAPI.Page.al'; Line = 24; Text = "ObsoleteReason = 'Feature Apps expose no API endpoints. Use the Orchestrator message types through Bifröst Foundation instead. Removal follow-up: businesscentralal/bc-origo-bifrost-orchestrator#332.';" }
    @{ File = 'src/JobQueue/API/EntriesAPI.Page.al'; Line = 25; Text = "ObsoleteTag = '28.0.9.0';" }
    @{ File = 'src/JobQueue/API/LogEntry.Page.al'; Line = 23; Text = 'ObsoleteState = Pending;' }
    @{ File = 'src/JobQueue/API/LogEntry.Page.al'; Line = 24; Text = "ObsoleteReason = 'Feature Apps expose no API endpoints. Use the Orchestrator message types through Bifröst Foundation instead. Removal follow-up: businesscentralal/bc-origo-bifrost-orchestrator#332.';" }
    @{ File = 'src/JobQueue/API/LogEntry.Page.al'; Line = 25; Text = "ObsoleteTag = '28.0.9.0';" }
    @{ File = 'src/JobQueue/API/ScheduledEntryAPI.Page.al'; Line = 23; Text = 'ObsoleteState = Pending;' }
    @{ File = 'src/JobQueue/API/ScheduledEntryAPI.Page.al'; Line = 24; Text = "ObsoleteReason = 'Feature Apps expose no API endpoints. Use the Orchestrator message types through Bifröst Foundation instead. Removal follow-up: businesscentralal/bc-origo-bifrost-orchestrator#332.';" }
    @{ File = 'src/JobQueue/API/ScheduledEntryAPI.Page.al'; Line = 25; Text = "ObsoleteTag = '28.0.9.0';" }
    @{ File = 'src/JobQueue/API/SchedulerStatus.Page.al'; Line = 23; Text = 'ObsoleteState = Pending;' }
    @{ File = 'src/JobQueue/API/SchedulerStatus.Page.al'; Line = 24; Text = "ObsoleteReason = 'Feature Apps expose no API endpoints. Use the Orchestrator message types through Bifröst Foundation instead. Removal follow-up: businesscentralal/bc-origo-bifrost-orchestrator#332.';" }
    @{ File = 'src/JobQueue/API/SchedulerStatus.Page.al'; Line = 25; Text = "ObsoleteTag = '28.0.9.0';" }
    # Exactly the fifteen #286 declarations (Copy Plan tables 10035577/10035578 and pages 10035580/10035604/10035608)
    # approved by Gunnar and the Architect on main (https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/286).
    # Architect ruling 7565917781 keeps these released objects Pending under the schema rule.
    @{ File = 'src/CopyPlan/CopyPlan.Table.al'; Line = 8; Text = 'ObsoleteState = Pending;' }
    @{ File = 'src/CopyPlan/CopyPlan.Table.al'; Line = 9; Text = "ObsoleteReason = 'Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.';" }
    @{ File = 'src/CopyPlan/CopyPlan.Table.al'; Line = 10; Text = "ObsoleteTag = '28.0.9.0';" }
    @{ File = 'src/CopyPlan/CopyPlanField.Table.al'; Line = 8; Text = 'ObsoleteState = Pending;' }
    @{ File = 'src/CopyPlan/CopyPlanField.Table.al'; Line = 9; Text = "ObsoleteReason = 'Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.';" }
    @{ File = 'src/CopyPlan/CopyPlanField.Table.al'; Line = 10; Text = "ObsoleteTag = '28.0.9.0';" }
    @{ File = 'src/CopyPlan/CopyPlans.Page.al'; Line = 8; Text = 'ObsoleteState = Pending;' }
    @{ File = 'src/CopyPlan/CopyPlans.Page.al'; Line = 9; Text = "ObsoleteReason = 'Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.';" }
    @{ File = 'src/CopyPlan/CopyPlans.Page.al'; Line = 10; Text = "ObsoleteTag = '28.0.9.0';" }
    @{ File = 'src/CopyPlan/CopyPlanCard.Page.al'; Line = 8; Text = 'ObsoleteState = Pending;' }
    @{ File = 'src/CopyPlan/CopyPlanCard.Page.al'; Line = 9; Text = "ObsoleteReason = 'Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.';" }
    @{ File = 'src/CopyPlan/CopyPlanCard.Page.al'; Line = 10; Text = "ObsoleteTag = '28.0.9.0';" }
    @{ File = 'src/CopyPlan/CopyPlanFields.Page.al'; Line = 8; Text = 'ObsoleteState = Pending;' }
    @{ File = 'src/CopyPlan/CopyPlanFields.Page.al'; Line = 9; Text = "ObsoleteReason = 'Use Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get instead.';" }
    @{ File = 'src/CopyPlan/CopyPlanFields.Page.al'; Line = 10; Text = "ObsoleteTag = '28.0.9.0';" }
    # Exactly the twelve #350 declarations (table 10035538, pages 10035545/10035546, field 280 on Scheduled Entry ori),
    # Architect CI confirmation: https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/350#issuecomment-7682427249
    @{ File = 'src/JobQueue/Setup/ClientCredentials.Table.al'; Line = 12; Text = 'ObsoleteState = Pending;' }
    @{ File = 'src/JobQueue/Setup/ClientCredentials.Table.al'; Line = 13; Text = "ObsoleteReason = 'The Client Credentials feature is removed with the Orchestrator API pages (#331); scheduling runs in-process.';" }
    @{ File = 'src/JobQueue/Setup/ClientCredentials.Table.al'; Line = 14; Text = "ObsoleteTag = '28.0.9.0';" }
    @{ File = 'src/JobQueue/Setup/CredentialsCard.Page.al'; Line = 15; Text = 'ObsoleteState = Pending;' }
    @{ File = 'src/JobQueue/Setup/CredentialsCard.Page.al'; Line = 16; Text = "ObsoleteReason = 'The Client Credentials feature is removed with the Orchestrator API pages (#331); scheduling runs in-process.';" }
    @{ File = 'src/JobQueue/Setup/CredentialsCard.Page.al'; Line = 17; Text = "ObsoleteTag = '28.0.9.0';" }
    @{ File = 'src/JobQueue/Setup/CredentialsList.Page.al'; Line = 19; Text = 'ObsoleteState = Pending;' }
    @{ File = 'src/JobQueue/Setup/CredentialsList.Page.al'; Line = 20; Text = "ObsoleteReason = 'The Client Credentials feature is removed with the Orchestrator API pages (#331); scheduling runs in-process.';" }
    @{ File = 'src/JobQueue/Setup/CredentialsList.Page.al'; Line = 21; Text = "ObsoleteTag = '28.0.9.0';" }
    @{ File = 'src/JobQueue/Entries/ScheduledEntry.Table.al'; Line = 436; Text = 'ObsoleteState = Pending;' }
    @{ File = 'src/JobQueue/Entries/ScheduledEntry.Table.al'; Line = 437; Text = "ObsoleteReason = 'The Client Credentials feature is removed with the Orchestrator API pages (#331); scheduling runs in-process.';" }
    @{ File = 'src/JobQueue/Entries/ScheduledEntry.Table.al'; Line = 438; Text = "ObsoleteTag = '28.0.9.0';" }
)
# Exactly the eleven #331 single-grant AL0432 triples (disable / one existing obsolete API page grant / restore), same
# Architect CI confirmation: https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/pull/333#issuecomment-7630311053
# (lines repinned by #350 after its grant removals and by #447 after its insertions), plus the #350 triples for tabledata "Client Credentials ori" in
# BIFROSTOrchestr and for the table read and the two retired Credentials pages in BIFROSTOrchSet (permission coverage check) (AS0103 requires a grant; Architect CI confirmation https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/350#issuecomment-7682427249)
# The #447 triples stand in their own block at the end of the list.
# File is app-relative, Line is the line of the closing restore, Text is the complete trimmed text of the three lines.
# No file-wide pragma is allowed: a wider, narrower, duplicate, unlisted, changed or missing triple fails.
$AllowedGrantPragmas = @(
    @{ File = 'src/JobQueue/BIFROSTOrchMgt.PermissionSet.al'; Line = 68; Text = @('#pragma warning disable AL0432', 'page "Scheduler Status ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchMgt.PermissionSet.al'; Line = 74; Text = @('#pragma warning disable AL0432', 'page "Log Entry ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchMgt.PermissionSet.al'; Line = 78; Text = @('#pragma warning disable AL0432', 'page "Categories ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchMgt.PermissionSet.al'; Line = 82; Text = @('#pragma warning disable AL0432', 'page "Entries API ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchMgt.PermissionSet.al'; Line = 86; Text = @('#pragma warning disable AL0432', 'page "Scheduled Entry API ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchSet.PermissionSet.al'; Line = 26; Text = @('#pragma warning disable AL0432', 'page "Scheduler Status ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchestr.PermissionSet.al'; Line = 61; Text = @('#pragma warning disable AL0432', 'page "Categories ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchestr.PermissionSet.al'; Line = 65; Text = @('#pragma warning disable AL0432', 'page "Entries API ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchestr.PermissionSet.al'; Line = 69; Text = @('#pragma warning disable AL0432', 'page "Log Entry ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchestr.PermissionSet.al'; Line = 89; Text = @('#pragma warning disable AL0432', 'page "Scheduled Entry API ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchestr.PermissionSet.al'; Line = 96; Text = @('#pragma warning disable AL0432', 'page "Scheduler Status ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchSet.PermissionSet.al'; Line = 30; Text = @('#pragma warning disable AL0432', 'tabledata "Client Credentials ori" = R,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchSet.PermissionSet.al'; Line = 34; Text = @('#pragma warning disable AL0432', 'page "Credentials Card ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchSet.PermissionSet.al'; Line = 38; Text = @('#pragma warning disable AL0432', 'page "Credentials List ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchestr.PermissionSet.al'; Line = 48; Text = @('#pragma warning disable AL0432', 'tabledata "Client Credentials ori" = RIMD,', '#pragma warning restore AL0432') }
    # Exactly the twenty-nine #447 triples: 26 grants of the Pending Copy Plan tables and pages (#286) and Copy Field Mapping
    # table (#301), the legacy-row variable in Copy Table Mapping OnDelete, and the signatures of its two obsolete events.
    # Architect CI confirmation: https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/447#issuecomment-7960815485
    @{ File = 'src/BIFROSTPlaybAdm.PermissionSet.al'; Line = 36; Text = @('#pragma warning disable AL0432', 'table "Copy Plan ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/BIFROSTPlaybAdm.PermissionSet.al'; Line = 39; Text = @('#pragma warning disable AL0432', 'page "Copy Plans ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/BIFROSTPlaybAdm.PermissionSet.al'; Line = 42; Text = @('#pragma warning disable AL0432', 'page "Copy Plan Card ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/BIFROSTPlaybAdm.PermissionSet.al'; Line = 45; Text = @('#pragma warning disable AL0432', 'page "Copy Plan Fields ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/BIFROSTPlaybAdm.PermissionSet.al'; Line = 48; Text = @('#pragma warning disable AL0432', 'tabledata "Copy Plan ori" = RIMD,', '#pragma warning restore AL0432') }
    @{ File = 'src/BIFROSTPlaybAdm.PermissionSet.al'; Line = 51; Text = @('#pragma warning disable AL0432', 'tabledata "Copy Plan Field ori" = RIMD,', '#pragma warning restore AL0432') }
    @{ File = 'src/BIFROSTPlaybAdm.PermissionSet.al'; Line = 56; Text = @('#pragma warning disable AL0432', 'table "Copy Field Mapping ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/BIFROSTPlaybAdm.PermissionSet.al'; Line = 61; Text = @('#pragma warning disable AL0432', 'tabledata "Copy Field Mapping ori" = RIMD,', '#pragma warning restore AL0432') }
    @{ File = 'src/BIFROSTPlaybVw.PermissionSet.al'; Line = 44; Text = @('#pragma warning disable AL0432', 'table "Copy Plan ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/BIFROSTPlaybVw.PermissionSet.al'; Line = 47; Text = @('#pragma warning disable AL0432', 'page "Copy Plans ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/BIFROSTPlaybVw.PermissionSet.al'; Line = 50; Text = @('#pragma warning disable AL0432', 'page "Copy Plan Card ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/BIFROSTPlaybVw.PermissionSet.al'; Line = 53; Text = @('#pragma warning disable AL0432', 'page "Copy Plan Fields ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/BIFROSTPlaybVw.PermissionSet.al'; Line = 56; Text = @('#pragma warning disable AL0432', 'tabledata "Copy Plan ori" = R,', '#pragma warning restore AL0432') }
    @{ File = 'src/BIFROSTPlaybVw.PermissionSet.al'; Line = 59; Text = @('#pragma warning disable AL0432', 'tabledata "Copy Plan Field ori" = R,', '#pragma warning restore AL0432') }
    @{ File = 'src/DataCopy/CopyTableMapping.Table.al'; Line = 325; Text = @('#pragma warning disable AL0432', 'FieldMapping: Record "Copy Field Mapping ori";', '#pragma warning restore AL0432') }
    @{ File = 'src/DataCopy/CopyTableMapping.Table.al'; Line = 866; Text = @('#pragma warning disable AL0432', 'local procedure OnAfterPopulatingCopyFieldMappingBeforeInsert(Rec: Record "Copy Table Mapping ori"; TableField: Record Field; var CopyFieldMapping: Record "Copy Field Mapping ori"; var IsHandled: Boolean)', '#pragma warning restore AL0432') }
    @{ File = 'src/DataCopy/CopyTableMapping.Table.al'; Line = 875; Text = @('#pragma warning disable AL0432', 'local procedure OnAfterSelectAllFields(var Rec: Record "Copy Table Mapping ori"; TableField: Record "Field"; CopyFieldMapping: Record "Copy Field Mapping ori")', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchestr.PermissionSet.al'; Line = 26; Text = @('#pragma warning disable AL0432', 'page "Copy Plans ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchestr.PermissionSet.al'; Line = 29; Text = @('#pragma warning disable AL0432', 'page "Copy Plan Card ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchestr.PermissionSet.al'; Line = 32; Text = @('#pragma warning disable AL0432', 'page "Copy Plan Fields ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchestr.PermissionSet.al'; Line = 35; Text = @('#pragma warning disable AL0432', 'tabledata "Copy Plan ori" = RIMD,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchestr.PermissionSet.al'; Line = 38; Text = @('#pragma warning disable AL0432', 'tabledata "Copy Plan Field ori" = RIMD,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchMgt.PermissionSet.al'; Line = 24; Text = @('#pragma warning disable AL0432', 'page "Copy Plans ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchMgt.PermissionSet.al'; Line = 27; Text = @('#pragma warning disable AL0432', 'page "Copy Plan Card ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchMgt.PermissionSet.al'; Line = 30; Text = @('#pragma warning disable AL0432', 'page "Copy Plan Fields ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchMgt.PermissionSet.al'; Line = 33; Text = @('#pragma warning disable AL0432', 'tabledata "Copy Plan ori" = RIMD,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchMgt.PermissionSet.al'; Line = 36; Text = @('#pragma warning disable AL0432', 'tabledata "Copy Plan Field ori" = RIMD,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchMgt.PermissionSet.al'; Line = 41; Text = @('#pragma warning disable AL0432', 'table "Copy Field Mapping ori" = X,', '#pragma warning restore AL0432') }
    @{ File = 'src/JobQueue/BIFROSTOrchMgt.PermissionSet.al'; Line = 46; Text = @('#pragma warning disable AL0432', 'tabledata "Copy Field Mapping ori" = RIMD,', '#pragma warning restore AL0432') }
)

# A property declaration starts the statement: "ObsoleteState = Pending;". A runtime filter never does.
$property = [regex]::new('^\s*Obsolete(State|Reason|Tag)\s*=', 'IgnoreCase')
$attribute = [regex]::new('\[\s*Obsolete\s*[\(\]]', 'IgnoreCase')
$pragma = [regex]::new('^\s*#pragma\s+warning\s+disable\b.*\b(AL0432|AL0667)\b', 'IgnoreCase')
$stringLiteral = [regex]::new("'(?:[^']|'')*'")
# The only shape the allow-list accepts: disable AL0432 / the one declaration / restore AL0432.
$allowedDisable = [regex]::new('^\s*#pragma\s+warning\s+disable\s+AL0432\s*$', 'IgnoreCase')
$allowedDeclaration = [regex]::new('^\s*\w+\s*:\s*Record\s+"VAT Amount Line"\s+temporary\s*;\s*$', 'IgnoreCase')
$allowedRestore = [regex]::new('^\s*#pragma\s+warning\s+restore\s+AL0432\s*$', 'IgnoreCase')

function Find-Obsolete([string]$Folder, [object[]]$Allowed, [object[]]$Declarations = @(), [object[]]$GrantPragmas = @()) {
    $violations = New-Object 'System.Collections.Generic.List[string]'
    $usedGrantPragmas = @{}
    $usedDeclarations = @{}
    $used = @{}
    foreach ($entry in $Allowed) { $used[$entry.File] = 0 }
    foreach ($file in Get-ChildItem -LiteralPath $Folder -Recurse -Filter '*.al') {
        $relative = [System.IO.Path]::GetRelativePath($Folder, $file.FullName).Replace('\', '/')
        $isListed = $used.ContainsKey($relative)
        $lines = @(Get-Content -LiteralPath $file.FullName -Encoding UTF8)
        for ($i = 0; $i -lt $lines.Count; $i++) {
            $line = $lines[$i]
            $lineNo = $i + 1
            if ($line.TrimStart().StartsWith('//')) { continue }
            $code = $stringLiteral.Replace($line, "''")
            $kind = $null
            if ($pragma.IsMatch($line)) {
                $kind = 'pragma'
                $wrapsOnlyVat = $allowedDisable.IsMatch($line) -and ($i + 2 -lt $lines.Count) `
                    -and $allowedDeclaration.IsMatch($lines[$i + 1]) -and $allowedRestore.IsMatch($lines[$i + 2])
                if ($isListed -and $wrapsOnlyVat -and $used[$relative] -eq 0) {
                    $used[$relative] = 1
                    continue
                }
                # An approved single-grant triple: the same file, closed on the listed line, with exactly the listed text.
                $closing = $lineNo + 2
                $grant = @($GrantPragmas | Where-Object { $_.File -ceq $relative -and $_.Line -eq $closing })
                if ($grant.Count -eq 1 -and $i + 2 -lt $lines.Count -and -not $usedGrantPragmas.ContainsKey("${relative}:${closing}") `
                    -and $lines[$i].Trim() -ceq $grant[0].Text[0] -and $lines[$i + 1].Trim() -ceq $grant[0].Text[1] `
                    -and $lines[$i + 2].Trim() -ceq $grant[0].Text[2]) {
                    $usedGrantPragmas["${relative}:${closing}"] = $true
                    continue
                }
            }
            elseif ($property.IsMatch($code)) { $kind = 'declaration' }
            elseif ($attribute.IsMatch($code)) { $kind = 'attribute' }
            if ($kind -in @('declaration', 'attribute')) {
                $approved = @($Declarations | Where-Object { $_.File -ceq $relative -and $_.Line -eq $lineNo -and $_.Text -ceq $line.Trim() })
                if ($approved.Count -eq 1) {
                    $usedDeclarations["${relative}:${lineNo}"] = $true
                    continue
                }
            }
            if ($kind) { $violations.Add("${relative}:${lineNo}: [$kind] $($line.Trim())") }
        }
    }
    foreach ($entry in $Allowed) {
        if ($used[$entry.File] -eq 0) {
            $violations.Add("$($entry.File): [stale-allow-list] no allowed VAT Amount Line pragma in this file any more; remove the entry from `$AllowedPragmas in tools/Test-NoObsolete.ps1")
        }
    }
    foreach ($entry in $Declarations) {
        if (-not $usedDeclarations.ContainsKey("$($entry.File):$($entry.Line)")) {
            $violations.Add("$($entry.File):$($entry.Line): [stale-allow-list] approved declaration is missing or changed; review the exact `$AllowedDeclarations entry")
        }
    }
    foreach ($entry in $GrantPragmas) {
        if (-not $usedGrantPragmas.ContainsKey("$($entry.File):$($entry.Line)")) {
            $violations.Add("$($entry.File):$($entry.Line): [stale-allow-list] approved single-line AL0432 triple is missing or changed; review the exact `$AllowedGrantPragmas entry")
        }
    }
    return ,$violations
}

# Self-test helper: writes a synthetic app in which every approved declaration and grant triple sits at its exact
# path and line (other lines are comments), applies one mutation, and returns the guard's report for it.
function Test-AllowListCase([string]$Root, [string]$Name, [scriptblock]$Mutate) {
    $folder = Join-Path $Root $Name
    $files = @{}
    foreach ($entry in $AllowedDeclarations) {
        if (-not $files.ContainsKey($entry.File)) { $files[$entry.File] = @{} }
        $files[$entry.File][$entry.Line] = $entry.Text
    }
    foreach ($entry in $AllowedGrantPragmas) {
        if (-not $files.ContainsKey($entry.File)) { $files[$entry.File] = @{} }
        for ($k = 0; $k -lt 3; $k++) { $files[$entry.File][$entry.Line - 2 + $k] = $entry.Text[$k] }
    }
    $content = @{}
    foreach ($file in $files.Keys) {
        $last = ($files[$file].Keys | Measure-Object -Maximum).Maximum
        $content[$file] = [System.Collections.Generic.List[string]]::new()
        for ($n = 1; $n -le $last + 1; $n++) {
            if ($files[$file].ContainsKey($n)) { $content[$file].Add('    ' + $files[$file][$n]) } else { $content[$file].Add('    // filler') }
        }
    }
    if ($Mutate) { & $Mutate $content }
    foreach ($file in $content.Keys) {
        $path = Join-Path $folder $file
        New-Item -ItemType Directory -Path (Split-Path $path) -Force | Out-Null
        Set-Content -LiteralPath $path -Value $content[$file] -Encoding UTF8
    }
    return ,(Find-Obsolete $folder @() $AllowedDeclarations $AllowedGrantPragmas)
}

function Invoke-SelfTest {
    $root = Join-Path ([System.IO.Path]::GetTempPath()) ("no-obsolete-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $root -Force | Out-Null
    try {
        @'
namespace Origo.Bifrost;
table 1 "Thing ori"
{
    ObsoleteState = Pending;
    ObsoleteReason = 'Gone.';
    ObsoleteTag = '28.0';
    fields
    {
        field(1; Old; Integer)
        {
            ObsoleteState = Removed;
        }
    }
    [Obsolete('Use New instead.', '28.0')]
    procedure Old()
    begin
    end;

#pragma warning disable AL0432
    procedure UsesObsolete()
    begin
    end;
#pragma warning restore AL0432

#pragma warning disable AL0667, AL0432
#pragma warning disable AL0667
}
'@ | Set-Content -LiteralPath (Join-Path $root 'Bad.Table.al') -Encoding UTF8
        @'
namespace Origo.Bifrost;
codeunit 2 "Clean ori"
{
    procedure Filters()
    var
        TableField: Record Field;
        TableMetadata: Record "Table Metadata";
    begin
        TableField.SetRange(ObsoleteState, TableField.ObsoleteState::No);
        TableField.SetFilter(ObsoleteState, '%1|%2', TableField.ObsoleteState::No, TableField.ObsoleteState::Pending);
        TableMetadata.SetFilter(ObsoleteState, '%1|%2', TableMetadata.ObsoleteState::No, TableMetadata.ObsoleteState::Pending);
        // ObsoleteState = Pending; is only a comment, and so is [Obsolete('x', '1')].
        Message('ObsoleteState = Pending; [Obsolete(] #pragma warning disable AL0432');
    end;

#pragma warning disable AL0432x
#pragma warning disable AA0137
}
'@ | Set-Content -LiteralPath (Join-Path $root 'Clean.Codeunit.al') -Encoding UTF8
        # Allowed: the VAT Amount Line pragma, in a listed file, wrapping only that declaration.
        @'
codeunit 3 "Vat Ok ori"
{
    local procedure Build()
    var
        SalesLine: Record "Sales Line";
        // Kept as a defensive guard: table 290 VAT Amount Line is already temporary in BC 28.
#pragma warning disable AL0432
        TempVATAmountLine: Record "VAT Amount Line" temporary;
#pragma warning restore AL0432
    begin
    end;
}
'@ | Set-Content -LiteralPath (Join-Path $root 'VatOk.Codeunit.al') -Encoding UTF8
        # Not allowed, in a listed file: another table, AL0667, an extra variable inside the pragma, and the second
        # well-formed VAT pair (the first one, "TempVATAmountLine3", uses up the one allowed pragma).
        @'
codeunit 4 "Vat Bad ori"
{
    local procedure Build()
    var
#pragma warning disable AL0432
        TempOther: Record "Some Obsolete Table" temporary;
#pragma warning restore AL0432
#pragma warning disable AL0667
        TempVATAmountLine: Record "VAT Amount Line" temporary;
#pragma warning restore AL0667
#pragma warning disable AL0432
        TempVATAmountLine2: Record "VAT Amount Line" temporary;
        Other: Record Customer;
#pragma warning restore AL0432
#pragma warning disable AL0432
        TempVATAmountLine3: Record "VAT Amount Line" temporary;
#pragma warning restore AL0432
#pragma warning disable AL0432
        TempVATAmountLine4: Record "VAT Amount Line" temporary;
#pragma warning restore AL0432
    begin
    end;
}
'@ | Set-Content -LiteralPath (Join-Path $root 'VatBad.Codeunit.al') -Encoding UTF8
        # Not listed: the allowed shape in a file that is not in the allow-list.
        @'
codeunit 5 "Vat Unlisted ori"
{
    local procedure Build()
    var
#pragma warning disable AL0432
        TempVATAmountLine: Record "VAT Amount Line" temporary;
#pragma warning restore AL0432
    begin
    end;
}
'@ | Set-Content -LiteralPath (Join-Path $root 'VatUnlisted.Codeunit.al') -Encoding UTF8

        $allowed = @(
            @{ File = 'VatOk.Codeunit.al'; Reason = 'self-test' },
            @{ File = 'VatBad.Codeunit.al'; Reason = 'self-test' },
            @{ File = 'Gone.Codeunit.al'; Reason = 'self-test: the file does not exist, so the entry is stale' }
        )
        $found = Find-Obsolete $root $allowed
        $failed = $false
        $bad = @($found | Where-Object { $_.StartsWith('Bad.Table.al:') })
        $clean = @($found | Where-Object { $_.StartsWith('Clean.Codeunit.al:') })
        $vatOk = @($found | Where-Object { $_.StartsWith('VatOk.Codeunit.al') })
        $vatBad = @($found | Where-Object { $_.StartsWith('VatBad.Codeunit.al:') })
        $vatUnlisted = @($found | Where-Object { $_.StartsWith('VatUnlisted.Codeunit.al:') })
        $stale = @($found | Where-Object { $_.Contains('[stale-allow-list]') })
        # 3 table properties + 1 field property + 1 attribute + 3 pragma disables; the restore line is not a disable.
        if ($bad.Count -ne 8) { Write-Host "SelfTest FAILED: expected 8 reports in Bad.Table.al, got $($bad.Count): $($bad -join '; ')"; $failed = $true }
        foreach ($kind in @('[declaration]', '[attribute]', '[pragma]')) {
            if (-not ($bad | Where-Object { $_.Contains($kind) })) { Write-Host "SelfTest FAILED: no $kind reported."; $failed = $true }
        }
        if ($clean.Count -ne 0) { Write-Host "SelfTest FAILED: the runtime filters must not be reported: $($clean -join '; ')"; $failed = $true }
        # The allowed VAT Amount Line pragma passes.
        if ($vatOk.Count -ne 0) { Write-Host "SelfTest FAILED: the allowed VAT Amount Line pragma must pass: $($vatOk -join '; ')"; $failed = $true }
        # Any other AL0432 pragma fails: other table, AL0667, extra variable inside the pragma, second VAT pair.
        if ($vatBad.Count -ne 4) { Write-Host "SelfTest FAILED: expected 4 reports in VatBad.Codeunit.al (other table, AL0667, extra variable, second VAT pair), got $($vatBad.Count): $($vatBad -join '; ')"; $failed = $true }
        if ($vatUnlisted.Count -ne 1) { Write-Host "SelfTest FAILED: a VAT pragma in a file that is not in the allow-list must fail, got $($vatUnlisted.Count)."; $failed = $true }
        # A stale allow-list entry fails.
        if ($stale.Count -ne 1 -or -not $stale[0].StartsWith('Gone.Codeunit.al')) { Write-Host "SelfTest FAILED: expected exactly one stale allow-list report for Gone.Codeunit.al, got: $($stale -join '; ')"; $failed = $true }

        # The exact #301/#331 declarations and #331 single-grant triples pass where they are listed.
        $page = 'src/JobQueue/API/SchedulerStatus.Page.al'
        $perm = 'src/JobQueue/BIFROSTOrchSet.PermissionSet.al'
        $exact = Test-AllowListCase $root 'exact' $null
        if ($exact.Count -ne 0) { Write-Host "SelfTest FAILED: the exact allow-listed declarations and grant triples must pass: $($exact -join '; ')"; $failed = $true }
        # Every mutation must fail with the named report.
        $negatives = @(
            @{ Name = 'changed-text'; Expect = "${page}:25: [declaration]"; Mutate = { param($c) $c[$page][24] = "    ObsoleteTag = '28.0.9.1';" } }
            @{ Name = 'changed-path'; Expect = "src/JobQueue/API/Other.Page.al:23: [declaration]"; Mutate = { param($c) $c['src/JobQueue/API/Other.Page.al'] = $c[$page]; $c.Remove($page) } }
            @{ Name = 'changed-line'; Expect = "${page}:24: [declaration]"; Mutate = { param($c) $c[$page].Insert(0, '    // moved') } }
            @{ Name = 'missing-file'; Expect = "${page}:23: [stale-allow-list]"; Mutate = { param($c) $c.Remove($page) } }
            @{ Name = 'missing-triple'; Expect = "${perm}:26: [stale-allow-list]"; Mutate = { param($c) for ($n = 23; $n -le 25; $n++) { $c[$perm][$n] = '    // filler' } } }
            @{ Name = 'changed-grant'; Expect = "${perm}:24: [pragma]"; Mutate = { param($c) $c[$perm][24] = '    page "Scheduler Status ori" = RX,' } }
            @{ Name = 'extra-grant'; Expect = "${perm}:24: [pragma]"; Mutate = { param($c) $c[$perm].Insert(24, '    page "Scheduled Entry Card ori" = X,') } }
            @{ Name = 'duplicate-triple'; Expect = "${perm}:40: [pragma]"; Mutate = { param($c) $c[$perm].AddRange([string[]]@('    #pragma warning disable AL0432', '    page "Scheduler Status ori" = X,', '    #pragma warning restore AL0432')) } }
            @{ Name = 'unlisted-triple'; Expect = "src/JobQueue/Unlisted.PermissionSet.al:1: [pragma]"; Mutate = { param($c) $c['src/JobQueue/Unlisted.PermissionSet.al'] = [System.Collections.Generic.List[string]]@('#pragma warning disable AL0432', 'page "Scheduler Status ori" = X,', '#pragma warning restore AL0432') } }
            @{ Name = 'al0667'; Expect = "${perm}:24: [pragma]"; Mutate = { param($c) $c[$perm][23] = '    #pragma warning disable AL0667' } }
            @{ Name = 'combined'; Expect = "${perm}:24: [pragma]"; Mutate = { param($c) $c[$perm][23] = '    #pragma warning disable AL0432, AL0667' } }
            @{ Name = 'file-wide'; Expect = "${perm}:1: [pragma]"; Mutate = { param($c) $c[$perm].Insert(0, '#pragma warning disable AL0432') } }
        )
        foreach ($case in $negatives) {
            $report = Test-AllowListCase $root $case.Name $case.Mutate
            if (-not ($report | Where-Object { $_.StartsWith($case.Expect) })) {
                Write-Host "SelfTest FAILED: $($case.Name) must report '$($case.Expect)', got: $($report -join '; ')"; $failed = $true
            }
        }
        if ($failed) { exit 1 }
        Write-Host 'SelfTest passed.'
    }
    finally {
        Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($SelfTest) {
    Invoke-SelfTest
    exit 0
}

$violations = Find-Obsolete $AppFolder $AllowedPragmas $AllowedDeclarations $AllowedGrantPragmas
if ($violations.Count -gt 0) {
    Write-Host "::error::The app must not declare anything obsolete or suppress AL0432/AL0667 before the AppSource publish, except the allow-listed VAT Amount Line pragmas, the exact approved #301/#286/#331/#350 declarations and the exact #331/#350/#447 single-line AL0432 triples ($($violations.Count) line(s)). Delete the code, or move the call to the supported replacement."
    $violations | ForEach-Object { Write-Host $_ }
    exit 1
}
Write-Host 'No obsolete declaration and no AL0432/AL0667 pragma in the app, apart from the exact allow-listed VAT Amount Line pragmas, the approved #301/#286/#331/#350 declarations and the #331/#350/#447 single-line AL0432 triples.'