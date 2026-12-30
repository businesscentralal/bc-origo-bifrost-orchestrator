namespace Origo.Bifrost.Orchestrator;

/// <summary>The number of runs that wait for a confirmation the signed-in user may give, on the Bifröst page.</summary>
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
        }
    }

    var
        RunsToConfirm: Integer;

    trigger OnOpenPage()
    begin
        CountRuns();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        CountRuns();
    end;

    local procedure CountRuns()
    var
        Instance: Record "Playbook Instance ori";
        Confirmation: Codeunit "Playbook Confirmation ori";
    begin
        RunsToConfirm := Confirmation.MarkRunsToConfirm(Instance);
    end;
}
