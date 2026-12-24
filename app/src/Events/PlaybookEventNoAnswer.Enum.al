namespace Origo.Bifrost.Orchestrator;

/// <summary>What happens to the user when the playbook of a line that runs at once cannot give an answer (issue #462).</summary>
enum 10035501 "Playbook Event No Answer ori"
{
    Extensible = false;
    Caption = 'Playbook Event No Answer', Comment = 'is-IS=Ekkert svar við atburði';

    value(0; Stop)
    {
        Caption = 'Stop', Comment = 'is-IS=Stöðva';
    }
    value(1; Continue)
    {
        Caption = 'Continue', Comment = 'is-IS=Halda áfram';
    }
}
