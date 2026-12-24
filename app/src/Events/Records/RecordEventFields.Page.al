namespace Origo.Bifrost.Orchestrator;

page 10035512 "Record Event Fields ori"
{
    PageType = ListPart;
    ApplicationArea = All;
    ContextSensitiveHelpPage = 'playbooks';
    SourceTable = "Record Event Field ori";
    Caption = 'Record Event Fields', Comment = 'is-IS=Reitir færsluatburðar';
    DelayedInsert = true;

    layout
    {
        area(Content)
        {
            repeater(Fields)
            {
                field("Field No."; Rec."Field No.") { }
                field(FieldCaption; Rec.GetCaption())
                {
                    Caption = 'Field', Comment = 'is-IS=Reitur';
                    ToolTip = 'Specifies the name of the field. When no field is chosen for a modified record, a change to any field starts the playbook and no old values are sent.', Comment = 'is-IS=Tilgreinir heiti reitsins. Ef enginn reitur er valinn fyrir breytta færslu ræsir breyting á hvaða reit sem er keðjuna og engin eldri gildi eru send.';
                    Editable = false;
                }
            }
        }
    }
}
