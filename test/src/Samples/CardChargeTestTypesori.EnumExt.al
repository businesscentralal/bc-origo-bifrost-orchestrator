namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;

/// <summary>Scripted stand-ins for the card charge types of Bifrost Iceland Treasury (#401). No card provider is called.</summary>
enumextension 96449 "Card Charge Test Types ori" extends "Message Type ori"
{
    value(96492; "Test.CardCharge.Export")
    {
        Caption = 'Test.CardCharge.Export', Locked = true;
        Implementation = "Msg Interface ori" = "Condition Response Msg ori", "Msg Contract ori" = "Condition Response Msg ori";
    }
    value(96493; "Test.CardCharge.Run")
    {
        Caption = 'Test.CardCharge.Run', Locked = true;
        Implementation = "Msg Interface ori" = "Condition Response Msg ori", "Msg Contract ori" = "Condition Response Msg ori";
    }
    value(96494; "Test.CardCharge.List")
    {
        Caption = 'Test.CardCharge.List', Locked = true;
        Implementation = "Msg Interface ori" = "Condition Response Msg ori", "Msg Contract ori" = "Condition Response Msg ori";
    }
    value(96495; "Test.CardCharge.Cancel")
    {
        Caption = 'Test.CardCharge.Cancel', Locked = true;
        Implementation = "Msg Interface ori" = "Condition Response Msg ori", "Msg Contract ori" = "Condition Response Msg ori";
    }
    value(96496; "Test.CardToken.List")
    {
        Caption = 'Test.CardToken.List', Locked = true;
        Implementation = "Msg Interface ori" = "Condition Response Msg ori", "Msg Contract ori" = "Condition Response Msg ori";
    }
}
