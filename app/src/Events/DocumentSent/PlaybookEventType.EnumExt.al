namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

enumextension 10035487 "Playbook Event Type ori" extends "Bifrost Event Type ori"
{
    value(10035485; "Document Sent ori")
    {
        Caption = 'Document Sent', Comment = 'is-IS=Skjal sent';
        Implementation = "Bifrost Event ori" = "Playbook Doc Sent ori", "Bifrost Event Setup ori" = "Playbook Doc Sent ori";
    }
}
