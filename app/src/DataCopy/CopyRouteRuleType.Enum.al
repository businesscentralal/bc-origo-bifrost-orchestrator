namespace Origo.Bifrost.Orchestrator;

/// <summary>#410: the kind of per-row condition of a Copy Mapping route.</summary>
enum 10035549 "Copy Route Rule Type ori"
{
    Extensible = true;
    Caption = 'Copy Route Rule Type', Comment = 'is-IS=Tegund leiðarreglu';

    value(0; LookupExists)
    {
        Caption = 'Lookup exists', Comment = 'is-IS=Uppfletting finnst';
    }
    value(1; LookupNotExists)
    {
        Caption = 'Lookup does not exist', Comment = 'is-IS=Uppfletting finnst ekki';
    }
    value(2; FieldValue)
    {
        Caption = 'Field value', Comment = 'is-IS=Reitagildi';
    }
}
