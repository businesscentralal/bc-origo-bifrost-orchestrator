namespace Origo.Bifrost.Orchestrator;

using System.Text;
using System.Utilities;

/// <summary>
/// Guards the XML conversions of Microsoft's JSON Management for the Transform operations Parse XML and Write XML.
/// JSON Management converts; this codeunit refuses what it cannot carry, protects what it would change, and never fetches anything.
/// </summary>
codeunit 10035499 "Playbook XML ori"
{
    Access = Internal;

    /// <summary>Reads XML text into JSON; the outer element is kept and every value is text.</summary>
    /// <param name="Source">Value holding the XML text.</param>
    /// <param name="ListPaths">Comma-separated paths that are always lists; empty for none.</param>
    /// <param name="PrefixOption">Empty to keep namespace prefixes, or RemovePrefixes.</param>
    /// <param name="Result">An object with the outer element as its only property.</param>
    [TryFunction]
    internal procedure TryParse(Source: JsonToken; ListPaths: Text; PrefixOption: Text; var Result: JsonToken)
    var
        JsonManagement: Codeunit "JSON Management";
        Document: XmlDocument;
        Root: XmlElement;
        Converted: JsonToken;
        Content: JsonToken;
        ResultObject: JsonObject;
        XmlText: Text;
        RootName: Text;
        Path: Text;
        CleanXml: TextBuilder;
    begin
        if not IsPrefixOptionValid(PrefixOption) then
            Refuse(PrefixOptionTxt);
        if not AreListPathsValid(ListPaths) then
            Refuse(ListPathsTxt);
        XmlText := ReadXmlText(Source);
        CheckNoDocumentType(XmlText);
        if not TryReadXml(XmlText, Document) then
            Refuse(InvalidXmlTxt);
        if not Document.GetRoot(Root) then
            Refuse(InvalidXmlTxt);

        RemovePrefixes := PrefixOption = RemovePrefixesTok;
        RootName := ElementName(Root);
        AppendElement(Root, CleanXml, 1);
        Clear(XmlText);
        if not TryConvertToJson(JsonManagement, CleanXml.ToText(), Converted) then
            Refuse(ConversionTxt);
        Clear(CleanXml);

        Content := ReadContent(Converted);
        if ListPaths.Trim() <> '' then
            foreach Path in ListPaths.Split(',') do
                ApplyListPath(Content, RootName, Path.Trim());
        CheckDepth(Content, 1);
        ResultObject.Add(RootName, Content);
        Result := ResultObject.AsToken();
    end;

    /// <summary>Writes JSON as XML text without a declaration and without indentation.</summary>
    /// <param name="Source">Content of the outer element: an object or a plain value.</param>
    /// <param name="RootName">Name of the outer element.</param>
    /// <param name="Reserved">Argument 2, which must be empty.</param>
    /// <param name="Result">The XML text.</param>
    [TryFunction]
    internal procedure TryWrite(Source: JsonToken; RootName: Text; Reserved: Text; var Result: JsonToken)
    var
        JsonManagement: Codeunit "JSON Management";
        Document: XmlDocument;
        Scope: Dictionary of [Text, Text];
        XmlValue: JsonValue;
        XmlText: Text;
        CleanJson: TextBuilder;
    begin
        if not IsElementNameValid(RootName) then
            Refuse(RootNameTxt);
        if Reserved <> '' then
            Refuse(ReservedArgumentTxt);
        if Source.IsArray() then
            Refuse(ListSourceTxt);
        ChooseMarker(Source, RootName);
        AppendContent(Source, RootName, CleanJson, Scope, 1);
        if not TryConvertToXml(JsonManagement, CleanJson.ToText(), ProtectName(RootName), XmlText) then
            Refuse(ConversionTxt);
        Clear(CleanJson);
        XmlText := XmlText.Replace(EncodedMarker(), '_').Replace(Marker, '');
        if StrLen(XmlText) > MaxXmlLength() then
            Refuse(StrSubstNo(TooLongTxt, MaxXmlLength()));
        // The last word: what leaves this operation can be read again.
        if not TryReadXml(XmlText, Document) then
            Refuse(ConversionTxt);
        XmlValue.SetValue(XmlText);
        Result := XmlValue.AsToken();
    end;

    /// <summary>Checks Argument 1 of Parse XML.</summary>
    /// <param name="ListPaths">Comma-separated paths; empty is valid.</param>
    /// <returns>False for empty path parts, invalid names, brackets, @ and a path to the root itself.</returns>
    internal procedure AreListPathsValid(ListPaths: Text): Boolean
    var
        Path: Text;
        Segment: Text;
    begin
        if ListPaths.Trim() = '' then
            exit(true);
        foreach Path in ListPaths.Split(',') do begin
            if not Path.Contains('.') then
                exit(false);
            foreach Segment in Path.Trim().Split('.') do
                if not IsElementNameValid(Segment) then
                    exit(false);
        end;
        exit(true);
    end;

    /// <summary>Checks Argument 2 of Parse XML.</summary>
    /// <param name="PrefixOption">Option text.</param>
    /// <returns>True when empty or exactly RemovePrefixes.</returns>
    internal procedure IsPrefixOptionValid(PrefixOption: Text): Boolean
    begin
        exit(PrefixOption in ['', RemovePrefixesTok]);
    end;

    /// <summary>Checks a name with an optional prefix, such as Invoice or cbc:ID.</summary>
    /// <param name="Name">Element name.</param>
    /// <returns>True for a valid XML name other than the reserved _attr and _text.</returns>
    internal procedure IsElementNameValid(Name: Text): Boolean
    begin
        exit((not (Name in [AttributesTok, TextTok])) and IsNameValid(Name));
    end;

    /// <summary>The size limit of the XML text in both directions.</summary>
    /// <returns>Number of characters.</returns>
    internal procedure MaxXmlLength(): Integer
    begin
        exit(10000000);
    end;

    /// <summary>The deepest nesting in both directions; elements and lists count, and Microsoft's JSON reader stops at 64.</summary>
    /// <returns>Number of levels.</returns>
    internal procedure MaxDepth(): Integer
    begin
        exit(60);
    end;

    local procedure ReadXmlText(Source: JsonToken) XmlText: Text
    begin
        if not Source.IsValue() then
            Refuse(NotTextTxt);
        if Source.AsValue().IsNull() then
            Refuse(NullTxt);
        XmlText := Source.AsValue().AsText();
        if StrLen(XmlText) > MaxXmlLength() then
            Refuse(StrSubstNo(TooLongTxt, MaxXmlLength()));
        if XmlText.StartsWith(ByteOrderMark()) then
            XmlText := CopyStr(XmlText, 2);
        if IsBlank(XmlText) then
            Refuse(EmptyTxt);
    end;

    /// <summary>Refuses XML text with a document type definition.</summary>
    /// <param name="XmlText">The text; what stands before its outer element is a declaration, comments, processing instructions or a DTD.</param>
    internal procedure CheckNoDocumentType(XmlText: Text)
    var
        Position: Integer;
        Skip: Text;
    begin
        Position := 1;
        while Position <= StrLen(XmlText) do begin
            Position := XmlText.IndexOf('<', Position);
            if Position = 0 then
                exit;
            Skip := '';
            if CopyStr(XmlText, Position, 4) = '<!--' then begin
                Skip := '-->';
                Position += 4;
            end else
                case CopyStr(XmlText, Position, 2) of
                    '<?':
                        begin
                            Skip := '?>';
                            Position += 2;
                        end;
                    '<!':
                        Refuse(DocumentTypeTxt);
                end;
            if (Skip = '') or (Position > StrLen(XmlText)) then
                exit;
            Position := XmlText.IndexOf(Skip, Position);
            if Position = 0 then
                exit;
            Position += StrLen(Skip);
        end;
    end;

    [TryFunction]
    local procedure TryReadXml(XmlText: Text; var Document: XmlDocument)
    var
        Options: XmlReadOptions;
    begin
        Options.PreserveWhitespace := true;
        if not XmlDocument.ReadFrom(XmlText, Options, Document) then
            Refuse(InvalidXmlTxt);
    end;

    [TryFunction]
    local procedure TryConvertToJson(var JsonManagement: Codeunit "JSON Management"; XmlText: Text; var Converted: JsonToken)
    begin
        Converted.ReadFrom(JsonManagement.XMLTextToJSONText(XmlText));
    end;

    [TryFunction]
    local procedure TryConvertToXml(var JsonManagement: Codeunit "JSON Management"; JsonText: Text; RootName: Text; var XmlText: Text)
    begin
        XmlText := JsonManagement.JSONTextToXMLText(JsonText, RootName);
    end;

    // Same elements, attributes and values, without comments, processing instructions and CDATA markers. Names are written in the
    // _xHHHH_ form that JSON Management decodes, so that a prefix, a namespace or a name cannot act on the conversion.
    local procedure AppendElement(Element: XmlElement; var CleanXml: TextBuilder; Level: Integer)
    var
        Child: XmlNode;
        Children: XmlNodeList;
        Names: Dictionary of [Text, Text];
        EncodedName: Text;
        LocalName: Text;
        OriginalName: Text;
        Value: TextBuilder;
        HasElements: Boolean;
    begin
        if Level > MaxDepth() then
            Refuse(StrSubstNo(TooDeepTxt, MaxDepth()));
        LocalName := ElementName(Element);
        if LocalName in [AttributesTok, TextTok] then
            Refuse(ReservedNameTxt);
        EncodedName := EncodeName(LocalName);
        CleanXml.Append('<' + EncodedName);
        AppendAttributes(Element, CleanXml);
        CleanXml.Append('>');

        Children := Element.GetChildNodes();
        foreach Child in Children do
            case true of
                Child.IsXmlElement():
                    begin
                        HasElements := true;
                        if RemovePrefixes then begin
                            LocalName := Child.AsXmlElement().LocalName();
                            OriginalName := QualifiedName(Child.AsXmlElement());
                            if not Names.ContainsKey(LocalName) then
                                Names.Add(LocalName, OriginalName);
                            if Names.Get(LocalName) <> OriginalName then
                                Refuse(NameClashTxt);
                        end;
                        AppendElement(Child.AsXmlElement(), CleanXml, Level + 1);
                    end;
                Child.IsXmlCData():
                    Value.Append(Child.AsXmlCData().Value());
                Child.IsXmlText():
                    Value.Append(Child.AsXmlText().Value());
            end;
        if HasElements then begin
            if not IsBlank(Value.ToText()) then
                Refuse(MixedContentTxt);
        end else
            CleanXml.Append(EscapeXml(ProtectBlank(Value.ToText())));
        CleanXml.Append('</' + EncodedName + '>');
    end;

    local procedure AppendAttributes(Element: XmlElement; var CleanXml: TextBuilder)
    var
        Attribute: XmlAttribute;
        Names: List of [Text];
        Name: Text;
    begin
        foreach Attribute in Element.Attributes() do
            if not (RemovePrefixes and Attribute.IsNamespaceDeclaration()) then begin
                Name := Attribute.LocalName();
                if Attribute.IsNamespaceDeclaration() then begin
                    if Name <> 'xmlns' then
                        Name := 'xmlns:' + Name;
                    Name := '_x0078_' + CopyStr(EncodeName(Name), 2);
                end else begin
                    if RemovePrefixes then begin
                        if Names.Contains(Name) then
                            Refuse(NameClashTxt);
                        Names.Add(Name);
                    end else
                        if Attribute.NamespacePrefix() <> '' then
                            Name := Attribute.NamespacePrefix() + ':' + Name;
                    Name := EncodeName(Name);
                end;
                CleanXml.Append(' ' + Name + '="' + EscapeXml(ProtectBlank(Attribute.Value())) + '"');
            end;
    end;

    local procedure ElementName(Element: XmlElement): Text
    begin
        if RemovePrefixes then
            exit(Element.LocalName());
        exit(QualifiedName(Element));
    end;

    // The platform writes a name in a default namespace as :Name.
    local procedure QualifiedName(Element: XmlElement): Text
    begin
        exit(DelChr(Element.Name(), '<', ':'));
    end;

    local procedure EncodeName(Name: Text): Text
    begin
        exit(Name.Replace('_x', '_x005F_x').Replace('_X', '_x005F_X').Replace(':', '_x003A_'));
    end;

    // JSON Management drops text that is only white space. The marker keeps it; ReadValue removes exactly one marker, so element
    // text and attribute values that already start with the marker get one more.
    local procedure ProtectBlank(Value: Text): Text
    begin
        if Value = '' then
            exit('');
        if Value.StartsWith(FirstMarker()) or IsBlank(Value) then
            exit(FirstMarker() + Value);
        exit(Value);
    end;

    local procedure EscapeXml(Value: Text): Text
    begin
        if DelChr(Value, '=', '&<>"' + LineCharacters()) = Value then
            exit(Value);
        exit(Value.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;')
            .Replace(Character(13), '&#13;').Replace(Character(10), '&#10;').Replace(Character(9), '&#9;'));
    end;

    // Renames Microsoft's @name and #text, and reads a missing value as an empty text.
    local procedure ReadContent(Converted: JsonToken): JsonToken
    var
        Content: JsonObject;
        Attributes: JsonObject;
        ContentList: JsonArray;
        ContentValue: JsonValue;
        Token: JsonToken;
        Name: Text;
        HasAttributes: Boolean;
        HasContent: Boolean;
    begin
        if Converted.IsArray() then begin
            foreach Token in Converted.AsArray() do
                ContentList.Add(ReadContent(Token));
            exit(ContentList.AsToken());
        end;
        if not Converted.IsObject() then begin
            ContentValue.SetValue(ReadValue(Converted));
            exit(ContentValue.AsToken());
        end;
        foreach Name in Converted.AsObject().Keys() do
            if Name.StartsWith('@') then begin
                Converted.AsObject().Get(Name, Token);
                Attributes.Add(CopyStr(Name, 2), ReadValue(Token));
                HasAttributes := true;
            end;
        if HasAttributes then
            Content.Add(AttributesTok, Attributes);
        foreach Name in Converted.AsObject().Keys() do
            if not Name.StartsWith('@') then begin
                Converted.AsObject().Get(Name, Token);
                if Name = '#text' then
                    Content.Add(TextTok, ReadValue(Token))
                else
                    Content.Add(Name, ReadContent(Token));
                HasContent := true;
            end;
        if not HasContent then
            Content.Add(TextTok, '');
        exit(Content.AsToken());
    end;

    local procedure ReadValue(Token: JsonToken) Value: Text
    begin
        if Token.AsValue().IsNull() then
            exit('');
        Value := Token.AsValue().AsText();
        if Value.StartsWith(FirstMarker()) then
            Value := CopyStr(Value, 2);
    end;

    local procedure ApplyListPath(var Content: JsonToken; RootName: Text; Path: Text)
    var
        Segments: List of [Text];
    begin
        Segments := Path.Split('.');
        if Segments.Get(1) = RootName then
            MakeList(Content, Segments, 2);
    end;

    // Returns true when the token was replaced, so that the caller stores the new one. Objects and lists are changed in place.
    local procedure MakeList(var Content: JsonToken; Segments: List of [Text]; Index: Integer): Boolean
    var
        Parent: JsonObject;
        ChildList: JsonArray;
        Child: JsonToken;
        Position: Integer;
        Replaced: Boolean;
    begin
        if Content.IsArray() then begin
            for Position := 0 to Content.AsArray().Count() - 1 do begin
                Content.AsArray().Get(Position, Child);
                if MakeList(Child, Segments, Index) then
                    Content.AsArray().Set(Position, Child);
            end;
            exit(false);
        end;
        if Content.IsObject() then
            Parent := Content.AsObject()
        else begin
            if Index < Segments.Count() then
                exit(false);
            // The parent exists as a plain text: it becomes an object, so that it can hold the empty list.
            if not IsBlank(Content.AsValue().AsText()) then
                Parent.Add(TextTok, Content.AsValue().AsText());
            Content := Parent.AsToken();
            Replaced := true;
        end;
        if not Parent.Get(Segments.Get(Index), Child) then begin
            if Index = Segments.Count() then
                Parent.Add(Segments.Get(Index), ChildList);
            exit(Replaced);
        end;
        if Index < Segments.Count() then begin
            if MakeList(Child, Segments, Index + 1) then
                Parent.Replace(Segments.Get(Index), Child);
            exit(Replaced);
        end;
        if not Child.IsArray() then begin
            ChildList.Add(Child);
            Parent.Replace(Segments.Get(Index), ChildList);
        end;
        exit(Replaced);
    end;

    local procedure CheckDepth(Content: JsonToken; Level: Integer)
    var
        Child: JsonToken;
    begin
        if Level > MaxDepth() then
            Refuse(StrSubstNo(TooDeepTxt, MaxDepth()));
        if Content.IsArray() then
            foreach Child in Content.AsArray() do
                CheckDepth(Child, Level + 1);
        if Content.IsObject() then
            foreach Child in Content.AsObject().Values() do
                CheckDepth(Child, Level + 1);
    end;

    // JSON for JSON Management: attributes first, then the text or the child elements.
    local procedure AppendContent(Source: JsonToken; Name: Text; var CleanJson: TextBuilder; Scope: Dictionary of [Text, Text]; Level: Integer)
    var
        Content: JsonObject;
        Child: JsonToken;
        PropertyName: Text;
        Value: Text;
        ChildCount: Integer;
        Separator: Text;
    begin
        if Level > MaxDepth() then
            Refuse(StrSubstNo(TooDeepTxt, MaxDepth()));
        if Source.IsValue() then begin
            CheckPrefix(Name, Scope);
            CleanJson.Append('{"#text":' + JsonString(PlainText(Source)) + '}');
            exit;
        end;
        Content := Source.AsObject();
        CleanJson.Append('{');
        if Content.Get(AttributesTok, Child) then
            Scope := AppendJsonAttributes(Child, CleanJson, Scope, Separator);
        CheckPrefix(Name, Scope);
        foreach PropertyName in Content.Keys() do
            if not (PropertyName in [AttributesTok, TextTok]) then begin
                if not IsNameValid(PropertyName) then
                    Refuse(PropertyNameTxt);
                Content.Get(PropertyName, Child);
                if Child.IsArray() then
                    ChildCount += Child.AsArray().Count()
                else
                    ChildCount += 1;
            end;
        if Content.Get(TextTok, Child) then begin
            if not Child.IsValue() then
                Refuse(TextValueTxt);
            Value := PlainText(Child);
            if (ChildCount > 0) and not IsBlank(Value) then
                Refuse(MixedContentTxt);
        end;
        if ChildCount = 0 then begin
            CleanJson.Append(Separator + '"#text":' + JsonString(Value) + '}');
            exit;
        end;
        foreach PropertyName in Content.Keys() do
            if not (PropertyName in [AttributesTok, TextTok]) then begin
                Content.Get(PropertyName, Child);
                CleanJson.Append(Separator + '"' + ProtectName(PropertyName) + '":');
                Separator := ',';
                if Child.IsArray() then
                    AppendList(Child.AsArray(), PropertyName, CleanJson, Scope, Level + 1)
                else
                    AppendContent(Child, PropertyName, CleanJson, Scope, Level + 1);
            end;
        CleanJson.Append('}');
        CheckWrittenLength(CleanJson);
    end;

    local procedure AppendList(Elements: JsonArray; Name: Text; var CleanJson: TextBuilder; Scope: Dictionary of [Text, Text]; Level: Integer)
    var
        Element: JsonToken;
        Separator: Text;
    begin
        if Level > MaxDepth() then
            Refuse(StrSubstNo(TooDeepTxt, MaxDepth()));
        CleanJson.Append('[');
        foreach Element in Elements do begin
            if Element.IsArray() then
                Refuse(NestedListTxt);
            CleanJson.Append(Separator);
            Separator := ',';
            AppendContent(Element, Name, CleanJson, Scope, Level + 1);
        end;
        CleanJson.Append(']');
    end;

    // Returns the namespace prefixes that are declared from this element inwards, with their namespaces.
    local procedure AppendJsonAttributes(Source: JsonToken; var CleanJson: TextBuilder; OuterScope: Dictionary of [Text, Text]; var Separator: Text) Scope: Dictionary of [Text, Text]
    var
        Token: JsonToken;
        ExpandedNames: List of [Text];
        Name: Text;
        Value: Text;
    begin
        if not Source.IsObject() then
            Refuse(AttributesTxt);
        foreach Name in OuterScope.Keys() do
            Scope.Add(Name, OuterScope.Get(Name));
        foreach Name in Source.AsObject().Keys() do begin
            Source.AsObject().Get(Name, Token);
            if not Token.IsValue() then
                Refuse(AttributesTxt);
            if not IsNameValid(Name) then
                Refuse(PropertyNameTxt);
            Value := PlainText(Token);
            if Name.StartsWith('xmlns:') then begin
                if (Value = '') or (Name = 'xmlns:xmlns') then
                    Refuse(PrefixTxt);
                Scope.Set(CopyStr(Name, 7), Value);
            end;
            CleanJson.Append(Separator + '"@' + ProtectName(Name) + '":' + JsonString(Value));
            Separator := ',';
        end;
        foreach Name in Source.AsObject().Keys() do
            if Name.Contains(':') and not Name.StartsWith('xmlns:') then begin
                CheckPrefix(Name, Scope);
                // Two prefixes of one namespace: JSON Management would keep only the last of two such attributes.
                if Scope.Get(CopyStr(Name, 1, Name.IndexOf(':') - 1), Value) then
                    Value += ' ' + CopyStr(Name, Name.IndexOf(':') + 1);
                if ExpandedNames.Contains(Value) then
                    Refuse(SameAttributeTxt);
                ExpandedNames.Add(Value);
            end;
    end;

    local procedure CheckPrefix(Name: Text; Scope: Dictionary of [Text, Text])
    var
        Prefix: Text;
    begin
        if not Name.Contains(':') then
            exit;
        Prefix := CopyStr(Name, 1, Name.IndexOf(':') - 1);
        if (Prefix <> 'xml') and not Scope.ContainsKey(Prefix) then
            Refuse(PrefixTxt);
    end;

    // Numbers and true/false in invariant format, null as an empty text.
    local procedure PlainText(Token: JsonToken) Value: Text
    var
        Number: Decimal;
    begin
        if Token.AsValue().IsNull() then
            exit('');
        Token.WriteTo(Value);
        if Value.StartsWith('"') then begin
            Value := Token.AsValue().AsText();
            if DelChr(Value, '=', InvalidCharacters) <> Value then
                Refuse(InvalidCharacterTxt);
            exit(Value);
        end;
        if Value in ['true', 'false'] then
            exit(Value);
        if Evaluate(Number, Value, 9) then
            if (Number <> 0) or (DelChr(Value, '=', '-0.') = '') then
                Value := Format(Number, 0, 9);
    end;

    // JSON Management rewrites text that looks like a date and time. Every such text starts with a digit or a slash.
    local procedure JsonString(Value: Text): Text
    begin
        if Value <> '' then
            if CopyStr(Value, 1, 1) in ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9', '/'] then
                Value := Marker + Value;
        if DelChr(Value, '=', '\"' + LineCharacters()) <> Value then
            Value := Value.Replace('\', '\\').Replace('"', '\"')
                .Replace(Character(13), '\r').Replace(Character(10), '\n').Replace(Character(9), '\t');
        exit('"' + Value + '"');
    end;

    // JSON Management would encode the underscore of a name such as _x0041_. The marker takes its place until the text is written.
    local procedure ProtectName(Name: Text): Text
    begin
        exit(Name.Replace('_x', Marker + 'x').Replace('_X', Marker + 'X'));
    end;

    local procedure EncodedMarker(): Text
    begin
        exit('_x' + MarkerCode + '_');
    end;

    local procedure ChooseMarker(Source: JsonToken; RootName: Text)
    var
        Regex: Codeunit Regex;
        SourceText: Text;
        Index: Integer;
    begin
        Source.WriteTo(SourceText);
        if Regex.IsMatch(SourceText, LoneSurrogateTok) then
            Refuse(InvalidCharacterTxt);
        SourceText += RootName;
        InvalidCharacters := ControlCharacters();
        for Index := 0 to 9 do begin
            Marker := Character(57344 + Index);
            MarkerCode := 'E00' + Format(Index);
            if not (SourceText.Contains(Marker) or SourceText.Contains(EncodedMarker())) then
                exit;
        end;
        Refuse(MarkerTxt);
    end;

    local procedure IsNameValid(Name: Text): Boolean
    var
        Parts: List of [Text];
        Part: Text;
        Valid: Boolean;
    begin
        if KnownNames.Get(Name, Valid) then
            exit(Valid);
        Parts := Name.Split(':');
        Valid := Parts.Count() <= 2;
        foreach Part in Parts do
            if Valid then
                Valid := (Part <> '') and TryName(Part);
        KnownNames.Add(Name, Valid);
        exit(Valid);
    end;

    [TryFunction]
    local procedure TryName(Name: Text)
    var
        Element: XmlElement;
    begin
        Element := XmlElement.Create(Name);
    end;

    local procedure CheckWrittenLength(var CleanJson: TextBuilder)
    begin
        // The JSON is at most a few times larger than its XML: stop a source that is far beyond the limit before it is converted.
        if CleanJson.Length() > 5 * MaxXmlLength() then
            Refuse(StrSubstNo(TooLongTxt, MaxXmlLength()));
    end;

    local procedure IsBlank(Value: Text): Boolean
    begin
        exit(DelChr(Value, '=', ' ' + LineCharacters()) = '');
    end;

    local procedure LineCharacters(): Text
    begin
        exit(Character(9) + Character(10) + Character(13));
    end;

    local procedure ControlCharacters() Characters: Text
    var
        Code: Integer;
    begin
        for Code := 0 to 31 do
            if not (Code in [9, 10, 13]) then
                Characters += Character(Code);
        Characters += Character(65534) + Character(65535);
    end;

    local procedure ByteOrderMark(): Text
    begin
        exit(Character(65279));
    end;

    local procedure FirstMarker(): Text
    begin
        exit(Character(57344));
    end;

    local procedure Character(Code: Integer) Value: Text[1]
    begin
        Value[1] := Code;
    end;

    local procedure Refuse(Reason: Text)
    begin
        Error(ErrorInfo.Create(Reason));
    end;

    var
        KnownNames: Dictionary of [Text, Boolean];
        RemovePrefixes: Boolean;
        Marker: Text;
        MarkerCode: Text;
        InvalidCharacters: Text;
        AttributesTok: Label '_attr', Locked = true;
        TextTok: Label '_text', Locked = true;
        RemovePrefixesTok: Label 'RemovePrefixes', Locked = true;
        LoneSurrogateTok: Label '[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]', Locked = true;
        NotTextTxt: Label 'the value is not a text.', Comment = 'is-IS=gildið er ekki texti.';
        NullTxt: Label 'the value is null.', Comment = 'is-IS=gildið er null.';
        EmptyTxt: Label 'the text is empty.', Comment = 'is-IS=textinn er auður.';
        TooLongTxt: Label 'the XML text is longer than %1 characters.', Comment = '%1 = largest number of characters, is-IS=XML textinn er lengri en %1 stafir.';
        TooDeepTxt: Label 'the content has more than %1 nested levels.', Comment = '%1 = largest number of levels, is-IS=innihaldið er hreiðrað dýpra en %1 stig.';
        DocumentTypeTxt: Label 'the XML has a document type definition (DTD), which is not allowed.', Comment = 'is-IS=XML textinn hefur skjalgerðarlýsingu (DTD), sem er ekki leyfð.';
        InvalidXmlTxt: Label 'the text is not valid XML.', Comment = 'is-IS=textinn er ekki gilt XML.';
        ConversionTxt: Label 'the content cannot be converted.', Comment = 'is-IS=ekki er hægt að umbreyta innihaldinu.';
        MixedContentTxt: Label 'an element has both text and child elements.', Comment = 'is-IS=eining hefur bæði texta og undireiningar.';
        ReservedNameTxt: Label 'an element is named _attr or _text, which are reserved for attributes and text.', Comment = 'is-IS=eining heitir _attr eða _text, en þau heiti eru frátekin fyrir eigindi og texta.';
        NameClashTxt: Label 'two different names become the same when the prefixes are removed.', Comment = 'is-IS=tvö ólík heiti verða eins þegar forskeytin eru fjarlægð.';
        PrefixOptionTxt: Label 'Argument 2 must be empty or RemovePrefixes.', Comment = 'is-IS=viðfang 2 verður að vera autt eða RemovePrefixes.';
        ListPathsTxt: Label 'Argument 1 must hold paths such as Invoice.InvoiceLine, separated by commas.', Comment = 'is-IS=viðfang 1 verður að innihalda slóðir eins og Invoice.InvoiceLine, aðskildar með kommum.';
        RootNameTxt: Label 'Argument 1 must be the name of the outer element.', Comment = 'is-IS=viðfang 1 verður að vera heiti ystu einingarinnar.';
        ReservedArgumentTxt: Label 'Argument 2 must be empty.', Comment = 'is-IS=viðfang 2 verður að vera autt.';
        ListSourceTxt: Label 'the value is a list. Write XML needs the content of the outer element.', Comment = 'is-IS=gildið er listi. Ritun XML þarf innihald ystu einingarinnar.';
        NestedListTxt: Label 'a list holds another list.', Comment = 'is-IS=listi inniheldur annan lista.';
        PropertyNameTxt: Label 'a property name is not a valid XML name.', Comment = 'is-IS=heiti á eigindi er ekki gilt XML heiti.';
        PrefixTxt: Label 'a namespace prefix is not declared.', Comment = 'is-IS=forskeyti nafnrýmis er ekki skilgreint.';
        SameAttributeTxt: Label 'an element has the same attribute twice, with different prefixes.', Comment = 'is-IS=eining hefur sama eigindið tvisvar, með ólíkum forskeytum.';
        AttributesTxt: Label '_attr must be an object with plain values.', Comment = 'is-IS=_attr verður að vera hlutur með stökum gildum.';
        TextValueTxt: Label '_text must be a plain value.', Comment = 'is-IS=_text verður að vera stakt gildi.';
        InvalidCharacterTxt: Label 'a text holds a character that XML does not allow.', Comment = 'is-IS=texti inniheldur staf sem XML leyfir ekki.';
        MarkerTxt: Label 'the text holds every character that is reserved for the conversion.', Comment = 'is-IS=textinn inniheldur alla stafi sem eru fráteknir fyrir umbreytinguna.';
}
