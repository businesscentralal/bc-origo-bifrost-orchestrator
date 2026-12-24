/// <summary>
/// Full-page editor for a playbook step's JSON request template, hosting the
/// Bifrost Base text editor control add-in.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

page 10035556 "Playbook Template Editor ori"
{
    ContextSensitiveHelpPage = 'playbook-template-editor';
    Extensible = false;
    Caption = 'Playbook Template Editor', Comment = 'is-IS=Ritill keðjusniðmáts';
    PageType = CardPart;
    SourceTable = "Playbook Step ori";
    DataCaptionExpression = GetCaption();
    UsageCategory = None;
    InsertAllowed = false;
    DeleteAllowed = false;
    ShowFilter = false;

    layout
    {
        area(Content)
        {
            field("Step Kind"; Rec."Step Kind")
            {
                ApplicationArea = All;
                Editable = false;
            }
            group(RequestTemplate)
            {
                Caption = 'Request Template', Comment = 'is-IS=Sniðmát beiðni';
                ShowCaption = false;

                usercontrol(DataEditor; "Text Editor ori")
                {
                    ApplicationArea = All;

                    trigger ControlReady()
                    begin
                        CurrPage.DataEditor.SetReadOnly(IsReadOnly());
                        CurrPage.DataEditor.SetContent(DataAsText);
                    end;

                    trigger ContentChanged(Content: Text)
                    begin
                        if IsReadOnly() then
                            exit;

                        Rec.SetRequestTemplate(Content);
                        Rec.Modify(true);
                    end;
                }
            }
        }
    }

    var
        DataAsText: Text;
        TransformInputLbl: Label 'Transform Input', Comment = 'is-IS=Inntak umbreytingar';

    trigger OnAfterGetCurrRecord()
    begin
        DataAsText := Rec.GetRequestTemplate();
        CurrPage.DataEditor.SetReadOnly(IsReadOnly());
        CurrPage.DataEditor.SetContent(DataAsText);
    end;

    local procedure IsReadOnly(): Boolean
    begin
        // A stop step has no request.
        exit(not CurrPage.Editable() or (Rec."Step Kind" = Rec."Step Kind"::StopWithError));
    end;

    local procedure GetCaption(): Text
    begin
        if Rec."Step Kind" = Rec."Step Kind"::Transform then
            exit(TransformInputLbl);
        exit(Rec.FieldCaption("Request Template"));
    end;
}
