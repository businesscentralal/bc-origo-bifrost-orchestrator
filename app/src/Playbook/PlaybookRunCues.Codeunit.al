namespace Origo.Bifrost.Orchestrator;

/// <summary>The run statistics on the Bifröst page: one filter per cue, used by both the count and the list the cue opens.</summary>
/// <remarks>Reads with the permissions and security filters of the signed-in user, so it declares no table permissions.</remarks>
codeunit 10035130 "Playbook Run Cues ori"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    /// <summary>The start of the 24-hour window that ends at the given time.</summary>
    internal procedure WindowStartAt(CountedAt: DateTime): DateTime
    begin
        exit(CountedAt - 24 * 60 * 60 * 1000);
    end;

    /// <summary>Counts the runs behind the four cues. A user without read access to the runs gets zeros.</summary>
    /// <param name="WindowStart">Earliest Started At (included) of the runs in the two 24-hour cues.</param>
    internal procedure CountRuns(WindowStart: DateTime; var RecentRuns: Integer; var FailedRuns: Integer; var RunningRuns: Integer; var WaitingRuns: Integer)
    var
        Instance: Record "Playbook Instance ori";
    begin
        RecentRuns := 0;
        FailedRuns := 0;
        RunningRuns := 0;
        WaitingRuns := 0;
        if not Instance.ReadPermission() then
            exit;
        FilterRecent(Instance, WindowStart);
        RecentRuns := Instance.Count();
        FilterFailed(Instance, WindowStart);
        FailedRuns := Instance.Count();
        FilterRunning(Instance);
        RunningRuns := Instance.Count();
        FilterWaiting(Instance);
        WaitingRuns := Instance.Count();
    end;

    internal procedure FilterRecent(var Instance: Record "Playbook Instance ori"; WindowStart: DateTime)
    begin
        Prepare(Instance);
        Instance.SetCurrentKey("Started At", Status);
        Instance.SetFilter("Started At", '>=%1', WindowStart);
        Instance.SetFilter(Status, '<>%1', Instance.Status::Draft);
    end;

    internal procedure FilterFailed(var Instance: Record "Playbook Instance ori"; WindowStart: DateTime)
    begin
        FilterRecent(Instance, WindowStart);
        Instance.SetRange(Status, Instance.Status::Failed);
    end;

    internal procedure FilterRunning(var Instance: Record "Playbook Instance ori")
    begin
        Prepare(Instance);
        Instance.SetCurrentKey(Status);
        Instance.SetRange(Status, Instance.Status::Running);
    end;

    internal procedure FilterWaiting(var Instance: Record "Playbook Instance ori")
    begin
        Prepare(Instance);
        Instance.SetCurrentKey(Status);
        Instance.SetRange(Status, Instance.Status::Waiting);
    end;

    /// <summary>Opens the run log with the filtered runs, newest first.</summary>
    internal procedure OpenLog(var Instance: Record "Playbook Instance ori")
    begin
        Instance.SetCurrentKey("Started At");
        Instance.Ascending(false);
        Page.Run(Page::"Playbook Instances ori", Instance);
    end;

    local procedure Prepare(var Instance: Record "Playbook Instance ori")
    begin
        Instance.Reset();
        Instance.SecurityFiltering(SecurityFilter::Filtered);
    end;
}
