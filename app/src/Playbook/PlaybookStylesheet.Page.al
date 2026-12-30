namespace Origo.Bifrost.Orchestrator;

/// <summary>Shows and edits the XSLT stylesheet of one Transform row. The caller saves the text when the user chooses OK.</summary>
page 10035110 "Playbook Stylesheet ori"
{
    Caption = 'Edit Stylesheet', Comment = 'is-IS=Breyta XSLT-skjali';
    PageType = StandardDialog;
    ApplicationArea = All;
    UsageCategory = None;
    ContextSensitiveHelpPage = 'playbooks';
    Extensible = false;

    layout
    {
        area(Content)
        {
            field(StylesheetText; StylesheetText)
            {
                ApplicationArea = All;
                Caption = 'Stylesheet', Comment = 'is-IS=XSLT-skjal';
                ToolTip = 'Specifies the XSLT 1.0 stylesheet that belongs to this row only. Clear the field to remove it.', Comment = 'is-IS=Tilgreinir XSLT 1.0 skjalið sem tilheyrir aðeins þessari línu. Hreinsaðu reitinn til að fjarlægja það.';
                MultiLine = true;
                ShowCaption = false;
            }
        }
    }

    /// <summary>Sets the text that the page opens with.</summary>
    /// <param name="NewText">The stylesheet.</param>
    internal procedure SetStylesheet(NewText: Text)
    begin
        StylesheetText := NewText;
    end;

    /// <summary>The text as the user left it.</summary>
    /// <returns>The stylesheet.</returns>
    internal procedure GetStylesheet(): Text
    begin
        exit(StylesheetText);
    end;

    var
        StylesheetText: Text;
}
