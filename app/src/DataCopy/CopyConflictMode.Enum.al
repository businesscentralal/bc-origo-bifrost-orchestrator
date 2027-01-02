namespace Origo.Bifrost.Orchestrator;

/// <summary>Defines copy conflict mode for declarative copying.</summary>
enum 10035542 "Copy Conflict Mode ori"
{
    Extensible = true;
    /// <summary>InsertOnly.</summary>
    value(0; InsertOnly)
    {
        Caption = 'Insert Only', Comment = 'is-IS=Aðeins stofna';
    }
    /// <summary>InsertOrModify.</summary>
    value(1; InsertOrModify)
    {
        Caption = 'Insert or Modify', Comment = 'is-IS=Stofna eða breyta';
    }
    /// <summary>ModifyOnly.</summary>
    value(2; ModifyOnly)
    {
        Caption = 'Modify Only', Comment = 'is-IS=Aðeins breyta';
    }
    /// <summary>SkipExisting.</summary>
    value(3; SkipExisting)
    {
        Caption = 'Skip Existing', Comment = 'is-IS=Sleppa fyrirliggjandi';
    }
}
