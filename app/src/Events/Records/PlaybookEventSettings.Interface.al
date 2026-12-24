namespace Origo.Bifrost.Orchestrator;

/// <summary>An event setup codeunit can have this interface in addition, to check its own settings when a line is turned on.</summary>
interface "Playbook Event Settings ori"
{
    Access = Internal;

    /// <summary>Errors when the settings of the line are not complete or not allowed.</summary>
    procedure CheckSettings(Line: Record "Playbook Event ori");
}
