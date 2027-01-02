namespace Origo.Bifrost.Orchestrator;

/// <summary>Defines copy on error for declarative copying.</summary>
enum 10035543 "Copy On Error ori"
{
    Extensible = true;
    /// <summary>Stop.</summary>
    value(0; Stop)
    {
        Caption = 'Stop', Comment = 'is-IS=Stöðva';
    }
    /// <summary>SkipRow.</summary>
    value(1; SkipRow)
    {
        Caption = 'Skip Row', Comment = 'is-IS=Sleppa línu';
    }
}
