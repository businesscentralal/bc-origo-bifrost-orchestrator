namespace Origo.Bifrost.Orchestrator;

/// <summary>Which webhooks a setup line of the event Webhook Received takes.</summary>
table 10035501 "Webhook Event Setup ori"
{
    Extensible = false;
    Caption = 'Bifrost Webhook Event Setup', Comment = 'is-IS=Vefkróksuppsetning Bifrastar';
    DataClassification = SystemMetadata;
    AllowInCustomizations = AsReadOnly;
    // Every webhook is checked against the settings, like the setup line. Writing needs "BIFROST EventAdm ori".
    InherentPermissions = R;
    InherentEntitlements = R;

    fields
    {
        field(1; "Code"; Code[20])
        {
            Caption = 'Code', Comment = 'is-IS=Kóði';
            ToolTip = 'Specifies the code of the line.', Comment = 'is-IS=Tilgreinir kóða línunnar.';
            NotBlank = true;
            TableRelation = "Playbook Event ori".Code;
        }
        field(2; "Source Filter"; Text[250])
        {
            Caption = 'Source', Comment = 'is-IS=Uppruni';
            ToolTip = 'Specifies a filter on the source of the webhook. Blank takes all. Upper and lower case count unless the filter starts with @. A webhook without a source has the source webhook/inbound.', Comment = 'is-IS=Tilgreinir síu á uppruna vefkróksins. Auð sía tekur allt. Há- og lágstafir skipta máli nema sían byrji á @. Vefkrókur án uppruna hefur upprunann webhook/inbound.';

            trigger OnValidate()
            begin
                CheckFilter("Source Filter");
            end;
        }
        field(3; "Type Filter"; Text[250])
        {
            Caption = 'Type', Comment = 'is-IS=Tegund';
            ToolTip = 'Specifies a filter on the event type of the webhook. Blank takes all, and two single quotes take an empty type. Upper and lower case count unless the filter starts with @.', Comment = 'is-IS=Tilgreinir síu á atburðartegund vefkróksins. Auð sía tekur allt og tvær einfaldar gæsalappir taka auða tegund. Há- og lágstafir skipta máli nema sían byrji á @.';

            trigger OnValidate()
            begin
                CheckFilter("Type Filter");
            end;
        }
    }

    keys
    {
        key(PK; "Code")
        {
            Clustered = true;
        }
    }

    var
        InvalidFilterErr: Label 'The filter %1 is not valid.', Comment = '%1 = filter|is-IS=Sían %1 er ekki gild.';

    trigger OnInsert()
    begin
        if ("Source Filter" <> '') or ("Type Filter" <> '') then
            TurnLineOff();
    end;

    trigger OnModify()
    var
        Stored: Record "Webhook Event Setup ori";
    begin
        if not Stored.Get(Code) then
            exit;
        if (Stored."Source Filter" <> "Source Filter") or (Stored."Type Filter" <> "Type Filter") then
            TurnLineOff();
    end;

    /// <summary>The values are stored as plain field values, so filter characters in a webhook are never read as a filter.</summary>
    internal procedure Matches(SourceValue: Text; TypeValue: Text): Boolean
    var
        TempValues: Record "Webhook Event Setup ori" temporary;
    begin
        TempValues."Source Filter" := CopyStr(SourceValue, 1, MaxStrLen(TempValues."Source Filter"));
        TempValues."Type Filter" := CopyStr(TypeValue, 1, MaxStrLen(TempValues."Type Filter"));
        TempValues.Insert(false);
        if "Source Filter" <> '' then
            TempValues.SetFilter("Source Filter", "Source Filter");
        if "Type Filter" <> '' then
            TempValues.SetFilter("Type Filter", "Type Filter");
        exit(not TempValues.IsEmpty());
    end;

    local procedure CheckFilter(FilterText: Text)
    begin
        if not TryApplyFilter(FilterText) then
            Error(InvalidFilterErr, FilterText);
    end;

    [TryFunction]
    local procedure TryApplyFilter(FilterText: Text)
    var
        TempValues: Record "Webhook Event Setup ori" temporary;
    begin
        TempValues.SetFilter("Source Filter", FilterText);
        if TempValues.IsEmpty() then;
    end;

    local procedure TurnLineOff()
    var
        Line: Record "Playbook Event ori";
    begin
        if not Line.Get(Code) then
            exit;
        if not Line.Enabled then
            exit;
        Line.Enabled := false;
        Line.Modify(false);
    end;
}
