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
        KeyMap: Record "Copy Key Map ori";
    begin
        if Rec.IsTemporary() then
            exit;
        KeyMap.SetCurrentKey("Data Exch. Entry No.");
        KeyMap.SetRange("Data Exch. Entry No.", Rec."Entry No.");
        if not KeyMap.IsEmpty() then
            KeyMap.DeleteAll();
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
