namespace Origo.Bifrost.Orchestrator;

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
    SourceTable = "Playbook Prepared Line ori";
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
                    ToolTip = 'Specifies which of the properties are shown. Use Next Columns and Previous Columns to see the others.', Comment = 'is-IS=Tilgreinir hvaða eigindir sjást. Notaðu Næstu dálkar og Fyrri dálkar til að sjá hinar.';
                }
            }
            group(Summary)
            {
                ShowCaption = false;

                field(LinesLeft; LinesLeftText)
                {
                    ApplicationArea = All;
                    Caption = 'Lines Left', Comment = 'is-IS=Línur eftir';
                    Editable = false;
                    ToolTip = 'Specifies how many lines are left of all the lines.', Comment = 'is-IS=Tilgreinir hversu margar línur eru eftir af öllum línunum.';
                }
                field(Totals; TotalsText)
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + TotalsCaption;
                    Editable = false;
                    MultiLine = true;
                    ToolTip = 'Specifies the sum over the lines that are left, one for each group.', Comment = 'is-IS=Tilgreinir samtölu þeirra lína sem eftir eru, eina fyrir hvern flokk.';
                    Visible = HasTotals;
                }
            }
            group(Find)
            {
                ShowCaption = false;

                // The client has no search box in this dialog.
                field(SearchFor; SearchText)
                {
                    ApplicationArea = All;
                    Caption = 'Search', Comment = 'is-IS=Leita';
                    ToolTip = 'Specifies a text to look for in the line key and in the columns that are shown now. Only lines with the text are listed, and Remove Lines and Put Back Lines work on those you select. Clear the field to see every line.', Comment = 'is-IS=Tilgreinir texta sem leitað er að í lykli línu og í þeim dálkum sem sjást núna. Aðeins línur með textanum sjást á listanum og aðgerðirnar Fjarlægja línur og Setja línur aftur inn ná til þeirra sem þú velur. Hreinsaðu reitinn til að sjá allar línur.';

                    trigger OnValidate()
                    begin
                        FindLines();
                        CurrPage.Update(false);
                    end;
                }
            }
            repeater(Lines)
            {
                field(Column1; Rec."Column 1")
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + ColumnCaptions[1];
                    Editable = Column1Used;
                    StyleExpr = Column1Style;
                    ToolTip = 'Specifies a value of the line. Only the properties that the playbook allows can be changed. A changed value is shown in bold and colour. Choose the button in the field to see the original value.', Comment = 'is-IS=Tilgreinir gildi línunnar. Aðeins er hægt að breyta þeim eigindum sem keðjan leyfir. Breytt gildi er feitletrað og í lit. Veldu hnappinn í reitnum til að sjá upphaflega gildið.';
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
                field(Column2; Rec."Column 2")
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + ColumnCaptions[2];
                    Editable = Column2Used;
                    StyleExpr = Column2Style;
                    ToolTip = 'Specifies a value of the line. Only the properties that the playbook allows can be changed. A changed value is shown in bold and colour. Choose the button in the field to see the original value.', Comment = 'is-IS=Tilgreinir gildi línunnar. Aðeins er hægt að breyta þeim eigindum sem keðjan leyfir. Breytt gildi er feitletrað og í lit. Veldu hnappinn í reitnum til að sjá upphaflega gildið.';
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
                field(Column3; Rec."Column 3")
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + ColumnCaptions[3];
                    Editable = Column3Used;
                    StyleExpr = Column3Style;
                    ToolTip = 'Specifies a value of the line. Only the properties that the playbook allows can be changed. A changed value is shown in bold and colour. Choose the button in the field to see the original value.', Comment = 'is-IS=Tilgreinir gildi línunnar. Aðeins er hægt að breyta þeim eigindum sem keðjan leyfir. Breytt gildi er feitletrað og í lit. Veldu hnappinn í reitnum til að sjá upphaflega gildið.';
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
                field(Column4; Rec."Column 4")
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + ColumnCaptions[4];
                    Editable = Column4Used;
                    StyleExpr = Column4Style;
                    ToolTip = 'Specifies a value of the line. Only the properties that the playbook allows can be changed. A changed value is shown in bold and colour. Choose the button in the field to see the original value.', Comment = 'is-IS=Tilgreinir gildi línunnar. Aðeins er hægt að breyta þeim eigindum sem keðjan leyfir. Breytt gildi er feitletrað og í lit. Veldu hnappinn í reitnum til að sjá upphaflega gildið.';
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
                field(Column5; Rec."Column 5")
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + ColumnCaptions[5];
                    Editable = Column5Used;
                    StyleExpr = Column5Style;
                    ToolTip = 'Specifies a value of the line. Only the properties that the playbook allows can be changed. A changed value is shown in bold and colour. Choose the button in the field to see the original value.', Comment = 'is-IS=Tilgreinir gildi línunnar. Aðeins er hægt að breyta þeim eigindum sem keðjan leyfir. Breytt gildi er feitletrað og í lit. Veldu hnappinn í reitnum til að sjá upphaflega gildið.';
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
                field(Column6; Rec."Column 6")
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + ColumnCaptions[6];
                    Editable = Column6Used;
                    StyleExpr = Column6Style;
                    ToolTip = 'Specifies a value of the line. Only the properties that the playbook allows can be changed. A changed value is shown in bold and colour. Choose the button in the field to see the original value.', Comment = 'is-IS=Tilgreinir gildi línunnar. Aðeins er hægt að breyta þeim eigindum sem keðjan leyfir. Breytt gildi er feitletrað og í lit. Veldu hnappinn í reitnum til að sjá upphaflega gildið.';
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
                field(Column7; Rec."Column 7")
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + ColumnCaptions[7];
                    Editable = Column7Used;
                    StyleExpr = Column7Style;
                    ToolTip = 'Specifies a value of the line. Only the properties that the playbook allows can be changed. A changed value is shown in bold and colour. Choose the button in the field to see the original value.', Comment = 'is-IS=Tilgreinir gildi línunnar. Aðeins er hægt að breyta þeim eigindum sem keðjan leyfir. Breytt gildi er feitletrað og í lit. Veldu hnappinn í reitnum til að sjá upphaflega gildið.';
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
                field(Column8; Rec."Column 8")
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + ColumnCaptions[8];
                    Editable = Column8Used;
                    StyleExpr = Column8Style;
                    ToolTip = 'Specifies a value of the line. Only the properties that the playbook allows can be changed. A changed value is shown in bold and colour. Choose the button in the field to see the original value.', Comment = 'is-IS=Tilgreinir gildi línunnar. Aðeins er hægt að breyta þeim eigindum sem keðjan leyfir. Breytt gildi er feitletrað og í lit. Veldu hnappinn í reitnum til að sjá upphaflega gildið.';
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
                field(Column9; Rec."Column 9")
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + ColumnCaptions[9];
                    Editable = Column9Used;
                    StyleExpr = Column9Style;
                    ToolTip = 'Specifies a value of the line. Only the properties that the playbook allows can be changed. A changed value is shown in bold and colour. Choose the button in the field to see the original value.', Comment = 'is-IS=Tilgreinir gildi línunnar. Aðeins er hægt að breyta þeim eigindum sem keðjan leyfir. Breytt gildi er feitletrað og í lit. Veldu hnappinn í reitnum til að sjá upphaflega gildið.';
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
                field(Column10; Rec."Column 10")
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + ColumnCaptions[10];
                    Editable = Column10Used;
                    StyleExpr = Column10Style;
                    ToolTip = 'Specifies a value of the line. Only the properties that the playbook allows can be changed. A changed value is shown in bold and colour. Choose the button in the field to see the original value.', Comment = 'is-IS=Tilgreinir gildi línunnar. Aðeins er hægt að breyta þeim eigindum sem keðjan leyfir. Breytt gildi er feitletrað og í lit. Veldu hnappinn í reitnum til að sjá upphaflega gildið.';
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
                field(LineKey; Rec."Line Key")
                {
                    ApplicationArea = All;
                    CaptionClass = '3,' + LineKeyCaption;
                    Editable = false;
                    ToolTip = 'Specifies the value that identifies the line.', Comment = 'is-IS=Tilgreinir gildið sem auðkennir línuna.';
                }
                field(LineStatus; Rec.Status)
                {
                    ApplicationArea = All;
                    Caption = 'Status', Comment = 'is-IS=Staða';
                    Editable = false;
                    StyleExpr = StatusStyle;
                    ToolTip = 'Specifies whether the line is removed. A removed line is not part of what is confirmed, and you can put it back until the run is confirmed.', Comment = 'is-IS=Tilgreinir hvort línan er fjarlægð. Fjarlægð lína er ekki hluti af því sem er staðfest og hægt er að setja hana aftur inn þar til keyrslan er staðfest.';
                    Visible = MayRemove;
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
            action(RemoveLines)
            {
                ApplicationArea = All;
                Caption = 'Remove Lines', Comment = 'is-IS=Fjarlægja línur';
                ToolTip = 'Takes the selected lines out of what is confirmed. They stay visible and can be put back.', Comment = 'is-IS=Tekur völdu línurnar úr því sem er staðfest. Þær sjást áfram og hægt er að setja þær aftur inn.';
                Image = RemoveLine;
                Visible = MayRemove;

                trigger OnAction()
                begin
                    MarkSelected(true);
                end;
            }
            action(PutBackLines)
            {
                ApplicationArea = All;
                Caption = 'Put Back Lines', Comment = 'is-IS=Setja línur aftur inn';
                ToolTip = 'Puts the selected removed lines back.', Comment = 'is-IS=Setur völdu fjarlægðu línurnar aftur inn.';
                Image = Undo;
                Visible = MayRemove;

                trigger OnAction()
                begin
                    MarkSelected(false);
                end;
            }
            action(PreviousColumns)
            {
                ApplicationArea = All;
                Caption = 'Previous Columns', Comment = 'is-IS=Fyrri dálkar';
                ToolTip = 'Shows the ten properties before these and clears the filters on the columns. Your changes are kept until you choose OK or Cancel.', Comment = 'is-IS=Sýnir tíu eigindir á undan þessum og hreinsar afmarkanir á dálkunum. Breytingar þínar geymast þar til þú velur Í lagi eða Hætta við.';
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
                ToolTip = 'Shows the next properties and clears the filters on the columns. Your changes are kept until you choose OK or Cancel.', Comment = 'is-IS=Sýnir næstu eigindir og hreinsar afmarkanir á dálkunum. Breytingar þínar geymast þar til þú velur Í lagi eða Hætta við.';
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
            actionref(RemoveLines_Promoted; RemoveLines)
            {
            }
            actionref(PutBackLines_Promoted; PutBackLines)
            {
            }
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
        SetStyles();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        SetStyles();
        if SelectedLine <> Rec."Line No." then begin
            SelectedLine := Rec."Line No.";
            SelectedColumn := 0;
        end;
        ShowOriginal();
    end;

    var
        EditLines: Codeunit "Playbook Edit Lines ori";
        Properties: List of [Text];
        Columns: List of [Text];
        Removed: Dictionary of [Integer, Boolean];
        SavedRemoved: Dictionary of [Integer, Boolean];
        OriginalLines: JsonArray;
        SavedLines: JsonArray;
        CurrentLines: JsonArray;
        EditedLines: List of [Integer];
        LinePositions: Dictionary of [Text, Integer];
        SearchText: Text;
        TitleText: Text;
        NoticeText: Text;
        LineKeyCaption: Text;
        ShownText: Text;
        OriginalText: Text;
        TotalName: Text;
        TotalByName: Text;
        LinesLeftText: Text;
        TotalsText: Text;
        TotalsCaption: Text;
        StatusStyle: Text;
        MayRemove: Boolean;
        HasTotals: Boolean;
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
        RemovedTxt: Label 'Removed', Comment = 'is-IS=Fjarlægð';
        LinesLeftTxt: Label '%1 of %2', Comment = '%1 = lines left, %2 = all lines, is-IS=%1 af %2';
        TotalTxt: Label 'Total %1', Comment = '%1 = property name, is-IS=Samtals %1';
        GroupTotalTxt: Label '%1: %2', Locked = true, Comment = '%1 = group value, %2 = total.';
        FiltersClearedTxt: Label 'The filters on the columns were cleared because other columns are shown. Check which lines are selected before you remove any.', Comment = 'is-IS=Afmarkanir á dálkunum voru hreinsaðar því nú sjást aðrir dálkar. Athugaðu hvaða línur eru valdar áður en þú fjarlægir línur.';

    /// <summary>Fills the page; call before RunModal.</summary>
    /// <param name="NewTitle">The title of the confirmation.</param>
    /// <param name="Editable">The list from Playbook Edit Lines.</param>
    internal procedure SetList(NewTitle: Text; Editable: JsonObject)
    var
        Line: JsonToken;
        KeyToken: JsonToken;
        Token: JsonToken;
        Position: Integer;
    begin
        TitleText := NewTitle;
        LineKeyCaption := Editable.GetText('lineKey');
        EditLines.GetProperties(Editable, Properties);
        foreach Token in Editable.GetArray('shown') do
            Columns.Add(Token.AsValue().AsText());
        foreach Token in Editable.GetArray('properties') do
            Columns.Add(Token.AsValue().AsText());
        MayRemove := Editable.GetBoolean('mayRemove');
        foreach Token in Editable.GetArray('removed') do begin
            Removed.Set(Token.AsValue().AsInteger() + 1, true);
            SavedRemoved.Set(Token.AsValue().AsInteger() + 1, true);
        end;
        TotalName := Editable.GetText('totalProperty');
        TotalByName := Editable.GetText('totalBy');
        HasTotals := TotalName <> '';
        TotalsCaption := StrSubstNo(TotalTxt, TotalName);
        EditLines.SetTotalName(TotalName);
        OriginalLines := Editable.GetArray('original');
        SavedLines := Editable.GetArray('lines');
        CurrentLines := SavedLines.Clone().AsArray();
        foreach Line in SavedLines do begin
            Line.AsObject().Get(LineKeyCaption, KeyToken);
            Position += 1;
            LinePositions.Set(KeyToken.AsValue().AsText(), Position);
            Rec.Init();
            Rec."Line No." := Position;
            Rec."Line Key" := CopyStr(KeyToken.AsValue().AsText(), 1, MaxStrLen(Rec."Line Key"));
            if Removed.ContainsKey(Position) then
                Rec.Status := RemovedTxt;
            Rec.Insert();
        end;
        SetVisibleColumns();
        ShowColumns(1);
        UpdateSummary();
        if Rec.FindFirst() then;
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
            RefreshRow(Position);
        end;
        UpdateSummary();
    end;

    /// <summary>Puts the removals and put backs of the page that was open before on top of the saved ones; call after SetList.</summary>
    /// <param name="TakenOut">Positions the user removed.</param>
    /// <param name="PutBack">Positions the user put back.</param>
    internal procedure SetRemovals(TakenOut: List of [Integer]; PutBack: List of [Integer])
    var
        Position: Integer;
    begin
        foreach Position in TakenOut do begin
            Removed.Set(Position, true);
            RefreshRow(Position);
        end;
        foreach Position in PutBack do
            if Removed.Remove(Position) then
                RefreshRow(Position);
        UpdateSummary();
    end;

    /// <summary>What the user removed and put back on this page. True when anything differs from the saved lines.</summary>
    /// <param name="TakenOut">Receives the positions the user removed.</param>
    /// <param name="PutBack">Receives the positions the user put back.</param>
    /// <param name="Remove">Receives the keys of every line that is out now.</param>
    internal procedure GetRemovals(var TakenOut: List of [Integer]; var PutBack: List of [Integer]; var Remove: JsonArray): Boolean
    var
        Token: JsonToken;
        Position: Integer;
    begin
        Clear(TakenOut);
        Clear(PutBack);
        Clear(Remove);
        for Position := 1 to CurrentLines.Count() do
            if Removed.ContainsKey(Position) then begin
                GetLine(CurrentLines, Position).Get(LineKeyCaption, Token);
                Remove.Add(Token.Clone());
                if not SavedRemoved.ContainsKey(Position) then
                    TakenOut.Add(Position);
            end else
                if SavedRemoved.ContainsKey(Position) then
                    PutBack.Add(Position);
        exit(TakenOut.Count() + PutBack.Count() > 0);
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
        foreach Position in EditedLines do
            // A removed line cannot be changed in the same update.
            if not Removed.ContainsKey(Position) then begin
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
        Position: Integer;
        Current: Integer;
        KeyFilter: Text;
        StatusFilter: Text;
        Filtered: Boolean;
    begin
        Filtered := HasColumnFilters() or (SearchText <> '');
        SearchText := '';
        KeyFilter := Rec.GetFilter("Line Key");
        StatusFilter := Rec.GetFilter(Status);
        Current := Rec."Line No.";
        FindLines();
        Rec.Reset();
        FirstColumn := NewFirst;
        SelectedColumn := 0;
        Last := FirstColumn + ColumnsPerPage() - 1;
        if Last > Columns.Count() then
            Last := Columns.Count();
        for Column := 1 to ColumnsPerPage() do
            if IsUsed(Column) then
                ColumnCaptions[Column] := Columns.Get(FirstColumn + Column - 1)
            else
                ColumnCaptions[Column] := ' ';
        ShownText := StrSubstNo(ShownTxt, FirstColumn, Last, Columns.Count());
        HasPrevious := FirstColumn > 1;
        HasNext := Last < Columns.Count();
        SetUsedColumns();
        for Position := 1 to CurrentLines.Count() do
            RefreshRow(Position);
        if KeyFilter <> '' then
            Rec.SetFilter("Line Key", KeyFilter);
        if StatusFilter <> '' then
            Rec.SetFilter(Status, StatusFilter);
        if Rec.Get(Current) then;
        if Filtered then begin
            NoticeText := FiltersClearedTxt;
            NoticeShown := true;
        end;
    end;

    // The search has its own filter group, so that it works together with the filters of the user.
    local procedure FindLines()
    var
        TempRow: Record "Playbook Prepared Line ori" temporary;
    begin
        if SearchText <> '' then begin
            TempRow.Copy(Rec, true);
            TempRow.Reset();
            if TempRow.FindSet() then
                repeat
                    TempRow.Found := HasText(TempRow, SearchText.ToLower());
                    TempRow.Modify();
                until TempRow.Next() = 0;
        end;
        Rec.FilterGroup(2);
        if SearchText = '' then
            Rec.SetRange(Found)
        else
            Rec.SetRange(Found, true);
        Rec.FilterGroup(0);
        if Rec.Find('=><') then;
    end;

    local procedure HasText(Line: Record "Playbook Prepared Line ori"; LowerText: Text): Boolean
    var
        RowRef: RecordRef;
        Column: Integer;
    begin
        if Line."Line Key".ToLower().Contains(LowerText) then
            exit(true);
        RowRef.GetTable(Line);
        for Column := 1 to ColumnsPerPage() do
            if Format(RowRef.Field(10 + Column).Value()).ToLower().Contains(LowerText) then
                exit(true);
        exit(false);
    end;

    local procedure HasColumnFilters(): Boolean
    var
        TempFilters: Record "Playbook Prepared Line ori" temporary;
    begin
        TempFilters.CopyFilters(Rec);
        TempFilters.SetRange("Line Key");
        TempFilters.SetRange(Status);
        exit(TempFilters.GetFilters() <> '');
    end;

    // Writes the texts of one line to its row; the row keeps the full value in CurrentLines.
    local procedure RefreshRow(Position: Integer)
    var
        TempRow: Record "Playbook Prepared Line ori" temporary;
        RowRef: RecordRef;
        CurrentLine: JsonObject;
        Column: Integer;
    begin
        TempRow.Copy(Rec, true);
        TempRow.Reset();
        if not TempRow.Get(Position) then
            exit;
        CurrentLine := GetLine(CurrentLines, Position);
        RowRef.GetTable(TempRow);
        for Column := 1 to ColumnsPerPage() do
            if IsUsed(Column) then
                RowRef.Field(10 + Column).Value := GetCellText(CurrentLine, Columns.Get(FirstColumn + Column - 1))
            else
                RowRef.Field(10 + Column).Value := '';
        RowRef.SetTable(TempRow);
        TempRow.Status := '';
        if Removed.ContainsKey(Position) then
            TempRow.Status := RemovedTxt;
        TempRow.Modify();
        if Rec."Line No." = Position then
            Rec.TransferFields(TempRow, false);
    end;

    local procedure GetCellText(Line: JsonObject; Name: Text) Result: Text
    var
        Token: JsonToken;
    begin
        if Line.Get(Name, Token) then
            if not Token.IsValue() then begin
                Token.WriteTo(Result);
                exit(CopyStr(Result, 1, 2048));
            end;
        exit(CopyStr(EditLines.ToCellText(Line, Name), 1, 2048));
    end;

    local procedure IsUsed(Column: Integer): Boolean
    begin
        exit(FirstColumn + Column - 1 <= Columns.Count());
    end;

    local procedure IsEditableColumn(Column: Integer): Boolean
    begin
        if not IsUsed(Column) then
            exit(false);
        exit(Properties.Contains(Columns.Get(FirstColumn + Column - 1)));
    end;

    local procedure ChangeCell(Column: Integer)
    var
        RowRef: RecordRef;
        CurrentLine: JsonObject;
        Value: JsonToken;
        Name: Text;
        CellText: Text;
    begin
        Name := Columns.Get(FirstColumn + Column - 1);
        CurrentLine := GetLine(CurrentLines, Rec."Line No.");
        RowRef.GetTable(Rec);
        CellText := RowRef.Field(10 + Column).Value;
        if CellText <> GetCellText(CurrentLine, Name) then begin
            Value := EditLines.FromCellText(GetLine(OriginalLines, Rec."Line No."), Name, CellText);
            if Name = TotalName then
                EditLines.CheckNewTotal(CurrentLines, Rec."Line No." - 1, Value);
            SetCurrentValue(CurrentLine, Rec."Line No.", Name, Value);
        end;
        RefreshRow(Rec."Line No.");
        UpdateSummary();
        SetStyles();
        SelectCell(Column);
    end;

    local procedure MarkSelected(TakeOut: Boolean)
    var
        TempSelected: Record "Playbook Prepared Line ori" temporary;
        Positions: List of [Integer];
        Position: Integer;
    begin
        TempSelected.Copy(Rec, true);
        CurrPage.SetSelectionFilter(TempSelected);
        if TempSelected.FindSet() then
            repeat
                Positions.Add(TempSelected."Line No.");
            until TempSelected.Next() = 0;
        foreach Position in Positions do begin
            if TakeOut then
                Removed.Set(Position, true)
            else
                if Removed.Remove(Position) then;
            RefreshRow(Position);
        end;
        UpdateSummary();
        SetStyles();
        CurrPage.Update(false);
    end;

    local procedure UpdateSummary()
    var
        GroupTotals: Dictionary of [Text, Decimal];
        Out: Dictionary of [Integer, Boolean];
        Text: TextBuilder;
        GroupText: Text;
        Position: Integer;
        LineFeed: Char;
    begin
        LinesLeftText := StrSubstNo(LinesLeftTxt, CurrentLines.Count() - Removed.Count(), CurrentLines.Count());
        if not HasTotals then
            exit;
        foreach Position in Removed.Keys() do
            Out.Add(Position - 1, true);
        EditLines.SumLines(CurrentLines, Out, TotalName, TotalByName, GroupTotals);
        LineFeed := 10;
        foreach GroupText in GroupTotals.Keys() do begin
            if Text.Length() > 0 then
                Text.Append(Format(LineFeed));
            if TotalByName = '' then
                Text.Append(Format(GroupTotals.Get(GroupText)))
            else
                Text.Append(StrSubstNo(GroupTotalTxt, GroupText, GroupTotals.Get(GroupText)));
        end;
        TotalsText := Text.ToText();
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
        SelectedLine := Rec."Line No.";
        SelectedColumn := Column;
        ShowOriginal();
    end;

    local procedure ShowOriginal()
    var
        Name: Text;
    begin
        OriginalText := '';
        if Rec."Line No." = 0 then
            exit;
        if SelectedColumn > 0 then begin
            if IsUsed(SelectedColumn) then
                OriginalText := GetOriginal(Columns.Get(FirstColumn + SelectedColumn - 1));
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
        Value := EditLines.ToCellText(GetLine(OriginalLines, Rec."Line No."), Name);
        if Value = '' then
            Value := EmptyTxt;
        exit(StrSubstNo(OriginalTxt, Name, Value));
    end;

    local procedure IsChanged(Name: Text): Boolean
    begin
        exit(not EditLines.IsSameInBoth(GetLine(OriginalLines, Rec."Line No."), GetLine(CurrentLines, Rec."Line No."), Name));
    end;

    local procedure GetStyle(Column: Integer): Text
    begin
        if Removed.ContainsKey(Rec."Line No.") then
            exit('Subordinate');
        if IsUsed(Column) then
            if IsChanged(Columns.Get(FirstColumn + Column - 1)) then
                exit('StrongAccent');
        exit('Standard');
    end;

    // A column cannot be shown after the page has opened, so all ten are visible when there is more than one set.
    local procedure SetVisibleColumns()
    begin
        Column1Visible := Columns.Count() >= 1;
        Column2Visible := Columns.Count() >= 2;
        Column3Visible := Columns.Count() >= 3;
        Column4Visible := Columns.Count() >= 4;
        Column5Visible := Columns.Count() >= 5;
        Column6Visible := Columns.Count() >= 6;
        Column7Visible := Columns.Count() >= 7;
        Column8Visible := Columns.Count() >= 8;
        Column9Visible := Columns.Count() >= 9;
        Column10Visible := Columns.Count() >= 10;
    end;

    local procedure SetUsedColumns()
    begin
        Column1Used := IsEditableColumn(1) and not Removed.ContainsKey(Rec."Line No.");
        Column2Used := IsEditableColumn(2) and not Removed.ContainsKey(Rec."Line No.");
        Column3Used := IsEditableColumn(3) and not Removed.ContainsKey(Rec."Line No.");
        Column4Used := IsEditableColumn(4) and not Removed.ContainsKey(Rec."Line No.");
        Column5Used := IsEditableColumn(5) and not Removed.ContainsKey(Rec."Line No.");
        Column6Used := IsEditableColumn(6) and not Removed.ContainsKey(Rec."Line No.");
        Column7Used := IsEditableColumn(7) and not Removed.ContainsKey(Rec."Line No.");
        Column8Used := IsEditableColumn(8) and not Removed.ContainsKey(Rec."Line No.");
        Column9Used := IsEditableColumn(9) and not Removed.ContainsKey(Rec."Line No.");
        Column10Used := IsEditableColumn(10) and not Removed.ContainsKey(Rec."Line No.");
    end;

    local procedure SetStyles()
    begin
        SetUsedColumns();
        if Rec."Line No." = 0 then
            exit;
        StatusStyle := 'Standard';
        if Removed.ContainsKey(Rec."Line No.") then
            StatusStyle := 'Unfavorable';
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
