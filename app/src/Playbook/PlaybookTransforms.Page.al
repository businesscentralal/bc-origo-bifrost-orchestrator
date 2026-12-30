namespace Origo.Bifrost.Orchestrator;

using System.Globalization;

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
                        CheckArguments();
                    end;
                }
                field("Argument 1"; Rec."Argument 1")
                {
                    ApplicationArea = All;
                    trigger OnValidate()
                    begin
                        CheckArguments();
                    end;
                }
                field("Argument 2"; Rec."Argument 2")
                {
                    ApplicationArea = All;
                    trigger OnLookup(var Text: Text): Boolean
                    begin
                        exit(LookupCulture(Text));
                    end;

                    trigger OnValidate()
                    begin
                        CheckArguments();
                    end;
                }
                field("Argument 3"; Rec."Argument 3")
                {
                    ApplicationArea = All;
                    trigger OnValidate()
                    begin
                        CheckArguments();
                    end;
                }
            }
        }
    }

    local procedure CheckArguments()
    begin
        CheckRoundArguments();
        CheckFormatArguments();
        CheckNumberArguments();
        CheckDateArguments();
        CheckTextArguments();
    end;

    // Empty values are left to Verify, so that the fields can be filled in any order.
    local procedure CheckTextArguments()
    var
        TransformText: Codeunit "Transform Text ori";
        Reason: Text;
    begin
        if Rec."Argument 1" <> '' then
            if not TransformText.IsFirstArgumentValid(Rec.Operation, Rec."Argument 1", Reason) then
                Error(ArgumentErr, Rec.FieldCaption("Argument 1"), Reason);
        if Rec."Argument 2" <> '' then
            if not TransformText.IsSecondArgumentValid(Rec.Operation, Rec."Argument 1", Rec."Argument 2", Reason) then
                Error(ArgumentErr, Rec.FieldCaption("Argument 2"), Reason);
        if not TransformText.IsThirdArgumentValid(Rec.Operation, Rec."Argument 3", Reason) then
            Error(ArgumentErr, Rec.FieldCaption("Argument 3"), Reason);
    end;

    // Empty values are left to Verify, so that the fields can be filled in any order.
    local procedure CheckNumberArguments()
    var
        Executor: Codeunit "Playbook Transform Exec ori";
        Reason: Text;
    begin
        if not Executor.IsNumberArgumentValid(Rec.Operation, 1, Rec."Argument 1", Reason) then
            Error(ArgumentErr, Rec.FieldCaption("Argument 1"), Reason);
        if Rec."Argument 2" <> '' then
            if not Executor.IsNumberArgumentValid(Rec.Operation, 2, Rec."Argument 2", Reason) then
                Error(ArgumentErr, Rec.FieldCaption("Argument 2"), Reason);
        if not Executor.IsNumberArgumentValid(Rec.Operation, 3, Rec."Argument 3", Reason) then
            Error(ArgumentErr, Rec.FieldCaption("Argument 3"), Reason);
    end;

    // Empty values, @ references and input paths are left to Verify.
    local procedure CheckDateArguments()
    var
        TransformDate: Codeunit "Transform Date ori";
        Reason: Text;
        SecondDate: Date;
    begin
        if (Rec."Argument 1" = '') or Rec."Argument 1".StartsWith('@') then
            exit;
        case Rec.Operation of
            Rec.Operation::"Calculate Date":
                if not TransformDate.IsFormulaValid(Rec."Argument 1", Reason) then
                    Error(ArgumentErr, Rec.FieldCaption("Argument 1"), Reason);
            Rec.Operation::"Days Between":
                if TransformDate.IsDateShape(Rec."Argument 1") then
                    if not TransformDate.ReadDate(Rec."Argument 1", SecondDate, Reason) then
                        Error(ArgumentErr, Rec.FieldCaption("Argument 1"), Reason);
        end;
    end;

    // The culture is written on the line only when a row is chosen. The list opens on the stored culture, else on the user's.
    local procedure LookupCulture(var Text: Text): Boolean
    var
        WindowsLanguage: Record "Windows Language";
        TransformFormat: Codeunit "Transform Format ori";
        Language: Codeunit Language;
        Cultures: Page "Transform Cultures ori";
        Culture: Text;
        Reason: Text;
    begin
        if not TransformFormat.IsFormatOperation(Rec.Operation) then
            exit(false);
        if not TransformFormat.FindCulture(Rec."Argument 2", Culture, Reason) then
            Culture := Language.GetUserLanguageTag();
        Cultures.SetCulture(Culture);
        Cultures.LookupMode(true);
        if Cultures.RunModal() <> Action::LookupOK then
            exit(false);
        Cultures.GetRecord(WindowsLanguage);
        Text := WindowsLanguage."Language Tag";
        exit(true);
    end;

    // Empty values and @ references are left to Verify.
    local procedure CheckFormatArguments()
    var
        TransformFormat: Codeunit "Transform Format ori";
        Culture: Text;
        Reason: Text;
    begin
        if not TransformFormat.IsFormatOperation(Rec.Operation) then
            exit;
        if Rec."Argument 1" <> '' then
            if not TransformFormat.IsFormatValid(Rec.Operation, Rec."Argument 1", Reason) then
                Error(ArgumentErr, Rec.FieldCaption("Argument 1"), Reason);
        if (Rec."Argument 2" <> '') and not Rec."Argument 2".StartsWith('@') then
            if not TransformFormat.FindCulture(Rec."Argument 2", Culture, Reason) then
                Error(ArgumentErr, Rec.FieldCaption("Argument 2"), Reason);
    end;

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
        ArgumentErr: Label '%1: %2', Comment = '%1 = field caption, %2 = reason, is-IS=%1: %2';
        PrecisionErr: Label 'Round needs a precision greater than zero in Argument 1, for example 0.01.', Comment = 'is-IS=Námundun þarf nákvæmni stærri en núll í viðfangi 1, til dæmis 0.01.';
        DirectionErr: Label 'The Round direction in Argument 2 must be empty, =, > or <.', Comment = 'is-IS=Stefna námundunar í viðfangi 2 verður að vera auð, =, > eða <.';
}
