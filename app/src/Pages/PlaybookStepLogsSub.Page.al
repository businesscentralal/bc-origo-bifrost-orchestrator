/// <summary>
/// Subpage showing step-level execution log within a playbook instance.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using System.Utilities;

page 10035552 "Playbook Step Logs Sub. ori"
{
    ContextSensitiveHelpPage = 'playbook-step-logs';
    Extensible = false;
    Caption = 'Playbook Step Log', Comment = 'is-IS=Atburðaskrá keðjuskrefa';
    PageType = ListPart;
    SourceTable = "Playbook Step Log ori";
    Editable = false;

    layout
    {
        area(Content)
        {
            repeater(StepLogs)
            {
                field("Step No."; Rec."Step No.")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the step number.', Comment = 'is-IS=Tilgreinir skrefnúmer.';
                }
                field("Iteration No."; Rec."Iteration No.")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the foreach iteration number (0 for single-call steps).', Comment = 'is-IS=Tilgreinir ítrunarnúmer (0 fyrir einfalt kall).';
                }
                field("Step Kind"; Rec."Step Kind")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the kind of step: a message, a local transform, a stop with an error, or a wait for confirmation.', Comment = 'is-IS=Tilgreinir gerð skrefsins: skilaboð, staðbundin umbreyting, stöðvun með villu eða bið eftir staðfestingu.';
                }
                field(MessageTypeText; MessageTypeText)
                {
                    ApplicationArea = All;
                    Caption = 'Message Type', Comment = 'is-IS=Skilaboðagerð';
                    ToolTip = 'Specifies the message type that was executed.', Comment = 'is-IS=Tilgreinir skilaboðagerð sem var keyrð.';
                }
                field(Status; Rec.Status)
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the step execution status.', Comment = 'is-IS=Tilgreinir stöðu keyrslu skrefsins.';
                    StyleExpr = StatusStyle;
                }
                field(Duration; Rec.Duration)
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies how long this step took.', Comment = 'is-IS=Tilgreinir hversu lengi skrefið tók.';
                }
                field("Error Text"; Rec."Error Text")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies why the step failed or was skipped. If the step ran another playbook that failed, the error of that playbook is shown here, also when the step itself is completed.', Comment = 'is-IS=Tilgreinir hvers vegna skrefið mistókst eða hvers vegna því var sleppt. Ef skrefið keyrði aðra keðju sem mistókst birtast villuboð þeirrar keðju hér, einnig þegar skrefinu sjálfu er lokið.';
                }
                field("Outcome Note"; Rec."Outcome Note")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies a result that is not an error, such as a Check that answered no, a search with nothing to try, or an attempt that is not done yet.', Comment = 'is-IS=Tilgreinir niðurstöðu sem er ekki villa, til dæmis athugun sem svaraði nei, leit þar sem ekkert var að reyna eða tilraun sem er ekki lokið enn.';
                }
                field("Confirmation Note"; Rec."Confirmation Note")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the preview count and the confirmed count of a step that confirms from the preview, or the refusal.', Comment = 'is-IS=Tilgreinir forskoðunarfjölda og staðfestan fjölda skrefs sem staðfestir út frá forskoðun, eða höfnunina.';
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(DownloadRequest)
            {
                ApplicationArea = All;
                Caption = 'Download Request', Comment = 'is-IS=Sækja beiðni';
                ToolTip = 'Download the request JSON sent to the message type.', Comment = 'is-IS=Sækja beiðni-JSON sem var send á skilaboðagerðina.';
                Image = SendTo;

                trigger OnAction()
                begin
                    CheckContentAccess();
                    DownloadBlob(Rec.GetRequestSent(), StrSubstNo(FileNameTok, 'request', Rec."Step No.", Rec."Iteration No."));
                end;
            }
            action(DownloadResponse)
            {
                ApplicationArea = All;
                Caption = 'Download Response', Comment = 'is-IS=Sækja svar';
                ToolTip = 'Download the response JSON returned by the message type.', Comment = 'is-IS=Sækja svar-JSON sem skilaboðagerðin skilaði.';
                Image = GetSourceDoc;

                trigger OnAction()
                begin
                    CheckContentAccess();
                    DownloadBlob(Rec.GetResponseReceived(), StrSubstNo(FileNameTok, 'response', Rec."Step No.", Rec."Iteration No."));
                end;
            }
            action(DownloadWorkspace)
            {
                ApplicationArea = All;
                Caption = 'Download Workspace', Comment = 'is-IS=Sækja vinnusvæði';
                ToolTip = 'Download the workspace JSON snapshot from this step.', Comment = 'is-IS=Sækja vinnusvæðis-JSON afrit frá þessu skrefi.';
                Image = Export;
                Enabled = SelectedStepFailed;

                trigger OnAction()
                begin
                    CheckContentAccess();
                    DownloadBlob(Rec.GetWorkspaceSnapshot(), StrSubstNo(FileNameTok, 'workspace', Rec."Step No.", Rec."Iteration No."));
                end;
            }
        }
    }

    var
        StatusStyle: Text;
        SelectedStepFailed: Boolean;
        MessageTypeText: Text;
        FileNameTok: Label '%1-step%2-iter%3.json', Locked = true;
        NoContentErr: Label 'No content available for download.', Comment = 'is-IS=Ekkert efni til niðurhals.';

    local procedure CheckContentAccess()
    var
        LogAccess: Codeunit "Playbook Log Access ori";
    begin
        if not LogAccess.CanRead(Rec."Instance ID") then
            Error(LogAccess.RestrictedText());
    end;

    local procedure DownloadBlob(Content: Text; FileName: Text)
    var
        TempBlob: Codeunit "Temp Blob";
        OutStr: OutStream;
        InStr: InStream;
    begin
        if Content = '' then
            Error(NoContentErr);
        TempBlob.CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.WriteText(Content);
        TempBlob.CreateInStream(InStr, TextEncoding::UTF8);
        DownloadFromStream(InStr, '', '', '*.json', FileName);
    end;

    trigger OnAfterGetCurrRecord()
    begin
        SelectedStepFailed := Rec.Status = Rec.Status::Failed;
    end;

    trigger OnAfterGetRecord()
    begin
        MessageTypeText := Rec.GetMessageTypeText();
        case Rec.Status of
            Rec.Status::Completed:
                StatusStyle := 'Favorable';
            Rec.Status::Failed:
                StatusStyle := 'Unfavorable';
            else
                StatusStyle := 'Standard';
        end;
    end;
}
