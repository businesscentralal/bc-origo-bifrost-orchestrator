namespace Origo.Bifrost.Orchestrator;

/// <summary>Shows metadata only. Temporary page rows never hold private file content.</summary>
page 10035105 "Playbook Confirm Files ori"
{
    PageType = ListPart;
    ContextSensitiveHelpPage = 'playbook-instances';
    SourceTable = "Playbook Confirm File ori";
    SourceTableTemporary = true;
    Editable = false;
    ApplicationArea = All;
    Caption = 'Prepared Files', Comment = 'is-IS=Tilbúnar skrár';
    layout
    {
        area(Content)
        {
            repeater(Files)
            {
                field("File Name"; Rec."File Name")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the prepared file name.', Comment = 'is-IS=Tilgreinir heiti tilbúinnar skrár.';
                }
                field("Content Type"; Rec."Content Type")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the file content type.', Comment = 'is-IS=Tilgreinir efnisgerð skrár.';
                }
                field("Size"; Rec."Size")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the file size in bytes.', Comment = 'is-IS=Tilgreinir stærð skrár í bætum.';
                }
                field("Row Count"; Rec."Row Count")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the number of JSON rows.', Comment = 'is-IS=Tilgreinir fjölda JSON-raða.';
                }
            }
        }
    }

    /// <summary>Copies only metadata from the protected file store. The rows are written through a second record, so the link filter of a host page stays.</summary>
    internal procedure SetRun(InstanceId: Guid)
    var
        TempFile: Record "Playbook Confirm File ori" temporary;
        Confirmation: Codeunit "Playbook Confirmation ori";
    begin
        TempFile.Copy(Rec, true);
        TempFile.Reset();
        TempFile.DeleteAll();
        Confirmation.CopyFileMetadata(InstanceId, TempFile);
        CurrPage.Update(false);
    end;
}
