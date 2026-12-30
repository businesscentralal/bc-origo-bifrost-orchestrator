namespace Origo.Bifrost.Orchestrator;

using Microsoft.Utilities;

/// <summary>The saved choices of a confirmation question (#559), from temporary records.</summary>
page 10035109 "Playbook Answer Choices ori"
{
    PageType = List;
    ContextSensitiveHelpPage = 'playbook-instances';
    ApplicationArea = All;
    UsageCategory = None;
    SourceTable = "Name/Value Buffer";
    SourceTableTemporary = true;
    Editable = false;
    Caption = 'Choices', Comment = 'is-IS=Valkostir';

    layout
    {
        area(Content)
        {
            repeater(Choices)
            {
                field(Choice; Rec.Name)
                {
                    ApplicationArea = All;
                    Caption = 'Choice', Comment = 'is-IS=Valkostur';
                    ToolTip = 'Specifies a value you can choose.', Comment = 'is-IS=Tilgreinir gildi sem þú getur valið.';
                }
            }
        }
    }

    /// <summary>Fills the page in the order of the list; call before RunModal.</summary>
    /// <param name="SavedChoices">The saved choices.</param>
    internal procedure SetChoices(SavedChoices: JsonArray)
    var
        SavedChoice: JsonToken;
    begin
        foreach SavedChoice in SavedChoices do begin
            Rec.Init();
            Rec.ID += 1;
            Rec.Name := CopyStr(SavedChoice.AsValue().AsText(), 1, MaxStrLen(Rec.Name));
            Rec.Insert();
        end;
        if Rec.FindFirst() then;
    end;

    /// <summary>The chosen value.</summary>
    internal procedure GetChoice(): Text
    begin
        exit(Rec.Name);
    end;
}
