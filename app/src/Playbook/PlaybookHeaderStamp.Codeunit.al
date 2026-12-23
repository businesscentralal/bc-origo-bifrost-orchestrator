/// <summary>
/// Writes the last-run fields of a playbook header from the newest started instance of the playbook (issue #425).
/// The header is locked first, so that overlapping runs of one playbook take turns here and nowhere else, and the
/// three fields always come from one instance. Run it as its own short transaction through StampAndCommit.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

codeunit 10035497 "Playbook Header Stamp ori"
{
    Access = Internal;
    TableNo = "Playbook ori";
    Permissions = tabledata "Playbook ori" = RM,
                  tabledata "Playbook Instance ori" = R;

    trigger OnRun()
    begin
        Stamp(Rec.Code);
    end;

    /// <summary>
    /// Commits the caller's instance row, then stamps the header in a transaction of its own and commits it.
    /// A stamp that fails on a lock is tried again and then given up: the run does not fail, and the next stamp
    /// corrects the header. Any other error is raised.
    /// </summary>
    /// <param name="PlaybookCode">The playbook whose header is stamped.</param>
    procedure StampAndCommit(PlaybookCode: Code[20])
    var
        Playbook: Record "Playbook ori";
        LockError: Codeunit "Playbook Run Scope ori";
        Attempt: Integer;
    begin
        Commit();
        // Under Omit Commit the Commit above is ignored; a scope that may fail on its own is then not possible.
        if Database.IsInWriteTransaction() then begin
            Stamp(PlaybookCode);
            exit;
        end;
        Playbook.Code := PlaybookCode;
        for Attempt := 1 to 3 do begin
            if Codeunit.Run(Codeunit::"Playbook Header Stamp ori", Playbook) then begin
                Commit();
                exit;
            end;
            if not LockError.IsLockErrorCode(GetLastErrorCode()) then
                Error(GetLastErrorText());
        end;
        ClearLastError();
    end;

    /// <summary>
    /// Locks the header and writes the three last-run fields from the instance with the newest Started At (the
    /// highest ID on a tie), in any status. Last Run At is its Completed At when it has ended, else its Started At.
    /// A playbook without instances is left as it is.
    /// </summary>
    /// <param name="PlaybookCode">The playbook whose header is stamped.</param>
    procedure Stamp(PlaybookCode: Code[20])
    var
        Playbook: Record "Playbook ori";
        Instance: Record "Playbook Instance ori";
    begin
        Playbook.ReadIsolation := IsolationLevel::UpdLock;
        if not Playbook.Get(PlaybookCode) then
            exit;
        Instance.ReadIsolation := IsolationLevel::ReadCommitted;
        Instance.SetLoadFields(Status, "Started At", "Completed At");
        Instance.SetCurrentKey("Playbook Code", "Started At");
        Instance.SetRange("Playbook Code", PlaybookCode);
        Instance.Ascending(false);
        if not Instance.FindFirst() then
            exit;
        Playbook."Last Run Instance ID" := Instance.ID;
        Playbook."Last Run Status" := Instance.Status;
        if Instance."Completed At" <> 0DT then
            Playbook."Last Run At" := Instance."Completed At"
        else
            Playbook."Last Run At" := Instance."Started At";
        Playbook.Modify();
    end;
}
