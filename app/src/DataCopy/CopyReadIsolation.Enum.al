namespace Origo.Bifrost.Orchestrator;

/// <summary>Stable configuration choices for posting copies, preserving existing defaults.</summary>
enum 10035547 "Copy Read Isolation ori"
{
    value(0; Default)
    {
        Caption = 'Default', Comment = 'is-IS=Sjálfgefið';
    }
    value(1; ReadCommitted)
    {
        Caption = 'ReadCommitted', Comment = 'is-IS=Lesa staðfest';
    }
    value(2; RepeatableRead)
    {
        Caption = 'RepeatableRead', Comment = 'is-IS=Endurtekinn lestur';
    }
    value(3; UpdLock)
    {
        Caption = 'UpdLock', Comment = 'is-IS=Uppfærslulás';
    }
}
