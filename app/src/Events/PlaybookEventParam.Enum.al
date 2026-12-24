namespace Origo.Bifrost.Orchestrator;

enum 10035500 "Playbook Event Param ori"
{
    Extensible = false;
    Caption = 'Playbook Event Parameter Type', Comment = 'is-IS=Tegund færibreytu atburðar';

    value(0; Text)
    {
        Caption = 'Text', Comment = 'is-IS=Texti';
    }
    value(1; Number)
    {
        Caption = 'Number', Comment = 'is-IS=Tala';
    }
    value(2; Boolean)
    {
        Caption = 'True/False', Comment = 'is-IS=Satt/ósatt';
    }
    value(3; FromEvent)
    {
        Caption = 'From the Event', Comment = 'is-IS=Úr atburðinum';
    }
}
