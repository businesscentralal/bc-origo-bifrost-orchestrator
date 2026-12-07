namespace Origo.Bifrost.Orchestrator.Test;

/// <summary>Grants only one side of the copy authoring fixture's table permissions for R1 tests.</summary>
permissionset 96474 "Copy Source Read ori"
{
    Assignable = true;
    Permissions = table "Test Copy Author Source ori" = X,
        table "Test Copy Author Target ori" = X,
        tabledata "Test Copy Author Source ori" = R,
        tabledata "Test Copy Author Target ori" = R;
}
