namespace Origo.Bifrost.Orchestrator;

using System.IO;
using System.Upgrade;

/// <summary>
/// Raises the events around the use of table mappings and around a data copy
/// (port of Tools for Power Users "Copy Table Events").
/// </summary>
codeunit 10035623 "Copy Table Events ori"
{
    Access = Public;
    Permissions = tabledata "Copy Key Map ori" = rd;

    /// <summary>New companies start after the legacy migration and retain atomic defaults.</summary>
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Upgrade Tag", 'OnGetPerCompanyUpgradeTags', '', false, false)]
    local procedure RegisterCopyAtomicUpgradeTag(var PerCompanyUpgradeTags: List of [Code[250]])
    var
        AppUpgrade: Codeunit "App Upgrade ori";
    begin
        PerCompanyUpgradeTags.Add(AppUpgrade.GetCopyAtomicUpgradeTag());
    end;

    /// <summary>#353: key map rows of a Data Exchange entry never outlive the entry.</summary>
    [EventSubscriber(ObjectType::Table, Database::"Data Exch.", OnAfterDeleteEvent, '', false, false)]
    local procedure DeleteKeyMapRowsOnDataExchDelete(var Rec: Record "Data Exch."; RunTrigger: Boolean)
    var
        FoundKeyMap: Record "Copy Key Map ori";
        KeyMap: Record "Copy Key Map ori";
        MappingIds: List of [Guid];
        SourceIds: List of [Guid];
        Index: Integer;
    begin
        if Rec.IsTemporary() then
            exit;
        // #616: no DeleteAll on the entry number. It can meet the uncommitted rows of another import and wait for them.
        // Find the rows of this entry without waiting, then lock each one by its primary key and check it again.
        FoundKeyMap.ReadIsolation := IsolationLevel::ReadUncommitted;
        FoundKeyMap.SetCurrentKey("Data Exch. Entry No.");
        FoundKeyMap.SetRange("Data Exch. Entry No.", Rec."Entry No.");
        FoundKeyMap.SetLoadFields("Data Exch. Entry No.");
        if FoundKeyMap.FindSet() then
            repeat
                MappingIds.Add(FoundKeyMap."Mapping ID");
                SourceIds.Add(FoundKeyMap."Source SystemId");
            until FoundKeyMap.Next() = 0;
        KeyMap.ReadIsolation := IsolationLevel::UpdLock;
        for Index := 1 to MappingIds.Count() do
            if KeyMap.Get(MappingIds.Get(Index), SourceIds.Get(Index)) then
                if KeyMap."Data Exch. Entry No." = Rec."Entry No." then
                    KeyMap.Delete();
    end;

    /// <summary>Raised when a table mapping list or job opens, before any mapping is used.</summary>
    /// <param name="Progress">The progress dialog of the run.</param>
    procedure BeforeUsingTableMapping(var Progress: Codeunit "Copy Table Progress Dialog ori")
    begin
        OnBeforeBeforeUsingTableMapping(Progress);
    end;

    /// <summary>Raised before a data copy starts.</summary>
    procedure BeforeDataCopy()
    begin
        OnBeforeDataCopy();
    end;

    /// <summary>Raised after a data copy finishes.</summary>
    procedure AfterDataCopy()
    begin
        OnAfterDataCopy();
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeBeforeUsingTableMapping(var Progress: Codeunit "Copy Table Progress Dialog ori")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeDataCopy()
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterDataCopy()
    begin
    end;
}
