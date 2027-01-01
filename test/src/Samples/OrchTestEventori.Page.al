namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Sales.Customer;
using Origo.Bifrost;

/// <summary>Raises the Sync test event from the client, to show what a user sees when a check stops the action (#462).</summary>
page 96400 "Orch Test Event ori"
{
    PageType = Card;
    ApplicationArea = All;
    Caption = 'Orchestrator Test Event', Locked = true;
    InsertAllowed = false;
    DeleteAllowed = false;
    ModifyAllowed = false;
    SourceTable = Customer;
    UsageCategory = None;

    layout
    {
        area(Content)
        {
            field("No."; Rec."No.")
            {
                ToolTip = 'Specifies the customer that the event is raised for.', Locked = true;
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(RaiseEvent)
            {
                Caption = 'Raise Event', Locked = true;
                ToolTip = 'Raises the Sync test event for the customer.', Locked = true;
                Image = Start;

                trigger OnAction()
                var
                    Events: Codeunit "Bifrost Events ori";
                    MainRecord: RecordRef;
                    Values: JsonObject;
                begin
                    MainRecord.GetTable(Rec);
                    Events.Raise("Bifrost Event Type ori"::"OrchTestSync ori", MainRecord, Values);
                end;
            }
        }
        area(Promoted)
        {
            actionref(RaiseEvent_Promoted; RaiseEvent) { }
        }
    }
}
