namespace Origo.Bifrost.Orchestrator;

/// <summary>
/// Retired list of Client Credentials records (code and description only). The feature is removed (#350).
/// </summary>
page 10035546 "Credentials List ori"
{
    Extensible = false;
    ApplicationArea = All;
    Caption = 'Client Credentials', Comment = 'is-IS=Auðkenni biðlara';
    ContextSensitiveHelpPage = 'credentials-list';
    PageType = List;
    SourceTable = "Client Credentials ori";
    UsageCategory = None;
    CardPageId = "Credentials Card ori";
    ShowFilter = false;
    Editable = false;
    LinksAllowed = false;
    ObsoleteState = Pending;
    ObsoleteReason = 'The Client Credentials feature is removed with the Orchestrator API pages (#331); scheduling runs in-process.';
    ObsoleteTag = '28.0.9.0';

    layout
    {
        area(Content)
        {
            repeater(General)
            {
                field(Code; Rec.Code)
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the unique code for this client credential pair.', Comment = 'is-IS=Tilgreinir einstæðan kóða fyrir þetta auðkennispar.';
                }
                field(Description; Rec.Description)
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies a description for this client credential pair.', Comment = 'is-IS=Tilgreinir lýsingu á þessu auðkennispari.';
                }
            }
        }
    }
}
