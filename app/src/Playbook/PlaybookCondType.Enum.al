/// <summary>
/// What a playbook condition governs. Start gates entry, Success classifies the
/// outcome and picks the branch, Error fails the run without changing the branch.
/// Done ends the attempts of a step that tries again.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

enum 10035600 "Playbook Cond. Type ori"
{
    Extensible = false;

    /// <summary>Evaluated against the workspace before the step runs. False = step is Cancelled.</summary>
    value(0; Start)
    {
        Caption = 'Start', Comment = 'is-IS=Upphaf';
    }
    /// <summary>Evaluated against the step response. Picks the success or failure branch.</summary>
    value(1; Success)
    {
        Caption = 'Success', Comment = 'is-IS=Árangur';
    }
    /// <summary>Evaluated after the step. True = mark the run failed, branch unchanged.</summary>
    value(2; Error)
    {
        Caption = 'Error', Comment = 'is-IS=Villa';
    }
    /// <summary>Evaluated against the answer of a step that tries again (#430). False = not done yet, wait for the next attempt.</summary>
    value(3; Done)
    {
        Caption = 'Done', Comment = 'is-IS=Lokið';
    }
}
