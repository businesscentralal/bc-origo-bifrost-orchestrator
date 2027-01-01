namespace Origo.Bifrost.Orchestrator;

using Microsoft.Utilities;

/// <summary>
/// The editable list of a confirmation step (#560), from temporary records. Ten columns show the editable properties, with
/// more behind Next Columns. The edits are kept on the page; the caller saves them after OK.
/// </summary>
page 10035108 "Playbook Prepared Lines ori"
{
    PageType = Worksheet;
    ContextSensitiveHelpPage = 'playbook-instances';
    ApplicationArea = All;
    UsageCategory = None;
    SourceTable = "Name/Value Buffer";
    SourceTableTemporary = true;
    InsertAllowed = false;
    DeleteAllowed = false;
    Caption = 'Prepared Lines', Comment = 'is-IS=Tilbúnar línur';
    DataCaptionExpression = TitleText;

    layout
    {
        area(Content)
        {
            group(Newer)
            {
                ShowCaption = false;
                Visible = NoticeShown;

                field(Notice; NoticeText)
                {
                    ApplicationArea = All;
                    Caption = 'Notice', Comment = 'is-IS=Ábending';
                    Editable = false;
                    MultiLine = true;
                    ShowCaption = false;
                    Style = Attention;
                    ToolTip = 'Specifies why the page opened again and which values both you and someone else changed.', Comment = 'is-IS=Tilgreinir hvers vegna síðan opnaðist aftur og hvaða gildum bæði þú og annar notandi breyttuð.';
                }
            }
            group(Shown)
            {
                ShowCaption = false;

                field(ShownColumns; ShownText)
                {
                    ApplicationArea = All;
                    Caption = 'Columns Shown', Comment = 'is-IS=Dálkar sem sjást';
                    Editable = false;
                    ToolTip = 'Specifies which of the properties that can be changed are shown. Use Next Columns and Previous Columns to see the others.', Comment = 'is-IS=Tilgreinir hvaða eigindir sem má breyta sjást. Notaðu Næstu dálkar og Fyrri dálkar til að sjá hinar.';
                }
            }
            repeater(Lines)
            {
                field(LineKey; Rec.Name)
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + LineKeyCaption;
                    Editable = false;
                    ToolTip = 'Specifies the value that identifies the line.', Comment = 'is-IS=Tilgreinir gildið sem auðkennir línuna.';
                }
                field(Column1; CellTexts[1])
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + ColumnCaptions[1];
                    Editable = Column1Used;
                    StyleExpr = Column1Style;
                    ToolTip = 'Specifies a value of the line that you can change. A changed value is shown in bold and colour. Choose the button in the field to see the original value.', Comment = 'is-IS=Tilgreinir gildi línunnar sem þú getur breytt. Breytt gildi er feitletrað og í lit. Veldu hnappinn í reitnum til að sjá upphaflega gildið.';
                    Visible = Column1Visible;

                    trigger OnValidate()
                    begin
                        ChangeCell(1);
                    end;

                    trigger OnAssistEdit()
                    begin
                        SelectCell(1);
                    end;
                }
                field(Column2; CellTexts[2])
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + ColumnCaptions[2];
                    Editable = Column2Used;
                    StyleExpr = Column2Style;
                    ToolTip = 'Specifies a value of the line that you can change. A changed value is shown in bold and colour. Choose the button in the field to see the original value.', Comment = 'is-IS=Tilgreinir gildi línunnar sem þú getur breytt. Breytt gildi er feitletrað og í lit. Veldu hnappinn í reitnum til að sjá upphaflega gildið.';
                    Visible = Column2Visible;

                    trigger OnValidate()
                    begin
                        ChangeCell(2);
                    end;

                    trigger OnAssistEdit()
                    begin
                        SelectCell(2);
                    end;
                }
                field(Column3; CellTexts[3])
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + ColumnCaptions[3];
                    Editable = Column3Used;
                    StyleExpr = Column3Style;
                    ToolTip = 'Specifies a value of the line that you can change. A changed value is shown in bold and colour. Choose the button in the field to see the original value.', Comment = 'is-IS=Tilgreinir gildi línunnar sem þú getur breytt. Breytt gildi er feitletrað og í lit. Veldu hnappinn í reitnum til að sjá upphaflega gildið.';
                    Visible = Column3Visible;

                    trigger OnValidate()
                    begin
                        ChangeCell(3);
                    end;

                    trigger OnAssistEdit()
                    begin
                        SelectCell(3);
                    end;
                }
                field(Column4; CellTexts[4])
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + ColumnCaptions[4];
                    Editable = Column4Used;
                    StyleExpr = Column4Style;
                    ToolTip = 'Specifies a value of the line that you can change. A changed value is shown in bold and colour. Choose the button in the field to see the original value.', Comment = 'is-IS=Tilgreinir gildi línunnar sem þú getur breytt. Breytt gildi er feitletrað og í lit. Veldu hnappinn í reitnum til að sjá upphaflega gildið.';
                    Visible = Column4Visible;

                    trigger OnValidate()
                    begin
                        ChangeCell(4);
                    end;

                    trigger OnAssistEdit()
                    begin
                        SelectCell(4);
                    end;
                }
                field(Column5; CellTexts[5])
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + ColumnCaptions[5];
                    Editable = Column5Used;
                    StyleExpr = Column5Style;
                    ToolTip = 'Specifies a value of the line that you can change. A changed value is shown in bold and colour. Choose the button in the field to see the original value.', Comment = 'is-IS=Tilgreinir gildi línunnar sem þú getur breytt. Breytt gildi er feitletrað og í lit. Veldu hnappinn í reitnum til að sjá upphaflega gildið.';
                    Visible = Column5Visible;

                    trigger OnValidate()
                    begin
                        ChangeCell(5);
                    end;

                    trigger OnAssistEdit()
                    begin
                        SelectCell(5);
                    end;
                }
                field(Column6; CellTexts[6])
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + ColumnCaptions[6];
                    Editable = Column6Used;
                    StyleExpr = Column6Style;
                    ToolTip = 'Specifies a value of the line that you can change. A changed value is shown in bold and colour. Choose the button in the field to see the original value.', Comment = 'is-IS=Tilgreinir gildi línunnar sem þú getur breytt. Breytt gildi er feitletrað og í lit. Veldu hnappinn í reitnum til að sjá upphaflega gildið.';
                    Visible = Column6Visible;

                    trigger OnValidate()
                    begin
                        ChangeCell(6);
                    end;

                    trigger OnAssistEdit()
                    begin
                        SelectCell(6);
                    end;
                }
                field(Column7; CellTexts[7])
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + ColumnCaptions[7];
                    Editable = Column7Used;
                    StyleExpr = Column7Style;
                    ToolTip = 'Specifies a value of the line that you can change. A changed value is shown in bold and colour. Choose the button in the field to see the original value.', Comment = 'is-IS=Tilgreinir gildi línunnar sem þú getur breytt. Breytt gildi er feitletrað og í lit. Veldu hnappinn í reitnum til að sjá upphaflega gildið.';
                    Visible = Column7Visible;

                    trigger OnValidate()
                    begin
                        ChangeCell(7);
                    end;

                    trigger OnAssistEdit()
                    begin
                        SelectCell(7);
                    end;
                }
                field(Column8; CellTexts[8])
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + ColumnCaptions[8];
                    Editable = Column8Used;
                    StyleExpr = Column8Style;
                    ToolTip = 'Specifies a value of the line that you can change. A changed value is shown in bold and colour. Choose the button in the field to see the original value.', Comment = 'is-IS=Tilgreinir gildi línunnar sem þú getur breytt. Breytt gildi er feitletrað og í lit. Veldu hnappinn í reitnum til að sjá upphaflega gildið.';
                    Visible = Column8Visible;

                    trigger OnValidate()
                    begin
                        ChangeCell(8);
                    end;

                    trigger OnAssistEdit()
                    begin
                        SelectCell(8);
                    end;
                }
                field(Column9; CellTexts[9])
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + ColumnCaptions[9];
                    Editable = Column9Used;
                    StyleExpr = Column9Style;
                    ToolTip = 'Specifies a value of the line that you can change. A changed value is shown in bold and colour. Choose the button in the field to see the original value.', Comment = 'is-IS=Tilgreinir gildi línunnar sem þú getur breytt. Breytt gildi er feitletrað og í lit. Veldu hnappinn í reitnum til að sjá upphaflega gildið.';
                    Visible = Column9Visible;

                    trigger OnValidate()
                    begin
                        ChangeCell(9);
                    end;

                    trigger OnAssistEdit()
                    begin
                        SelectCell(9);
                    end;
                }
                field(Column10; CellTexts[10])
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + ColumnCaptions[10];
                    Editable = Column10Used;
                    StyleExpr = Column10Style;
                    ToolTip = 'Specifies a value of the line that you can change. A changed value is shown in bold and colour. Choose the button in the field to see the original value.', Comment = 'is-IS=Tilgreinir gildi línunnar sem þú getur breytt. Breytt gildi er feitletrað og í lit. Veldu hnappinn í reitnum til að sjá upphaflega gildið.';
                    Visible = Column10Visible;

                    trigger OnValidate()
                    begin
                        ChangeCell(10);
                    end;

                    trigger OnAssistEdit()
                    begin
                        SelectCell(10);
                    end;
                }
            }
            group(Original)
            {
                Caption = 'Selected Value', Comment = 'is-IS=Valið gildi';

                field(OriginalValue; OriginalText)
                {
                    ApplicationArea = All;
                    Caption = 'Original Value', Comment = 'is-IS=Upphaflegt gildi';
                    Editable = false;
                    MultiLine = true;
                    ToolTip = 'Specifies the value the run prepared, for the field you chose or changed. For another line it lists the original values of what has changed.', Comment = 'is-IS=Tilgreinir gildið sem keyrslan undirbjó, fyrir reitinn sem þú valdir eða breyttir. Fyrir aðra línu eru upphafleg gildi þess sem hefur breyst talin upp.';
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(PreviousColumns)
            {
                ApplicationArea = All;
                Caption = 'Previous Columns', Comment = 'is-IS=Fyrri dálkar';
                ToolTip = 'Shows the ten properties before these. Your changes are kept until you choose OK or Cancel.', Comment = 'is-IS=Sýnir tíu eigindir á undan þessum. Breytingar þínar geymast þar til þú velur Í lagi eða Hætta við.';
                Image = PreviousSet;
                Enabled = HasPrevious;

                trigger OnAction()
                begin
                    ShowColumns(FirstColumn - ColumnsPerPage());
                    CurrPage.Update(false);
                end;
            }
            action(NextColumns)
            {
                ApplicationArea = All;
                Caption = 'Next Columns', Comment = 'is-IS=Næstu dálkar';
                ToolTip = 'Shows the next properties. Your changes are kept until you choose OK or Cancel.', Comment = 'is-IS=Sýnir næstu eigindir. Breytingar þínar geymast þar til þú velur Í lagi eða Hætta við.';
                Image = NextSet;
                Enabled = HasNext;

                trigger OnAction()
                begin
                    ShowColumns(FirstColumn + ColumnsPerPage());
                    CurrPage.Update(false);
                end;
            }
        }
        area(Promoted)
        {
            actionref(PreviousColumns_Promoted; PreviousColumns)
            {
            }
            actionref(NextColumns_Promoted; NextColumns)
            {
            }
        }
    }

    trigger OnAfterGetRecord()
    begin
        LoadCells();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        LoadCells();
        if SelectedLine <> Rec.ID then begin
            SelectedLine := Rec.ID;
            SelectedColumn := 0;
        end;
        ShowOriginal();
    end;

    var
        EditLines: Codeunit "Playbook Edit Lines ori";
        Properties: List of [Text];
        OriginalLines: JsonArray;
        SavedLines: JsonArray;
        CurrentLines: JsonArray;
        EditedLines: List of [Integer];
        LinePositions: Dictionary of [Text, Integer];
        TitleText: Text;
        NoticeText: Text;
        LineKeyCaption: Text;
        ShownText: Text;
        OriginalText: Text;
        CellTexts: array[10] of Text;
        ColumnCaptions: array[10] of Text;
        FirstColumn: Integer;
        SelectedLine: Integer;
        SelectedColumn: Integer;
        HasPrevious: Boolean;
        HasNext: Boolean;
        NoticeShown: Boolean;
        Column1Used: Boolean;
        Column2Used: Boolean;
        Column3Used: Boolean;
        Column4Used: Boolean;
        Column5Used: Boolean;
        Column6Used: Boolean;
        Column7Used: Boolean;
        Column8Used: Boolean;
        Column9Used: Boolean;
        Column10Used: Boolean;
        Column1Visible: Boolean;
        Column2Visible: Boolean;
        Column3Visible: Boolean;
        Column4Visible: Boolean;
        Column5Visible: Boolean;
        Column6Visible: Boolean;
        Column7Visible: Boolean;
        Column8Visible: Boolean;
        Column9Visible: Boolean;
        Column10Visible: Boolean;
        Column1Style: Text;
        Column2Style: Text;
        Column3Style: Text;
        Column4Style: Text;
        Column5Style: Text;
        Column6Style: Text;
        Column7Style: Text;
        Column8Style: Text;
        Column9Style: Text;
        Column10Style: Text;
        ShownTxt: Label '%1–%2 of %3', Comment = '%1 = first column, %2 = last column, %3 = number of properties, is-IS=%1–%2 af %3';
        OriginalTxt: Label '%1: %2', Locked = true, Comment = '%1 = property name, %2 = original value.';
        EmptyTxt: Label '(empty)', Comment = 'is-IS=(autt)';

    /// <summary>Fills the page; call before RunModal.</summary>
    /// <param name="NewTitle">The title of the confirmation.</param>
    /// <param name="Editable">The list from Playbook Edit Lines.</param>
    internal procedure SetList(NewTitle: Text; Editable: JsonObject)
    var
        Line: JsonToken;
        KeyToken: JsonToken;
        Position: Integer;
    begin
        TitleText := NewTitle;
        LineKeyCaption := Editable.GetText('lineKey');
        EditLines.GetProperties(Editable, Properties);
        OriginalLines := Editable.GetArray('original');
        SavedLines := Editable.GetArray('lines');
        CurrentLines := SavedLines.Clone().AsArray();
        foreach Line in SavedLines do begin
            Line.AsObject().Get(LineKeyCaption, KeyToken);
            Position += 1;
            LinePositions.Set(KeyToken.AsValue().AsText(), Position);
            Rec.Init();
            Rec.ID := Position;
            Rec.Name := CopyStr(KeyToken.AsValue().AsText(), 1, MaxStrLen(Rec.Name));
            Rec.Insert();
        end;
        if Rec.FindFirst() then;
        SetVisibleColumns();
        ShowColumns(1);
    end;

    /// <summary>Puts earlier edits on top of the saved lines and shows why the page opened again; call after SetList.</summary>
    /// <param name="Changes">The edits from GetChanges of the page that was open before.</param>
    /// <param name="NewNotice">The text above the lines.</param>
    internal procedure SetEdits(Changes: JsonArray; NewNotice: Text)
    var
        CurrentLine: JsonObject;
        Change: JsonToken;
        Token: JsonToken;
        Name: Text;
        Position: Integer;
    begin
        NoticeText := NewNotice;
        NoticeShown := true;
        foreach Change in Changes do begin
            Change.AsObject().Get(LineKeyCaption, Token);
            Position := LinePositions.Get(Token.AsValue().AsText());
            CurrentLine := GetLine(CurrentLines, Position);
            foreach Name in Properties do
                if Change.AsObject().Get(Name, Token) then
                    SetCurrentValue(CurrentLine, Position, Name, Token.Clone());
        end;
    end;

    /// <summary>The lines with an edited value, each with the line key and only the edited properties.</summary>
    internal procedure GetChanges() Changes: JsonArray
    var
        Change: JsonObject;
        SavedLine: JsonObject;
        CurrentLine: JsonObject;
        Token: JsonToken;
        Name: Text;
        Position: Integer;
    begin
        foreach Position in EditedLines do begin
            SavedLine := GetLine(SavedLines, Position);
            CurrentLine := GetLine(CurrentLines, Position);
            Clear(Change);
            foreach Name in Properties do
                if not EditLines.IsSameInBoth(SavedLine, CurrentLine, Name) then begin
                    CurrentLine.Get(Name, Token);
                    Change.Add(Name, Token.Clone());
                end;
            if Change.Keys().Count() > 0 then begin
                CurrentLine.Get(LineKeyCaption, Token);
                Change.Add(LineKeyCaption, Token.Clone());
                Changes.Add(Change);
            end;
        end;
    end;

    local procedure ColumnsPerPage(): Integer
    begin
        exit(10);
    end;

    local procedure GetLine(FromLines: JsonArray; LineId: Integer): JsonObject
    var
        Token: JsonToken;
    begin
        FromLines.Get(LineId - 1, Token);
        exit(Token.AsObject());
    end;

    local procedure ShowColumns(NewFirst: Integer)
    var
        Column: Integer;
        Last: Integer;
    begin
        FirstColumn := NewFirst;
        SelectedColumn := 0;
        Last := FirstColumn + ColumnsPerPage() - 1;
        if Last > Properties.Count() then
            Last := Properties.Count();
        for Column := 1 to ColumnsPerPage() do
            if IsUsed(Column) then
                ColumnCaptions[Column] := Properties.Get(FirstColumn + Column - 1)
            else
                ColumnCaptions[Column] := ' ';
        ShownText := StrSubstNo(ShownTxt, FirstColumn, Last, Properties.Count());
        HasPrevious := FirstColumn > 1;
        HasNext := Last < Properties.Count();
        SetUsedColumns();
    end;

    local procedure IsUsed(Column: Integer): Boolean
    begin
        exit(FirstColumn + Column - 1 <= Properties.Count());
    end;

    local procedure LoadCells()
    var
        CurrentLine: JsonObject;
        Column: Integer;
    begin
        Clear(CellTexts);
        if Rec.ID = 0 then
            exit;
        CurrentLine := GetLine(CurrentLines, Rec.ID);
        for Column := 1 to ColumnsPerPage() do
            if IsUsed(Column) then
                CellTexts[Column] := EditLines.ToCellText(CurrentLine, Properties.Get(FirstColumn + Column - 1));
        SetStyles();
    end;

    local procedure ChangeCell(Column: Integer)
    var
        CurrentLine: JsonObject;
        Value: JsonToken;
        Name: Text;
    begin
        Name := Properties.Get(FirstColumn + Column - 1);
        CurrentLine := GetLine(CurrentLines, Rec.ID);
        if CellTexts[Column] <> EditLines.ToCellText(CurrentLine, Name) then begin
            Value := EditLines.FromCellText(GetLine(OriginalLines, Rec.ID), Name, CellTexts[Column]);
            SetCurrentValue(CurrentLine, Rec.ID, Name, Value);
        end;
        LoadCells();
        SelectCell(Column);
    end;

    local procedure SetCurrentValue(CurrentLine: JsonObject; Position: Integer; Name: Text; Value: JsonToken)
    begin
        if CurrentLine.Contains(Name) then
            CurrentLine.Replace(Name, Value)
        else
            CurrentLine.Add(Name, Value);
        if not EditedLines.Contains(Position) then
            EditedLines.Add(Position);
    end;

    local procedure SelectCell(Column: Integer)
    begin
        SelectedLine := Rec.ID;
        SelectedColumn := Column;
        ShowOriginal();
    end;

    local procedure ShowOriginal()
    var
        Name: Text;
    begin
        OriginalText := '';
        if Rec.ID = 0 then
            exit;
        if SelectedColumn > 0 then begin
            if IsUsed(SelectedColumn) then
                OriginalText := GetOriginal(Properties.Get(FirstColumn + SelectedColumn - 1));
            exit;
        end;
        foreach Name in Properties do
            if IsChanged(Name) then begin
                if OriginalText <> '' then
                    OriginalText += '; ';
                OriginalText += GetOriginal(Name);
            end;
    end;

    local procedure GetOriginal(Name: Text): Text
    var
        Value: Text;
    begin
        Value := EditLines.ToCellText(GetLine(OriginalLines, Rec.ID), Name);
        if Value = '' then
            Value := EmptyTxt;
        exit(StrSubstNo(OriginalTxt, Name, Value));
    end;

    local procedure IsChanged(Name: Text): Boolean
    begin
        exit(not EditLines.IsSameInBoth(GetLine(OriginalLines, Rec.ID), GetLine(CurrentLines, Rec.ID), Name));
    end;

    local procedure GetStyle(Column: Integer): Text
    begin
        if IsUsed(Column) then
            if IsChanged(Properties.Get(FirstColumn + Column - 1)) then
                exit('StrongAccent');
        exit('Standard');
    end;

    // A column cannot be shown after the page has opened, so all ten are visible when there is more than one set.
    local procedure SetVisibleColumns()
    begin
        Column1Visible := Properties.Count() >= 1;
        Column2Visible := Properties.Count() >= 2;
        Column3Visible := Properties.Count() >= 3;
        Column4Visible := Properties.Count() >= 4;
        Column5Visible := Properties.Count() >= 5;
        Column6Visible := Properties.Count() >= 6;
        Column7Visible := Properties.Count() >= 7;
        Column8Visible := Properties.Count() >= 8;
        Column9Visible := Properties.Count() >= 9;
        Column10Visible := Properties.Count() >= 10;
    end;

    local procedure SetUsedColumns()
    begin
        Column1Used := IsUsed(1);
        Column2Used := IsUsed(2);
        Column3Used := IsUsed(3);
        Column4Used := IsUsed(4);
        Column5Used := IsUsed(5);
        Column6Used := IsUsed(6);
        Column7Used := IsUsed(7);
        Column8Used := IsUsed(8);
        Column9Used := IsUsed(9);
        Column10Used := IsUsed(10);
    end;

    local procedure SetStyles()
    begin
        Column1Style := GetStyle(1);
        Column2Style := GetStyle(2);
        Column3Style := GetStyle(3);
        Column4Style := GetStyle(4);
        Column5Style := GetStyle(5);
        Column6Style := GetStyle(6);
        Column7Style := GetStyle(7);
        Column8Style := GetStyle(8);
        Column9Style := GetStyle(9);
        Column10Style := GetStyle(10);
    end;
}
