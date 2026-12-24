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
            actionref(StopRun_Promoted; StopRun) { }
        }
    }

    var
        CanStopRun: Boolean;
        StopQst: Label 'Stop this waiting run? No more steps are run, and the run cannot be continued.', Comment = 'is-IS=Stöðva þessa keyrslu sem bíður? Engin fleiri skref eru keyrð og ekki er hægt að halda henni áfram.';

    trigger OnAfterGetCurrRecord()
    begin
        CanStopRun := (Rec."Attempt No." > 0) and (Rec.Status in [Rec.Status::Waiting, Rec.Status::Running]);
    end;
}
