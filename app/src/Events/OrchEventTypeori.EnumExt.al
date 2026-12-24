namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>The events that Orchestrator itself reports.</summary>
enumextension 10035500 "Orch. Event Type ori" extends "Bifrost Event Type ori"
{
    value(10035500; "Webhook Received ori")
    {
        Caption = 'Webhook Received', Comment = 'is-IS=Vefkrókur móttekinn';
        Implementation = "Bifrost Event ori" = "Webhook Event ori", "Bifrost Event Setup ori" = "Webhook Event ori";
    }
}
