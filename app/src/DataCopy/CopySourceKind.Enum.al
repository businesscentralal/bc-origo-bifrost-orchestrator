namespace Origo.Bifrost.Orchestrator;

/// <summary>Where a copy mapping reads its source rows (#353). Table is the released behaviour and must stay ordinal 0.</summary>
enum 10035546 "Copy Source Kind ori"
{
    Extensible = true;
    Caption = 'Copy Source Kind', Comment = 'is-IS=Tegund upprunagagna afritunar';

    value(0; Table)
    {
        Caption = 'Table', Comment = 'is-IS=Tafla';
    }
    value(1; "Data Exchange Line")
    {
        Caption = 'Data Exchange Line', Comment = 'is-IS=Lína gagnaskipta';
    }
}
