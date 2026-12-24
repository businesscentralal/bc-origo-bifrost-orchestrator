namespace Origo.Bifrost.Orchestrator;

using Microsoft.Sales.History;
using Origo.Bifrost;

/// <summary>The playbook event Sales Credit Memo Posted.</summary>
codeunit 10035514 "PB Evt Sales CrMemo ori" implements "Bifrost Event ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    procedure GetMainTableId(SetupCode: Code[20]): Integer
    begin
        exit(Database::"Sales Cr.Memo Header");
    end;

    procedure IsSyncAllowed(SetupCode: Code[20]): Boolean
    begin
        exit(false);
    end;

    procedure GetValueDefinitions(SetupCode: Code[20]; var Definitions: JsonArray)
    var
        EventValues: Codeunit "Playbook Event Values ori";
    begin
        EventValues.AddDefinitions(Enum::"Bifrost Event Type ori"::SalesCreditMemoPosted, Definitions);
    end;

    procedure BuildRequest(SetupCode: Code[20]; MainRecord: RecordRef; Values: JsonObject; var Data: JsonObject)
    var
        EventValues: Codeunit "Playbook Event Values ori";
    begin
        EventValues.CopyValues(Values, Data);
    end;

    procedure GetSample(SetupCode: Code[20]; var MainRecord: RecordRef; var Values: JsonObject): Boolean
    var
        EventValues: Codeunit "Playbook Event Values ori";
    begin
        exit(EventValues.GetSample(Enum::"Bifrost Event Type ori"::SalesCreditMemoPosted, MainRecord, Values));
    end;
}
