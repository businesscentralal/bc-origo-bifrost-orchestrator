namespace Origo.Bifrost.Orchestrator;

using System.DataAdministration;
using System.Environment.Configuration;
using System.Threading;

/// <summary>Turns every line off in a copied company or environment, and keeps playbooks in use from being deleted.</summary>
codeunit 10035505 "Playbook Event Guard ori"
{
    Access = Internal;
    Permissions = tabledata "Playbook Event ori" = RM;

    var
        InUseErr: Label 'The playbook %1 is used by the enabled event line %2. Turn the line off first.', Comment = '%1 = playbook code, %2 = line code|is-IS=Keðjan %1 er notuð af virku atburðarlínunni %2. Slökktu fyrst á línunni.';

    [EventSubscriber(ObjectType::Report, Report::"Copy Company", OnAfterCreatedNewCompanyByCopyCompany, '', false, false)]
    local procedure AfterCopyCompany(NewCompanyName: Text[30])
    begin
        TurnAllOff(NewCompanyName);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Environment Cleanup", OnClearCompanyConfig, '', false, false)]
    local procedure AfterEnvironmentCopy(CompanyName: Text)
    begin
        TurnAllOff(CopyStr(CompanyName, 1, 30));
    end;

    /// <summary>Turns every line off in the company and puts its waiting event runs on hold.</summary>
    procedure TurnAllOff(InCompany: Text[30])
    var
        Line: Record "Playbook Event ori";
        JobQueueEntry: Record "Job Queue Entry";
    begin
        if InCompany <> CompanyName() then begin
            Line.ChangeCompany(InCompany);
            JobQueueEntry.ChangeCompany(InCompany);
        end;
        Line.SetRange(Enabled, true);
        Line.ModifyAll(Enabled, false, false);
        JobQueueEntry.SetRange("Object Type to Run", JobQueueEntry."Object Type to Run"::Codeunit);
        JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Playbook Event Job ori");
        JobQueueEntry.SetRange(Status, JobQueueEntry.Status::Ready);
        JobQueueEntry.ModifyAll(Status, JobQueueEntry.Status::"On Hold", false);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Playbook ori", OnBeforeDeleteEvent, '', false, false)]
    local procedure BeforeDeletePlaybook(var Rec: Record "Playbook ori")
    var
        Line: Record "Playbook Event ori";
    begin
        if Rec.IsTemporary() then
            exit;
        Line.SetRange("Playbook Code", Rec.Code);
        Line.SetRange(Enabled, true);
        if Line.FindFirst() then
            Error(InUseErr, Rec.Code, Line.Code);
    end;
}
