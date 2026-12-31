namespace Origo.Bifrost.Orchestrator;

/// <summary>Shows the title, the text and the expiry of the confirmation that the selected run waits for. The host page reads the details and passes them in.</summary>
page 10035111 "Playbook Confirm Details ori"
{
    PageType = CardPart;
    ContextSensitiveHelpPage = 'playbook-instances';
    Editable = false;
    ApplicationArea = All;
    Caption = 'Confirmation', Comment = 'is-IS=Staðfesting';
    layout
    {
        area(Content)
        {
            field(ConfirmationTitle; ConfirmationTitle)
            {
                ApplicationArea = All;
                Caption = 'Title', Comment = 'is-IS=Titill';
                ToolTip = 'Shows the prepared confirmation title.', Comment = 'is-IS=Sýnir titil staðfestingar.';
            }
            field(ConfirmationText; ConfirmationText)
            {
                ApplicationArea = All;
                Caption = 'Text', Comment = 'is-IS=Texti';
                ToolTip = 'Shows the explanation prepared by the playbook.', Comment = 'is-IS=Sýnir skýringu sem keðjan undirbjó.';
                MultiLine = true;
                ShowCaption = false;
            }
            field(ConfirmationExpiry; ConfirmationExpiry)
            {
                ApplicationArea = All;
                Caption = 'Expires At', Comment = 'is-IS=Rennur út';
                ToolTip = 'Shows when the answer expires.', Comment = 'is-IS=Sýnir hvenær svarfrestur rennur út.';
            }
        }
    }

    var
        ConfirmationTitle: Text;
        ConfirmationText: Text;
        ConfirmationExpiry: DateTime;

    /// <summary>Takes the details that the host page read for the selected run, so that the user sees the version an answer is given for.</summary>
    internal procedure SetDetails(NewTitle: Text; NewText: Text; NewExpiry: DateTime)
    begin
        ConfirmationTitle := NewTitle;
        ConfirmationText := NewText;
        ConfirmationExpiry := NewExpiry;
        CurrPage.Update(false);
    end;
}
