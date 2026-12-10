namespace Origo.Bifrost.Orchestrator.Test;

/// <summary>#283 exact permission fixture; grants only the specified scratch data rights.</summary>
permissionset 96405 "Copy Marker Wr ori"
{
    Assignable = true;
    Permissions = tabledata "Copy Marker Target ori" = IMD;
}
