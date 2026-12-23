namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;

/// <summary>Stand-ins for the Attachments types DataExchange.Entry.Delete and DataExchange.Entry.Get (issue #358), and for the ODBC type ODBC.Query.Run (issue #359); the guard matches them by name prefix.</summary>
enumextension 96463 "Import Template Types ori" extends "Message Type ori"
{
    value(96469; "DataExchange.Entry.Delete.Test")
    {
        Caption = 'DataExchange.Entry.Delete.Test', Locked = true;
        Implementation = "Msg Interface ori" = "Effect Contract Fixture ori", "Msg Contract ori" = "Effect Contract Fixture ori";
    }
    value(96470; "DataExchange.Entry.Get.Test")
    {
        Caption = 'DataExchange.Entry.Get.Test', Locked = true;
        Implementation = "Msg Interface ori" = "Effect Contract Fixture ori", "Msg Contract ori" = "Effect Contract Fixture ori";
    }
    value(96471; "ODBC.Query.Run.Test")
    {
        Caption = 'ODBC.Query.Run.Test', Locked = true;
        Implementation = "Msg Interface ori" = "Effect Contract Fixture ori", "Msg Contract ori" = "Effect Contract Fixture ori";
    }
}
