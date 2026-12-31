namespace Origo.Bifrost.Orchestrator;

/// <summary>Ordered field mappings belonging to a Transform step; contains definitions, never business data.</summary>
table 10035625 "Playbook Transform ori"
{
    Access = Internal;
    Caption = 'Playbook Transform', Comment = 'is-IS=Umbreyting keðju';
    DataClassification = CustomerContent;
    fields
    {
        field(1; "Playbook Code"; Code[20])
        {
            Caption = 'Playbook Code', Comment = 'is-IS=Keðjukóði';
            ToolTip = 'Specifies the playbook that owns this mapping.', Comment = 'is-IS=Tilgreinir keðjuna sem á þessa vörpun.';
            TableRelation = "Playbook ori".Code;
            ValidateTableRelation = false;
        }
        field(2; "Step No."; Integer)
        {
            Caption = 'Step No.', Comment = 'is-IS=Skrefnúmer';
            ToolTip = 'Specifies the Transform step.', Comment = 'is-IS=Tilgreinir umbreytingarskrefið.';
            TableRelation = "Playbook Step ori"."Step No." where("Playbook Code" = field("Playbook Code"));
            ValidateTableRelation = false;

        }
        field(3; "Line No."; Integer)
        {
            Caption = 'Line No.', Comment = 'is-IS=Línunúmer';
            ToolTip = 'Specifies the order of this mapping.', Comment = 'is-IS=Tilgreinir röð þessarar vörpunar.';
        }
        field(10; "Target Path"; Text[250])
        {
            Caption = 'Target Path', Comment = 'is-IS=Markslóð';
            ToolTip = 'Specifies the dot-separated path in the output row.', Comment = 'is-IS=Tilgreinir slóðina í úttaksfærslunni, með punktum á milli hluta.';
        }
        field(20; "Source Path"; Text[250])
        {
            Caption = 'Source Path', Comment = 'is-IS=Upprunaslóð';
            ToolTip = 'Specifies the path in the input row, an @workspace reference, or @_row.path for the target of an earlier mapping.', Comment = 'is-IS=Tilgreinir slóðina í inntaksfærslunni, @workspace-tilvísun eða @_row.slóð fyrir markslóð fyrri vörpunar.';
        }
        field(30; "Operation"; Enum "Transform Operation ori")
        {
            Caption = 'Operation', Comment = 'is-IS=Aðgerð';
            ToolTip = 'Specifies the operation applied to the source value. Format Number and Format Date write text with a .NET format string in Argument 1 and a .NET culture name in Argument 2. Transform XML uses an XSLT 1.0 stylesheet.', Comment = 'is-IS=Tilgreinir aðgerðina sem beitt er á upprunagildið. Sníða tölu og Sníða dagsetningu skrifa texta með .NET-sniðstreng í viðfangi 1 og .NET-menningarheiti í viðfangi 2. Umbreyta XML notar XSLT 1.0 skjal.';
        }
        field(40; "Argument 1"; Text[250])
        {
            Caption = 'Argument 1', Comment = 'is-IS=Viðfang 1';
            ToolTip = 'Specifies the constant, the text to replace, the second value, the precision, the property to add up or filter on, the fallback, the second list, the list to look in, the format, the paths that are always lists (Parse XML, separated by commas), the outer element (Write XML), the date formula (Calculate Date, such as -7D or CM+10D), the second date (Days Between), the start position (Substring) or the regular expression (Regex operations, Regex Extract All included, never an @ reference) or the @ path to the stylesheet (Transform XML, empty means the stylesheet of this row), depending on the operation. The format is a .NET format string, such as 0.00 or dd.MM.yyyy. It is not a Business Central format such as <Day,2>.<Month,2>.<Year4>.', Comment = 'is-IS=Tilgreinir fastann, textann sem skipta á út, seinna gildið, nákvæmnina, eigindið sem leggja á saman eða afmarka á, varagildið, seinni listann, listann sem fletta á upp í, sniðið, slóðirnar sem eru alltaf listar (Þátta XML, aðskildar með kommum), ystu eininguna (Rita XML), dagsetningarregluna (Reikna dagsetningu, til dæmis -7D eða CM+10D), seinni dagsetninguna (Dagar á milli), upphafsstöðuna (Hlutstrengur) eða reglulegu segðina (aðgerðir með reglulegri segð, þar með talin Sækja allt með reglulegri segð, aldrei @-tilvísun) eða @-slóðina á XSLT-skjalið (Umbreyta XML, autt merkir XSLT-skjal þessarar línu), eftir aðgerð. Sniðið er .NET-sniðstrengur, til dæmis 0.00 eða dd.MM.yyyy. Það er ekki Business Central-snið á borð við <Day,2>.<Month,2>.<Year4>.';
        }
        field(50; "Argument 2"; Text[250])
        {
            Caption = 'Argument 2', Comment = 'is-IS=Viðfang 2';
            ToolTip = 'Specifies the replacement text, the rounding direction of Round (=, > or <), the precision of Divide (such as 0.00001), a third list, the property that Lookup matches, the culture, RemovePrefixes (Parse XML), the length (Substring, empty means the rest of the text), the number or name of the group (Regex Extract, empty means the whole match) or the groups whose texts are joined, separated by commas (Regex Extract All, empty means the whole match), depending on the operation. The culture is a .NET culture name, such as is-IS, or an @ reference to a culture name or a language code. Empty means neutral text.', Comment = 'is-IS=Tilgreinir nýja textann, stefnu námundunar í Námunda (=, > eða <), nákvæmni deilingar (til dæmis 0.00001), þriðja listann, eigindið sem uppfletting ber saman, menningarheitið, RemovePrefixes (Þátta XML), lengdina (Hlutstrengur, autt merkir það sem eftir er af textanum), númer eða heiti hópsins (Sækja með reglulegri segð, autt merkir alla samsvörunina) eða hópana sem textarnir eru skeyttir saman úr, aðskilda með kommum (Sækja allt með reglulegri segð, autt merkir alla samsvörunina), eftir aðgerð. Menningarheitið er .NET-menningarheiti, til dæmis is-IS, eða @-tilvísun í menningarheiti eða tungumálakóða. Autt gefur hlutlausan texta.';
        }
        field(60; "Argument 3"; Text[250])
        {
            Caption = 'Argument 3', Comment = 'is-IS=Viðfang 3';
            ToolTip = 'Specifies the property that Lookup returns from the matching list entry, the rounding direction of Divide (=, > or <), or KeepDuplicates for Regex Extract All, which keeps every match instead of each value once. For Transform XML, this field must be empty. Other operations ignore it.', Comment = 'is-IS=Tilgreinir eigindið sem uppfletting skilar úr samsvarandi staki listans, stefnu námundunar við deilingu (=, > eða <) eða KeepDuplicates við Sækja allt með reglulegri segð, sem heldur öllum samsvörunum í stað þess að halda hverju gildi einu sinni. Við aðgerðina Umbreyta XML verður þessi reitur að vera auður. Aðrar aðgerðir nota hann ekki.';
        }
        field(70; Stylesheet; Blob)
        {
            Caption = 'Stylesheet', Comment = 'is-IS=XSLT-skjal';
            ToolTip = 'Specifies the XSLT 1.0 stylesheet that belongs to this row only. Transform XML uses it when Argument 1 is empty.', Comment = 'is-IS=Tilgreinir XSLT 1.0 skjalið sem tilheyrir aðeins þessari línu. Umbreyta XML notar það þegar viðfang 1 er autt.';
        }
        field(321; "Step Exists"; Boolean)
        {
            Caption = 'Step Exists', Comment = 'is-IS=Skref er til';
            FieldClass = FlowField;
            CalcFormula = exist("Playbook Step ori" where("Playbook Code" = field("Playbook Code"), "Step No." = field("Step No.")));
            Editable = false;
        }

    }
    keys
    {
        key(PK; "Playbook Code", "Step No.", "Line No.") { Clustered = true; }
    }

    /// <summary>The stylesheet of this row as text, or an empty text.</summary>
    /// <returns>The stylesheet.</returns>
    internal procedure GetStylesheet() Result: Text
    var
        InStr: InStream;
    begin
        CalcFields(Stylesheet);
        if not Stylesheet.HasValue() then
            exit;
        Stylesheet.CreateInStream(InStr, TextEncoding::UTF8);
        InStr.Read(Result);
    end;

    /// <summary>Stores the stylesheet of this row; the caller saves the record.</summary>
    /// <param name="StylesheetText">The stylesheet. An empty text removes it.</param>
    internal procedure SetStylesheet(StylesheetText: Text)
    var
        OutStr: OutStream;
    begin
        Clear(Stylesheet);
        if StylesheetText = '' then
            exit;
        Stylesheet.CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.WriteText(StylesheetText);
    end;
}
