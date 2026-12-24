namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;

// The codeunit range of this app is full, so the enqueue test codeunit implements the test events.
enumextension 96400 "Orch Test Event ori" extends "Bifrost Event Type ori"
{
    value(96400; "OrchTestAsync ori")
    {
        Implementation = "Bifrost Event ori" = "Enqueue Playbook Tests";
    }
    value(96401; "OrchTestSync ori")
    {
        Implementation = "Bifrost Event ori" = "Enqueue Playbook Tests";
    }
    value(96402; "OrchTestNoRecord ori")
    {
        Implementation = "Bifrost Event ori" = "Enqueue Playbook Tests";
    }
    value(96403; "OrchTestSetup ori")
    {
        Implementation = "Bifrost Event ori" = "Enqueue Playbook Tests", "Bifrost Event Setup ori" = "Enqueue Playbook Tests";
    }
}
