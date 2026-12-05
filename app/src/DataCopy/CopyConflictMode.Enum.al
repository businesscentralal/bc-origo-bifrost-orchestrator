namespace Origo.Bifrost.Orchestrator;

/// <summary>Defines copy conflict mode for declarative copying.</summary>
enum 10035542 "Copy Conflict Mode ori"
{
    Extensible = true;
    /// <summary>InsertOnly.</summary>
    value(0; InsertOnly)
    {
        Caption = 'InsertOnly', Comment = 'is-IS=Aðeins stofna';
    }
    /// <summary>InsertOrModify.</summary>
    value(1; InsertOrModify)
    {
        Caption = 'InsertOrModify', Comment = 'is-IS=Stofna eða breyta';
    }
    /// <summary>ModifyOnly.</summary>
    value(2; ModifyOnly)
    {
        Caption = 'ModifyOnly', Comment = 'is-IS=Aðeins breyta';
    }
    /// <summary>SkipExisting.</summary>
    value(3; SkipExisting)
    {
        Caption = 'SkipExisting', Comment = 'is-IS=Sleppa fyrirliggjandi';
    }
}
