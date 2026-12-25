namespace Origo.Bifrost.Orchestrator.Test;

using System.IO;

/// <summary>#410 exact permission fixture; grants only the Data Exchange read and the target write that a router run needs.</summary>
permissionset 96408 "Copy Route Run ori"
{
    Assignable = true;
    Permissions =
        tabledata "Copy Exch Target ori" = RIMD,
        tabledata "Data Exch." = R,
        tabledata "Data Exch. Def" = R,
        tabledata "Data Exch. Line Def" = R,
        tabledata "Data Exch. Column Def" = R,
        tabledata "Data Exch. Field" = R;
}
