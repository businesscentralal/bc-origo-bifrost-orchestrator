namespace Origo.Bifrost.Orchestrator;

/// <summary>Edits the ordered mappings for the selected Transform step.</summary>
page 10035626 "Playbook Transforms ori"
{
    Caption = 'Transform Fields', Comment = 'is-IS=Reitaumbreytingar';
    PageType = ListPart;
    SourceTable = "Playbook Transform ori";
    ApplicationArea = All;
    ContextSensitiveHelpPage = 'playbooks';
    AutoSplitKey = true;
    DelayedInsert = true;
    layout
    {
        area(Content)
        {
            repeater(Mappings)
            {
                field("Target Path"; Rec."Target Path") { ApplicationArea = All; }
                field("Source Path"; Rec."Source Path") { ApplicationArea = All; }
                field("Operation"; Rec."Operation")
                {
                    ApplicationArea = All;
                    trigger OnValidate()
                    begin
                        CheckRoundArguments();
                    end;
                }
                field("Argument 1"; Rec."Argument 1")
                {
                    ApplicationArea = All;
                    trigger OnValidate()
                    begin
                        CheckRoundArguments();
                    end;
                }
                field("Argument 2"; Rec."Argument 2")
                {
                    ApplicationArea = All;
                    trigger OnValidate()
                    begin
                        CheckRoundArguments();
                    end;
                }
                field("Argument 3"; Rec."Argument 3") { ApplicationArea = All; }
            }
        }
    }

    // Empty values are left to Verify, so that the fields can be filled in any order.
    local procedure CheckRoundArguments()
    var
        Executor: Codeunit "Playbook Transform Exec ori";
        Precision: Decimal;
    begin
        if Rec.Operation <> Rec.Operation::Round then
            exit;
        if Rec."Argument 1" <> '' then begin
            if not Executor.TryParseNumber(Rec."Argument 1", Precision) then
                Error(PrecisionErr);
            if Precision <= 0 then
                Error(PrecisionErr);
        end;
        if not (Rec."Argument 2" in ['', '=', '>', '<']) then
            Error(DirectionErr);
    end;

    var
        PrecisionErr: Label 'Round needs a precision greater than zero in Argument 1, for example 0.01.', Comment = 'is-IS=Námundun þarf nákvæmni stærri en núll í viðfangi 1, til dæmis 0.01.';
        DirectionErr: Label 'The Round direction in Argument 2 must be empty, =, > or <.', Comment = 'is-IS=Stefna námundunar í viðfangi 2 verður að vera auð, =, > eða <.';
}
