namespace Origo.Bifrost.Orchestrator;

/// <summary>Shows the title, the text and the expiry of the confirmation that the selected run waits for. The host page reads the details and passes them in. The link to the host clears the part when the list is empty.</summary>
page 10035111 "Playbook Confirm Details ori"
{
    PageType = CardPart;
    SourceTable = "Playbook Instance ori";
    ContextSensitiveHelpPage = 'playbook-instances';
    Editable = false;
    ApplicationArea = All;
    Caption = 'Confirmation', Comment = 'is-IS=Staðfesting';
    layout
    {
        area(Content)
        {
            group(Details)
            {
                ShowCaption = false;
                Visible = DetailsShown;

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
    }

    var
        ConfirmationTitle: Text;
        ConfirmationText: Text;
        ConfirmationExpiry: DateTime;
        DetailsId: Guid;
        DetailsShown: Boolean;

    trigger OnAfterGetCurrRecord()
    begin
        ShowOwnDetails();
    end;

    /// <summary>Takes the details that the host page read for the selected run, so that the user sees the version an answer is given for.</summary>
    internal procedure SetDetails(InstanceId: Guid; NewTitle: Text; NewText: Text; NewExpiry: DateTime)
    begin
        DetailsId := InstanceId;
        ConfirmationTitle := NewTitle;
        ConfirmationText := NewText;
        ConfirmationExpiry := NewExpiry;
        ShowOwnDetails();
        CurrPage.Update(false);
    end;

    /// <summary>Shows the details only for the run they were read for. The host's call and the part's own read come in either order, so the values are kept.</summary>
    local procedure ShowOwnDetails()
    begin
        DetailsShown := (not IsNullGuid(Rec.ID)) and (Rec.ID = DetailsId);
    end;
}
