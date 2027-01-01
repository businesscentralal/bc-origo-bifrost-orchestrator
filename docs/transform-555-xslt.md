# Transform: XML with an XSLT stylesheet (#555)

`Transform XML` converts XML with an XSLT 1.0 stylesheet. Codeunit 10035128 `Playbook XSLT ori` reads both
texts and calls .NET; codeunit 10035129 `XSLT Check ori` decides whether the stylesheet can be run.

## Why there is a check

A stylesheet that calls itself without end overflows the stack. .NET cannot catch that: the process stops, and in
Business Central that is the service for every user. The check runs before .NET sees the stylesheet, for all three
sources and in Verify. It accepts only what it can show to end.

- **Nodes** are templates, attribute sets, and global variables and parameters.
- **Edges** are `xsl:call-template`, `xsl:apply-templates`, `use-attribute-sets` and `$name`. An
  `xsl:apply-templates` goes to every template with the same mode. Match patterns and priorities are not
  evaluated, and names are compared without their namespace: there can be too many edges, never too few.
- **Class of an edge.** *Down* when the selection is empty or uses only the child and attribute axes, with
  predicates and unions. *Same* for `xsl:call-template` and attribute sets outside `xsl:for-each`. Everything else is
  *not down*. A surrounding `xsl:for-each` that is not down makes the edge not down.
- **Refused:** a circle with an edge that is not down, and a circle of *same* edges only.

An allowed circle goes down at least one level each time, and the XML has at most 60 levels.

## Limits

Measured with finite stylesheets in a separate .NET process (9 and 10) on a thread with a 256 KB stack, never on a Business
Central server. Each limit is at most half of the largest value that worked.

| Limit | Value | Worked with 256 KB |
|---|---|---|
| characters in one expression | 250 | 1,000 in 15 of 16 kinds of expression; the last one is `//`, see the next line |
| `//` in one expression | 8 | 31; 62 needed 384 KB, already when .NET loads the stylesheet |
| `xsl:when` in one `xsl:choose` | 100 | 400 |
| templates, counted per part of a match | 200 | 400; 800 overflowed |
| global variables, parameters and attribute sets together | 200 | 800 |
| nested elements in the stylesheet | 50 | 184 |
| chain of templates for the same element | 9 | 18 over 60 levels with parameters; 50 in the smallest templates |
| variables, parameters and passed parameters (`xsl:with-param`) in one template | 50 | 200 over 1 level |
| calls for the same element | 10,000 | time, not stack |
| estimated stack of the deepest run | 80 KB | see below |

The last limit is there because a template is on the stack once for each level of the XML. One template with 100
variables used 5 MB over 60 levels, with none of the other limits exceeded. The check therefore estimates the size of
each template from its expressions, elements and variables, and multiplies the most expensive chain in a circle by the
levels of the XML that is converted. A template whose match fits one level only, such as `/Order`, counts once.

Together: about 2,300 random stylesheets that the check accepts, many of them close to the estimate, ran on **half** the
stack (128 KB) without an overflow. Their expressions were random XPath or one of the 16 kinds. The same test with an
earlier estimate, which did not weigh steps along an axis and had no limit on `//`, gave 3 overflows in about 400.

If the weights or limits change, measure again, also together. Never try an endless or crashing stylesheet on a
Business Central server.

## Decisions

- **Direct use of `DotNet_XmlDocument` and `DotNet_XslCompiledTransform`.** The procedures of codeunit 6224 load both
  documents without white space, so `<xsl:text> </xsl:text>` disappears without an error.
- **The XML declaration is removed** before the text is written as UTF-8. Bytes that are not UTF-8 are refused.
- **Errors.** The reason from .NET is shown. In errors about the XML, everything between the first and the last
  quotation mark is left out, because it can be content.
- **Waiting runs.** The stylesheet is part of the playbook's fingerprint when it is not empty.
