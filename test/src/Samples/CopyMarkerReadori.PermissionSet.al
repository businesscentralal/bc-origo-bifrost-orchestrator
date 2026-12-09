namespace Origo.Bifrost.Orchestrator.Test;

/// <summary>#283 exact permission fixture; grants only the specified scratch data rights.</summary>
permissionset 96404 "Copy Marker Read ori"
{
    Assignable = true;
    Permissions = tabledata "Copy Marker Source ori" = R;
}
