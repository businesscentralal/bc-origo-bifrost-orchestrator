namespace Origo.Bifrost.Orchestrator;

page 10035486 "Playbook Event Doc ori"
{
    ApplicationArea = All;
    Caption = 'Document Sent Setup', Comment = 'is-IS=Uppsetning fyrir send skjöl';
    ContextSensitiveHelpPage = 'playbooks';
    DeleteAllowed = false;
    InsertAllowed = false;
    PageType = Card;
    SourceTable = "Playbook Event Doc ori";
    UsageCategory = None;

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'General', Comment = 'is-IS=Almennt';

                field("Setup Code"; Rec."Setup Code") { }
                field(Document; Rec.Document) { }
                field("Sending Profile Code"; Rec."Sending Profile Code") { }
            }
        }
    }
}
