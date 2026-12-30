namespace Origo.Bifrost.Orchestrator;

/// <summary>Stable aggregate codes for native copy execution.</summary>
enum 10035545 "Copy Issue Code ori"
{
    Extensible = false;
    value(0; None)
    {
        Caption = 'None', Comment = 'is-IS=Ekkert';
    }
    value(1; NotFound)
    {
        Caption = 'NotFound', Comment = 'is-IS=Fannst ekki';
    }
    value(2; NoFieldRules)
    {
        Caption = 'NoFieldRules', Comment = 'is-IS=Engar reitareglur';
    }
    value(3; Blocked)
    {
        Caption = 'Blocked', Comment = 'is-IS=Lokað';
    }
    value(4; VersionChanged)
    {
        Caption = 'VersionChanged', Comment = 'is-IS=Útgáfa breytt';
    }
    value(5; Policy)
    {
        Caption = 'Policy', Comment = 'is-IS=Stefna';
    }
    value(6; Validation)
    {
        Caption = 'Validation', Comment = 'is-IS=Sannprófun';
    }
    value(7; DuplicateKey)
    {
        Caption = 'DuplicateKey', Comment = 'is-IS=Tvítekinn lykill';
    }
    value(8; Conversion)
    {
        Caption = 'Conversion', Comment = 'is-IS=Gildabreyting';
    }
    value(9; "Trigger")
    {
        Caption = 'Trigger', Comment = 'is-IS=Kveikja';
    }
    value(10; RelatedRecord)
    {
        Caption = 'RelatedRecord', Comment = 'is-IS=Tengd færsla';
    }
    value(11; OpenTransaction)
    {
        Caption = 'OpenTransaction', Comment = 'is-IS=Opin færsla';
    }
    value(12; UnsupportedFieldType)
    {
        Caption = 'UnsupportedFieldType', Comment = 'is-IS=Óstudd reitagerð';
    }
    value(13; MissingKeyMap)
    {
        Caption = 'MissingKeyMap', Comment = 'is-IS=Lykilvörpun vantar';
    }
    value(14; Failed)
    {
        Caption = 'Failed', Comment = 'is-IS=Mistókst';
    }
    value(15; ClassificationDowngrade)
    {
        Caption = 'ClassificationDowngrade', Comment = 'is-IS=Flokkunarlækkun';
    }
    value(16; SetupModeRequired)
    {
        Caption = 'SetupModeRequired', Comment = 'is-IS=Uppsetningarhamur nauðsynlegur';
    }
    value(17; ForegroundOnly)
    {
        Caption = 'ForegroundOnly', Comment = 'is-IS=Aðeins forgrunnur';
    }
    value(20; AtomicLimit)
    {
        Caption = 'AtomicLimit', Comment = 'is-IS=Hámark heildarkeyrslu';
    }
    value(18; ClassificationFailed)
    {
        Caption = 'ClassificationFailed', Comment = 'is-IS=Verndarskoðun mistókst';
    }
    value(19; ParseFailed)
    {
        Caption = 'ParseFailed', Comment = 'is-IS=Þáttun mistókst';
    }
    value(21; SourceChanged)
    {
        Caption = 'SourceChanged', Comment = 'is-IS=Uppruni breyttur';
    }
    value(22; DeleteSourceNotAllowed)
    {
        Caption = 'DeleteSourceNotAllowed', Comment = 'is-IS=Eyðing uppruna ekki leyfð';
    }
    value(23; ParameterMissing)
    {
        Caption = 'ParameterMissing', Comment = 'is-IS=Viðfang vantar';
    }
    value(24; ParameterUnknown)
    {
        Caption = 'ParameterUnknown', Comment = 'is-IS=Óþekkt viðfang';
    }
    value(25; ParameterType)
    {
        Caption = 'ParameterType', Comment = 'is-IS=Tegund viðfangs';
    }
    value(26; RouteUnmatched)
    {
        Caption = 'RouteUnmatched', Comment = 'is-IS=Engin leið passar';
    }
    value(27; RouteAmbiguous)
    {
        Caption = 'RouteAmbiguous', Comment = 'is-IS=Fleiri en ein leið passar';
    }
    value(28; RecordLocked)
    {
        Caption = 'RecordLocked', Comment = 'is-IS=Færsla læst';
    }
}
