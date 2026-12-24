namespace Origo.Bifrost.Orchestrator;

using System.Threading;
using System.Utilities;

/// <summary>Optional. The rights Business Central needs to queue a background job; without them an event starts nothing.</summary>
permissionset 10035500 "BIFROST EventUse ori"
{
    Caption = 'Bifrost Event Causer', Comment = 'is-IS=Bifröst atburðavaldur';
    Assignable = true;

    Permissions =
        tabledata "Job Queue Entry" = rimd,
        tabledata "Job Queue Log Entry" = rimd,
        tabledata "Error Message" = RIMD,
        tabledata "Error Message Register" = RIMD;
}
