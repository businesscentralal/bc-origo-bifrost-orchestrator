/// <summary>
/// Where a saved run stands around an attempt of its waiting step (issue #430). The phase is committed before and
/// after every call, so that a run can be taken over from the database alone.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

enum 10035510 "Playbook Wait Phase ori"
{
    Access = Internal;
    Caption = 'Playbook Wait Phase', Comment = 'is-IS=Biðstig keðju';

    /// <summary>No session holds the run; its job starts the next attempt.</summary>
    value(0; Waiting)
    {
        Caption = 'Waiting', Comment = 'is-IS=Bíður';
    }
    /// <summary>A session holds the run and may have made the call; the answer is not saved.</summary>
    value(1; "Attempt Started")
    {
        Caption = 'Attempt Started', Comment = 'is-IS=Tilraun hafin';
    }
    /// <summary>The step is finished and saved; later steps may have run, so the run is never repeated.</summary>
    value(2; "Step Finished")
    {
        Caption = 'Step Finished', Comment = 'is-IS=Skrefi lokið';
    }
    /// <summary>No job may claim a run waiting for an answer.</summary>
    value(3; Confirmation)
    {
        Caption = 'Confirmation', Comment = 'is-IS=Staðfesting';
    }
    /// <summary>The starter has answered; its booked job has not yet claimed it.</summary>
    value(4; "Confirmation Queued")
    {
        Caption = 'Confirmation Queued', Comment = 'is-IS=Staðfesting í biðröð';
    }
    /// <summary>Later steps may have run; this claim must never be replayed.</summary>
    value(5; "Confirmation Claimed")
    {
        Caption = 'Confirmation Claimed', Comment = 'is-IS=Staðfesting tekin';
    }
}
