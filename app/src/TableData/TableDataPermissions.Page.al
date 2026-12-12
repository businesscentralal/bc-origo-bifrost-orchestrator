namespace Origo.Bifrost.Orchestrator;

using System.Reflection;

/// <summary>
/// FactBox list part showing read and write permission status for the currently selected table.
/// </summary>
page 10035631 "Table Data Permissions ori"
{
    ApplicationArea = All;
    Caption = 'Permissions', Comment = 'is-IS=Heimildir';
    PageType = ListPart;
    SourceTable = "Table Metadata";
    UsageCategory = None;
    Editable = false;
    Extensible = false;
    ContextSensitiveHelpPage = 'playbooks';

    layout
    {
        area(Content)
        {
            repeater(General)
            {
                field(ID; Rec.ID)
                {
                    ToolTip = 'Specifies the object ID.', Comment = 'is-IS=Tilgreinir hlutarkenni.';
                }
                field(Name; Rec.Name)
                {
                    ToolTip = 'Specifies the names of the available Windows languages.', Comment = 'is-IS=Tilgreinir heiti tiltækra Windows-tungumála.';
                }
                field(ReadRestricted; Restriction.IsReadRestricted(Rec.ID))
                {
                    Caption = 'Read restricted by Bifrost', Comment = 'is-IS=Lestur takmarkaður af Bifröst';
                    ToolTip = 'Specifies whether Bifrost restricts reading the table.', Comment = 'is-IS=Tilgreinir hvort Bifröst takmarki lestur töflunnar.';
                }
                field(WriteRestricted; Restriction.IsWriteRestricted(Rec.ID))
                {
                    Caption = 'Write restricted by Bifrost', Comment = 'is-IS=Skrif takmörkuð af Bifröst';
                    ToolTip = 'Specifies whether Bifrost restricts writing the table.', Comment = 'is-IS=Tilgreinir hvort Bifröst takmarki skrif í töfluna.';
                }
                field("Has Read Permission"; Restriction.HasPermission(Rec.ID, false))
                {
                    Caption = 'Has Read Permission', Comment = 'is-IS=Hefur lesheimildir';
                    ToolTip = 'Specifies whether the user has read permission for the table.', Comment = 'is-IS=Tilgreinir hvort að notandi hefur lesheimildir í töfluna.';
                }
                field("Has Write Permission"; Restriction.HasPermission(Rec.ID, true))
                {
                    Caption = 'Has Write Permission', Comment = 'is-IS=Hefur skrifheimildir';
                    ToolTip = 'Specifies whether the user has write permission for the table.', Comment = 'is-IS=Tilgreinir hvort að notandi hefur skrifheimildir í töfluna.';
                }
            }
        }
    }

    var
        Restriction: Codeunit "Table Data Restriction ori";
}
