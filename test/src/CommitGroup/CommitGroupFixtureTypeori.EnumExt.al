namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;

/// <summary>Test-only write fixture for Commit With Next Step (issue #288); never calls an external provider.</summary>
enumextension 96474 "Commit Group Fixture Type ori" extends "Message Type ori"
{
    value(96474; "Test.Orchestrator.CommitGroupWrite")
    {
        Caption = 'Test.Orchestrator.CommitGroupWrite', Locked = true;
        Implementation = "Msg Interface ori" = "Commit Group Fixture Msg ori",
                         "Msg Contract ori" = "Commit Group Fixture Msg ori";
    }
}
