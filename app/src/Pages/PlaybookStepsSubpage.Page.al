/// <summary>
/// Subpage for playbook steps — inline editing of step definitions.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using System.Utilities;

page 10035553 "Playbook Steps Subpage ori"
{
    ContextSensitiveHelpPage = 'playbook-steps';
    Extensible = false;
    Caption = 'Playbook Steps', Comment = 'is-IS=Keðjuskref';
    PageType = ListPart;
    SourceTable = "Playbook Step ori";
    AutoSplitKey = true;
    DelayedInsert = true;

    layout
    {
        area(Content)
        {
            repeater(Steps)
            {
                IndentationColumn = IndentLevel;
                IndentationControls = Description;

                field("Step No."; Rec."Step No.")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the step sequence number. Renumbering moves its conditions and field transforms and updates references. Save the step before adding conditions or field transforms. A playbook import saves steps before their children in one transaction; a failed row rolls back the whole import.', Comment = 'is-IS=Tilgreinir raðnúmer skrefsins. Endurnúmerun flytur skilyrði og reitaumbreytingar þess og uppfærir tilvísanir. Vistaðu skrefið áður en skilyrðum eða reitaumbreytingum er bætt við. Keðjuinnflutningur vistar skref á undan undirlínum í einni færslu; villa í línu bakfærir allan innflutninginn.';
                    StyleExpr = StepStatusStyle;
                }
                field(LastStatus; LastRunStatusText)
                {
                    ApplicationArea = All;
                    Caption = 'Last Run', Comment = 'is-IS=Síðasta keyrsla';
                    ToolTip = 'Status from the most recent playbook execution.', Comment = 'is-IS=Staða úr síðustu keyrslu keðju.';
                    Editable = false;
                    StyleExpr = StepStatusStyle;
                    Width = 6;
                }
                field(Description; Rec.Description)
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the step description.', Comment = 'is-IS=Tilgreinir lýsingu skrefsins.';
                    StyleExpr = DescriptionStyle;

                    trigger OnValidate()
                    begin
                        SetDescriptionStyle();
                    end;
                }
                field("Confirmation Title"; Rec."Confirmation Title")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the title shown before the run is confirmed.', Comment = 'is-IS=Tilgreinir titil sem birtist áður en keyrslan er staðfest.';
                }
                field("Confirmation Text"; Rec."Confirmation Text")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the explanation shown before confirmation. Workspace references are filled in.', Comment = 'is-IS=Tilgreinir skýringu sem birtist fyrir staðfestingu. Tilvísanir í vinnusvæði eru fylltar út.';
                }
                field("Confirmation Files"; Rec."Confirmation Files")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies workspace paths containing staging IDs, separated by commas. Files are held with the run.', Comment = 'is-IS=Tilgreinir vinnusvæðisslóðir með sviðsetningarauðkennum, aðskildar með kommum. Skrár eru varðveittar með keyrslunni.';
                }
                field("Confirmation Hours"; Rec."Confirmation Hours")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the hours before confirmation expires, from 1 to 720. Default 24.', Comment = 'is-IS=Tilgreinir klukkustundir þar til staðfesting rennur út, frá 1 til 720. Sjálfgefið er 24.';
                }
                field("Answer Name"; Rec."Answer Name")
                {
                    ApplicationArea = All;
                    Visible = false;
                }
                field("Answer Label"; Rec."Answer Label")
                {
                    ApplicationArea = All;
                    Visible = false;
                }
                field("Choices From"; Rec."Choices From")
                {
                    ApplicationArea = All;
                    Visible = false;
                }
                field("Choice Property"; Rec."Choice Property")
                {
                    ApplicationArea = All;
                    Visible = false;
                }
                field("Allow Another Value"; Rec."Allow Another Value")
                {
                    ApplicationArea = All;
                    Visible = false;
                }
                field("Answer Required"; Rec."Answer Required")
                {
                    ApplicationArea = All;
                    Visible = false;
                }
                field("Answer Pattern"; Rec."Answer Pattern")
                {
                    ApplicationArea = All;
                    Visible = false;
                }
                field("Editable File"; Rec."Editable File")
                {
                    ApplicationArea = All;
                    Visible = false;
                }
                field("Lines May Be Removed"; Rec."Lines May Be Removed")
                {
                    ApplicationArea = All;
                    Visible = false;
                }
                field("Shown Properties"; Rec."Shown Properties")
                {
                    ApplicationArea = All;
                    Visible = false;
                }
                field("Total Property"; Rec."Total Property")
                {
                    ApplicationArea = All;
                    Visible = false;
                }
                field("Total By"; Rec."Total By")
                {
                    ApplicationArea = All;
                    Visible = false;
                }
                field("Editable List"; Rec."Editable List")
                {
                    ApplicationArea = All;
                    Visible = false;
                }
                field("Line Key"; Rec."Line Key")
                {
                    ApplicationArea = All;
                    Visible = false;
                }
                field("Editable Properties"; Rec."Editable Properties")
                {
                    ApplicationArea = All;
                    Visible = false;
                }
                field("Step Kind"; Rec."Step Kind")
                {
                    ApplicationArea = All;

                    trigger OnValidate()
                    begin
                        SetStopStep();
                    end;
                }
                field("Error Text"; Rec."Error Text")
                {
                    ApplicationArea = All;
                    Editable = IsStopStep;
                }
                field("Message Type"; Rec."Message Type")
                {
                    ApplicationArea = All;
                    Editable = not IsStopStep;
                    ToolTip = 'Specifies the Bifrost message type to execute.', Comment = 'is-IS=Tilgreinir Bifröst skilaboðagerð til keyrslu.';
                }
                field("Iterate Array Path"; Rec."Iterate Array Path")
                {
                    ApplicationArea = All;
                    Editable = not IsStopStep;
                    ToolTip = 'Specifies the path to the array to loop over. A Transform step maps every element without a message call and returns all rows as one list in result. Leave empty for a single call.', Comment = 'is-IS=Tilgreinir slóð fylkisins sem á að ítra. Umbreytingarskref varpar hverju staki án skilaboðakalls og skilar öllum línunum sem einum lista í result. Skilja eftir autt fyrir eitt kall.';
                }
                field("Iterate Source Step No."; Rec."Iterate Source Step No.")
                {
                    ApplicationArea = All;
                    Editable = not IsStopStep;
                    ToolTip = 'Specifies which prior step''s response contains the array to iterate.', Comment = 'is-IS=Tilgreinir hvaða fyrra skref inniheldur fylkið til ítrunar.';
                }
                field("Step Type"; Rec."Step Type")
                {
                    ApplicationArea = All;
                    Editable = not IsStopStep;
                    ToolTip = 'Action: a false success condition is a failure. Check: it is simply the answer, and does not fail the run.', Comment = 'is-IS=Aðgerð: ósatt árangursskilyrði telst villa. Athugun: það er einfaldlega svarið og fellir ekki keyrsluna.';
                }
                field("Result Log Paths"; Rec."Result Log Paths")
                {
                    ApplicationArea = All;
                    Editable = not IsStopStep;
                    ToolTip = 'Specifies the response values stored for later steps, as source>target pairs separated by commas. For example, result.no>customerNo on step 10 is read by a later step as @10.customerNo.', Comment = 'is-IS=Tilgreinir gildi úr svarinu sem eru geymd fyrir síðari skref, sem pör á forminu source>target aðskilin með kommum. Til dæmis les síðara skref gildið úr result.no>customerNo á skrefi 10 sem @10.customerNo.';
                }
                field("Summary Paths"; Rec."Summary Paths")
                {
                    ApplicationArea = All;
                    Editable = not IsStopStep;
                    ToolTip = 'Response paths copied into the run report for this step. Keep it small — this feeds the report, not later steps.', Comment = 'is-IS=Slóðir í svari sem afritast í keyrsluskýrslu þessa skrefs. Hafðu það stutt — þetta fer í skýrsluna, ekki í síðari skref.';
                }
                field("Max Count"; Rec."Max Count")
                {
                    ApplicationArea = All;
                    Editable = not IsStopStep;
                    ToolTip = 'Specifies the most the step may confirm on its own when its request sends "expectedCount": "@preview". Above it the step stops with ConfirmationRequired. Leave blank otherwise.', Comment = 'is-IS=Tilgreinir mest það sem skrefið má staðfesta sjálft þegar beiðnin sendir "expectedCount": "@preview". Yfir því stöðvast skrefið með ConfirmationRequired. Skildu annars autt.';
                }
                field("Exclude From Run Status"; Rec."Exclude From Run Status")
                {
                    ApplicationArea = All;
                    Editable = not IsStopStep;
                    ToolTip = 'Leave this step out of the run status and the report. Use it for the reporting steps themselves.', Comment = 'is-IS=Halda þessu skrefi utan við stöðu keyrslu og skýrslu. Notist fyrir skýrsluskrefin sjálf.';
                }
                field("Next Step No. (Success)"; Rec."Next Step No. (Success)")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the next step when the condition succeeds. 0 = playbook complete.', Comment = 'is-IS=Tilgreinir næsta skref þegar skilyrði stenst. 0 = keðja lokið.';
                }
                field("Next Step No. (Failure)"; Rec."Next Step No. (Failure)")
                {
                    ApplicationArea = All;
                    Editable = not IsStopStep;
                    ToolTip = 'Specifies the next step when the condition fails. 0 = playbook ends.', Comment = 'is-IS=Tilgreinir næsta skref þegar skilyrði bregst. 0 = keðju lýkur.';
                }
                field("Stop On Item Error"; Rec."Stop On Item Error")
                {
                    ApplicationArea = All;
                    Editable = not IsStopStep;
                    ToolTip = 'Specifies whether to abort the playbook when a foreach item fails.', Comment = 'is-IS=Tilgreinir hvort stöðva eigi keðjuna þegar hlutur í ítrun bregst.';
                }
                field("Stop At First Success"; Rec."Stop At First Success")
                {
                    ApplicationArea = All;
                    Editable = not IsStopStep;
                }
                field("Commit After Step"; Rec."Commit After Step")
                {
                    ApplicationArea = All;
                    Editable = not IsStopStep;
                }
                field("Retry Until Done"; Rec."Retry Until Done")
                {
                    ApplicationArea = All;
                }
                field("Retry Every (Minutes)"; Rec."Retry Every (Minutes)")
                {
                    ApplicationArea = All;
                    Editable = Rec."Retry Until Done";
                }
                field("Max Attempts"; Rec."Max Attempts")
                {
                    ApplicationArea = All;
                    Editable = Rec."Retry Until Done";
                }
                field(Disabled; Rec.Disabled)
                {
                    ApplicationArea = All;
                    ToolTip = 'Disables this step so the runner skips it without executing.', Comment = 'is-IS=Gerir skrefið óvirkt svo keyrsluvélin sleppi því.';

                    trigger OnValidate()
                    begin
                        CurrPage.SaveRecord();
                        UpdateDisabledState();
                    end;
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(DeleteDisabledSteps)
            {
                ApplicationArea = All;
                Caption = 'Delete Disabled Steps', Comment = 'is-IS=Eyða óvirkum skrefum';
                ToolTip = 'Delete all disabled steps in this playbook with their conditions and Transform mappings, preserving flow and run history.', Comment = 'is-IS=Eyða öllum óvirkum skrefum í þessari keðju ásamt skilyrðum og umbreytingarvörpunum, varðveita flæði og keyrslusögu.';
                Image = Delete;
                AccessByPermission = tabledata "Playbook Step ori" = D;
                Enabled = HasDisabledSteps;

                trigger OnAction()
                begin
                    DeleteDisabledStepsWithConfirmation();
                end;
            }
        }
    }

    trigger OnInsertRecord(BelowxRec: Boolean): Boolean
    var
        Integrity: Codeunit "Playbook Integrity ori";
    begin
        Integrity.NotifySavedRows(Rec."Playbook Code", Rec."Step No.");
        exit(true);
    end;

    trigger OnAfterGetCurrRecord()
    begin
        SetStopStep();
        UpdateDisabledState();
    end;

    trigger OnNewRecord(BelowxRec: Boolean)
    begin
        IsStopStep := false;
        UpdateDisabledState();
    end;

    local procedure DeleteDisabledStepsWithConfirmation()
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
        ConfirmManagement: Codeunit "Confirm Management";
        StepNumbers: Text;
        Removed: Integer;
    begin
        CurrPage.SaveRecord();
        Step.SetRange("Playbook Code", Rec."Playbook Code");
        Step.SetRange(Disabled, true);
        Step.SetLoadFields("Step No.");
        Step.ReadIsolation := IsolationLevel::ReadCommitted;
        if not Step.FindSet() then begin
            Message(NothingToDeleteMsg);
            exit;
        end;
        repeat
            if StepNumbers <> '' then
                StepNumbers += ', ';
            StepNumbers += Format(Step."Step No.");
        until Step.Next() = 0;
        if not ConfirmManagement.GetResponseOrDefault(StrSubstNo(DeleteDisabledQst, Step.Count(), StepNumbers, Rec."Playbook Code"), false) then
            exit;
        Playbook.Get(Rec."Playbook Code");
        Removed := Playbook.DeleteDisabledSteps();
        CurrPage.Update(false);
        Message(DisabledRemovedMsg, Removed);
    end;

    local procedure UpdateDisabledState()
    var
        Step: Record "Playbook Step ori";
    begin
        Step.SetRange("Playbook Code", Rec."Playbook Code");
        Step.SetRange(Disabled, true);
        HasDisabledSteps := not Step.IsEmpty();
    end;

    trigger OnAfterGetRecord()
    begin
        SetDescriptionStyle();
        SetLastRunStatus();
    end;

    local procedure SetStopStep()
    begin
        IsStopStep := Rec."Step Kind" = Rec."Step Kind"::StopWithError;
    end;

    local procedure SetDescriptionStyle()
    begin
        if Rec.Disabled then begin
            IndentLevel := 0;
            DescriptionStyle := 'Subordinate';
            exit;
        end;
        if Rec."Iterate Array Path" <> '' then begin
            IndentLevel := 1;
            DescriptionStyle := 'Subordinate';
        end else begin
            IndentLevel := 0;
            DescriptionStyle := 'Standard';
        end;
    end;

    local procedure SetLastRunStatus()
    var
        Playbook: Record "Playbook ori";
        StepLog: Record "Playbook Step Log ori";
    begin
        LastRunStatusText := '';
        StepStatusStyle := 'Standard';

        if not Playbook.Get(Rec."Playbook Code") then
            exit;
        if IsNullGuid(Playbook."Last Run Instance ID") then
            exit;

        StepLog.SetRange("Instance ID", Playbook."Last Run Instance ID");
        StepLog.SetRange("Step No.", Rec."Step No.");
        StepLog.SetLoadFields(Status);
        StepLog.ReadIsolation := IsolationLevel::ReadCommitted;
        if not StepLog.FindLast() then begin
            LastRunStatusText := NotRunTok;
            StepStatusStyle := 'Subordinate';
            exit;
        end;

        case StepLog.Status of
            StepLog.Status::Completed:
                begin
                    LastRunStatusText := CompletedTok;
                    StepStatusStyle := 'Favorable';
                end;
            StepLog.Status::Failed:
                begin
                    LastRunStatusText := FailedTok;
                    StepStatusStyle := 'Unfavorable';
                end;
            StepLog.Status::Cancelled:
                begin
                    LastRunStatusText := SkippedTok;
                    StepStatusStyle := 'Ambiguous';
                end;
            else begin
                LastRunStatusText := Format(StepLog.Status);
                StepStatusStyle := 'Standard';
            end;
        end;
    end;

    var
        HasDisabledSteps: Boolean;
        IsStopStep: Boolean;
        DeleteDisabledQst: Label 'Delete %1 disabled steps (%2) from playbook %3? Their conditions and Transform mappings are deleted too. Run history is kept.', Comment = '%1 = count, %2 = step numbers, %3 = playbook code, is-IS=Eyða %1 óvirkum skrefum (%2) úr keðju %3? Skilyrðum þeirra og umbreytingarvörpunum verður einnig eytt. Keyrslusaga er varðveitt.';
        DisabledRemovedMsg: Label '%1 disabled steps deleted.', Comment = '%1 = number removed, is-IS=%1 óvirkum skrefum var eytt.';
        NothingToDeleteMsg: Label 'There are no disabled steps to delete.', Comment = 'is-IS=Engin óvirk skref eru til að eyða.';
        IndentLevel: Integer;
        DescriptionStyle: Text;
        StepStatusStyle: Text;
        LastRunStatusText: Text;
        CompletedTok: Label '✓', Locked = true;
        FailedTok: Label '✗', Locked = true;
        SkippedTok: Label '–', Locked = true;
        NotRunTok: Label '·', Locked = true;
}
