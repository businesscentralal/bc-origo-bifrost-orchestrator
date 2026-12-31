/// <summary>
/// Card page for a single playbook execution instance, with step log detail.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

page 10035549 "Playbook Instance Card ori"
{
    Extensible = false;
    Caption = 'Playbook Execution Detail', Comment = 'is-IS=Upplýsingar um keðjukeyrslu';
    ContextSensitiveHelpPage = 'playbook-instance-card';
    PageType = Card;
    ApplicationArea = All;
    SourceTable = "Playbook Instance ori";
    Editable = false;
    UsageCategory = None;
    DataCaptionExpression = StrSubstNo('%1 · %2', Rec."Playbook Code", Rec.Status);

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'General', Comment = 'is-IS=Almennt';

                field("Playbook Code"; Rec."Playbook Code")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the playbook that was executed.', Comment = 'is-IS=Tilgreinir keðjuna sem var keyrð.';
                }
                field(Status; Rec.Status)
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the execution status.', Comment = 'is-IS=Tilgreinir stöðu keyrslu.';
                }
                field("Started At"; Rec."Started At")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies when the execution started.', Comment = 'is-IS=Tilgreinir hvenær keyrsla hófst.';
                }
                field("Completed At"; Rec."Completed At")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies when the execution completed.', Comment = 'is-IS=Tilgreinir hvenær keyrslu lauk.';
                }
                field("Total Duration"; Rec."Total Duration")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the total execution time.', Comment = 'is-IS=Tilgreinir heildartíma keyrslu.';
                }
            }
            group(ConfirmationDetails)
            {
                Caption = 'Confirmation', Comment = 'is-IS=Staðfesting';
                Visible = Rec.Status = Rec.Status::"Waiting for Confirmation";
                field(ConfirmationTitle; ConfirmationTitle)
                {
                    ApplicationArea = All;
                    ToolTip = 'Shows the prepared confirmation title.', Comment = 'is-IS=Sýnir titil staðfestingar.';
                    Caption = 'Title', Comment = 'is-IS=Titill';
                }
                field(ConfirmationText; ConfirmationText)
                {
                    ApplicationArea = All;
                    ToolTip = 'Shows the explanation prepared by the playbook.', Comment = 'is-IS=Sýnir skýringu sem keðjan undirbjó.';
                    Caption = 'Text', Comment = 'is-IS=Texti';
                    MultiLine = true;
                }
                field(ConfirmationExpiry; ConfirmationExpiry)
                {
                    ApplicationArea = All;
                    ToolTip = 'Shows when the answer expires.', Comment = 'is-IS=Sýnir hvenær svarfrestur rennur út.';
                    Caption = 'Expires At', Comment = 'is-IS=Rennur út';
                }
                field(ConfirmationWorkspace; ConfirmationWorkspace)
                {
                    ApplicationArea = All;
                    ToolTip = 'Shows the masked workspace to the user who started the run and to users who may confirm it.', Comment = 'is-IS=Sýnir hulið vinnusvæði þeim sem ræsti keyrsluna og notendum sem mega staðfesta hana.';
                    Caption = 'Workspace', Comment = 'is-IS=Vinnusvæði';
                    MultiLine = true;
                }
                part(ConfirmationFiles; "Playbook Confirm Files ori")
                {
                    ApplicationArea = All;
                }
            }
            group(Waiting)
            {
                Caption = 'Attempts', Comment = 'is-IS=Tilraunir';
                Visible = Rec."Attempt No." > 0;

                field("Waiting Step No."; Rec."Waiting Step No.")
                {
                    ApplicationArea = All;
                }
                field("Attempt No."; Rec."Attempt No.")
                {
                    ApplicationArea = All;
                }
                field("Next Attempt At"; Rec."Next Attempt At")
                {
                    ApplicationArea = All;
                }
            }
            group(ConfirmationAnswer)
            {
                Caption = 'Confirmation Answer', Comment = 'is-IS=Svar við staðfestingu';
                Visible = IsAnswered;

                field("Started By"; StartedByName)
                {
                    ApplicationArea = All;
                    Caption = 'Started By', Comment = 'is-IS=Ræst af';
                    ToolTip = 'Specifies the user who started the run.', Comment = 'is-IS=Tilgreinir notandann sem ræsti keyrsluna.';
                }
                field("Answered By"; AnsweredByName)
                {
                    ApplicationArea = All;
                    Caption = 'Answered By', Comment = 'is-IS=Svarað af';
                    ToolTip = 'Specifies the user who answered the confirmation.', Comment = 'is-IS=Tilgreinir notandann sem svaraði staðfestingunni.';
                }
                field("Answered At"; Rec."Answered At")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies when the confirmation was answered.', Comment = 'is-IS=Tilgreinir hvenær staðfestingunni var svarað.';
                }
                field("Answer Reason"; Rec."Answer Reason")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the reason recorded with the answer.', Comment = 'is-IS=Tilgreinir ástæðuna sem var skráð með svarinu.';
                }
                field("Answer Source"; AnswerSourceText)
                {
                    ApplicationArea = All;
                    Caption = 'Answer Source', Comment = 'is-IS=Uppruni svars';
                    ToolTip = 'Specifies whether the answer came from the run log or a message type.', Comment = 'is-IS=Tilgreinir hvort svarið kom úr keyrsluskrá eða skilaboðagerð.';
                }
            }
            group(Counters)
            {
                Caption = 'Counters', Comment = 'is-IS=Teljarar';

                field("Steps Executed"; Rec."Steps Executed")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the number of steps executed.', Comment = 'is-IS=Tilgreinir fjölda keyrðra skrefa.';
                }
                field("Steps Failed"; Rec."Steps Failed")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the number of steps that failed.', Comment = 'is-IS=Tilgreinir fjölda skrefa sem mistókst.';
                }
                field("Items Processed"; Rec."Items Processed")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the total foreach items processed.', Comment = 'is-IS=Tilgreinir heildarfjölda hluta unninna.';
                }
            }
            group(ErrorGroup)
            {
                Caption = 'Error', Comment = 'is-IS=Villa';
                Visible = Rec."Error Text" <> '';

                field("Authored Stop"; Rec."Authored Stop")
                {
                    ApplicationArea = All;
                }
                field("Error Text"; Rec."Error Text")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the error message if the playbook failed.', Comment = 'is-IS=Tilgreinir villuboð ef keðjan mistókst.';
                }
            }
            part(StepLogs; "Playbook Step Logs Sub. ori")
            {
                ApplicationArea = All;
                SubPageLink = "Instance ID" = field(ID);
                Caption = 'Step Log', Comment = 'is-IS=Atburðaskrá skrefa';
            }
        }
        area(FactBoxes)
        {
            part(StepLogDetail; "Playbook Step Log Dtl. FB ori")
            {
                ApplicationArea = All;
                Provider = StepLogs;
                SubPageLink = "Instance ID" = field("Instance ID"), "Step No." = field("Step No."), "Iteration No." = field("Iteration No.");
                Caption = 'Selected Step', Comment = 'is-IS=Valið skref';
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(ConfirmRun)
            {
                ApplicationArea = All;
                Caption = 'Confirm', Comment = 'is-IS=Staðfesta';
                ToolTip = 'Confirm the prepared run. Its starter may confirm it, and so may a user with Bifrost Confirm Prepared Runs. The rest of the run uses the permissions of the user who confirms.', Comment = 'is-IS=Staðfesta tilbúna keyrslu. Upphafsnotandi má staðfesta hana og einnig notandi með Bifröst staðfesta tilbúnar keyrslur. Afgangur keyrslunnar notar heimildir þess sem staðfestir.';
                Image = Approve;
                Enabled = Rec.Status = Rec.Status::"Waiting for Confirmation";
                trigger OnAction()
                var
                    Confirmation: Codeunit "Playbook Confirmation ori";
                begin
                    Confirmation.AnswerFromPage(Rec.ID, 'confirm', PreparedAt);
                    CurrPage.Update(false);
                end;
            }
            action(PreparedLines)
            {
                ApplicationArea = All;
                Caption = 'Prepared Lines', Comment = 'is-IS=Tilbúnar línur';
                ToolTip = 'Shows the lines the run has prepared, and lets you change the values the playbook allows. The run keeps waiting. The user who started the run and a user with Bifrost Confirm Prepared Runs can open them.', Comment = 'is-IS=Sýnir línurnar sem keyrslan hefur undirbúið og leyfir þér að breyta þeim gildum sem keðjan leyfir. Keyrslan bíður áfram. Sá sem ræsti keyrsluna og notandi með Bifröst staðfesta tilbúnar keyrslur geta opnað þær.';
                Image = EditLines;
                Enabled = CanOpenLines;

                trigger OnAction()
                var
                    Confirmation: Codeunit "Playbook Confirmation ori";
                begin
                    Confirmation.OpenLines(Rec.ID, PreparedAt);
                    CurrPage.Update(false);
                end;
            }
            action(RejectRun)
            {
                ApplicationArea = All;
                Caption = 'Reject', Comment = 'is-IS=Hafna';
                ToolTip = 'Reject the prepared run. Its starter may reject it, and so may a user with Bifrost Reject Prepared Runs or Bifrost Confirm Prepared Runs.', Comment = 'is-IS=Hafna tilbúinni keyrslu. Upphafsnotandi má hafna henni og einnig notandi með Bifröst hafna tilbúnum keyrslum eða Bifröst staðfesta tilbúnar keyrslur.';
                Image = Reject;
                Enabled = Rec.Status = Rec.Status::"Waiting for Confirmation";
                trigger OnAction()
                var
                    Confirmation: Codeunit "Playbook Confirmation ori";
                begin
                    Confirmation.AnswerFromPage(Rec.ID, 'reject', PreparedAt);
                    CurrPage.Update(false);
                end;
            }

            action(StopRun)
            {
                ApplicationArea = All;
                Caption = 'Stop Waiting Run', Comment = 'is-IS=Stöðva keyrslu sem bíður';
                ToolTip = 'Stops a run that waits for its next attempt. Its job is removed, no more steps are run and the status becomes Cancelled. An attempt that is being made finishes its call.', Comment = 'is-IS=Stöðvar keyrslu sem bíður eftir næstu tilraun. Verk hennar er fjarlægt, engin fleiri skref eru keyrð og staðan verður Hætt við. Tilraun sem stendur yfir klárar kall sitt.';
                Image = Stop;
                AccessByPermission = tabledata "Playbook Instance ori" = M;
                Enabled = CanStopRun;

                trigger OnAction()
                var
                    WaitMgt: Codeunit "Playbook Wait Mgt ori";
                begin
                    if not Confirm(StopQst) then
                        exit;
                    WaitMgt.Stop(Rec.ID);
                    CurrPage.Update(false);
                end;
            }
        }
        area(Promoted)
        {
            actionref(ConfirmRun_Promoted; ConfirmRun)
            {
            }
            actionref(PreparedLines_Promoted; PreparedLines)
            {
            }
            actionref(RejectRun_Promoted; RejectRun)
            {
            }
            actionref(StopRun_Promoted; StopRun)
            {
            }
        }
    }

    var
        ConfirmationTitle: Text;
        ConfirmationText: Text;
        ConfirmationWorkspace: Text;
        ConfirmationExpiry: DateTime;
        PreparedAt: DateTime;
        StartedByName: Text;
        AnsweredByName: Text;
        AnswerSourceText: Text;
        RunLogLbl: Label 'Run log', Comment = 'is-IS=Keyrsluskrá';
        MessageTypeLbl: Label 'Message type', Comment = 'is-IS=Skilaboðagerð';
        CanStopRun: Boolean;
        CanOpenLines: Boolean;
        IsAnswered: Boolean;
        StopQst: Label 'Stop this waiting run? No more steps are run, and the run cannot be continued.', Comment = 'is-IS=Stöðva þessa keyrslu sem bíður? Engin fleiri skref eru keyrð og ekki er hægt að halda henni áfram.';

    trigger OnAfterGetCurrRecord()
    var
        Confirmation: Codeunit "Playbook Confirmation ori";
    begin
        LoadConfirmation();
        StartedByName := Confirmation.GetUserName(Rec."Initiated By");
        AnsweredByName := Confirmation.GetUserName(Rec."Answered By");
        case Rec."Answer Source" of
            'Run log':
                AnswerSourceText := RunLogLbl;
            'Message type':
                AnswerSourceText := MessageTypeLbl;
            else
                AnswerSourceText := Rec."Answer Source";
        end;
        // The Web Client does not hide a group on a comparison with 0DT in the Visible property.
        IsAnswered := Rec."Answered At" <> 0DT;
        CanOpenLines := (Rec.Status = Rec.Status::"Waiting for Confirmation") and Confirmation.CanOpenLines(Rec.ID);
        CanStopRun := (Rec."Attempt No." > 0) and (Rec.Status in [Rec.Status::Waiting, Rec.Status::Running]);
    end;
    local procedure LoadConfirmation()
    var
        Confirmation: Codeunit "Playbook Confirmation ori";
    begin
        Confirmation.GetPageDetails(Rec.ID, ConfirmationTitle, ConfirmationText, ConfirmationExpiry, ConfirmationWorkspace, PreparedAt);
        CurrPage.ConfirmationFiles.Page.SetRun(Rec.ID);
    end;
}
