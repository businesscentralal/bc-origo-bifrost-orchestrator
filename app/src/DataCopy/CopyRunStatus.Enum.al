namespace Origo.Bifrost.Orchestrator;

/// <summary>Stable aggregate codes for native copy execution.</summary>
enum 10035544 "Copy Run Status ori"
{
    Extensible = false;
    value(0; Running)
    {
        Caption = 'Running', Comment = 'is-IS=Í gangi';
    }
    value(1; Completed)
    {
        Caption = 'Completed', Comment = 'is-IS=Lokið';
    }
    value(2; Stopped)
    {
        Caption = 'Stopped', Comment = 'is-IS=Stöðvað';
    }
    value(3; Failed)
    {
        Caption = 'Failed', Comment = 'is-IS=Mistókst';
    }
}
