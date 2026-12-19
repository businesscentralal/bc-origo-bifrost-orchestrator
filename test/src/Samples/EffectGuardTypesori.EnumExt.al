namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;

/// <summary>Stable test-only contract and no-contract types for fail-closed validation.</summary>
enumextension 96461 "Effect Guard Types ori" extends "Message Type ori"
{
    value(96461; "Test.Effect.Missing")
    {
        Caption = 'Test.Effect.Missing', Locked = true;
        Implementation = "Msg Interface ori" = "Effect Contract Fixture ori";
    }
    value(96462; "Test.Effect.Contract")
    {
        Caption = 'Test.Effect.Contract', Locked = true;
        Implementation = "Msg Interface ori" = "Effect Contract Fixture ori", "Msg Contract ori" = "Effect Contract Fixture ori";
    }
    value(96466; "Test.Orchestrator.CommitGroupWrite")
    {
        Caption = 'Test.Orchestrator.CommitGroupWrite', Locked = true;
        Implementation = "Msg Interface ori" = "Effect Contract Fixture ori", "Msg Contract ori" = "Effect Contract Fixture ori";
    }
    value(96467; "Storage.Test.External")
    {
        Caption = 'Storage.Test.External', Locked = true;
        Implementation = "Msg Interface ori" = "Effect Contract Fixture ori", "Msg Contract ori" = "Effect Contract Fixture ori";
    }
    value(96468; "DataExchange.Import.Test")
    {
        Caption = 'DataExchange.Import.Test', Locked = true;
        Implementation = "Msg Interface ori" = "Effect Contract Fixture ori", "Msg Contract ori" = "Effect Contract Fixture ori";
    }
}
