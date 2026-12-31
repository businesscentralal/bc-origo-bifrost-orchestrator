namespace Origo.Bifrost.Orchestrator;

page 10035499 "Playbook Event Params ori"
{
    PageType = List;
    ApplicationArea = All;
    ContextSensitiveHelpPage = 'playbooks';
    SourceTable = "Playbook Event Param ori";
    UsageCategory = None;
    Caption = 'Playbook Event Parameters', Comment = 'is-IS=Færibreytur keðjuatburðar';
    AutoSplitKey = true;
    DelayedInsert = true;
    PopulateAllFields = true;

    layout
    {
        area(Content)
        {
            repeater(Parameters)
            {
                field(Name; Rec.Name) { }
                field("Value Type"; Rec."Value Type") { }
                field("Value"; Rec."Value") { }
            }
        }
    }
}
