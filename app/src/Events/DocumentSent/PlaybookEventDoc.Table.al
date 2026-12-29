namespace Origo.Bifrost.Orchestrator;

using Microsoft.Foundation.Reporting;

/// <summary>The settings of a line with the event Document Sent.</summary>
table 10035486 "Playbook Event Doc ori"
{
    Caption = 'Playbook Event Document', Comment = 'is-IS=Skjal atburðar';
    DataClassification = CustomerContent;
    InherentEntitlements = RIMDX;
    InherentPermissions = X;

    fields
    {
        field(1; "Setup Code"; Code[20])
        {
            Caption = 'Line', Comment = 'is-IS=Lína';
            ToolTip = 'Specifies the playbook event line.', Comment = 'is-IS=Tilgreinir atburðalínuna.';
            Editable = false;
            TableRelation = "Playbook Event ori".Code;
        }
        field(2; Document; Enum "Playbook Sent Document ori")
        {
            Caption = 'Document', Comment = 'is-IS=Skjal';
            AllowInCustomizations = AsReadOnly;
            ToolTip = 'Specifies the kind of document that starts the playbook when it is sent. Leave it empty for every document in the list.', Comment = 'is-IS=Tilgreinir hvers konar skjal ræsir keðjuna þegar það er sent. Hafðu reitinn auðan fyrir öll skjöl í listanum.';

            trigger OnValidate()
            var
                Line: Record "Playbook Event ori";
                EventMgt: Codeunit "Playbook Event Mgt ori";
            begin
                if (Document = xRec.Document) or not Line.Get("Setup Code") then
                    exit;
                if Line."Table View" = '' then
                    exit;
                // The filter is checked against the table of the new document.
                Modify(false);
                EventMgt.NormalizeView(Line, Line."Table View");
            end;
        }
        field(3; "Sending Profile Code"; Code[20])
        {
            Caption = 'Sending Profile', Comment = 'is-IS=Forstilling skjalasendingar';
            AllowInCustomizations = AsReadOnly;
            ToolTip = 'Specifies the document sending profile with the choice Bifröst Playbook.', Comment = 'is-IS=Tilgreinir forstillingu skjalasendingar sem hefur valkostinn Bifröst keðja.';
            TableRelation = "Document Sending Profile".Code;
        }
    }

    keys
    {
        key(PK; "Setup Code")
        {
            Clustered = true;
        }
    }

    trigger OnInsert()
    begin
        TurnLineOff();
    end;

    trigger OnModify()
    begin
        TurnLineOff();
    end;

    /// <summary>A changed line is turned off until it is checked and turned on again.</summary>
    local procedure TurnLineOff()
    var
        Line: Record "Playbook Event ori";
    begin
        if not Line.Get("Setup Code") then
            exit;
        if not Line.Enabled then
            exit;
        Line.Enabled := false;
        Line.Modify(false);
    end;
}
