namespace Origo.Bifrost.Orchestrator.Test;

using System.TestLibraries.Email;

/// <summary>The two tables of Microsoft's mock e-mail connector, for tests that send under lowered permissions (#536).</summary>
permissionset 96431 "Orch Mock Email ori"
{
    Assignable = true;
    Permissions = table "Test Email Account" = X,
        tabledata "Test Email Account" = RIMD,
        table "Test Email Connector Setup" = X,
        tabledata "Test Email Connector Setup" = RIMD;
}
