/// <summary>
/// List page for playbook execution instances (log).
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

page 10035550 "Playbook Instances ori"
{
    Extensible = false;
    Caption = 'Playbook Execution Log', Comment = 'is-IS=Keyrsluskrá keðju';
    ContextSensitiveHelpPage = 'playbook-instances';
    PageType = List;
    ApplicationArea = All;
    UsageCategory = None;
    SourceTable = "Playbook Instance ori";
    Editable = false;
    CardPageId = "Playbook Instance Card ori";
    SourceTableView = sorting("Playbook Code", "Started At") order(descending);

    layout
    {
        area(Content)
        {
            group(PreparedRun)
            {
                Caption = 'Confirmation', Comment = 'is-IS=Staðfesting';
                field(WaitingCount; WaitingCount)
                {
                    ApplicationArea = All;
                    Caption = 'Waiting Runs', Comment = 'is-IS=Keyrslur sem bíða';
                    ToolTip = 'Shows the number of runs waiting for confirmation in this playbook view.', Comment = 'is-IS=Sýnir fjölda keyrslna sem bíða staðfestingar í þessari keðjusýn.';
                }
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
                }
                field(ConfirmationExpiry; ConfirmationExpiry)
                {
                    ApplicationArea = All;
                    Caption = 'Expires At', Comment = 'is-IS=Rennur út';
                    ToolTip = 'Shows when the answer expires.', Comment = 'is-IS=Sýnir hvenær svarfrestur rennur út.';
                }
                field(ConfirmationWorkspace; ConfirmationWorkspace)
                {
                    ApplicationArea = All;
                    Caption = 'Workspace', Comment = 'is-IS=Vinnusvæði';
                    ToolTip = 'Shows the masked workspace to the user who started the run and to users who may confirm it.', Comment = 'is-IS=Sýnir hulið vinnusvæði þeim sem ræsti keyrsluna og notendum sem mega staðfesta hana.';
                    MultiLine = true;
                }
                part(ConfirmationFiles; "Playbook Confirm Files ori")
                {
                    ApplicationArea = All;
                }
            }
            repeater(Instances)
            {
                field("Playbook Code"; Rec."Playbook Code")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the playbook that was executed.', Comment = 'is-IS=Tilgreinir keðjuna sem var keyrð.';
                }
                field(Status; Rec.Status)
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the execution status.', Comment = 'is-IS=Tilgreinir stöðu keyrslu.';
                    StyleExpr = StatusStyle;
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
                field("Error Text"; Rec."Error Text")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the error message if the playbook failed.', Comment = 'is-IS=Tilgreinir villuboð ef keðjan mistókst.';
                }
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
            action(CloseAbandoned)
            {
                ApplicationArea = All;
                Caption = 'Close Abandoned Runs', Comment = 'is-IS=Loka yfirgefnum keyrslum';
                ToolTip = 'Marks the runs in this list that have been Running for more than 24 hours as Failed, with an error text and a completion time. Nothing is deleted and the step log stays.', Comment = 'is-IS=Merkir keyrslur á þessum lista sem hafa verið í gangi í meira en 24 klukkustundir sem mistókst, með villutexta og lokatíma. Engu er eytt og skrefaskráin helst.';
                Image = Close;

                trigger OnAction()
                var
                    Instance: Record "Playbook Instance ori";
                    LogMgt: Codeunit "Playbook Log Mgt ori";
                    Closed: Integer;
                begin
                    if not Confirm(CloseAbandonedQst) then
                        exit;
                    Instance.CopyFilters(Rec);
                    Closed := LogMgt.CloseAbandonedInstances(Instance, 24);
                    CurrPage.Update(false);
                    Message(ClosedMsg, Closed);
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
            actionref(CloseAbandoned_Promoted; CloseAbandoned)
            {
            }
        }
    }

    views
    {
        view(WaitingConfirmation)
        {
            Caption = 'Waiting for Confirmation', Comment = 'is-IS=Bíður staðfestingar';
            Filters = where(Status = const("Waiting for Confirmation"));
        }
    }


    var
        WaitingCount: Integer;
        ConfirmationTitle: Text;
        ConfirmationText: Text;
        ConfirmationWorkspace: Text;
        ConfirmationExpiry: DateTime;
        PreparedAt: DateTime;
        StatusStyle: Text;
        CanStopRun: Boolean;
        CanOpenLines: Boolean;
        StopQst: Label 'Stop this waiting run? No more steps are run, and the run cannot be continued.', Comment = 'is-IS=Stöðva þessa keyrslu sem bíður? Engin fleiri skref eru keyrð og ekki er hægt að halda henni áfram.';
        CloseAbandonedQst: Label 'Mark every run in this list that has been Running for more than 24 hours as Failed? Nothing is deleted.', Comment = 'is-IS=Merkja allar keyrslur á þessum lista sem hafa verið í gangi í meira en 24 klukkustundir sem mistókst? Engu er eytt.';
        ClosedMsg: Label '%1 abandoned run(s) closed as Failed.', Comment = '%1 = number of runs, is-IS=%1 yfirgefnum keyrslum var lokað sem mistókst.';

    trigger OnAfterGetCurrRecord()
    var
        WaitingInstance: Record "Playbook Instance ori";
        Confirmation: Codeunit "Playbook Confirmation ori";
    begin
        WaitingInstance.CopyFilters(Rec);
        WaitingInstance.SetRange(Status, WaitingInstance.Status::"Waiting for Confirmation");
        WaitingCount := WaitingInstance.Count();
        Confirmation.GetPageDetails(Rec.ID, ConfirmationTitle, ConfirmationText, ConfirmationExpiry, ConfirmationWorkspace, PreparedAt);
        CurrPage.ConfirmationFiles.Page.SetRun(Rec.ID);
        CanOpenLines := (Rec.Status = Rec.Status::"Waiting for Confirmation") and Confirmation.CanOpenLines(Rec.ID);
        CanStopRun := (Rec."Attempt No." > 0) and (Rec.Status in [Rec.Status::Waiting, Rec.Status::Running]);
    end;

    trigger OnAfterGetRecord()
    begin
        case Rec.Status of
            Rec.Status::Completed:
                StatusStyle := 'Favorable';
            Rec.Status::Failed:
                StatusStyle := 'Unfavorable';
            Rec.Status::Running, Rec.Status::Waiting:
                StatusStyle := 'Ambiguous';
            else
                StatusStyle := 'Standard';
        end;
    end;
}
