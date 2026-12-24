namespace Origo.Bifrost.Orchestrator;

enum 10035499 "Playbook Event Run ori"
{
    Extensible = false;
    Caption = 'Playbook Event Run', Comment = 'is-IS=Keyrsla atburðar';

    value(0; Async)
    {
        Caption = 'Async', Comment = 'is-IS=Í bakgrunni';
    }
    value(1; Sync)
    {
        Caption = 'Sync', Comment = 'is-IS=Strax';
    }
}
