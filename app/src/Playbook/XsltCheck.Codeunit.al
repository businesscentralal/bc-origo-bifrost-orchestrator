namespace Origo.Bifrost.Orchestrator;

using System.Utilities;

/// <summary>
/// Decides whether an XSLT 1.0 stylesheet can be run. A stylesheet that calls itself without end overflows the stack and stops
/// the whole service, and nothing can catch that. The check therefore accepts only what it can show to end, and refuses the rest.
/// The limits are half or less of what worked in a .NET process with a stack of 256 KB (#555).
/// </summary>
codeunit 10035129 "XSLT Check ori"
{
    Access = Internal;

    /// <summary>Checks a stylesheet that is well-formed XML; the error names the template or the element.</summary>
    /// <param name="Document">The stylesheet.</param>
    /// <param name="Levels">Nested levels of the XML that the stylesheet will read. Use 1 when the XML is not known.</param>
    [TryFunction]
    internal procedure TryCheck(Document: XmlDocument; Levels: Integer)
    var
        Root: XmlElement;
    begin
        ClearAll();
        Document.GetRoot(Root);
        CheckRoot(Root);
        RegisterNodes(Root);
        WalkNodes(Root);
        FindComponents();
        CheckCircles();
        CheckChains();
        // The document node and the text or attributes below the innermost element are levels too.
        CheckStack(Levels + 2);
    end;

    /// <summary>Tells whether a selection can only give children, attributes or nodes below them.</summary>
    /// <param name="Selection">XPath expression.</param>
    /// <returns>False when it is not certain.</returns>
    internal procedure IsDown(Selection: Text): Boolean
    var
        Regex: Codeunit Regex;
        Plain: Text;
    begin
        if not RemovePredicates(Selection, Plain) then
            exit(false);
        exit(Regex.IsMatch(Plain, DownPatternTok));
    end;

    /// <summary>Largest number of characters in one expression.</summary>
    /// <returns>Number of characters.</returns>
    internal procedure MaxExpressionLength(): Integer
    begin
        exit(250);
    end;

    /// <summary>Largest number of // in one expression. .NET needs most stack for these, already when it loads the stylesheet.</summary>
    /// <returns>Number of //.</returns>
    internal procedure MaxDescendantSteps(): Integer
    begin
        exit(8);
    end;

    /// <summary>Largest number of xsl:when in one xsl:choose.</summary>
    /// <returns>Number of elements.</returns>
    internal procedure MaxWhens(): Integer
    begin
        exit(100);
    end;

    /// <summary>Largest number of templates; every part of a match with | between counts. Also the largest number of global variables, parameters and attribute sets together.</summary>
    /// <returns>Number of templates.</returns>
    internal procedure MaxTemplates(): Integer
    begin
        exit(200);
    end;

    /// <summary>Deepest nesting of elements in the stylesheet.</summary>
    /// <returns>Number of levels.</returns>
    internal procedure MaxNesting(): Integer
    begin
        exit(50);
    end;

    /// <summary>Longest chain of templates that start each other for the same element.</summary>
    /// <returns>Number of templates.</returns>
    internal procedure MaxChain(): Integer
    begin
        exit(9);
    end;

    /// <summary>Largest number of variables, parameters and passed parameters in one template.</summary>
    /// <returns>Number of variables.</returns>
    internal procedure MaxVariables(): Integer
    begin
        exit(50);
    end;

    /// <summary>Largest number of calls that one template can start for the same element.</summary>
    /// <returns>Number of calls.</returns>
    internal procedure MaxCalls(): Integer
    begin
        exit(10000);
    end;

    /// <summary>Largest estimated stack in bytes for the deepest run through the templates.</summary>
    /// <returns>Number of bytes.</returns>
    internal procedure MaxStack(): Integer
    begin
        exit(81920);
    end;

    local procedure CheckRoot(Root: XmlElement)
    var
        VersionAttribute: XmlAttribute;
    begin
        if (Root.NamespaceUri() <> XsltNamespaceTok) or not (Root.LocalName() in ['stylesheet', 'transform']) then
            Refuse(RootTxt);
        if not Root.Attributes().Get('version', VersionAttribute) then
            Refuse(VersionTxt);
        if VersionAttribute.Value().Trim() <> '1.0' then
            Refuse(VersionTxt);
        CheckElementAttributes(Root);
    end;

    // ---- Nodes: templates, attribute sets, global variables and global parameters ----

    local procedure RegisterNodes(Root: XmlElement)
    var
        Child: XmlNode;
        Element: XmlElement;
        Name: Text;
        Match: Text;
        Templates: Integer;
        Others: Integer;
    begin
        foreach Child in Root.GetChildElements() do begin
            Element := Child.AsXmlElement();
            Name := LocalPart(AttributeValue(Element, 'name'));
            if Element.NamespaceUri() = XsltNamespaceTok then
                case Element.LocalName() of
                    'template':
                        begin
                            Match := AttributeValue(Element, 'match');
                            Templates += 1 + CountOf(Match, '|');
                            if Templates > MaxTemplates() then
                                Refuse(StrSubstNo(TemplatesTxt, MaxTemplates(), TemplateLabel(Element)));
                            AddNode(TemplateLabel(Element), IsAtFixedLevel(Match) and (Name = ''));
                            if Name <> '' then
                                AddTo(NamedTemplates, Name, NodeLabels.Count());
                            if Match <> '' then
                                AddTo(ModeTemplates, LocalPart(AttributeValue(Element, 'mode')), NodeLabels.Count());
                        end;
                    'attribute-set', 'variable', 'param':
                        begin
                            Others += 1;
                            if Others > MaxTemplates() then
                                Refuse(StrSubstNo(GlobalsTxt, MaxTemplates(), ElementLabel(Element)));
                            AddNode(ElementLabel(Element), false);
                            if Element.LocalName() = 'attribute-set' then
                                AddTo(AttributeSets, Name, NodeLabels.Count())
                            else
                                AddTo(GlobalVariables, Name, NodeLabels.Count());
                        end;
                end;
        end;
        TemplateCount := Templates;
    end;

    local procedure AddNode(NodeLabel: Text; FixedLevel: Boolean)
    var
        SameTargets: Dictionary of [Integer, Integer];
        UpTargets: Dictionary of [Integer, Integer];
        DownTargets: Dictionary of [Integer, Integer];
    begin
        NodeLabels.Add(NodeLabel);
        FixedLevels.Add(FixedLevel);
        SameEdges.Add(SameTargets);
        UpEdges.Add(UpTargets);
        DownEdges.Add(DownTargets);
    end;

    // The same name in two namespaces counts as one name: that can only give too many edges, never too few.
    local procedure AddTo(var Index: Dictionary of [Text, List of [Integer]]; Name: Text; Node: Integer)
    var
        Nodes: List of [Integer];
    begin
        if Index.ContainsKey(Name) then
            Index.Get(Name, Nodes);
        Nodes.Add(Node);
        Index.Set(Name, Nodes);
    end;

    // A match such as / or /Order fits one level of the XML only, so the template is on the stack once and not once for each level.
    local procedure IsAtFixedLevel(Match: Text): Boolean
    begin
        exit(Match.Trim().StartsWith('/') and not Match.Contains('//') and not Match.Contains('|'));
    end;

    local procedure WalkNodes(Root: XmlElement)
    var
        Child: XmlNode;
        Element: XmlElement;
        Kind: Text;
    begin
        foreach Child in Root.GetChildElements() do begin
            Element := Child.AsXmlElement();
            Kind := Element.LocalName();
            if Element.NamespaceUri() = MicrosoftNamespaceTok then
                Refuse(StrSubstNo(ElementTxt, Element.Name()));
            // Elements in other namespaces at this level are data that XSLT never runs, but .NET reads them.
            CheckNesting(Element, 2, ElementLabel(Element));
            if Element.NamespaceUri() = XsltNamespaceTok then
                if Kind in ['template', 'attribute-set', 'variable', 'param'] then
                    WalkNode(Element)
                else begin
                    if not (Kind in ['output', 'key', 'decimal-format', 'namespace-alias', 'preserve-space']) then
                        Refuse(StrSubstNo(ElementTxt, Element.Name()));
                    CurrentNode := 0;
                    CurrentLabel := ElementLabel(Element);
                    CheckElementAttributes(Element);
                    if Kind = 'output' then
                        CheckOutput(Element);
                end;
        end;
    end;

    local procedure WalkNode(Element: XmlElement)
    begin
        WalkedNodes += 1;
        CurrentNode := WalkedNodes;
        CurrentLabel := NodeLabels.Get(CurrentNode);
        Cost := 250 + 8 * TemplateCount;
        Variables := 0;
        Clear(SeenEdges);
        WalkElement(Element, 2, SameClass());
        if Variables > MaxVariables() then
            Refuse(StrSubstNo(VariablesTxt, CurrentLabel, MaxVariables()));
        NodeCosts.Add(Cost + 10 * Variables * Variables);
    end;

    local procedure CheckOutput(Element: XmlElement)
    var
        Encoding: Text;
    begin
        Encoding := AttributeValue(Element, 'encoding').Trim();
        if (Encoding <> '') and (Encoding.ToUpper() <> 'UTF-8') then
            Refuse(StrSubstNo(EncodingTxt, Encoding));
    end;

    local procedure CheckNesting(Element: XmlElement; Level: Integer; OuterLabel: Text)
    var
        Child: XmlNode;
    begin
        if Level > MaxNesting() then
            Refuse(StrSubstNo(NestingTxt, OuterLabel, MaxNesting()));
        foreach Child in Element.GetChildElements() do
            CheckNesting(Child.AsXmlElement(), Level + 1, OuterLabel);
    end;

    // ---- One template ----

    local procedure WalkElement(Element: XmlElement; Level: Integer; Class: Integer)
    var
        Child: XmlNode;
        ChildClass: Integer;
        Whens: Integer;
    begin
        if Element.NamespaceUri() = MicrosoftNamespaceTok then
            Refuse(StrSubstNo(ElementInTxt, Element.Name(), CurrentLabel));
        CheckElementAttributes(Element);
        ChildClass := Class;
        if Element.NamespaceUri() = XsltNamespaceTok then begin
            Cost += 40;
            ChildClass := AddInstruction(Element, Level, Class);
        end;
        AddAttributeSets(Element, Class);
        foreach Child in Element.GetChildElements() do begin
            if IsXslt(Child.AsXmlElement(), 'when') then begin
                Whens += 1;
                if Whens > MaxWhens() then
                    Refuse(StrSubstNo(WhensTxt, CurrentLabel, MaxWhens()));
            end;
            WalkElement(Child.AsXmlElement(), Level + 1, ChildClass);
        end;
    end;

    // Returns the class of what is inside the element: only xsl:for-each changes it.
    local procedure AddInstruction(Element: XmlElement; Level: Integer; Class: Integer): Integer
    var
        Selection: Text;
        Terminate: Text;
    begin
        case Element.LocalName() of
            'template', 'attribute-set':
                if Level > 2 then
                    Refuse(StrSubstNo(ElementInTxt, Element.Name(), CurrentLabel));
            'value-of', 'copy-of', 'choose', 'when', 'otherwise', 'if', 'text', 'processing-instruction', 'comment', 'element', 'attribute', 'copy', 'sort', 'fallback':
                exit(Class);
            'number':
                Cost += 200;
            'variable', 'param', 'with-param':
                Variables += 1;
            'message':
                begin
                    // The text of a message that stops the run would be shown in the error, and it can hold content of the XML.
                    Terminate := AttributeValue(Element, 'terminate').Trim();
                    if not (Terminate in ['', 'no']) then
                        Refuse(StrSubstNo(MessageTxt, CurrentLabel));
                end;
            'call-template':
                AddEdges(NamedTemplates, 'name', LocalPart(AttributeValue(Element, 'name')), Class);
            'apply-templates':
                begin
                    Selection := AttributeValue(Element, 'select');
                    AddEdges(ModeTemplates, 'mode', LocalPart(AttributeValue(Element, 'mode')), Combine(Class, SelectionClass(Selection, HasAttribute(Element, 'select'))));
                end;
            'for-each':
                exit(Combine(Class, SelectionClass(AttributeValue(Element, 'select'), true)));
            else
                Refuse(StrSubstNo(ElementInTxt, Element.Name(), CurrentLabel));
        end;
        exit(Class);
    end;

    local procedure AddAttributeSets(Element: XmlElement; Class: Integer)
    var
        Attribute: XmlAttribute;
        Name: Text;
    begin
        foreach Attribute in Element.Attributes() do
            if (Attribute.LocalName() = 'use-attribute-sets') and ((Attribute.NamespaceUri() = XsltNamespaceTok) or (Element.NamespaceUri() = XsltNamespaceTok)) then
                foreach Name in SpaceSeparated(Attribute.Value()) do
                    AddEdges(AttributeSets, 'set', LocalPart(Name), Class);
    end;

    local procedure AddEdges(Index: Dictionary of [Text, List of [Integer]]; Kind: Text; Name: Text; Class: Integer)
    var
        Edges: Dictionary of [Integer, Integer];
        Targets: List of [Integer];
        Target: Integer;
        Calls: Integer;
    begin
        // Outside a template (CurrentNode 0) nothing can be started. An unknown name is refused by .NET when it loads the stylesheet.
        if CurrentNode = 0 then
            exit;
        if not Index.Get(Name, Targets) then
            exit;
        // Only calls for the same element are counted; for the others one edge is enough.
        if Class <> SameClass() then begin
            if SeenEdges.Contains(StrSubstNo(EdgeTok, Kind, Class, Name)) then
                exit;
            SeenEdges.Add(StrSubstNo(EdgeTok, Kind, Class, Name));
        end;
        case Class of
            SameClass():
                Edges := SameEdges.Get(CurrentNode);
            DownClass():
                Edges := DownEdges.Get(CurrentNode);
            else
                Edges := UpEdges.Get(CurrentNode);
        end;
        foreach Target in Targets do begin
            Calls := 0;
            if Edges.ContainsKey(Target) then
                Edges.Get(Target, Calls);
            Edges.Set(Target, Calls + 1);
        end;
    end;

    local procedure SelectionClass(Selection: Text; HasSelection: Boolean): Integer
    begin
        if not HasSelection then
            exit(DownClass());
        if IsDown(Selection) then
            exit(DownClass());
        exit(UpClass());
    end;

    local procedure Combine(Outer: Integer; Inner: Integer): Integer
    begin
        if (Outer = UpClass()) or (Inner = UpClass()) then
            exit(UpClass());
        if (Outer = DownClass()) or (Inner = DownClass()) then
            exit(DownClass());
        exit(SameClass());
    end;

    local procedure SameClass(): Integer
    begin
        exit(1);
    end;

    local procedure DownClass(): Integer
    begin
        exit(2);
    end;

    // Not certain to go down.
    local procedure UpClass(): Integer
    begin
        exit(3);
    end;

    // ---- Expressions ----

    local procedure CheckElementAttributes(Element: XmlElement)
    var
        Attribute: XmlAttribute;
        InXslt: Boolean;
        IsTemplateValue: Boolean;
        Value: Text;
        ForbidVariables: Boolean;
    begin
        InXslt := Element.NamespaceUri() = XsltNamespaceTok;
        foreach Attribute in Element.Attributes() do
            if not Attribute.IsNamespaceDeclaration() then begin
                Value := Attribute.Value();
                if (Attribute.LocalName() = 'extension-element-prefixes') and (InXslt or (Attribute.NamespaceUri() = XsltNamespaceTok)) then
                    Refuse(StrSubstNo(AttributeTxt, Attribute.Name(), ElementLabel(Element)));
                if (Attribute.LocalName() = 'version') and (Attribute.NamespaceUri() = XsltNamespaceTok) and (Value.Trim() <> '1.0') then
                    Refuse(VersionTxt);
                if Attribute.NamespaceUri() = MicrosoftNamespaceTok then
                    Refuse(StrSubstNo(AttributeTxt, Attribute.Name(), ElementLabel(Element)));
                if InXslt or Value.Contains('{') then begin
                    if StrLen(Value) > MaxExpressionLength() then
                        Refuse(StrSubstNo(ExpressionTxt, Attribute.Name(), PlaceLabel(Element), MaxExpressionLength()));
                    IsTemplateValue := not (InXslt and (Attribute.LocalName() in ['select', 'test', 'match', 'use', 'count', 'from', 'value']));
                    ForbidVariables := InXslt and ((Attribute.LocalName() = 'match') or (Element.LocalName() = 'key'));
                    ScanExpression(Value, IsTemplateValue, ForbidVariables, IsXslt(Element, 'key'));
                    if Occurrences(Value, '//') > MaxDescendantSteps() then
                        Refuse(StrSubstNo(DescendantTxt, Attribute.Name(), PlaceLabel(Element), MaxDescendantSteps()));
                    Cost += ExpressionCost(Value);
                    if not InXslt then
                        Cost += 40;
                end;
            end;
    end;

    // Estimated stack in bytes, fitted to measurements (docs/transform-555-xslt.md). Comparisons and steps along an axis cost more the more there are.
    local procedure ExpressionCost(Value: Text): Integer
    var
        Compares: Integer;
        AxisSteps: Integer;
    begin
        Compares := CountOf(Value, '=<>');
        AxisSteps := Occurrences(Value, '::') + Occurrences(Value, '..') + Occurrences(Value, '//');
        exit(8 * StrLen(Value) + 3 * Compares * Compares + 30 * AxisSteps * AxisSteps + 48 * CountOf(Value, '|,+[*/'));
    end;

    // Finds the variables and functions of an expression, outside texts in quotes. In an attribute value template only the parts in {} count.
    local procedure ScanExpression(Value: Text; IsTemplateValue: Boolean; ForbidVariables: Boolean; InKey: Boolean)
    var
        Position: Integer;
        InExpression: Boolean;
        LastName: Text;
        Mark: Text[1];
    begin
        InExpression := not IsTemplateValue;
        Position := 1;
        while Position <= StrLen(Value) do begin
            Mark := CopyStr(Value, Position, 1);
            if not InExpression then begin
                if Mark = '{' then
                    if CopyStr(Value, Position + 1, 1) = '{' then
                        Position += 1
                    else
                        InExpression := true;
                LastName := '';
                Position += 1;
            end else
                case true of
                    Mark in ['''', '"']:
                        begin
                            Position := Value.IndexOf(Mark, Position + 1) + 1;
                            if Position = 1 then
                                exit;
                            LastName := '';
                        end;
                    Mark = '$':
                        begin
                            Position += 1;
                            while IsSpace(CopyStr(Value, Position, 1)) do
                                Position += 1;
                            if ForbidVariables then
                                Refuse(StrSubstNo(VariableInMatchTxt, CurrentLabel));
                            AddEdges(GlobalVariables, 'variable', LocalPart(ReadName(Value, Position)), UpClass());
                            LastName := '';
                        end;
                    Mark = '(':
                        begin
                            CheckFunction(LastName, InKey);
                            LastName := '';
                            Position += 1;
                        end;
                    IsSpace(Mark):
                        Position += 1;
                    IsTemplateValue and (Mark = '}'):
                        begin
                            InExpression := false;
                            Position += 1;
                        end;
                    IsNameStart(Mark):
                        LastName := ReadName(Value, Position);
                    else begin
                        LastName := '';
                        Position += 1;
                    end;
                end;
        end;
    end;

    local procedure CheckFunction(Name: Text; InKey: Boolean)
    begin
        if Name.Contains('::') then
            Name := CopyStr(Name, Name.LastIndexOf('::') + 2);
        if Name.Contains(':') or (Name = 'document') or (InKey and (Name = 'key')) then
            Refuse(StrSubstNo(FunctionTxt, Name, CurrentLabel));
    end;

    local procedure ReadName(Value: Text; var Position: Integer): Text
    var
        Start: Integer;
    begin
        Start := Position;
        while (Position <= StrLen(Value)) and IsNamePart(CopyStr(Value, Position, 1)) do
            Position += 1;
        exit(CopyStr(Value, Start, Position - Start));
    end;

    local procedure IsNamePart(Mark: Text): Boolean
    begin
        exit((Mark <> '') and not IsSpace(Mark) and (StrPos('()[]{}@,|=<>!+*/$"''', Mark) = 0));
    end;

    local procedure IsNameStart(Mark: Text): Boolean
    begin
        exit(IsNamePart(Mark) and (StrPos('0123456789.-', Mark) = 0));
    end;

    // White space is dropped, except between two names, where it separates an operator such as or.
    local procedure RemovePredicates(Selection: Text; var Plain: Text): Boolean
    var
        Result: TextBuilder;
        Position: Integer;
        Depth: Integer;
        Mark: Text[1];
        Previous: Text[1];
        Spaced: Boolean;
    begin
        Depth := 0;
        Position := 1;
        while Position <= StrLen(Selection) do begin
            Mark := CopyStr(Selection, Position, 1);
            case true of
                Mark in ['''', '"']:
                    begin
                        // A text outside a predicate is not a step.
                        if Depth = 0 then
                            exit(false);
                        Position := Selection.IndexOf(Mark, Position + 1);
                        if Position = 0 then
                            exit(false);
                    end;
                Mark = '[':
                    Depth += 1;
                Mark = ']':
                    begin
                        Depth -= 1;
                        if Depth < 0 then
                            exit(false);
                        Previous := ']';
                    end;
                Depth > 0:
                    ;
                IsSpace(Mark):
                    Spaced := true;
                else begin
                    if Spaced and IsNamePart(Mark) and IsNamePart(Previous) then
                        Result.Append(' ');
                    // A name straight after a predicate is not a path.
                    if (Previous = ']') and not (Mark in ['/', '|']) then
                        exit(false);
                    Spaced := false;
                    Previous := Mark;
                    Result.Append(Mark);
                end;
            end;
            Position += 1;
        end;
        Plain := Result.ToText();
        exit(Depth = 0);
    end;

    // ---- Circles ----

    // Tarjan: nodes that can reach each other get the same component. A component is numbered after everything it can reach.
    local procedure FindComponents()
    var
        Node: Integer;
    begin
        for Node := 1 to NodeLabels.Count() do begin
            VisitNumbers.Add(0);
            LowNumbers.Add(0);
            Components.Add(0);
        end;
        for Node := 1 to NodeLabels.Count() do
            if VisitNumbers.Get(Node) = 0 then
                Visit(Node);
    end;

    local procedure Visit(Node: Integer)
    var
        Member: Integer;
    begin
        VisitCount += 1;
        VisitNumbers.Set(Node, VisitCount);
        LowNumbers.Set(Node, VisitCount);
        Pending.Add(Node);
        VisitTargets(Node, SameEdges.Get(Node));
        VisitTargets(Node, DownEdges.Get(Node));
        VisitTargets(Node, UpEdges.Get(Node));
        if LowNumbers.Get(Node) <> VisitNumbers.Get(Node) then
            exit;
        ComponentCount += 1;
        repeat
            Member := Pending.Get(Pending.Count());
            Pending.RemoveAt(Pending.Count());
            Components.Set(Member, ComponentCount);
        until Member = Node;
    end;

    local procedure VisitTargets(Node: Integer; Targets: Dictionary of [Integer, Integer])
    var
        Target: Integer;
    begin
        foreach Target in Targets.Keys() do
            if VisitNumbers.Get(Target) = 0 then begin
                Visit(Target);
                if LowNumbers.Get(Target) < LowNumbers.Get(Node) then
                    LowNumbers.Set(Node, LowNumbers.Get(Target));
            end else
                if (Components.Get(Target) = 0) and (VisitNumbers.Get(Target) < LowNumbers.Get(Node)) then
                    LowNumbers.Set(Node, VisitNumbers.Get(Target));
    end;

    local procedure CheckCircles()
    var
        Node: Integer;
        Target: Integer;
    begin
        for Node := 1 to NodeLabels.Count() do
            foreach Target in UpEdges.Get(Node).Keys() do
                if Components.Get(Target) = Components.Get(Node) then
                    Refuse(StrSubstNo(CircleTxt, NodeLabels.Get(Node)));
    end;

    // ---- Chains of templates that stay on the same element ----

    local procedure CheckChains()
    var
        Node: Integer;
    begin
        for Node := 1 to NodeLabels.Count() do begin
            ChainLengths.Add(0);
            CallCounts.Add(0);
        end;
        for Node := 1 to NodeLabels.Count() do
            MeasureChain(Node, Node, 1);
    end;

    // -1 marks a node that is being measured: reaching it again is a circle that never goes down.
    local procedure MeasureChain(Node: Integer; First: Integer; Position: Integer)
    var
        Same: Dictionary of [Integer, Integer];
        Up: Dictionary of [Integer, Integer];
        Target: Integer;
        Longest: Integer;
        Calls: Decimal;
        MostCalls: Decimal;
    begin
        if ChainLengths.Get(Node) > 0 then
            exit;
        if ChainLengths.Get(Node) < 0 then
            Refuse(StrSubstNo(CircleTxt, NodeLabels.Get(Node)));
        // Refused on the way down, so that a long chain cannot use up the stack of the check itself.
        if Position > MaxChain() then
            Refuse(StrSubstNo(ChainTxt, NodeLabels.Get(First), MaxChain()));
        ChainLengths.Set(Node, -1);
        Longest := 0;
        MostCalls := 0;
        Calls := 1;
        Same := SameEdges.Get(Node);
        foreach Target in Same.Keys() do begin
            MeasureChain(Target, First, Position + 1);
            if ChainLengths.Get(Target) > Longest then
                Longest := ChainLengths.Get(Target);
            Calls += Same.Get(Target) * CallCounts.Get(Target);
        end;
        Up := UpEdges.Get(Node);
        foreach Target in Up.Keys() do begin
            MeasureChain(Target, First, Position + 1);
            if ChainLengths.Get(Target) > Longest then
                Longest := ChainLengths.Get(Target);
            if CallCounts.Get(Target) > MostCalls then
                MostCalls := CallCounts.Get(Target);
        end;
        Calls += MostCalls;
        if Longest + 1 > MaxChain() then
            Refuse(StrSubstNo(ChainTxt, NodeLabels.Get(Node), MaxChain()));
        if Calls > MaxCalls() then
            Refuse(StrSubstNo(CallsTxt, NodeLabels.Get(Node), MaxCalls()));
        ChainLengths.Set(Node, Longest + 1);
        CallCounts.Set(Node, Calls);
    end;

    // ---- Stack ----

    // Inside a component every level of the XML can add its most expensive chain; components follow each other.
    local procedure CheckStack(Levels: Integer)
    var
        LevelCosts: List of [Integer];
        SingleCosts: List of [Integer];
        PathCosts: List of [Integer];
        Heaviest: Integer;
        Node: Integer;
        Component: Integer;
        Target: Integer;
        Next: List of [Integer];
        Members: List of [List of [Integer]];
        Empty: List of [Integer];
        Total: Decimal;
    begin
        for Node := 1 to NodeLabels.Count() do
            ChainCosts.Add(0);
        for Component := 1 to ComponentCount do begin
            LevelCosts.Add(0);
            SingleCosts.Add(0);
            Clear(Empty);
            Members.Add(Empty);
        end;
        for Node := 1 to NodeLabels.Count() do begin
            Component := Components.Get(Node);
            Members.Get(Component).Add(Node);
            if FixedLevels.Get(Node) or not InCircle(Node) then
                SingleCosts.Set(Component, SingleCosts.Get(Component) + NodeCosts.Get(Node))
            else
                if ChainCost(Node) > LevelCosts.Get(Component) then
                    LevelCosts.Set(Component, ChainCost(Node));
        end;
        for Component := 1 to ComponentCount do begin
            Heaviest := 0;
            foreach Node in Members.Get(Component) do begin
                Clear(Next);
                Next.AddRange(SameEdges.Get(Node).Keys());
                Next.AddRange(DownEdges.Get(Node).Keys());
                Next.AddRange(UpEdges.Get(Node).Keys());
                foreach Target in Next do
                    if Components.Get(Target) <> Component then
                        if PathCosts.Get(Components.Get(Target)) > Heaviest then
                            Heaviest := PathCosts.Get(Components.Get(Target));
            end;
            Total := SingleCosts.Get(Component) + Levels * LevelCosts.Get(Component) + Heaviest;
            if Total > MaxStack() then
                Refuse(StrSubstNo(StackTxt, HeaviestLabel(Members.Get(Component)), Levels - 2));
            PathCosts.Add(Total);
        end;
    end;

    local procedure InCircle(Node: Integer): Boolean
    var
        Target: Integer;
    begin
        foreach Target in SameEdges.Get(Node).Keys() do
            if Components.Get(Target) = Components.Get(Node) then
                exit(true);
        foreach Target in DownEdges.Get(Node).Keys() do
            if Components.Get(Target) = Components.Get(Node) then
                exit(true);
    end;

    // The chain has no circle here: CheckChains has refused those.
    local procedure ChainCost(Node: Integer) Result: Integer
    var
        Target: Integer;
        Longest: Integer;
    begin
        Result := ChainCosts.Get(Node);
        if Result > 0 then
            exit;
        Longest := 0;
        foreach Target in SameEdges.Get(Node).Keys() do
            if Components.Get(Target) = Components.Get(Node) then
                if ChainCost(Target) > Longest then
                    Longest := ChainCost(Target);
        Result := NodeCosts.Get(Node) + Longest;
        ChainCosts.Set(Node, Result);
    end;

    local procedure HeaviestLabel(Members: List of [Integer]) Result: Text
    var
        Node: Integer;
        Most: Integer;
    begin
        Most := 0;
        foreach Node in Members do
            if NodeCosts.Get(Node) > Most then begin
                Most := NodeCosts.Get(Node);
                Result := NodeLabels.Get(Node);
            end;
    end;

    // ---- Helpers ----

    local procedure TemplateLabel(Element: XmlElement): Text
    var
        Value: Text;
    begin
        Value := AttributeValue(Element, 'name');
        if Value <> '' then
            exit(StrSubstNo(NamedElementTok, Element.Name(), 'name', Shorten(Value)));
        Value := AttributeValue(Element, 'mode');
        if Value <> '' then
            exit(StrSubstNo(ModeElementTok, Element.Name(), 'match', Shorten(AttributeValue(Element, 'match')), 'mode', Shorten(Value)));
        exit(StrSubstNo(NamedElementTok, Element.Name(), 'match', Shorten(AttributeValue(Element, 'match'))));
    end;

    local procedure ElementLabel(Element: XmlElement): Text
    begin
        if IsXslt(Element, 'template') then
            exit(TemplateLabel(Element));
        if (Element.NamespaceUri() = XsltNamespaceTok) and HasAttribute(Element, 'name') then
            exit(StrSubstNo(NamedElementTok, Element.Name(), 'name', Shorten(AttributeValue(Element, 'name'))));
        exit(Element.Name());
    end;

    local procedure PlaceLabel(Element: XmlElement): Text
    begin
        if CurrentLabel = '' then
            exit(ElementLabel(Element));
        exit(CurrentLabel);
    end;

    local procedure Shorten(Value: Text): Text
    begin
        if StrLen(Value) <= 60 then
            exit(Value);
        exit(CopyStr(Value, 1, 57) + '...');
    end;

    local procedure IsXslt(Element: XmlElement; Name: Text): Boolean
    begin
        exit((Element.LocalName() = Name) and (Element.NamespaceUri() = XsltNamespaceTok));
    end;

    local procedure HasAttribute(Element: XmlElement; Name: Text): Boolean
    var
        Attribute: XmlAttribute;
    begin
        exit(Element.Attributes().Get(Name, Attribute));
    end;

    local procedure AttributeValue(Element: XmlElement; Name: Text): Text
    var
        Attribute: XmlAttribute;
    begin
        if Element.Attributes().Get(Name, Attribute) then
            exit(Attribute.Value());
    end;

    local procedure LocalPart(Name: Text): Text
    begin
        Name := Name.Trim();
        exit(CopyStr(Name, Name.LastIndexOf(':') + 1));
    end;

    local procedure SpaceSeparated(Value: Text) Names: List of [Text]
    var
        Name: Text;
    begin
        foreach Name in ConvertStr(Value, SpaceCharacters(), '    ').Split(' ') do
            if Name <> '' then
                Names.Add(Name);
    end;

    local procedure CountOf(Value: Text; Characters: Text): Integer
    begin
        exit(StrLen(Value) - StrLen(DelChr(Value, '=', Characters)));
    end;

    local procedure Occurrences(Value: Text; Part: Text): Integer
    begin
        exit((StrLen(Value) - StrLen(Value.Replace(Part, ''))) div StrLen(Part));
    end;

    local procedure IsSpace(Mark: Text): Boolean
    begin
        exit((Mark <> '') and (StrPos(SpaceCharacters(), Mark) > 0));
    end;

    local procedure SpaceCharacters() Result: Text[4]
    begin
        Result := '    ';
        Result[2] := 9;
        Result[3] := 10;
        Result[4] := 13;
    end;

    local procedure Refuse(Reason: Text)
    begin
        Error(ErrorInfo.Create(Reason));
    end;

    var
        NamedTemplates: Dictionary of [Text, List of [Integer]];
        ModeTemplates: Dictionary of [Text, List of [Integer]];
        AttributeSets: Dictionary of [Text, List of [Integer]];
        GlobalVariables: Dictionary of [Text, List of [Integer]];
        SameEdges: List of [Dictionary of [Integer, Integer]];
        UpEdges: List of [Dictionary of [Integer, Integer]];
        DownEdges: List of [Dictionary of [Integer, Integer]];
        NodeLabels: List of [Text];
        FixedLevels: List of [Boolean];
        NodeCosts: List of [Integer];
        VisitNumbers: List of [Integer];
        LowNumbers: List of [Integer];
        Components: List of [Integer];
        Pending: List of [Integer];
        SeenEdges: List of [Text];
        ChainLengths: List of [Integer];
        ChainCosts: List of [Integer];
        CallCounts: List of [Decimal];
        CurrentLabel: Text;
        CurrentNode: Integer;
        WalkedNodes: Integer;
        TemplateCount: Integer;
        VisitCount: Integer;
        ComponentCount: Integer;
        Cost: Integer;
        Variables: Integer;
        XsltNamespaceTok: Label 'http://www.w3.org/1999/XSL/Transform', Locked = true;
        MicrosoftNamespaceTok: Label 'urn:schemas-microsoft-com:xslt', Locked = true;
        EdgeTok: Label '%1|%2|%3', Locked = true;
        NamedElementTok: Label '%1 %2="%3"', Locked = true;
        ModeElementTok: Label '%1 %2="%3" %4="%5"', Locked = true;
        DownPatternTok: Label '^(?:@|child::|attribute::)?(?:\*|[^\s\d.\-:*()$/|@=<>!+,"''][^\s:*()$/|@=<>!+,"'']*(?::(?:\*|[^\s\d.\-:*()$/|@=<>!+,"''][^\s:*()$/|@=<>!+,"'']*))?|(?:node|text|comment|processing-instruction)\(\))(?:[/|](?:@|child::|attribute::)?(?:\*|[^\s\d.\-:*()$/|@=<>!+,"''][^\s:*()$/|@=<>!+,"'']*(?::(?:\*|[^\s\d.\-:*()$/|@=<>!+,"''][^\s:*()$/|@=<>!+,"'']*))?|(?:node|text|comment|processing-instruction)\(\)))*$', Locked = true;
        RootTxt: Label 'the outer element of the stylesheet must be xsl:stylesheet or xsl:transform.', Comment = 'is-IS=ysta eining XSLT-skjalsins verður að vera xsl:stylesheet eða xsl:transform.';
        VersionTxt: Label 'the version of the stylesheet must be 1.0. Only XSLT 1.0 is supported.', Comment = 'is-IS=útgáfa XSLT-skjalsins verður að vera 1.0. Aðeins XSLT 1.0 er stutt.';
        ElementTxt: Label 'the stylesheet has the element %1, which is not allowed.', Comment = '%1 = element name, is-IS=XSLT-skjalið hefur eininguna %1, sem er ekki leyfð.';
        ElementInTxt: Label 'the element %1 in %2 is not allowed.', Comment = '%1 = element name, %2 = template, is-IS=einingin %1 í %2 er ekki leyfð.';
        AttributeTxt: Label 'the attribute %1 on %2 is not allowed.', Comment = '%1 = attribute name, %2 = element, is-IS=eigindið %1 á %2 er ekki leyft.';
        FunctionTxt: Label 'the function %1 in %2 is not allowed.', Comment = '%1 = function name, %2 = template, is-IS=fallið %1 í %2 er ekki leyft.';
        EncodingTxt: Label 'xsl:output has the encoding %1. Only UTF-8 is supported.', Comment = '%1 = encoding, is-IS=xsl:output hefur stafakóðunina %1. Aðeins UTF-8 er studd.';
        MessageTxt: Label 'xsl:message in %1 stops the run (terminate), which is not allowed.', Comment = '%1 = template, is-IS=xsl:message í %1 stöðvar keyrsluna (terminate), sem er ekki leyft.';
        VariableInMatchTxt: Label 'a variable is used in the match of %1, which XSLT 1.0 does not allow.', Comment = '%1 = template or element, is-IS=breyta er notuð í match á %1, sem XSLT 1.0 leyfir ekki.';
        CircleTxt: Label 'the stylesheet may run without end: %1 can start itself again without going down to a child element.', Comment = '%1 = template, is-IS=XSLT-skjalið gæti keyrt endalaust: %1 getur ræst sjálft sig aftur án þess að fara niður í undireiningu.';
        ChainTxt: Label '%1 starts a chain of more than %2 templates for the same element.', Comment = '%1 = template, %2 = largest number, is-IS=%1 ræsir keðju með fleiri en %2 sniðmátum fyrir sömu eininguna.';
        CallsTxt: Label '%1 can start more than %2 templates for the same element.', Comment = '%1 = template, %2 = largest number, is-IS=%1 getur ræst fleiri en %2 sniðmát fyrir sömu eininguna.';
        StackTxt: Label 'the templates are too large to run for XML with %2 nested levels. The largest is %1: make it smaller, or split the work over more mappings.', Comment = '%1 = template, %2 = number of levels, is-IS=sniðmátin eru of stór fyrir keyrslu á XML með %2 hreiðruðum stigum. Það stærsta er %1: minnkaðu það eða skiptu verkinu á fleiri varpanir.';
        ExpressionTxt: Label 'the attribute %1 in %2 is longer than %3 characters.', Comment = '%1 = attribute name, %2 = template, %3 = largest number, is-IS=eigindið %1 í %2 er lengra en %3 stafir.';
        DescendantTxt: Label 'the attribute %1 in %2 has // more than %3 times.', Comment = '%1 = attribute name, %2 = template, %3 = largest number, is-IS=eigindið %1 í %2 hefur // oftar en %3 sinnum.';
        WhensTxt: Label '%1 has an xsl:choose with more than %2 xsl:when.', Comment = '%1 = template, %2 = largest number, is-IS=%1 hefur xsl:choose með fleiri en %2 xsl:when.';
        TemplatesTxt: Label 'the stylesheet has more than %1 templates; every part of a match with | between counts. The first one over the limit is %2.', Comment = '%1 = largest number, %2 = template, is-IS=XSLT-skjalið hefur fleiri en %1 sniðmát; hver hluti af match með | á milli er talinn. Það fyrsta yfir mörkunum er %2.';
        GlobalsTxt: Label 'the stylesheet has more than %1 global variables, parameters and attribute sets. The first one over the limit is %2.', Comment = '%1 = largest number, %2 = element, is-IS=XSLT-skjalið hefur fleiri en %1 altækar breytur, færibreytur og eigindasöfn. Það fyrsta yfir mörkunum er %2.';
        NestingTxt: Label 'the elements in %1 are nested deeper than %2 levels.', Comment = '%1 = template, %2 = largest number, is-IS=einingarnar í %1 eru hreiðraðar dýpra en %2 stig.';
        VariablesTxt: Label '%1 has more than %2 variables, parameters and passed parameters (xsl:with-param).', Comment = '%1 = template, %2 = largest number, is-IS=%1 hefur fleiri en %2 breytur, færibreytur og sendar færibreytur (xsl:with-param).';
}
