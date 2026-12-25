namespace Origo.Bifrost.Orchestrator;

/// <summary>#410: Edits the ordered target mappings of one route.</summary>
page 10035558 "Copy Mapping Route Targets ori"
{
    ApplicationArea = All;
    Caption = 'Copy Mapping Route Targets', Comment = 'is-IS=Skotmörk leiðar';
    PageType = List;
    DelayedInsert = true;
    SourceTable = "Copy Mapping Route Target ori";
    UsageCategory = None;
    ContextSensitiveHelpPage = 'playbooks';

    layout
    {
        area(Content)
        {
            repeater(General)
            {
                field("Sequence"; Rec."Sequence")
                {
                }
                field("Target Mapping ID"; Rec."Target Mapping ID")
                {
                }
            }
        }
    }

}
