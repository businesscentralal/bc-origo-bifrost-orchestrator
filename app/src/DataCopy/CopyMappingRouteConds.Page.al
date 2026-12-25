namespace Origo.Bifrost.Orchestrator;

/// <summary>#410: Edits the AND conditions of one route.</summary>
page 10035559 "Copy Mapping Route Conds ori"
{
    ApplicationArea = All;
    Caption = 'Copy Mapping Route Conditions', Comment = 'is-IS=Skilyrði leiðar';
    PageType = List;
    DelayedInsert = true;
    SourceTable = "Copy Mapping Route Cond ori";
    UsageCategory = None;
    ContextSensitiveHelpPage = 'playbooks';

    layout
    {
        area(Content)
        {
            repeater(General)
            {
                field("Line No."; Rec."Line No.")
                {
                }
                field("Rule Type"; Rec."Rule Type")
                {
                }
                field("Column No."; Rec."Column No.")
                {
                }
                field("Lookup Table ID"; Rec."Lookup Table ID")
                {
                }
                field("Lookup Field ID"; Rec."Lookup Field ID")
                {
                }
                field("Lookup Table View"; Rec."Lookup Table View")
                {
                }
                field("Operator"; Rec."Operator")
                {
                }
                field("Compare Value"; Rec."Compare Value")
                {
                }
            }
        }
    }

}
