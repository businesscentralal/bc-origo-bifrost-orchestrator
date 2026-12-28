/// <summary>
/// Factbox showing the request sent and response received for the selected step log entry.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

page 10035555 "Playbook Step Log Dtl. FB ori"
{
    ContextSensitiveHelpPage = 'playbook-step-log-detail-fact-box';
    Extensible = false;
    Caption = 'Selected Step', Comment = 'is-IS=Valið skref';
    PageType = CardPart;
    SourceTable = "Playbook Step Log ori";
    Editable = false;

    layout
    {
        area(Content)
        {
            group(RestrictedGroup)
            {
                ShowCaption = false;
                Visible = Restricted;

                field(RestrictedText; RestrictedText)
                {
                    ApplicationArea = All;
                    ShowCaption = false;
                    ToolTip = 'Specifies why the stored content of the selected step is not shown.', Comment = 'is-IS=Tilgreinir hvers vegna vistað innihald valda skrefsins er ekki sýnt.';
                    MultiLine = true;
                }
            }
            group(RequestGroup)
            {
                Visible = not Restricted;
                Caption = 'Request Sent', Comment = 'is-IS=Beiðni send';

                field(RequestText; RequestText)
                {
                    ApplicationArea = All;
                    ShowCaption = false;
                    ToolTip = 'Specifies the request payload sent to the message type for the selected step.', Comment = 'is-IS=Tilgreinir beiðnina sem var send á skilaboðagerðina fyrir valið skref.';
                    MultiLine = true;
                }
            }
            group(ResponseGroup)
            {
                Visible = not Restricted;
                Caption = 'Response Received', Comment = 'is-IS=Svar móttekið';

                field(ResponseText; ResponseText)
                {
                    ApplicationArea = All;
                    ShowCaption = false;
                    ToolTip = 'Specifies the response returned by the message type for the selected step.', Comment = 'is-IS=Tilgreinir svarið sem skilaboðagerðin skilaði fyrir valið skref.';
                    MultiLine = true;
                }
            }
            group(WorkspaceGroup)
            {
                Visible = not Restricted;
                Caption = 'Workspace Snapshot', Comment = 'is-IS=Vinnusvæðisafrit';

                field(WorkspaceText; WorkspaceText)
                {
                    ApplicationArea = All;
                    ShowCaption = false;
                    ToolTip = 'Workspace JSON at the time of failure.', Comment = 'is-IS=Vinnusvæðis-JSON þegar villa átti sér stað.';
                    MultiLine = true;
                }
            }
        }
    }

    var
        RequestText: Text;
        ResponseText: Text;
        WorkspaceText: Text;
        RestrictedText: Text;
        Restricted: Boolean;

    trigger OnAfterGetRecord()
    var
        LogAccess: Codeunit "Playbook Log Access ori";
    begin
        Restricted := not LogAccess.CanRead(Rec."Instance ID");
        if Restricted then begin
            RestrictedText := LogAccess.RestrictedText();
            Clear(RequestText);
            Clear(ResponseText);
            Clear(WorkspaceText);
            exit;
        end;
        RequestText := Rec.GetRequestSent();
        ResponseText := Rec.GetResponseReceived();
        WorkspaceText := Rec.GetWorkspaceSnapshot();
    end;
}
