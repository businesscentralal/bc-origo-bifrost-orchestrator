/// <summary>
/// Handles data upgrades for the Job Queue Orchestrator extension.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.DataAdministration;
using System.Environment.Configuration;
using System.Upgrade;
using System.Reflection;
using System.Security.Encryption;

codeunit 10035538 "App Upgrade ori"
{
    Access = Internal;
    Subtype = Upgrade;

    trigger OnCheckPreconditionsPerCompany()
    var
        JobQueueManagement: Codeunit "Scheduler Mgt ori";
    begin
        JobQueueManagement.RegisterJobQueues();
    end;

    trigger OnUpgradePerCompany()
    var
        Secrets: Codeunit "Secrets ori";
        OrphanCredentialsTagTok: Label 'ORI-481-REMOVE-ORPHAN-CREDENTIALS-20261226', Locked = true;
    begin
        // "Allow HttpClient Requests" is deliberately NOT set here. It is the administrator's
        // consent switch for outbound HTTP; an upgrade that silently turned it back on would undo
        // a decision the administrator made on purpose, without a dialog and without a trace.
        // The setup page and the setup wizard both detect the disabled state and offer to enable
        // it, and every outbound caller checks it before use.
        CreateJobqueueOrchestratorSetup();
        SetDefaultTypeToCodeunit();
        RegisterRetentionPolicies();
        DropLegacySecretKeys();
        RemoveClientCredentials();
        RemoveOrphanClientCredentials(Secrets.GetAppId(), OrphanCredentialsTagTok);
        RegisterSecrets();
        SetCommitAfterStepOnExistingSteps();
        ConvertLegacyFieldMappings();
        RemoveOrphanStepRows();
        RearmManagementJob();
        PreserveExistingCopyAtomicity();
    end;

    /// <summary>Identifies the one-time legacy copy migration for upgrades, installs and new companies.</summary>
    internal procedure GetCopyAtomicUpgradeTag(): Code[250]
    var
        AtomicTagTok: Label 'ORI-Orchestrator-CopyAtomic-355-20261217', Locked = true;
    begin
        exit(AtomicTagTok);
    end;

    /// <summary>Preserves existing table-source copy behaviour once; Data Exchange always remains atomic.</summary>
    internal procedure PreserveExistingCopyAtomicity()
    var
        Mapping: Record "Copy Table Mapping ori";
        Setup: Record "Scheduler Setup ori";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasUpgradeTag(GetCopyAtomicUpgradeTag()) then
            exit;
        if Setup.Get() then
            if Setup."Atomic Max Rows" = 0 then begin
                Setup."Atomic Max Rows" := 100000;
                Setup.Modify(false);
            end;
        Mapping.SetRange("Source Kind", Mapping."Source Kind"::Table);
        Mapping.ModifyAll(Atomic, false, false);
        UpgradeTag.SetUpgradeTag(GetCopyAtomicUpgradeTag());
    end;

    /// <summary>
    /// Issue #350: the Client Credentials feature is removed. Once per company, under its own upgrade tag and in one
    /// transaction: (1) unregister secrets referenced by credential rows or scheduled entries, (2) blank field 280 on
    /// every Scheduled Entry, (3) empty the obsolete Client Credentials table. No secret value is ever read.
    /// </summary>
    internal procedure RemoveClientCredentials()
    var
        UpgradeTag: Codeunit "Upgrade Tag";
        RemoveClientCredentialsTagTok: Label 'ORI-350-REMOVE-CLIENT-CREDENTIALS-20261215', Locked = true;
    begin
        if UpgradeTag.HasUpgradeTag(RemoveClientCredentialsTagTok) then
            exit;
        ClearClientCredentials();
        UpgradeTag.SetUpgradeTag(RemoveClientCredentialsTagTok);
    end;

    /// <summary>
    /// Removes orphan credential registrations independently of the old row cleanup tag.
    /// A refused listing leaves this step open for the next upgrade. Unregister failures propagate and roll back the upgrade.
    /// </summary>
    /// <param name="AppId">The Orchestrator app id; Foundation refuses another app's id.</param>
    /// <param name="UpgradeTagCode">The per-company completion tag; tests use independent synthetic tags.</param>
    internal procedure RemoveOrphanClientCredentials(AppId: Guid; UpgradeTagCode: Code[250])
    var
        SecretStore: Codeunit "Secret Store ori";
        UpgradeTag: Codeunit "Upgrade Tag";
        SecretCodes: List of [Code[50]];
        SecretCode: Code[50];
        CustomDimensions: Dictionary of [Text, Text];
        ListingSkippedTok: Label 'Orphan credential removal could not list registrations. The step remains pending for the next upgrade.', Locked = true;
    begin
        if UpgradeTag.HasUpgradeTag(UpgradeTagCode) then
            exit;
        if not TryGetCredentialSecretCodes(AppId, SecretCodes) then begin
            ClearLastError();
            Session.LogMessage('O4NJQS-0481', ListingSkippedTok, Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::All, CustomDimensions);
            exit;
        end;

        foreach SecretCode in SecretCodes do
            SecretStore.Unregister(AppId, SecretCode);
        UpgradeTag.SetUpgradeTag(UpgradeTagCode);
    end;

    [TryFunction]
    local procedure TryGetCredentialSecretCodes(AppId: Guid; var SecretCodes: List of [Code[50]])
    var
        SecretStore: Codeunit "Secret Store ori";
    begin
        SecretStore.GetSecretCodes(AppId, CredentialPrefixTok, SecretCodes);
    end;

    /// <summary>
    /// The untagged body of <c>RemoveClientCredentials</c>; idempotent, so tests can run it on a company whose tag is already set.
    /// The secret codes are derived from this app's own tables (every Client Credentials row and every code still set in
    /// field 280), using the naming rule of the removed feature. Orphan registrations are removed separately by
    /// RemoveOrphanClientCredentials, including in companies where the old row cleanup tag is already set.
    /// </summary>
    internal procedure ClearClientCredentials()
    var
        ScheduledEntry: Record "Scheduled Entry ori";
        ClientCredentials: Record "Client Credentials ori";
        SecretStore: Codeunit "Secret Store ori";
        Secrets: Codeunit "Secrets ori";
        SecretCodes: List of [Code[50]];
        SecretCode: Code[50];
        CustomDimensions: Dictionary of [Text, Text];
        RemovedCount: Integer;
        RemovedTelemetryTok: Label 'Client credentials removal unregistered secret registrations.', Locked = true;
    begin
        ClientCredentials.SetLoadFields(Code);
        if ClientCredentials.FindSet() then
            repeat
                AddCredentialSecretCodes(ClientCredentials.Code, SecretCodes);
            until ClientCredentials.Next() = 0;

        ScheduledEntry.SetLoadFields("Client Credentials Code");
        ScheduledEntry.SetFilter("Client Credentials Code", '<>%1', '');
        if ScheduledEntry.FindSet() then
            repeat
                AddCredentialSecretCodes(ScheduledEntry."Client Credentials Code", SecretCodes);
            until ScheduledEntry.Next() = 0;

        foreach SecretCode in SecretCodes do begin
            SecretStore.Unregister(Secrets.GetAppId(), SecretCode);
            RemovedCount += 1;
        end;

        ScheduledEntry.SetLoadFields();
        ScheduledEntry.ModifyAll("Client Credentials Code", '', false);
        ClientCredentials.DeleteAll(false);

        if RemovedCount > 0 then begin
            CustomDimensions.Add('RemovedRegistrations', Format(RemovedCount));
            Session.LogMessage('O4NJQS-0350', RemovedTelemetryTok, Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::All, CustomDimensions);
        end;
    end;

    /// <summary>Adds the client id and client secret codes of one removed credential to the list, without duplicates.</summary>
    local procedure AddCredentialSecretCodes(CredentialCode: Code[50]; var SecretCodes: List of [Code[50]])
    begin
        if CredentialCode = '' then
            exit;
        AddSecretCode(CopyStr(CredentialPrefixTok + NormalizeCredentialCode(CredentialCode) + ClientIdSuffixTok, 1, 50), SecretCodes);
        AddSecretCode(CopyStr(CredentialPrefixTok + NormalizeCredentialCode(CredentialCode) + ClientSecretSuffixTok, 1, 50), SecretCodes);
    end;

    local procedure AddSecretCode(SecretCode: Code[50]; var SecretCodes: List of [Code[50]])
    begin
        if not SecretCodes.Contains(SecretCode) then
            SecretCodes.Add(SecretCode);
    end;

    /// <summary>The naming rule of the removed Client Credentials feature: long codes keep 16 characters plus an 8-character SHA256 prefix.</summary>
    local procedure NormalizeCredentialCode(CredentialCode: Code[50]): Text
    var
        CryptographyManagement: Codeunit "Cryptography Management";
        HashAlgorithmType: Option MD5,SHA1,SHA256,SHA384,SHA512;
        UpperCode: Text;
    begin
        UpperCode := UpperCase(CredentialCode);
        if StrLen(UpperCode) <= 50 - StrLen(CredentialPrefixTok) - StrLen(ClientSecretSuffixTok) then
            exit(UpperCode);
        exit(CopyStr(UpperCode, 1, 16) + '-' + CopyStr(UpperCase(CryptographyManagement.GenerateHash(UpperCode, HashAlgorithmType::SHA256)), 1, 8));
    end;

    /// <summary>Removes legacy conditions and field transforms without a step once per company, with grouped telemetry.</summary>
    internal procedure RemoveOrphanStepRows()
    var
        UpgradeTag: Codeunit "Upgrade Tag";
        Integrity: Codeunit "Playbook Integrity ori";
        OrphanRowsTagTok: Label 'ORI-321-OrphanStepRows-20261210', Locked = true;
    begin
        if UpgradeTag.HasUpgradeTag(OrphanRowsTagTok) then
            exit;
        Integrity.RemoveOrphans('');
        UpgradeTag.SetUpgradeTag(OrphanRowsTagTok);
    end;

    /// <summary>Issue #302: an Error management Job Queue Entry is re-armed on every upgrade (no upgrade tag).</summary>
    local procedure RearmManagementJob()
    var
        SchedulerMgt: Codeunit "Scheduler Mgt ori";
    begin
        SchedulerMgt.RearmManagementJobAfterUpgrade();
    end;

    /// <summary>
    /// Issue #288 (Gunnar 04.12.2026): "Playbook Step ori"."Commit After Step" defaults to true. Existing steps get
    /// true once, guarded by an upgrade tag, so no existing playbook changes behaviour.
    /// </summary>
    local procedure SetCommitAfterStepOnExistingSteps()
    var
        CommitGroup: Codeunit "Playbook Effect Guard ori";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasUpgradeTag(CommitAfterStepUpgradeTagTok) then
            exit;
        CommitGroup.SetCommitAfterStepOnExistingSteps();
        UpgradeTag.SetUpgradeTag(CommitAfterStepUpgradeTagTok);
    end;

    /// <summary>Converts retained legacy lines once, preserving header ownership and version without running owner triggers.</summary>
    internal procedure ConvertLegacyFieldMappings()
    var
        Header: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        UpgradeTag: Codeunit "Upgrade Tag";
        DroppedLines: Integer;
    begin
        if UpgradeTag.HasUpgradeTag(FieldRulesUpgradeTagTok) then
            exit;
        Header.SetLoadFields(ID, "Destination Table ID");
        if Header.FindSet() then
            repeat
                Rule.SetRange("Mapping ID", Header.ID);
                if Rule.IsEmpty() then
                    ConvertMappingLines(Header, DroppedLines);
            until Header.Next() = 0;
        if DroppedLines > 0 then
            Session.LogMessage('ORI000301', StrSubstNo(DuplicateLinesTok, DroppedLines), Verbosity::Normal,
                DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', 'Upgrade');
        UpgradeTag.SetUpgradeTag(FieldRulesUpgradeTagTok);
    end;

    local procedure ConvertMappingLines(Header: Record "Copy Table Mapping ori"; var DroppedLines: Integer)
    var
        Legacy: Record "Copy Field Mapping ori";
        Rule: Record "Copy Field Rule ori";
        DestinationField: Record Field;
        SequenceNo: Integer;
        Pass: Integer;
        PrimaryKeyField: Boolean;
    begin
        Legacy.SetLoadFields("Copy Table Mapping ID", "Source Field ID", "Destination Field ID", "Transformation Rule");
        Legacy.SetRange("Copy Table Mapping ID", Header.ID);
        Legacy.SetFilter("Destination Field ID", '<>%1', 0);
        for Pass := 1 to 2 do
            if Legacy.FindSet() then
                repeat
                    PrimaryKeyField := false;
                    if DestinationField.Get(Header."Destination Table ID", Legacy."Destination Field ID") then
                        PrimaryKeyField := DestinationField.IsPartOfPrimaryKey;
                    if PrimaryKeyField = (Pass = 1) then begin
                        SequenceNo += 10;
                        if Rule.Get(Header.ID, Legacy."Destination Field ID") then begin
                            DroppedLines += 1;
                            Rule.Delete(false);
                        end;
                        Rule.Init();
                        Rule."Mapping ID" := Header.ID;
                        Rule."Destination Field ID" := Legacy."Destination Field ID";
                        Rule."Source Field ID" := Legacy."Source Field ID";
                        Rule.Transform := Rule.Transform::Copy;
                        if Legacy."Transformation Rule" <> '' then begin
                            Rule.Transform := Rule.Transform::BCRule;
                            Rule."BC Transformation Rule" := Legacy."Transformation Rule";
                        end;
                        Rule."Sequence No." := SequenceNo;
                        Rule.Insert(false);
                    end;
                until Legacy.Next() = 0;
    end;

    local procedure CreateJobqueueOrchestratorSetup()
    var
        "Scheduler Setup ori": Record "Scheduler Setup ori";
    begin
        "Scheduler Setup ori".OnOpenEmptyRec();
    end;

    local procedure SetDefaultTypeToCodeunit()
    var
        "Scheduled Entry ori": Record "Scheduled Entry ori";
    begin
        "Scheduled Entry ori".SetRange("Object Type to Run", 0);
        if "Scheduled Entry ori".IsEmpty() then exit;
        "Scheduled Entry ori".ModifyAll("Object Type to Run", "Scheduled Entry ori"."Object Type to Run"::Codeunit);
    end;

    local procedure RegisterRetentionPolicies()
    var
        RetenPolAllowedTables: Codeunit "Reten. Pol. Allowed Tables";
        Filters: JsonArray;
    begin
        RetenPolAllowedTables.AddAllowedTable(Database::"Playbook Instance ori", 30, 28,
            Enum::"Reten. Pol. Filtering"::"Playbook Run ori", Enum::"Reten. Pol. Deleting"::Default, Filters);
        RetenPolAllowedTables.AddAllowedTable(Database::"Playbook Step Log ori");
    end;

    /// <summary>
    /// Registers every secret of this application in the Bifröst Foundation secret store, so an
    /// environment that was upgraded from a build predating the secret store still lists them.
    /// </summary>
    local procedure RegisterSecrets()
    var
        Secrets: Codeunit "Secrets ori";
    begin
        Secrets.RegisterAll();
    end;

    /// <summary>
    /// Best-effort cleanup of the values earlier pre-release builds wrote into this extension's own
    /// IsolatedStorage under a random GUID key held in "Scheduler Setup ori"."Telegram Bot Token ID"
    /// (field 60) and "Client Credentials ori"."Client ID" / "Client Secret" (fields 30 and 40).
    /// Those fields were removed when the secrets moved into the Bifröst secret store, so the keys
    /// are only reachable while the platform still exposes the dropped columns; every access is
    /// guarded with <c>FieldExist</c> and the routine is a no-op once the columns are gone.
    /// </summary>
    local procedure DropLegacySecretKeys()
    begin
        DeleteLegacyKeys(Database::"Scheduler Setup ori", 60);
        DeleteLegacyKeys(Database::"Client Credentials ori", 30);
        DeleteLegacyKeys(Database::"Client Credentials ori", 40);
    end;

    local procedure DeleteLegacyKeys(TableId: Integer; FieldNo: Integer)
    var
        RecRef: RecordRef;
        KeyFieldRef: FieldRef;
        StorageKey: Guid;
    begin
        RecRef.Open(TableId);
        if not RecRef.FieldExist(FieldNo) then begin
            RecRef.Close();
            exit;
        end;

        if RecRef.FindSet() then
            repeat
                KeyFieldRef := RecRef.Field(FieldNo);
                StorageKey := KeyFieldRef.Value();
                if not IsNullGuid(StorageKey) then begin
                    // The removed code wrote the key with the default GUID format, braces included.
                    if IsolatedStorage.Delete(Format(StorageKey), DataScope::Company) then;
                    if IsolatedStorage.Delete(Format(StorageKey, 0, 4), DataScope::Company) then;
                end;
            until RecRef.Next() = 0;
        RecRef.Close();
    end;

    var
        FieldRulesUpgradeTagTok: Label 'ORI-301-FIELD-RULES-20261207', Locked = true;
        DuplicateLinesTok: Label 'Copy field rule upgrade dropped %1 duplicate destination lines.', Locked = true;
        CommitAfterStepUpgradeTagTok: Label 'ORI-288-COMMIT-AFTER-STEP-20261204', Locked = true;
        CredentialPrefixTok: Label 'CREDENTIAL-', Locked = true;
        ClientIdSuffixTok: Label '-CLIENT-ID', Locked = true;
        ClientSecretSuffixTok: Label '-CLIENT-SECRET', Locked = true;
}
