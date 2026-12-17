namespace Origo.Bifrost.Orchestrator;

/// <summary>
/// Retired card of one Client Credentials record (code and description only). The feature is removed (#350).
/// </summary>
page 10035545 "Credentials Card ori"
{
    Caption = 'Client Credentials Card', Comment = 'is-IS=Spjald auðkenni biðlara';
    ContextSensitiveHelpPage = 'credentials-card';
    PageType = Card;
    SourceTable = "Client Credentials ori";
    UsageCategory = None;
    Extensible = false;
    Editable = false;
    ObsoleteState = Pending;
    ObsoleteReason = 'The Client Credentials feature is removed with the Orchestrator API pages (#331); scheduling runs in-process.';
    ObsoleteTag = '28.0.9.0';

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'General', Comment = 'is-IS=Almennt';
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
