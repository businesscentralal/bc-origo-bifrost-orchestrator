namespace Origo.Bifrost.Orchestrator;

using System.Reflection;

/// <summary>Edits the shared destination-keyed field rules of one owned Copy Table Mapping.</summary>
page 10035614 "Copy Fields Mapping ori"
{
    ApplicationArea = All;
    Caption = 'Copy Fields Mapping', Comment = 'is-IS=Reitaafritun - vörpun';
    PageType = List;
    DelayedInsert = true;
    // AS0035: the source table differs from release 28.0.7 on purpose. The page edits the field rules of #301;
    // "Copy Field Mapping ori" is obsolete and its lines were converted by the upgrade.
#pragma warning disable AS0035
    SourceTable = "Copy Field Rule ori";
#pragma warning restore AS0035
    UsageCategory = None;
    ContextSensitiveHelpPage = 'playbooks';

    layout
    {
        area(Content)
        {
            repeater(General)
            {
                field("Destination Field ID"; Rec."Destination Field ID")
                {
                    Editable = NewRule;
                    ShowMandatory = true;
                    trigger OnLookup(var Text: Text): Boolean
                    begin
                        exit(LookupField(false, Text));
                    end;
                }
                field("Destination Field Caption"; DestinationCaption)
                {
                    Caption = 'Destination Field Caption', Comment = 'is-IS=Texti viðtökureits';
                    ToolTip = 'Shows the destination field name.', Comment = 'is-IS=Sýnir heiti viðtökureits.';
                    Editable = false;
                }
                field("Source Field ID"; Rec."Source Field ID")
                {
                    Editable = Rec."Value Source" = Rec."Value Source"::Field;
                    trigger OnLookup(var Text: Text): Boolean
                    begin
                        exit(LookupField(true, Text));
                    end;
                }
                field("Source Field Caption"; SourceCaption)
                {
                    Caption = 'Source Field Caption', Comment = 'is-IS=Texti upprunareits';
                    ToolTip = 'Shows the source field name, or blank for a source-less rule.', Comment = 'is-IS=Sýnir heiti upprunareits eða autt fyrir reglu án upprunareits.';
                    Editable = false;
                }
                field("Value Source"; Rec."Value Source")
                {
                }
                field("Parameter Name"; Rec."Parameter Name")
                {
                    Editable = Rec."Value Source" = Rec."Value Source"::Parameter;
                }
                field("Transform"; Rec."Transform")
                {
                }
                field("Argument 1"; Rec."Argument 1")
                {
                }
                field("Argument 2"; Rec."Argument 2")
                {
                }
                field("Argument 3"; Rec."Argument 3")
                {
                }
                field("Value Map Code"; Rec."Value Map Code")
                {
                }
                field("Transformation Rule"; Rec."BC Transformation Rule")
                {
                }
                field("Require Related"; Rec."Require Related")
                {
                }
                field("Validate Field"; Rec."Validate Field")
                {
                }
                field("Sequence No."; Rec."Sequence No.")
                {
                }
                field("Parse Format"; Rec."Parse Format")
                {
                }
                field("Date Pattern"; Rec."Date Pattern")
                {
                }
                field("Decimal Separator"; Rec."Decimal Separator")
                {
                }
                field("Thousand Separator"; Rec."Thousand Separator")
                {
                }
                field("Empty Handling"; Rec."Empty Handling")
                {
                }
                field("True Values"; Rec."True Values")
                {
                }
                field("False Values"; Rec."False Values")
                {
                }
                field("Is Part Of Primary Key"; IsPrimaryKey)
                {
                    Caption = 'Is Part Of Primary Key', Comment = 'is-IS=Er hluti af frumlykli';
                    ToolTip = 'Shows whether the destination field belongs to the primary key.', Comment = 'is-IS=Sýnir hvort viðtökureitur tilheyrir frumlykli.';
                    Editable = false;
                }
            }
        }
    }
    actions
    {
        area(Processing)
        {
            action(ClearDestinationMapping)
            {
                Caption = 'Clear Destination Mapping', Comment = 'is-IS=Hreinsa vörpun viðtökustaðar.';
                Image = Restore;
                ToolTip = 'Deletes the selected destination field rule.', Comment = 'is-IS=Eyðir valinni reglu viðtökureits.';
                trigger OnAction()
                begin
                    Rec.Delete(true);
                end;
            }
        }
        area(Promoted)
        {
            group(Category_Process)
            {
                actionref(ClearDestinationMapping_Promoted; ClearDestinationMapping)
                {
                }
            }
        }
    }

    trigger OnNewRecord(BelowxRec: Boolean)
    var
        MappingId: Guid;
    begin
        if Evaluate(MappingId, Rec.GetFilter("Mapping ID")) then
            Rec.Validate("Mapping ID", MappingId);
        NewRule := true;
        UpdateMetadata();
    end;

    trigger OnAfterGetRecord()
    begin
        UpdateMetadata();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        NewRule := IsNullGuid(Rec.SystemId);
        UpdateMetadata();
    end;

    local procedure UpdateMetadata()
    var
        Header: Record "Copy Table Mapping ori";
        TableField: Record Field;
    begin
        Clear(SourceCaption);
        Clear(DestinationCaption);
        IsPrimaryKey := false;
        if not Header.Get(Rec."Mapping ID") then
            exit;
        if TableField.Get(Header."Source Table ID", Rec."Source Field ID") then
            SourceCaption := TableField."Field Caption";
        if TableField.Get(Header."Destination Table ID", Rec."Destination Field ID") then begin
            DestinationCaption := TableField."Field Caption";
            IsPrimaryKey := TableField.IsPartOfPrimaryKey;
        end;
    end;

    local procedure LookupField(Source: Boolean; var Text: Text): Boolean
    var
        Header: Record "Copy Table Mapping ori";
        TableField: Record Field;
        Selection: Page "Copy Tbl. Fields Selection ori";
    begin
        Header.Get(Rec."Mapping ID");
        if Source then begin
            Selection.SetTableId(Header."Source Table ID");
            Selection.SetIncludeFlowFields();
        end else
            Selection.SetTableId(Header."Destination Table ID");
        Selection.LookupMode(true);
        if Selection.RunModal() <> Action::LookupOK then
            exit(false);
        Selection.GetRecord(TableField);
        if Source then
            Rec.Validate("Source Field ID", TableField."No.")
        else
            Rec.Validate("Destination Field ID", TableField."No.");
        // The client writes Text back to the control when the lookup returns true; without this the old value replaces the choice.
        Text := Format(TableField."No.");
        UpdateMetadata();
        exit(true);
    end;

    var
        SourceCaption: Text[250];
        DestinationCaption: Text[250];
        IsPrimaryKey: Boolean;
        NewRule: Boolean;
}
