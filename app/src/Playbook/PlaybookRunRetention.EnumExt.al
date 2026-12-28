namespace Origo.Bifrost.Orchestrator;

using System.DataAdministration;

/// <summary>Registers the run-log selection that protects confirmation waits.</summary>
enumextension 10035106 "Playbook Run Retention ori" extends "Reten. Pol. Filtering"
{
    value(10035106; "Playbook Run ori")
    {
        Caption = 'Playbook Run', Comment = 'is-IS=Keðjukeyrsla';
        Implementation = "Reten. Pol. Filtering" = "Playbook Run Retention ori";
    }
}
