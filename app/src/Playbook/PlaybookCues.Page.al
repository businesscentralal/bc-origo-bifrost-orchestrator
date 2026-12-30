namespace Origo.Bifrost.Orchestrator;

/// <summary>Playbook run cues on the Bifröst page: runs to confirm, runs of the last 24 hours and runs that are open now.</summary>
page 10035107 "Playbook Cues ori"
{
    PageType = CardPart;
    ApplicationArea = All;
    Caption = 'Playbook Runs', Comment = 'is-IS=Keðjukeyrslur';
    ContextSensitiveHelpPage = 'playbook-instances';
    Editable = false;

    layout
    {
        area(Content)
        {
            cuegroup(Runs)
            {
                Caption = 'Playbooks', Comment = 'is-IS=Keðjur';
                field(RunsToConfirm; RunsToConfirm)
                {
                    ApplicationArea = All;
                    Caption = 'Runs to Confirm', Comment = 'is-IS=Keyrslur til staðfestingar';
                    ToolTip = 'Shows the number of prepared playbook runs that wait for confirmation and that you may confirm.', Comment = 'is-IS=Sýnir fjölda tilbúinna keðjukeyrslna sem bíða staðfestingar og sem þú mátt staðfesta.';

                    trigger OnDrillDown()
                    var
                        Instance: Record "Playbook Instance ori";
                        Confirmation: Codeunit "Playbook Confirmation ori";
                    begin
                        Confirmation.MarkRunsToConfirm(Instance);
                        Instance.MarkedOnly(true);
                        Page.Run(Page::"Playbook Instances ori", Instance);
                    end;
                }
            }
            cuegroup(Last24Hours)
            {
                Caption = 'Last 24 hours', Comment = 'is-IS=Síðasti sólarhringur';
                field(RecentRuns; RecentRuns)
                {
                    ApplicationArea = All;
                    Caption = 'Runs (24 h)', Comment = 'is-IS=Keyrslur (24 klst.)';
                    ToolTip = 'Shows the number of playbook runs that started in the last 24 hours. Drafts are not counted.', Comment = 'is-IS=Sýnir fjölda keðjukeyrslna sem byrjuðu á síðasta sólarhring. Drög eru ekki talin.';

                    trigger OnDrillDown()
                    var
                        Instance: Record "Playbook Instance ori";
                        RunCues: Codeunit "Playbook Run Cues ori";
                    begin
                        RunCues.FilterRecent(Instance, WindowStart);
                        RunCues.OpenLog(Instance);
                    end;
                }
                field(FailedRuns; FailedRuns)
                {
                    ApplicationArea = All;
                    Caption = 'Failed Runs (24 h)', Comment = 'is-IS=Misheppnaðar keyrslur (24 klst.)';
                    ToolTip = 'Shows the number of failed playbook runs that started in the last 24 hours. The start time decides, not the time the run failed.', Comment = 'is-IS=Sýnir fjölda misheppnaðra keðjukeyrslna sem byrjuðu á síðasta sólarhring. Upphafstíminn ræður, ekki hvenær keyrslan mistókst.';
                    StyleExpr = FailedStyle;

                    trigger OnDrillDown()
                    var
                        Instance: Record "Playbook Instance ori";
                        RunCues: Codeunit "Playbook Run Cues ori";
                    begin
                        RunCues.FilterFailed(Instance, WindowStart);
                        RunCues.OpenLog(Instance);
                    end;
                }
            }
            cuegroup(Now)
            {
                Caption = 'Now', Comment = 'is-IS=Núna';
                field(RunningRuns; RunningRuns)
                {
                    ApplicationArea = All;
                    Caption = 'Running Now', Comment = 'is-IS=Í keyrslu núna';
                    ToolTip = 'Shows the number of playbook runs that are running now.', Comment = 'is-IS=Sýnir fjölda keðjukeyrslna sem eru í keyrslu núna.';

                    trigger OnDrillDown()
                    var
                        Instance: Record "Playbook Instance ori";
                        RunCues: Codeunit "Playbook Run Cues ori";
                    begin
                        RunCues.FilterRunning(Instance);
                        RunCues.OpenLog(Instance);
                    end;
                }
                field(WaitingRuns; WaitingRuns)
                {
                    ApplicationArea = All;
                    Caption = 'Waiting', Comment = 'is-IS=Bíða næstu tilraunar';
                    ToolTip = 'Shows the number of playbook runs that wait for their next attempt. Runs that wait for confirmation are not included.', Comment = 'is-IS=Sýnir fjölda keðjukeyrslna sem bíða næstu tilraunar. Keyrslur sem bíða staðfestingar eru ekki taldar með.';

                    trigger OnDrillDown()
                    var
                        Instance: Record "Playbook Instance ori";
                        RunCues: Codeunit "Playbook Run Cues ori";
                    begin
                        RunCues.FilterWaiting(Instance);
                        RunCues.OpenLog(Instance);
                    end;
                }
            }
        }
    }

    var
        RunsToConfirm: Integer;
        RecentRuns: Integer;
        FailedRuns: Integer;
        RunningRuns: Integer;
        WaitingRuns: Integer;
        WindowStart: DateTime;
        FailedStyle: Text;

    // The page has no source table: this trigger runs once when it opens and again on each refresh, so it counts once.
    trigger OnAfterGetCurrRecord()
    begin
        CountRuns();
    end;

    local procedure CountRuns()
    var
        Instance: Record "Playbook Instance ori";
        Confirmation: Codeunit "Playbook Confirmation ori";
        RunCues: Codeunit "Playbook Run Cues ori";
    begin
        RunsToConfirm := Confirmation.MarkRunsToConfirm(Instance);
        // The same start of the window is used by the drill-down of the two 24-hour cues.
        WindowStart := RunCues.WindowStartAt(CurrentDateTime());
        RunCues.CountRuns(WindowStart, RecentRuns, FailedRuns, RunningRuns, WaitingRuns);
        if FailedRuns > 0 then
            FailedStyle := 'Unfavorable'
        else
            FailedStyle := 'Standard';
    end;
}
