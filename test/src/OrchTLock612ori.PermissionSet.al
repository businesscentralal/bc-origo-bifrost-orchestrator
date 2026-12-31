namespace Origo.Bifrost.Orchestrator.Test;

/// <summary>#612: lets the restricted lock test write the marker target fixture through Data.Records.Set.</summary>
permissionset 96428 "Orch T Lock612 ori"
{
    Assignable = true;
    Permissions = table "Copy Marker Target ori" = X,
        tabledata "Copy Marker Target ori" = RIMD;
}
