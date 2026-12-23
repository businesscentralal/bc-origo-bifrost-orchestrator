namespace Origo.Bifrost.Orchestrator;

using System.Globalization;

/// <summary>Lookup of the .NET cultures that Business Central knows, for the formatting operations of a Transform step.</summary>
page 10035500 "Transform Cultures ori"
{
    Caption = 'Cultures', Comment = 'is-IS=Menningarheiti';
    PageType = List;
    SourceTable = "Windows Language";
    SourceTableView = sorting(Name) where("Language Tag" = filter(<> ''));
    ApplicationArea = All;
    UsageCategory = None;
    ContextSensitiveHelpPage = 'playbooks';
    Editable = false;
    layout
    {
        area(Content)
        {
            repeater(Cultures)
            {
                field(Name; Rec.Name)
                {
                    Caption = 'Name', Comment = 'is-IS=Heiti';
                    ToolTip = 'Specifies the name of the language and region.', Comment = 'is-IS=Tilgreinir heiti tungumálsins og svæðisins.';
                }
                field("Language Tag"; Rec."Language Tag")
                {
                    Caption = 'Culture', Comment = 'is-IS=Menningarheiti';
                    ToolTip = 'Specifies the .NET culture name, for example is-IS, that is stored on the mapping line.', Comment = 'is-IS=Tilgreinir .NET-menningarheitið, til dæmis is-IS, sem er vistað á vörpunarlínunni.';
                }
            }
        }
    }

    /// <summary>Opens the list on a culture; an unknown one leaves the position unchanged.</summary>
    /// <param name="Culture">Culture name, for example is-IS.</param>
    internal procedure SetCulture(Culture: Text)
    var
        WindowsLanguage: Record "Windows Language";
    begin
        WindowsLanguage.SetRange("Language Tag", Culture);
        if WindowsLanguage.FindFirst() then
            CurrPage.SetRecord(WindowsLanguage);
    end;
}
