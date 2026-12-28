namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>
/// Keeps scheduling identities out of generic writes. Notification recipients open only
/// for an approved source in setup mode; dedicated scheduling and page edits remain available.
/// </summary>
codeunit 10035557 "Sched Field Restrict ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        EntryUserHintTxt: Label 'the Scheduled Entry card (Job Queue User ID)', Comment = 'is-IS=spjald áætlaðrar færslu (notandakenni verkraðar)';
        SetupUserHintTxt: Label 'the Scheduler Setup page (Job Queue User ID)', Comment = 'is-IS=síðuna Uppsetning verkstýringar (notandakenni verkraðar)';
        RecipientHintTxt: Label 'Orchestrator.Playbook.Schedule (notificationRecipient) or the Scheduled Entry card (Notification Recipient)', Comment = 'is-IS=Orchestrator.Playbook.Schedule (notificationRecipient) eða spjald áætlaðrar færslu (viðtakandi tilkynningar)';
        SetupScopeTxt: Label 'Orchestrator: Scheduled Entry Notification Recipient opens for writes in setup mode. Job Queue User ID on Scheduled Entry and Scheduler Setup stays closed, including with force.', Comment = 'is-IS=Stjórnandi: Viðtakandi tilkynningar á áætlaðri færslu opnast fyrir skrif í uppsetningarham. Notandakenni verkraðar á áætlaðri færslu og í uppsetningu verkstýringar er áfram lokað, einnig með force.';

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Bifrost Setup Mode ori", OnCollectSetupModeScope, '', false, false)]
    local procedure CollectSetupModeScope(var ScopeText: TextBuilder)
    begin
        ScopeText.AppendLine(SetupScopeTxt);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", OnAfterIsFieldWriteRestrictedForDataRecords, '', false, false)]
    local procedure RestrictScheduledFields(TableNo: Integer; FieldNo: Integer; Force: Boolean; var IsRestricted: Boolean)
    var
        Entry: Record "Scheduled Entry ori";
        Setup: Record "Scheduler Setup ori";
        SetupMode: Codeunit "Bifrost Setup Mode ori";
    begin
        // Setup mode opens the recipient only. Force never opens run-as identities.
        case TableNo of
            Database::"Scheduled Entry ori":
                if (FieldNo = Entry.FieldNo("Job Queue User ID")) or
                   ((FieldNo = Entry.FieldNo("Notification Recipient")) and not SetupMode.IsActive())
                then
                    IsRestricted := true;
            Database::"Scheduler Setup ori":
                if FieldNo = Setup.FieldNo("Job Queue User ID") then
                    IsRestricted := true;
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", OnGetDedicatedMessageTypeHintForField, '', false, false)]
    local procedure HintScheduledFields(TableNo: Integer; FieldNo: Integer; var Hint: Text)
    var
        Entry: Record "Scheduled Entry ori";
        Setup: Record "Scheduler Setup ori";
    begin
        case TableNo of
            Database::"Scheduled Entry ori":
                case FieldNo of
                    Entry.FieldNo("Job Queue User ID"):
                        Hint := EntryUserHintTxt;
                    Entry.FieldNo("Notification Recipient"):
                        Hint := RecipientHintTxt;
                end;
            Database::"Scheduler Setup ori":
                if FieldNo = Setup.FieldNo("Job Queue User ID") then
                    Hint := SetupUserHintTxt;
        end;
    end;
}
