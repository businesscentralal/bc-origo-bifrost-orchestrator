/// <summary>
/// Executes the Orchestrator.Status.* message types: report orchestrator health and restart
/// the orchestrator management Job Queue Entry unconditionally or only when needed.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Threading;

codeunit 10035551 "Status Msg Handler ori"
{
    Access = Internal;
    Permissions =
        tabledata "Scheduler Setup ori" = R,
        tabledata "Scheduled Entry ori" = R,
        tabledata "Job Queue Entry" = RM;

    /// <summary>
    /// Returns the current health status of the Job Queue Orchestrator and entry counts.
    /// </summary>
    /// <param name="Argument">Message argument carrying the request and receiving the response.</param>
    procedure ExecuteGet(var Argument: Record "Message Argument ori")
    var
        Setup: Record "Scheduler Setup ori";
        Entry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
        ResponseJson: JsonObject;
        EntriesJson: JsonObject;
        StatusText: Text;
        StyleExpr: Text;
    begin
        // Issue #302: the diagnostic fields come from Job Queue Entry, so the caller must be allowed to read it.
        if not JobQueueEntry.ReadPermission() then
            Error(JobQueueReadDeniedErr);
        Setup.GetRecordOnce();

        ResponseJson.Add('status', 'Success');
        Mgt.GetJobQueueStatus(StatusText, StyleExpr);
        ResponseJson.Add('orchestratorStatus', StatusText);
        ResponseJson.Add('jobQueueCategoryCode', Setup."Job Queue Category Code");
        ResponseJson.Add('logJobQueueActivity', Setup."Log Job Queue Activity");

        Entry.SetLoadFields(Blocked);
        EntriesJson.Add('total', Entry.Count());
        Entry.SetRange(Blocked, true);
        EntriesJson.Add('blocked', Entry.Count());
        Entry.SetRange(Blocked, false);
        EntriesJson.Add('active', Entry.Count());
        ResponseJson.Add('entries', EntriesJson);
        ResponseJson.Add('managementJob', GetManagementJobJson(Mgt));
        ResponseJson.Add('failedEntries', GetFailedEntriesJson());

        Argument.SetResponseJson(ResponseJson);
    end;

    local procedure GetManagementJobJson(Mgt: Codeunit "Scheduler Mgt ori"): JsonObject
    var
        JobQueueEntry: Record "Job Queue Entry";
        ManagementJson: JsonObject;
    begin
        // Validated: a row hidden by a security filter raises the platform permission error instead of "NotFound".
        JobQueueEntry.SecurityFiltering(SecurityFilter::Validated);
        JobQueueEntry.SetLoadFields(Status, "Error Message");
        if JobQueueEntry.Get(Mgt.GetManagementJobQueueId()) then begin
            ManagementJson.Add('status', GetStatusName(JobQueueEntry));
            ManagementJson.Add('errorMessage', CopyStr(JobQueueEntry."Error Message", 1, 250));
        end else
            ManagementJson.Add('status', NotFoundTok);
        exit(ManagementJson);
    end;

    local procedure GetStatusName(JobQueueEntry: Record "Job Queue Entry"): Text
    begin
        // Untranslated, so the value is the same in every session language.
        case JobQueueEntry.Status of
            JobQueueEntry.Status::Ready:
                exit('Ready');
            JobQueueEntry.Status::"In Process":
                exit('In Process');
            JobQueueEntry.Status::Error:
                exit('Error');
            JobQueueEntry.Status::"On Hold":
                exit('On Hold');
            JobQueueEntry.Status::Finished:
                exit('Finished');
            else
                exit('On Hold with Inactivity Timeout');
        end;
    end;

    local procedure GetFailedEntriesJson(): JsonArray
    var
        JobQueueEntry: Record "Job Queue Entry";
        Entry: Record "Scheduled Entry ori";
        FailedJson: JsonArray;
        ItemJson: JsonObject;
    begin
        JobQueueEntry.SecurityFiltering(SecurityFilter::Validated);
        JobQueueEntry.SetLoadFields(ID, Status, "Object ID to Run", "Error Message");
        JobQueueEntry.SetRange(Status, JobQueueEntry.Status::Error);
        Entry.SetLoadFields(ID, Description, "Object ID to Run");
        if JobQueueEntry.FindSet() then
            repeat
                if Entry.Get(JobQueueEntry.ID) then begin
                    Clear(ItemJson);
                    ItemJson.Add('id', Format(Entry.ID, 0, 4));
                    ItemJson.Add('description', Entry.Description);
                    ItemJson.Add('objectIdToRun', Entry."Object ID to Run");
                    ItemJson.Add('jobQueueObjectIdToRun', JobQueueEntry."Object ID to Run");
                    ItemJson.Add('errorMessage', CopyStr(JobQueueEntry."Error Message", 1, 250));
                    FailedJson.Add(ItemJson);
                end;
            until JobQueueEntry.Next() = 0;
        exit(FailedJson);
    end;

    /// <summary>
    /// Unconditionally restarts the orchestrator management Job Queue Entry.
    /// </summary>
    /// <param name="Argument">Message argument carrying the request and receiving the response.</param>
    procedure ExecuteRestart(var Argument: Record "Message Argument ori")
    var
        Setup: Record "Scheduler Setup ori";
        Mgt: Codeunit "Scheduler Mgt ori";
        Parts: Codeunit "Orch B1 Contract Parts ori";
        ResponseJson: JsonObject;
        StatusText: Text;
        StyleExpr: Text;
    begin
        if not Setup.ReadPermission() then begin
            Parts.RespondReadDenied(Argument, Database::"Scheduler Setup ori", Parts.PermissionSetNextStep('BIFROST Orchestr ori'));
            exit;
        end;
        Setup.GetRecordOnce();
        Mgt.ScheduleJobQueueEntry(Setup."Job Queue Category Code", Setup."Job Queue User ID");
        Mgt.GetJobQueueStatus(StatusText, StyleExpr);
        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('message', RestartedMsg);
        ResponseJson.Add('orchestratorStatus', StatusText);
        Argument.SetResponseJson(ResponseJson);
    end;

    /// <summary>
    /// Restarts the orchestrator only if it is not already running.
    /// </summary>
    /// <param name="Argument">Message argument carrying the request and receiving the response.</param>
    procedure ExecuteRestartIfNeeded(var Argument: Record "Message Argument ori")
    var
        Setup: Record "Scheduler Setup ori";
        JQEntry: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
        Parts: Codeunit "Orch B1 Contract Parts ori";
        ResponseJson: JsonObject;
        MgtJQPkId: Guid;
        AlreadyRunning: Boolean;
    begin
        if not Setup.ReadPermission() then begin
            Parts.RespondReadDenied(Argument, Database::"Scheduler Setup ori", Parts.PermissionSetNextStep('BIFROST Orchestr ori'));
            exit;
        end;
        Setup.GetRecordOnce();
        MgtJQPkId := Mgt.GetManagementJobQueueId();
        if not IsNullGuid(MgtJQPkId) then begin
            JQEntry.SetLoadFields(Status);
            if JQEntry.Get(MgtJQPkId) then
                AlreadyRunning := JQEntry.Status in [JQEntry.Status::Ready, JQEntry.Status::"In Process"];
        end;

        // expectedCount is accepted and ignored: the type writes and never posts, so nothing confirms it (issue #257).
        if AlreadyRunning then begin
            ResponseJson.Add('status', 'Success');
            ResponseJson.Add('message', AlreadyRunningMsg);
            ResponseJson.Add('restarted', false);
            Argument.SetResponseJson(ResponseJson);
            exit;
        end;

        Mgt.ScheduleJobQueueEntry(Setup."Job Queue Category Code", Setup."Job Queue User ID");
        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('message', RestartedMsg);
        ResponseJson.Add('restarted', true);
        Argument.SetResponseJson(ResponseJson);
    end;

    var
        JobQueueReadDeniedErr: Label 'Reading the orchestrator job queue diagnostics needs permission to read Job Queue Entry.', Comment = 'is-IS=Til að lesa greiningu vinnsluraðar þarf heimild til að lesa Job Queue Entry.';
        NotFoundTok: Label 'NotFound', Locked = true;
        RestartedMsg: Label 'Orchestrator restarted.', Comment = 'is-IS=Áætlari endurræstur.';
        AlreadyRunningMsg: Label 'Orchestrator is already running.', Comment = 'is-IS=Áætlari er þegar í gangi.';
}
