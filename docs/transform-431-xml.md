# Transform operations Parse XML and Write XML

Issue #431. The user guide, with a complete example, is the chapter "Read and write XML" in `Help.Orchestrator.Get`. This page explains why the code around the conversion exists. Codeunit 10035499 `Playbook XML ori` holds all of it.

Microsoft's `JSON Management` (codeunit 5459) converts in both directions. Called alone it changes or invents content, so the codeunit cleans what goes in and checks what comes out.

| Input | Risk without a guard | Guard |
|---|---|---|
| comment in the XML | copied into the JSON unescaped, so it can add properties | comments and processing instructions are removed |
| name such as `_x0040_id` | decoded to `@id` | the underscore is encoded once more |
| prefix, namespace declaration | the prefix is looked up again by namespace, and `json:Array` acts as an instruction | the colon is encoded, so JSON Management sees no namespaces |
| value of only white space | dropped | a marker character in front, removed again |
| date and time text on Write | rewritten in another time zone or format | a marker character in front of values that start with a digit or `/` |
| `!DOCTYPE`, `?xml`, `#text`, `$type`, `@id` as a property on Write | written as markup or as something else | refused |
| undeclared prefix on Write | dropped | refused |
| two attributes of one namespace with different prefixes on Write | the first is lost | refused |

A DTD is refused before any XML reader sees the text. Depth is limited to 60 because Microsoft's JSON reader stops at 64; elements and lists both count.

Measured on a local BC 29 tenant with 55,927 invoice lines in 9,999,890 characters: Parse XML 4.5 seconds, Write XML 3.0 seconds. The limit of 10,000,000 characters therefore stays.
