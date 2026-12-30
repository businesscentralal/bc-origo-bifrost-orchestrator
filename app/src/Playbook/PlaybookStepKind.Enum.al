namespace Origo.Bifrost.Orchestrator;

/// <summary>Distinguishes dispatched messages from local workspace transformations; zero preserves existing steps.</summary>
enum 10035623 "Playbook Step Kind ori"
{
    Extensible = true;
    /// <summary>Calls an existing Foundation message type.</summary>
    value(0; Message)
    {
        Caption = 'Message', Comment = 'is-IS=Skilaboð';
    }
    /// <summary>Maps JSON fields locally without dispatching a message.</summary>
    value(1; Transform)
    {
        Caption = 'Transform', Comment = 'is-IS=Umbreyting';
    }
    /// <summary>Ends the run as Failed with the author's error text; sends no message.</summary>
    value(2; StopWithError)
    {
        Caption = 'Stop with error', Comment = 'is-IS=Stöðva með villu';
    }
    /// <summary>Saves the run until its starter, or another user with the right to answer, confirms or rejects.</summary>
    value(3; WaitForConfirmation)
    {
        Caption = 'Wait for Confirmation', Comment = 'is-IS=Bíða eftir staðfestingu';
    }
}
