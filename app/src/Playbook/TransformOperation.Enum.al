namespace Origo.Bifrost.Orchestrator;

/// <summary>Operations supported by a local JSON field mapping.</summary>
enum 10035624 "Transform Operation ori"
{
    /// <summary>Preserves the source JSON token and its type.</summary>
    value(0; Copy)
    {
        Caption = 'Copy', Comment = 'is-IS=Afrita';
    }
    /// <summary>Uses Argument 1 as a literal text value.</summary>
    value(1; Constant)
    {
        Caption = 'Constant', Comment = 'is-IS=Fasti';
    }
    /// <summary>Changes the sign of an invariant numeric value.</summary>
    value(2; Negate)
    {
        Caption = 'Negate', Comment = 'is-IS=Skipta um formerki';
    }
    /// <summary>Replaces literal text, preserving case sensitivity.</summary>
    value(3; "Replace Text")
    {
        Caption = 'Replace Text', Comment = 'is-IS=Skipta út texta';
    }
    /// <summary>Parses JSON text (for example a language model reply) into a JSON object or array.</summary>
    value(4; "Parse JSON")
    {
        Caption = 'Parse JSON', Comment = 'is-IS=Þátta JSON';
    }
    /// <summary>Adds the second value to the source number.</summary>
    value(5; Add)
    {
        Caption = 'Add', Comment = 'is-IS=Leggja við';
    }
    /// <summary>Subtracts the second value from the source number.</summary>
    value(6; Subtract)
    {
        Caption = 'Subtract', Comment = 'is-IS=Draga frá';
    }
    /// <summary>Multiplies the source number by the second value.</summary>
    value(7; Multiply)
    {
        Caption = 'Multiply', Comment = 'is-IS=Margfalda';
    }
    /// <summary>Rounds the source number as the Round function does.</summary>
    value(8; Round)
    {
        Caption = 'Round', Comment = 'is-IS=Námunda';
    }
    /// <summary>Adds up one property of every element in a list.</summary>
    value(9; Sum)
    {
        Caption = 'Sum', Comment = 'is-IS=Summa';
    }
    /// <summary>Counts the elements in a list.</summary>
    value(10; Count)
    {
        Caption = 'Count', Comment = 'is-IS=Telja';
    }
    /// <summary>Uses a fallback when the source is missing, null or empty.</summary>
    value(11; Default)
    {
        Caption = 'Default', Comment = 'is-IS=Sjálfgefið gildi';
    }
    /// <summary>Joins two or three lists in the order given.</summary>
    value(12; "Join Lists")
    {
        Caption = 'Join Lists', Comment = 'is-IS=Sameina lista';
    }
    /// <summary>Writes a number as text with a .NET format string and a .NET culture name.</summary>
    value(13; "Format Number")
    {
        Caption = 'Format Number', Comment = 'is-IS=Sníða tölu';
    }
    /// <summary>Writes a date, or a date with time in UTC, as text with a .NET format string and a .NET culture name.</summary>
    value(14; "Format Date")
    {
        Caption = 'Format Date', Comment = 'is-IS=Sníða dagsetningu';
    }
    /// <summary>Finds the entry of a list that matches a value and returns one of its properties.</summary>
    value(15; Lookup)
    {
        Caption = 'Lookup', Comment = 'is-IS=Fletta upp';
    }
    /// <summary>Turns the distinct values of one list property into a Business Central filter.</summary>
    value(16; "Filter Text")
    {
        Caption = 'Filter Text', Comment = 'is-IS=Afmörkunartexti';
    }
    /// <summary>Reads XML text into a JSON object that keeps the outer element.</summary>
    value(17; "Parse XML")
    {
        Caption = 'Parse XML', Comment = 'is-IS=Þátta XML';
    }
    /// <summary>Writes a JSON object as XML text with the given outer element.</summary>
    value(18; "Write XML")
    {
        Caption = 'Write XML', Comment = 'is-IS=Rita XML';
    }
}
