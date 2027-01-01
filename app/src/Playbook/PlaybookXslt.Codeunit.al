namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Text;
using System.Utilities;
using System.Xml;

/// <summary>
/// Runs the Transform operation Transform XML: reads the XML and the stylesheet, checks both and lets .NET convert.
/// There is no other way into the conversion than TryTransform and TryCheckStylesheet, and both check the stylesheet first.
/// </summary>
codeunit 10035128 "Playbook XSLT ori"
{
    Access = Internal;
    Permissions = tabledata "Playbook Transform ori" = R;

    /// <summary>Reads the stylesheet that is stored on the row.</summary>
    /// <param name="Mapping">The Transform row.</param>
    /// <param name="StylesheetText">The stylesheet without a declaration.</param>
    [TryFunction]
    internal procedure TryReadRow(Mapping: Record "Playbook Transform ori"; var StylesheetText: Text)
    var
        TempBlob: Codeunit "Temp Blob";
    begin
        TempBlob.FromRecord(Mapping, Mapping.FieldNo(Stylesheet));
        if not TempBlob.HasValue() then
            Refuse(NoStylesheetTxt);
        StylesheetText := ReadBytes(TempBlob, MaxStylesheetLength());
    end;

    /// <summary>Reads a staging id, XML text or base64 as XML text. A staged file is read, never taken.</summary>
    /// <param name="Content">The value.</param>
    /// <param name="MaxLength">Largest number of characters.</param>
    /// <param name="ContentText">The XML text without a declaration.</param>
    [TryFunction]
    internal procedure TryReadContent(Content: JsonToken; MaxLength: Integer; var ContentText: Text)
    var
        BlobStaging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        StagingId: Guid;
        Value: Text;
    begin
        if not Content.IsValue() then
            Refuse(NotTextTxt);
        if Content.AsValue().IsNull() then
            Refuse(NullTxt);
        Value := Content.AsValue().AsText();
        if IsBlank(Value) then
            Refuse(EmptyTxt);
        if StartsAsXml(Value) then begin
            // The text is already decoded, so the encoding that its declaration names no longer applies.
            CheckLength(Value, MaxLength);
            ContentText := RemoveDeclaration(Value, false);
            exit;
        end;
        if ReadStagingId(Value, StagingId) then begin
            if not BlobStaging.Read(StagingId, TempBlob) then
                Refuse(StagingNotFoundTxt);
            if not TempBlob.HasValue() then
                Refuse(EmptyTxt);
        end else
            if not TryFromBase64(Value, TempBlob) then
                Refuse(NotXmlNotBase64Txt);
        ContentText := ReadBytes(TempBlob, MaxLength);
        if not StartsAsXml(ContentText) then
            Refuse(NotXmlTxt);
    end;

    /// <summary>Checks both texts and converts the XML.</summary>
    /// <param name="Source">The XML: a staging id, XML text or base64.</param>
    /// <param name="StylesheetText">The stylesheet.</param>
    /// <param name="ResultText">The result without a byte order mark.</param>
    [TryFunction]
    internal procedure TryTransform(Source: JsonToken; StylesheetText: Text; var ResultText: Text)
    var
        XslTransform: Codeunit DotNet_XslCompiledTransform;
        TempResult: Codeunit "Temp Blob";
        SourceText: Text;
        Levels: Integer;
    begin
        Clear(SourceErrorCode);
        if not TryReadContent(Source, MaxSourceLength(), SourceText) then begin
            SourceErrorCode := GetLastErrorCode();
            Error(ErrorInfo.Create(GetLastErrorText()));
        end;
        Levels := CheckSource(SourceText);
        LoadStylesheet(StylesheetText, Levels, XslTransform);
        if not TryRun(XslTransform, SourceText, TempResult) then
            Refuse(StrSubstNo(RunTxt, HideContent(ErrorReason())));
        ResultText := ReadResult(TempResult);
    end;

    /// <summary>#612: the platform error code when the last TryTransform could not read its source; else empty.</summary>
    internal procedure GetSourceErrorCode(): Text
    begin
        exit(SourceErrorCode);
    end;

    /// <summary>Makes every check that can be made without the XML, and lets .NET load the stylesheet.</summary>
    /// <param name="StylesheetText">The stylesheet.</param>
    [TryFunction]
    internal procedure TryCheckStylesheet(StylesheetText: Text)
    var
        XslTransform: Codeunit DotNet_XslCompiledTransform;
    begin
        LoadStylesheet(StylesheetText, 1, XslTransform);
    end;

    /// <summary>Largest number of characters in a stylesheet.</summary>
    /// <returns>Number of characters.</returns>
    internal procedure MaxStylesheetLength(): Integer
    begin
        exit(250000);
    end;

    /// <summary>Largest number of characters in the XML.</summary>
    /// <returns>Number of characters.</returns>
    internal procedure MaxSourceLength(): Integer
    begin
        exit(1000000);
    end;

    /// <summary>Largest number of characters in the result.</summary>
    /// <returns>Number of characters.</returns>
    internal procedure MaxResultLength(): Integer
    begin
        exit(10000000);
    end;

    /// <summary>Judges Argument 1, 2 or 3 of Transform XML.</summary>
    /// <param name="ArgumentNo">1 = where the stylesheet is, 2 and 3 are not used.</param>
    /// <param name="Argument">Argument text.</param>
    /// <param name="Reason">Why the argument is refused.</param>
    /// <returns>True when the argument can be used.</returns>
    internal procedure IsArgumentValid(ArgumentNo: Integer; Argument: Text; var Reason: Text): Boolean
    var
        Executor: Codeunit "Playbook Transform Exec ori";
    begin
        Clear(Reason);
        if Argument = '' then
            exit(true);
        if ArgumentNo > 1 then
            Reason := StrSubstNo(NotUsedTxt, ArgumentNo)
        else
            if not Argument.StartsWith('@') or not Executor.IsReferenceSyntaxValid(Argument) then
                Reason := ReferenceTxt;
        exit(Reason = '');
    end;

    /// <summary>The reason used when a row has no stylesheet at all.</summary>
    /// <returns>Text in the language of the session.</returns>
    internal procedure NoStylesheetReason(): Text
    begin
        exit(NoStylesheetTxt);
    end;

    /// <summary>The reason used when a row has a stylesheet of its own and a path to another one.</summary>
    /// <returns>Text in the language of the session.</returns>
    internal procedure TwoStylesheetsReason(): Text
    begin
        exit(TwoStylesheetsTxt);
    end;

    // The check runs before .NET sees the stylesheet, whatever place it came from.
    local procedure LoadStylesheet(StylesheetText: Text; Levels: Integer; var XslTransform: Codeunit DotNet_XslCompiledTransform)
    var
        PlaybookXml: Codeunit "Playbook XML ori";
        XsltCheck: Codeunit "XSLT Check ori";
        Document: XmlDocument;
    begin
        CheckLength(StylesheetText, MaxStylesheetLength());
        PlaybookXml.CheckNoDocumentType(StylesheetText);
        if not TryReadXml(StylesheetText, Document) then
            Refuse(StrSubstNo(StylesheetXmlTxt, ErrorReason()));
        if not XsltCheck.TryCheck(Document, Levels) then
            Error(ErrorInfo.Create(GetLastErrorText()));
        if not TryLoad(XslTransform, StylesheetText) then
            Refuse(StrSubstNo(LoadTxt, ErrorReason()));
    end;

    local procedure CheckSource(SourceText: Text) Levels: Integer
    var
        PlaybookXml: Codeunit "Playbook XML ori";
        Document: XmlDocument;
        Root: XmlElement;
    begin
        PlaybookXml.CheckNoDocumentType(SourceText);
        if not TryReadXml(SourceText, Document) then
            Refuse(StrSubstNo(SourceXmlTxt, HideContent(ErrorReason())));
        Document.GetRoot(Root);
        MeasureLevels(Root, 1, Levels);
    end;

    local procedure MeasureLevels(Element: XmlElement; Level: Integer; var Deepest: Integer)
    var
        PlaybookXml: Codeunit "Playbook XML ori";
        Child: XmlNode;
    begin
        if Level > PlaybookXml.MaxDepth() then
            Refuse(StrSubstNo(TooDeepTxt, PlaybookXml.MaxDepth()));
        if Level > Deepest then
            Deepest := Level;
        foreach Child in Element.GetChildElements() do
            MeasureLevels(Child.AsXmlElement(), Level + 1, Deepest);
    end;

    [TryFunction]
    local procedure TryReadXml(XmlText: Text; var Document: XmlDocument)
    var
        Options: XmlReadOptions;
    begin
        Options.PreserveWhitespace := true;
        // Without a return value the error of .NET, with line and position, is kept.
        XmlDocument.ReadFrom(XmlText, Options, Document);
    end;

    // White space is kept in both documents. Without that <xsl:text> </xsl:text> would disappear without an error. XSLT itself
    // does not write white space that stands alone between the elements of the stylesheet, unless xml:space says so (#644).
    [TryFunction]
    local procedure TryLoad(var XslTransform: Codeunit DotNet_XslCompiledTransform; StylesheetText: Text)
    var
        Stylesheet: Codeunit DotNet_XmlDocument;
    begin
        LoadDocument(StylesheetText, Stylesheet);
        XslTransform.XslCompiledTransform();
        XslTransform.Load(Stylesheet);
    end;

    [TryFunction]
    local procedure TryRun(var XslTransform: Codeunit DotNet_XslCompiledTransform; SourceText: Text; var TempResult: Codeunit "Temp Blob")
    var
        Source: Codeunit DotNet_XmlDocument;
        Arguments: Codeunit DotNet_XsltArgumentList;
        ResultOutStr: OutStream;
    begin
        LoadDocument(SourceText, Source);
        TempResult.CreateOutStream(ResultOutStr);
        XslTransform.Transform(Source, Arguments, ResultOutStr);
    end;

    local procedure LoadDocument(XmlText: Text; var Document: Codeunit DotNet_XmlDocument)
    var
        TempBlob: Codeunit "Temp Blob";
        InStr: InStream;
        OutStr: OutStream;
    begin
        TempBlob.CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.WriteText(XmlText);
        TempBlob.CreateInStream(InStr);
        Document.InitXmlDocument();
        Document.PreserveWhitespace(true);
        Document.Load(InStr);
    end;

    local procedure ReadResult(var TempResult: Codeunit "Temp Blob") ResultText: Text
    var
        InStr: InStream;
    begin
        if not TempResult.HasValue() then
            exit;
        // A character has at least one byte in UTF-8 and at most four bytes for two characters.
        if TempResult.Length() > 3 * MaxResultLength() + 3 then
            Refuse(StrSubstNo(ResultTooLongTxt, MaxResultLength()));
        TempResult.CreateInStream(InStr, TextEncoding::UTF8);
        InStr.Read(ResultText);
        ResultText := RemoveByteOrderMark(ResultText);
        if StrLen(ResultText) > MaxResultLength() then
            Refuse(StrSubstNo(ResultTooLongTxt, MaxResultLength()));
    end;

    // The bytes must give the same bytes again when they are written: bytes that are not UTF-8 are refused, never repaired.
    local procedure ReadBytes(var TempBlob: Codeunit "Temp Blob"; MaxLength: Integer) Value: Text
    var
        Base64Convert: Codeunit "Base64 Convert";
        InStr: InStream;
        Encoded: Text;
    begin
        if TempBlob.Length() > 3 * MaxLength + 3 then
            Refuse(StrSubstNo(TooLongTxt, MaxLength));
        TempBlob.CreateInStream(InStr);
        Encoded := Base64Convert.ToBase64(InStr);
        Value := Base64Convert.FromBase64(Encoded);
        if Base64Convert.ToBase64(Value) <> Encoded then
            Refuse(NotUtf8Txt);
        CheckLength(Value, MaxLength);
        if IsBlank(RemoveByteOrderMark(Value)) then
            Refuse(EmptyTxt);
        Value := RemoveDeclaration(Value, true);
    end;

    [TryFunction]
    local procedure TryFromBase64(Value: Text; var TempBlob: Codeunit "Temp Blob")
    var
        Base64Convert: Codeunit "Base64 Convert";
        OutStr: OutStream;
    begin
        TempBlob.CreateOutStream(OutStr);
        Base64Convert.FromBase64(Value, OutStr);
    end;

    // The declaration is removed, so that .NET cannot read the text with another encoding than the one it is written in.
    local procedure RemoveDeclaration(Value: Text; CheckEncoding: Boolean): Text
    var
        TempGroups: Record Groups temporary;
        TempMatches: Record Matches temporary;
        Regex: Codeunit Regex;
        Declaration: Text;
        Length: Integer;
    begin
        Value := RemoveByteOrderMark(Value);
        if not Value.StartsWith('<?xml ') and not Regex.IsMatch(CopyStr(Value, 1, 6), DeclarationStartTok) then
            exit(Value);
        Length := Value.IndexOf('?>');
        if Length = 0 then
            exit(Value);
        Declaration := CopyStr(Value, 1, Length + 1);
        if CheckEncoding then begin
            Regex.Match(Declaration, EncodingTok, TempMatches);
            if TempMatches.FindFirst() and TempMatches.Success then begin
                Regex.Groups(TempMatches, TempGroups);
                TempGroups.Get(1);
                if TempGroups.ReadValue().ToUpper() <> 'UTF-8' then
                    Refuse(StrSubstNo(DeclaredEncodingTxt, TempGroups.ReadValue()));
            end;
        end;
        // Its line breaks stay, so that .NET counts the lines as the user does.
        exit(DelChr(Declaration, '=', DelChr(Declaration, '=', LineFeed())) + CopyStr(Value, Length + 2));
    end;

    local procedure ReadStagingId(Value: Text; var StagingId: Guid): Boolean
    begin
        // Only the written form with hyphens: 32 characters without them are valid base64 too.
        if not (StrLen(Value) in [36, 38]) or (StrLen(DelChr(Value, '=', '-')) <> StrLen(Value) - 4) then
            exit(false);
        exit(Evaluate(StagingId, Value));
    end;

    local procedure StartsAsXml(Value: Text): Boolean
    begin
        exit(DelChr(RemoveByteOrderMark(Value), '<', SpaceCharacters()).StartsWith('<'));
    end;

    local procedure CheckLength(Value: Text; MaxLength: Integer)
    begin
        if StrLen(Value) > MaxLength then
            Refuse(StrSubstNo(TooLongTxt, MaxLength));
    end;

    local procedure IsBlank(Value: Text): Boolean
    begin
        exit(DelChr(Value, '=', SpaceCharacters()) = '');
    end;

    local procedure RemoveByteOrderMark(Value: Text): Text
    var
        Mark: Text[1];
    begin
        Mark[1] := 65279;
        if Value.StartsWith(Mark) then
            exit(CopyStr(Value, 2));
        exit(Value);
    end;

    local procedure LineFeed() Result: Text[1]
    begin
        Result[1] := 10;
    end;

    local procedure SpaceCharacters() Result: Text[4]
    begin
        Result := '    ';
        Result[2] := 9;
        Result[3] := 10;
        Result[4] := 13;
    end;

    // The part after Business Central's own introduction to an error from .NET. The introduction follows the language of the session, but always names the .NET type and ends with a colon.
    local procedure ErrorReason() Reason: Text
    var
        Start: Integer;
    begin
        Reason := GetLastErrorText();
        Start := Reason.IndexOf(': ');
        if Start > 0 then
            if CopyStr(Reason, 1, Start).Contains(DotNetTypeTok) then
                Reason := CopyStr(Reason, Start + 2).Trim();
    end;

    // .NET quotes names and values. Everything from the first to the last quotation mark can be content of the XML and is left out.
    local procedure HideContent(Reason: Text): Text
    var
        First: Integer;
        Last: Integer;
    begin
        First := Reason.IndexOfAny('''"');
        if First = 0 then
            exit(Reason);
        Last := Reason.LastIndexOf('''');
        if Reason.LastIndexOf('"') > Last then
            Last := Reason.LastIndexOf('"');
        exit(CopyStr(Reason, 1, First - 1) + '...' + CopyStr(Reason, Last + 1));
    end;

    local procedure Refuse(Reason: Text)
    begin
        Error(ErrorInfo.Create(Reason));
    end;

    var
        SourceErrorCode: Text;
        DotNetTypeTok: Label 'System.Xml', Locked = true;
        DeclarationStartTok: Label '^<\?xml\s', Locked = true;
        EncodingTok: Label '\sencoding\s*=\s*["'']([^"'']*)["'']', Locked = true;
        NotTextTxt: Label 'the value is not a text.', Comment = 'is-IS=gildið er ekki texti.';
        NullTxt: Label 'the value is null.', Comment = 'is-IS=gildið er null.';
        EmptyTxt: Label 'the content is empty.', Comment = 'is-IS=innihaldið er autt.';
        TooLongTxt: Label 'the content is longer than %1 characters.', Comment = '%1 = largest number of characters, is-IS=innihaldið er lengra en %1 stafir.';
        TooDeepTxt: Label 'the XML has more than %1 nested levels.', Comment = '%1 = largest number of levels, is-IS=XML-textinn er hreiðraður dýpra en %1 stig.';
        ResultTooLongTxt: Label 'the result is longer than %1 characters.', Comment = '%1 = largest number of characters, is-IS=niðurstaðan er lengri en %1 stafir.';
        StagingNotFoundTxt: Label 'the staged file was not found. It may have been deleted, or another user created it.', Comment = 'is-IS=skráin í bið fannst ekki. Henni gæti hafa verið eytt eða annar notandi stofnað hana.';
        NotXmlNotBase64Txt: Label 'the value is not a staging id, XML text or base64.', Comment = 'is-IS=gildið er ekki auðkenni skrár í bið, XML-texti eða base64.';
        NotXmlTxt: Label 'the content is not XML.', Comment = 'is-IS=innihaldið er ekki XML.';
        NotUtf8Txt: Label 'the content is not UTF-8 text.', Comment = 'is-IS=innihaldið er ekki UTF-8-texti.';
        DeclaredEncodingTxt: Label 'the XML declaration names the encoding %1. Only UTF-8 is supported.', Comment = '%1 = encoding, is-IS=XML-yfirlýsingin tilgreinir stafakóðunina %1. Aðeins UTF-8 er studd.';
        SourceXmlTxt: Label 'the text is not valid XML. %1', Comment = '%1 = reason from .NET, is-IS=textinn er ekki gilt XML. %1';
        StylesheetXmlTxt: Label 'the stylesheet is not valid XML. %1', Comment = '%1 = reason from .NET, is-IS=XSLT-skjalið er ekki gilt XML. %1';
        LoadTxt: Label 'the stylesheet cannot be used. %1', Comment = '%1 = reason from .NET, is-IS=ekki er hægt að nota XSLT-skjalið. %1';
        RunTxt: Label 'the stylesheet stopped with an error. %1', Comment = '%1 = reason from .NET, is-IS=XSLT-skjalið stöðvaðist með villu. %1';
        NoStylesheetTxt: Label 'there is no stylesheet. Add one to the row with Edit Stylesheet or Import Stylesheet, or give its path in Argument 1.', Comment = 'is-IS=XSLT-skjal vantar. Settu það á línuna með Breyta XSLT-skjali eða Flytja inn XSLT-skjal, eða gefðu upp slóð þess í viðfangi 1.';
        TwoStylesheetsTxt: Label 'the row has a stylesheet, and Argument 1 points to another one. Remove one of them.', Comment = 'is-IS=línan hefur XSLT-skjal og viðfang 1 vísar á annað. Fjarlægðu annað þeirra.';
        NotUsedTxt: Label 'Argument %1 of Transform XML must be empty.', Comment = '%1 = argument number, is-IS=viðfang %1 við Umbreyta XML verður að vera autt.';
        ReferenceTxt: Label 'Argument 1 of Transform XML must be empty or an @ path to the stylesheet, for example @20.stagingId.', Comment = 'is-IS=viðfang 1 við Umbreyta XML verður að vera autt eða @-slóð á XSLT-skjalið, til dæmis @20.stagingId.';
}
