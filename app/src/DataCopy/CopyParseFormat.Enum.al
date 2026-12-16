namespace Origo.Bifrost.Orchestrator;

/// <summary>Defines how the Parse transform reads text: the invariant wire syntax or an explicit pattern (#352).</summary>
enum 10035626 "Copy Parse Format ori"
{
    Extensible = false;
    /// <summary>Invariant wire syntax (Evaluate with format 9).</summary>
    value(0; Invariant)
    {
        Caption = 'Invariant', Comment = 'is-IS=Óháð málsvæði';
    }
    /// <summary>Explicit Date Pattern, separators or Boolean token lists.</summary>
    value(1; Pattern)
    {
        Caption = 'Pattern', Comment = 'is-IS=Mynstur';
    }
}
