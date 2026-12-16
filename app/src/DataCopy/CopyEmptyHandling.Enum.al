namespace Origo.Bifrost.Orchestrator;

/// <summary>Defines what the Parse transform does with a zero-length value (#352).</summary>
enum 10035627 "Copy Empty Handling ori"
{
    Extensible = false;
    /// <summary>Nothing is assigned; the field keeps its default.</summary>
    value(0; Blank)
    {
        Caption = 'Blank', Comment = 'is-IS=Autt';
    }
    /// <summary>An empty value is a ParseFailed row issue.</summary>
    value(1; Error)
    {
        Caption = 'Error', Comment = 'is-IS=Villa';
    }
}
