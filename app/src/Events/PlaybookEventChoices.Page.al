namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>The list of events in the guide Set Up Event. The selected line is the choice.</summary>
page 10035488 "Playbook Event Choices ori"
{
    ApplicationArea = All;
    Caption = 'Events', Comment = 'is-IS=Atburðir';
    ContextSensitiveHelpPage = 'playbooks';
    DeleteAllowed = false;
    Editable = false;
    InsertAllowed = false;
    LinksAllowed = false;
    ModifyAllowed = false;
    PageType = ListPart;
    SourceTable = "Playbook Event ori";
    SourceTableTemporary = true;

    layout
    {
        area(Content)
        {
            repeater(Events)
            {
                field(Description; Rec.Description)
                {
                    Caption = 'Event', Comment = 'is-IS=Atburður';
                    ToolTip = 'Specifies what starts the playbook. Select the line.', Comment = 'is-IS=Tilgreinir hvað ræsir keðjuna. Veldu línuna.';
                }
            }
        }
    }

    trigger OnOpenPage()
    var
        Guide: Codeunit "Playbook Event Guide ori";
    begin
        Guide.FillEvents(Rec);
    end;

    internal procedure GetEventType(): Enum "Bifrost Event Type ori"
    begin
        exit(Rec."Event Type");
    end;

    internal procedure SelectEventType(EventType: Enum "Bifrost Event Type ori")
    begin
        Rec.SetRange("Event Type", EventType);
        if Rec.FindFirst() then;
        Rec.SetRange("Event Type");
        CurrPage.Update(false);
    end;
}
