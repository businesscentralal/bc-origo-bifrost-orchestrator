namespace Origo.Bifrost.Orchestrator;

/// <summary>#410: how a Field Value route condition compares the raw imported column value.</summary>
enum 10035550 "Copy Route Operator ori"
{
    Extensible = true;
    Caption = 'Copy Route Operator', Comment = 'is-IS=Samanburðaraðgerð leiðar';

    value(0; Equals)
    {
        Caption = 'Equals', Comment = 'is-IS=Jafnt og';
    }
    value(1; NotEquals)
    {
        Caption = 'Not equals', Comment = 'is-IS=Ekki jafnt og';
    }
    value(2; IsBlank)
    {
        Caption = 'Is blank', Comment = 'is-IS=Er autt';
    }
}
