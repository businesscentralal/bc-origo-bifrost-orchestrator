# Throwaway prototype source — #433

These are research fixtures, not AL projects in this repository. They were compiled and deployed only to w129-15, then uninstalled with data deletion and unpublished. Object IDs are local throwaway IDs; no product IDs are allocated. Copy the fenced files into two separate directories to reproduce, download their dependencies with `bc_dev_get_symbols`, compile the first app with `alc`, publish it, download its symbols, then compile/publish the provider. Never deploy these fixtures to shared or customer environments.

The code is deliberately experimental: it stores synthetic observations, includes test-only permission sets, and ignores commits in the send probe only to roll back its fixtures. It is not a production implementation.

## prototype/app.json

SHA-256: `9f4bb91e6c8d5c15774fa73d0cb217894deebfab0e65ed8a274670450bcc6357`

```json
{
  "id": "723db9a8-3ab1-4c51-b6df-ff3d637b4335",
  "name": "X433 Research Worker5",
  "publisher": "Origo",
  "version": "1.0.0.0",
  "platform": "29.0.0.0",
  "application": "29.0.0.0",
  "runtime": "18.0",
  "target": "OnPrem",
  "idRanges": [
    {
      "from": 50150,
      "to": 50199
    },
    {
      "from": 100433,
      "to": 100433
    }
  ],
  "dependencies": [
    {
      "id": "e7320ebb-08b3-4406-b1ec-b4927d3e280b",
      "name": "Any",
      "publisher": "Microsoft",
      "version": "29.0.0.0"
    },
    {
      "id": "d852d5d2-a39d-4179-baeb-f99a19e32510",
      "name": "Application Test Library",
      "publisher": "Microsoft",
      "version": "29.0.0.0"
    },
    {
      "id": "dd0be2ea-f733-4d65-bb34-a28f4624fb14",
      "name": "Library Assert",
      "publisher": "Microsoft",
      "version": "29.0.0.0"
    },
    {
      "id": "40860557-a18d-42ad-aecb-22b7dd80dc80",
      "name": "Permissions Mock",
      "publisher": "Microsoft",
      "version": "29.0.0.0"
    },
    {
      "id": "9856ae4f-d1a7-46ef-89bb-6ef056398228",
      "name": "System Application Test Library",
      "publisher": "Microsoft",
      "version": "29.0.0.0"
    },
    {
      "id": "5d86850b-0d76-4eca-bd7b-951ad998e997",
      "name": "Tests-TestLibraries",
      "publisher": "Microsoft",
      "version": "29.0.0.0"
    },
    {
      "id": "23de40a6-dfe8-4f80-80db-d70f83ce8caf",
      "name": "Test Runner",
      "publisher": "Microsoft",
      "version": "29.0.0.0"
    }
  ],
  "features": [
    "NoImplicitWith"
  ],
  "resourceExposurePolicy": {
    "allowDebugging": true,
    "allowDownloadingSource": true,
    "includeSourceInSymbolFile": true
  }
}
```

## prototype/src/50160.Interface.al

SHA-256: `fd929231a22e719675490ca6e774101c235190ca82b9accfa20bab2d789ec96d`

```al
namespace Origo.Bifrost.Orchestrator;
/// <summary>Copy of the unreleased Foundation research contract.</summary>
interface "X433 Event ori"
{
    /// <summary>Research signature.</summary>
    procedure GetMainTableId(SetupCode: Code[20]):Integer;
    /// <summary>Research signature.</summary>
    procedure IsSyncAllowed(SetupCode: Code[20]):Boolean;
    /// <summary>Research signature.</summary>
    procedure GetValueDefinitions(SetupCode: Code[20]; var Definitions: JsonArray);
    /// <summary>Research signature.</summary>
    procedure BuildRequest(MainRecord: RecordRef; Values: JsonObject; var Data: JsonObject);
    /// <summary>Research signature.</summary>
    procedure GetSample(var MainRecord: RecordRef; var Values: JsonObject):Boolean;
}
```

## prototype/src/50161.Interface.al

SHA-256: `e051745dd841e36955500f1e4df328707f13439de011049fbca5e69ae8085256`

```al
namespace Origo.Bifrost.Orchestrator;
/// <summary>Copy of the unreleased Foundation research contract.</summary>
interface "X433 Event Setup ori"
{
    /// <summary>Research signature.</summary>
    procedure HasSetupPage(SetupCode: Code[20]):Boolean;
    /// <summary>Research signature.</summary>
    procedure OpenSetup(SetupCode: Code[20]);
    /// <summary>Research signature.</summary>
    procedure GetSummary(SetupCode: Code[20]):Text;
    /// <summary>Research signature.</summary>
    procedure CheckMatch(SetupCode: Code[20]; MainRecord: RecordRef; Values: JsonObject; var IsMatch: Boolean);
    /// <summary>Research signature.</summary>
    procedure GetSettings(SetupCode: Code[20]; var Settings: JsonObject);
    /// <summary>Research signature.</summary>
    procedure SetSettings(SetupCode: Code[20]; Settings: JsonObject);
    /// <summary>Research signature.</summary>
    procedure DeleteSettings(SetupCode: Code[20]);
}
```

## prototype/src/DROP0.PermissionSet.al

SHA-256: `e1348eb9dd1cd7e6d35377b884e38823f38afab0f8d139aaab75a0155e688d96`

```al
namespace Origo.Bifrost.Orchestrator;
using System.Threading;
using System.Utilities;
/// <summary>Smallest-rights research candidate.</summary>
permissionset 50177 "X433 DROP0 ori"
{
    Assignable = true;
    IncludedPermissionSets = "X433 BASE ori";
    Permissions = tabledata "Job Queue Log Entry" = rimd, tabledata "Error Message Register" = RIMD, tabledata "Error Message" = RIMD;
}
```

## prototype/src/DROP1.PermissionSet.al

SHA-256: `2057d641a512ddf38d5defc1a8cd6d7d385a6cd1f56b9c462189a8d6f8c68f12`

```al
namespace Origo.Bifrost.Orchestrator;
using System.Threading;
using System.Utilities;
/// <summary>Smallest-rights research candidate.</summary>
permissionset 50178 "X433 DROP1 ori"
{
    Assignable = true;
    IncludedPermissionSets = "X433 BASE ori";
    Permissions = tabledata "Job Queue Entry" = rimd, tabledata "Error Message Register" = RIMD, tabledata "Error Message" = RIMD;
}
```

## prototype/src/DROP2.PermissionSet.al

SHA-256: `4be06388305179446bd866fe6e0017f67702d4ed7b42f6bffe56e1e3f2849876`

```al
namespace Origo.Bifrost.Orchestrator;
using System.Threading;
using System.Utilities;
/// <summary>Smallest-rights research candidate.</summary>
permissionset 50179 "X433 DROP2 ori"
{
    Assignable = true;
    IncludedPermissionSets = "X433 BASE ori";
    Permissions = tabledata "Job Queue Entry" = rimd, tabledata "Job Queue Log Entry" = rimd, tabledata "Error Message" = RIMD;
}
```

## prototype/src/DROP3.PermissionSet.al

SHA-256: `19ea12d449a874535409ec0d172fabcf2ae6c538d3f3e4277bebbf4f887ef07c`

```al
namespace Origo.Bifrost.Orchestrator;
using System.Threading;
using System.Utilities;
/// <summary>Smallest-rights research candidate.</summary>
permissionset 50180 "X433 DROP3 ori"
{
    Assignable = true;
    IncludedPermissionSets = "X433 BASE ori";
    Permissions = tabledata "Job Queue Entry" = rimd, tabledata "Job Queue Log Entry" = rimd, tabledata "Error Message Register" = RIMD;
}
```

## prototype/src/Enqueue50157.Codeunit.al

SHA-256: `36c914f332e125d5dda8492b3bd68ba521046b588a917ce94d5a4bca97a40066`

```al
namespace Origo.Bifrost.Orchestrator;
using System.Threading;
using System.Utilities;
/// <summary>Disposable enqueue caller with no table elevation.</summary>
codeunit 50157 "X433 Enqueue 50157 ori"
{

    TableNo = "Job Queue Entry";
    trigger OnRun()
    begin
        Rec."Object Type to Run" := Rec."Object Type to Run"::Codeunit;
        Rec."Object ID to Run" := Codeunit::"X433 Background ori";
        Rec.Description := 'X433 permission variant';
        Rec."Earliest Start Date/Time" := CurrentDateTime() + 3600000;
        Codeunit.Run(Codeunit::"Job Queue - Enqueue", Rec);
    end;
}
```

## prototype/src/Enqueue50158.Codeunit.al

SHA-256: `bc40a59971c7dbc8706575e1c96e9a30604e41ef4d9b8155966265c1109421af`

```al
namespace Origo.Bifrost.Orchestrator;
using System.Threading;
using System.Utilities;
/// <summary>Disposable enqueue caller with explicit table elevation.</summary>
codeunit 50158 "X433 Enqueue 50158 ori"
{
    Permissions = tabledata "Job Queue Entry" = rimd, tabledata "Job Queue Log Entry" = rimd, tabledata "Error Message Register" = rimd, tabledata "Error Message" = rimd;
    TableNo = "Job Queue Entry";
    trigger OnRun()
    begin
        Rec."Object Type to Run" := Rec."Object Type to Run"::Codeunit;
        Rec."Object ID to Run" := Codeunit::"X433 Background ori";
        Rec.Description := 'X433 permission variant';
        Rec."Earliest Start Date/Time" := CurrentDateTime() + 3600000;
        Codeunit.Run(Codeunit::"Job Queue - Enqueue", Rec);
    end;
}
```

## prototype/src/GrantDIR.PermissionSet.al

SHA-256: `1ef96713022c741749d000363ad95e517447cf6a7019cae5c95a12c0c25512bb`

```al
namespace Origo.Bifrost.Orchestrator;
using System.Threading;
using System.Utilities;
/// <summary>Disposable permission matrix grant DIR.</summary>
permissionset 50171 "X433 DIR ori"
{
    Assignable = true;
    IncludedPermissionSets = "X433 BASE ori";
    Permissions = tabledata "Job Queue Entry" = RIMD, tabledata "Job Queue Log Entry" = RIMD, tabledata "Error Message Register" = RIMD, tabledata "Error Message" = RIMD;
}
```

## prototype/src/GrantIND.PermissionSet.al

SHA-256: `5b3caebd867faa936b9bef0bd10db42cd143cb81e6488d71ea6bffc8893e6cda`

```al
namespace Origo.Bifrost.Orchestrator;
using System.Threading;
using System.Utilities;
/// <summary>Disposable permission matrix grant IND.</summary>
permissionset 50170 "X433 IND ori"
{
    Assignable = true;
    IncludedPermissionSets = "X433 BASE ori";
    Permissions = tabledata "Job Queue Entry" = rimd, tabledata "Job Queue Log Entry" = rimd, tabledata "Error Message Register" = rimd, tabledata "Error Message" = rimd;
}
```

## prototype/src/GrantM0.PermissionSet.al

SHA-256: `e0897718b44ca8c2bd31377a0e6c46cea6d1dd7cb90f4fc9b37125816f58ef92`

```al
namespace Origo.Bifrost.Orchestrator;
using System.Threading;
using System.Utilities;
/// <summary>Disposable permission matrix grant M0.</summary>
permissionset 50172 "X433 M0 ori"
{
    Assignable = true;
    IncludedPermissionSets = "X433 BASE ori";
    Permissions = tabledata "Job Queue Log Entry" = rimd, tabledata "Error Message Register" = rimd, tabledata "Error Message" = rimd;
}
```

## prototype/src/GrantM1.PermissionSet.al

SHA-256: `6e6af6e7e025c1d92d6a0a4e554670242c18a962197471896c684d3c7a462dc6`

```al
namespace Origo.Bifrost.Orchestrator;
using System.Threading;
using System.Utilities;
/// <summary>Disposable permission matrix grant M1.</summary>
permissionset 50173 "X433 M1 ori"
{
    Assignable = true;
    IncludedPermissionSets = "X433 BASE ori";
    Permissions = tabledata "Job Queue Entry" = rimd, tabledata "Error Message Register" = rimd, tabledata "Error Message" = rimd;
}
```

## prototype/src/GrantM2.PermissionSet.al

SHA-256: `bde6bad38d8058d98b514680e8c7ef5ba3f2fca32e64f3d101dd38d5af15b7b2`

```al
namespace Origo.Bifrost.Orchestrator;
using System.Threading;
using System.Utilities;
/// <summary>Disposable permission matrix grant M2.</summary>
permissionset 50174 "X433 M2 ori"
{
    Assignable = true;
    IncludedPermissionSets = "X433 BASE ori";
    Permissions = tabledata "Job Queue Entry" = rimd, tabledata "Job Queue Log Entry" = rimd, tabledata "Error Message" = rimd;
}
```

## prototype/src/GrantM3.PermissionSet.al

SHA-256: `2fbc8b87bda0749ae9db209c5f93d8dd0041fd35aa1de21e12f48925b710828f`

```al
namespace Origo.Bifrost.Orchestrator;
using System.Threading;
using System.Utilities;
/// <summary>Disposable permission matrix grant M3.</summary>
permissionset 50175 "X433 M3 ori"
{
    Assignable = true;
    IncludedPermissionSets = "X433 BASE ori";
    Permissions = tabledata "Job Queue Entry" = rimd, tabledata "Job Queue Log Entry" = rimd, tabledata "Error Message Register" = rimd;
}
```

## prototype/src/MIX.PermissionSet.al

SHA-256: `d92af978f2283fbf1c787ce091715e2cd0ddcd2236b9e9ae0a3c00f04c4a7683`

```al
namespace Origo.Bifrost.Orchestrator;
using System.Threading;
using System.Utilities;
/// <summary>Smallest-rights research candidate.</summary>
permissionset 50176 "X433 MIX ori"
{
    Assignable = true;
    IncludedPermissionSets = "X433 BASE ori";
    Permissions = tabledata "Job Queue Entry" = rimd, tabledata "Job Queue Log Entry" = rimd, tabledata "Error Message Register" = RIMD, tabledata "Error Message" = RIMD;
}
```

## prototype/src/PostingProbe.Codeunit.al

SHA-256: `5db69bf76d19dda7c549b7b5c8a53468be735d553e7ae2bea4a85fa5774f631d`

```al
namespace Origo.Bifrost.Orchestrator;
using Microsoft.Sales.Document;
using Microsoft.Sales.Posting;
/// <summary>Measures a real thousand-line posting, then rolls all fixtures back.</summary>
codeunit 50159 "X433 Posting Probe ori"
{
    trigger OnRun()
    begin
        Measure();
    end;

    [CommitBehavior(CommitBehavior::Error)]
    local procedure Measure()
    var
        Header: Record "Sales Header";
        Line: Record "Sales Line";
        LibrarySales: Codeunit "Library - Sales";
        LibraryERM: Codeunit "Library - ERM";
        SalesPost: Codeunit "Sales-Post";
        Watch: Codeunit "X433 Watch ori";
        AccountNo: Code[20];
        StartedAt: DateTime;
        I: Integer;
    begin
        AccountNo := LibraryERM.CreateGLAccountWithSalesSetup();
        LibrarySales.CreateSalesHeader(Header, Header."Document Type"::Order, LibrarySales.CreateCustomerNo());
        for I := 1 to 1000 do begin
            LibrarySales.CreateSalesLine(Line, Header, Line.Type::"G/L Account", AccountNo, 1);
            Line.Validate("Unit Price", 0.01);
            Line.Modify(true);
        end;
        Header.Ship := true;
        Header.Invoice := true;
        SalesPost.SetSuppressCommit(true);
        Watch.Reset();
        StartedAt := CurrentDateTime();
        SalesPost.Run(Header);
        Watch.SetMeasurement(StrSubstNo('ms=%1;', CurrentDateTime() - StartedAt) + Watch.Snapshot());
        Error('X433 intentional posting measurement rollback');
    end;
}
```

## prototype/src/Research.Enum.al

SHA-256: `bb9c6032e3b7685b076f656275765e0ac795118c372b3de0977ab600ead537f9`

```al
namespace Origo.Bifrost.Orchestrator;
/// <summary>Empty enum with default setup and unknown-value fallbacks.</summary>
enum 50160 "X433 Event Type ori" implements "X433 Event ori", "X433 Event Setup ori"
{
    Extensible = true;
    DefaultImplementation = "X433 Event Setup ori" = "X433 None ori";
    UnknownValueImplementation = "X433 Event ori" = "X433 None ori", "X433 Event Setup ori" = "X433 None ori";
}
```

## prototype/src/Research.Tables.al

SHA-256: `aa05aef284b0077cb6f452444c8550dca9a220d7e518a8aed5a3bfaf88bedf16`

```al
namespace Origo.Bifrost.Orchestrator;
/// <summary>Disposable watch configuration for issue 433.</summary>
table 50150 "X433 Config ori"
{
    DataClassification = SystemMetadata;
    fields
    {
        field(1; Id; Integer) { }
        field(2; Mode; Integer) { }
    }
    keys { key(PK; Id) { Clustered = true; } }
}
/// <summary>Disposable database-trigger target.</summary>
table 100433 "X433 Row ori"
{
    DataClassification = SystemMetadata;
    fields
    {
        field(1; Id; Integer) { }
        field(2; Value; Integer) { }
    }
    keys { key(PK; Id) { Clustered = true; } }
}
/// <summary>Disposable API requests and measurement results.</summary>
table 50152 "X433 Request ori"
{
    DataClassification = SystemMetadata;
    fields
    {
        field(1; Id; Integer) { AutoIncrement = true; }
        field(2; Command; Text[30]) { }
        field(3; Mode; Integer) { }
        field(4; Result; Text[2048]) { }
        field(5; "Caller Security Id"; Guid) { }
        field(6; "Executed Same User"; Boolean) { }
        field(7; "Task Id"; Guid) { }
        field(8; Origin; Text[30]) { }
    }
    keys { key(PK; Id) { Clustered = true; } }
}
```

## prototype/src/ResearchApi.Page.al

SHA-256: `563b1175352e31ee4dd99da7e18fd3c4ba4673f7e45bbb904d3cc30e060537b4`

```al
namespace Origo.Bifrost.Orchestrator;
/// <summary>Disposable request API; outputs contain synthetic results only.</summary>
page 50152 "X433 Requests ori"
{
    PageType = API;
    APIPublisher = 'origo';
    APIGroup = 'research';
    APIVersion = 'v1.0';
    EntityName = 'request';
    EntitySetName = 'requests';
    SourceTable = "X433 Request ori";
    ODataKeyFields = SystemId;
    DelayedInsert = true;
    layout
    {
        area(Content)
        {
            repeater(General)
            {
                field(id; Rec.SystemId) { }
                field(command; Rec.Command) { }
                field(mode; Rec.Mode) { }
                field(origin; Rec.Origin) { Editable = false; }
                field(result; Rec.Result) { Editable = false; }
                field(sameUser; Rec."Executed Same User") { Editable = false; }
            }
        }
    }
    trigger OnInsertRecord(BelowxRec: Boolean): Boolean
    var
        Engine: Codeunit "X433 Engine ori";
    begin
        Engine.Execute(Rec);
        exit(Rec.Command <> 'enqueue');
    end;
}
```

## prototype/src/ResearchConsole.Page.al

SHA-256: `cf88110dc26cf4eb6677d478c92c57609e81d44378a53119530917ee7bd59b4a`

```al
namespace Origo.Bifrost.Orchestrator;
/// <summary>Disposable web-session commands; no production UI change.</summary>
page 50153 "X433 Console ori"
{
    PageType = Card;
    Caption = 'X433 Research';
    ApplicationArea = All;
    UsageCategory = Tasks;
    layout
    {
        area(Content)
        {
            group(Measurement)
            {
                field(Observation; Observation) { ApplicationArea = All; Editable = false; MultiLine = true; }
            }
        }
    }
    actions
    {
        area(Processing)
        {
            action(Warm) { ApplicationArea = All; Caption = 'Warm'; trigger OnAction() begin RunCommand('warm'); end; }
            action(Cause) { ApplicationArea = All; Caption = 'Cause'; trigger OnAction() begin RunCommand('cause'); end; }
            action(Cache) { ApplicationArea = All; Caption = 'Cache'; trigger OnAction() begin RunCommand('cache'); end; }
            action(Enqueue) { ApplicationArea = All; Caption = 'Enqueue'; trigger OnAction() begin RunCommand('enqueue'); end; }
        }
    }
    var
        Observation: Text;
    local procedure RunCommand(Command: Text[30])
    var
        Request: Record "X433 Request ori";
        Engine: Codeunit "X433 Engine ori";
    begin
        Request.Command := Command;
        Engine.Execute(Request);
        if Command <> 'enqueue' then
            Request.Insert();
        Observation := Request.Result;
    end;
}
```

## prototype/src/ResearchEngine.Codeunit.al

SHA-256: `9e37133bc8dc170ae6b7f7323e8eb4eb1043aa121b208da075870fbbc5d45218`

```al
namespace Origo.Bifrost.Orchestrator;
using System.Threading;
using System.Environment;
using Microsoft.Sales.Document;
using Microsoft.Sales.Customer;
/// <summary>Executes bounded synthetic experiments on the worker tenant.</summary>
codeunit 50150 "X433 Engine ori"
{
    /// <summary>Runs one named experiment and stores its observation.</summary>
    procedure Execute(var Request: Record "X433 Request ori")
    var
        Config: Record "X433 Config ori";
        Row: Record "X433 Row ori";
        Entry: Record "Job Queue Entry";
        LogEntry: Record "Job Queue Log Entry";
        Watch: Codeunit "X433 Watch ori";
        InterfaceProbe: Codeunit "X433 Interface Probe ori";
        StartTime: DateTime;
        I: Integer;
    begin
        if not Config.Get(1) then begin
            Config.Id := 1;
            Config.Insert();
        end;
        Request."Caller Security Id" := UserSecurityId();
        Request.Origin := CopyStr(Format(CurrentClientType()), 1, MaxStrLen(Request.Origin));
        case Request.Command of
            'send': begin
                Watch.SetMeasurement('');
                asserterror Codeunit.Run(Codeunit::"X433 Send Probe ori");
                if Watch.GetMeasurement() = '' then
                    Error(GetLastErrorText());
                Request.Result := CopyStr(Watch.GetMeasurement(), 1, MaxStrLen(Request.Result));
            end;
            'interfaces': Request.Result := CopyStr(InterfaceProbe.RunAll(Request.Mode), 1, MaxStrLen(Request.Result));
            'cleanup': begin
                Entry.SetFilter(Description, 'X433*');
                if Entry.FindSet() then
                    repeat
                        Entry.CancelTask();
                        Entry.Delete(true);
                    until Entry.Next() = 0;
                LogEntry.SetRange("Object Type to Run", LogEntry."Object Type to Run"::Codeunit);
                LogEntry.SetRange("Object ID to Run", 50152);
                LogEntry.DeleteAll(true);
                Request.Result := 'own queued entries and logs removed';
            end;
            'config': begin
                Config.Mode := Request.Mode;
                Config.Modify();
                Request.Result := StrSubstNo('mode=%1', Config.Mode);
            end;
            'old': begin
                Watch.Reset();
                Row.DeleteAll();
                Row.Id := 1;
                Row.Value := 10;
                Row.Insert();
                Row.Value := 20;
                Row.Modify();
                Row.Value := 30;
                Row.Modify();
                Request.Result := CopyStr(Watch.Snapshot(), 1, MaxStrLen(Request.Result));
            end;
            'bulk': begin
                Row.DeleteAll();
                for I := 1 to 5000 do begin
                    Row.Init();
                    Row.Id := I;
                    Row.Insert();
                end;
                Watch.Reset();
                StartTime := CurrentDateTime();
                Row.ModifyAll(Value, 1, false);
                Request.Result := CopyStr(StrSubstNo('ms=%1;', CurrentDateTime() - StartTime) + Watch.Snapshot(), 1, MaxStrLen(Request.Result));
                Row.DeleteAll();
            end;
            'cause': begin
                if not Row.Get(1) then begin
                    Row.Id := 1;
                    Row.Insert();
                end;
                Row.Value += 1;
                Row.Modify();
                Request.Result := 'record changed event caused enqueue';
            end;
            'warm': begin
                Watch.Reset();
                if not Row.Get(1) then begin
                    Row.Id := 1;
                    Row.Insert();
                end;
                Row.Value += 1;
                Row.Modify();
                Request.Result := CopyStr(Watch.Snapshot(), 1, MaxStrLen(Request.Result));
            end;
            'cache': begin
                Config.Mode := 0;
                Config.Modify();
                Watch.Reset();
                Row.DeleteAll();
                Row.Id := 1;
                Row.Insert();
                Row.Value := 1;
                Row.Modify();
                Request.Result := CopyStr('before:' + Watch.Snapshot(), 1, MaxStrLen(Request.Result));
                Config.Mode := 2;
                Config.Modify();
                Row.Value := 2;
                Row.Modify();
                Request.Result := CopyStr(Request.Result + ';after:' + Watch.Snapshot(), 1, MaxStrLen(Request.Result));
            end;
            'enqueue': begin
                Request.Insert();
                Entry."Object Type to Run" := Entry."Object Type to Run"::Codeunit;
                Entry."Object ID to Run" := Codeunit::"X433 Background ori";
                Entry."Parameter String" := Format(Request.SystemId, 0, 4);
                Entry.Description := 'X433 disposable background identity measurement';
                Entry."Earliest Start Date/Time" := CurrentDateTime() + 5000;
                Codeunit.Run(Codeunit::"Job Queue - Enqueue", Entry);
                Request."Task Id" := Entry."System Task ID";
                Request.Result := 'queued';
                Request.Modify();
            end;
            'rollback': begin
                asserterror Codeunit.Run(Codeunit::"X433 Rollback ori");
                Entry.SetRange(Description, 'X433 rollback');
                if not Entry.IsEmpty() then
                    Error('Q5: job queue entry survived rollback.');
                Request.Result := StrSubstNo('rollback:entryAbsent=true;taskAbsent=%1', Watch.RollbackTaskAbsent());
            end;
            'post': begin
                Watch.SetMeasurement('');
                asserterror Codeunit.Run(Codeunit::"X433 Posting Probe ori");
                if Watch.GetMeasurement() = '' then
                    Error(GetLastErrorText());
                Request.Result := CopyStr(Watch.GetMeasurement(), 1, MaxStrLen(Request.Result));
            end;
            else Error('Unknown research command.');
        end;
    end;

}
/// <summary>Writes a bounded completion marker, never calling providers.</summary>
codeunit 50152 "X433 Background ori"
{
    TableNo = "Job Queue Entry";
    trigger OnRun()
    var
        Request: Record "X433 Request ori";
        RequestId: Guid;
        Engine: Codeunit "X433 Engine ori";
        TempRequest: Record "X433 Request ori";
    begin
        Evaluate(RequestId, Rec."Parameter String");
        Request.GetBySystemId(RequestId);
        Request."Executed Same User" := Request."Caller Security Id" = UserSecurityId();
        if Request.Mode = 1 then begin
            TempRequest.Command := 'cache';
            Engine.Execute(TempRequest);
            Request.Result := CopyStr('background-cache:' + TempRequest.Result, 1, MaxStrLen(Request.Result));
        end else
            Request.Result := 'executed;clientType=' + Format(CurrentClientType());
        Request.Modify();
    end;
}
/// <summary>Queues a task then raises an error to prove transaction rollback.</summary>
codeunit 50153 "X433 Rollback ori"
{
    trigger OnRun()
    var
        Entry: Record "Job Queue Entry";
        Watch: Codeunit "X433 Watch ori";
    begin
        Entry."Object Type to Run" := Entry."Object Type to Run"::Codeunit;
        Entry."Object ID to Run" := Codeunit::"X433 Background ori";
        Entry.Description := 'X433 rollback';
        Entry."Earliest Start Date/Time" := CurrentDateTime() + 60000;
        Codeunit.Run(Codeunit::"Job Queue - Enqueue", Entry);
        Watch.SaveRollbackTask(Entry."System Task ID");
        Error('X433 intentional rollback');
    end;
}
```

## prototype/src/ResearchNone.Codeunit.al

SHA-256: `dc13ebadce75b53fe33918775d52e79efa5d1b6b8468580522822e41afcefef4`

```al
namespace Origo.Bifrost.Orchestrator;
/// <summary>Disposable interface implementation.</summary>
codeunit 50160 "X433 None ori" implements "X433 Event ori", "X433 Event Setup ori"
{
    /// <summary>Research implementation.</summary>
    procedure GetMainTableId(SetupCode: Code[20]):Integer
    begin
        exit(0);
    end;
    /// <summary>Research implementation.</summary>
    procedure IsSyncAllowed(SetupCode: Code[20]):Boolean
    begin
        exit(false);
    end;
    /// <summary>Research implementation.</summary>
    procedure GetValueDefinitions(SetupCode: Code[20]; var Definitions: JsonArray)
    begin

    end;
    /// <summary>Research implementation.</summary>
    procedure BuildRequest(MainRecord: RecordRef; Values: JsonObject; var Data: JsonObject)
    begin

    end;
    /// <summary>Research implementation.</summary>
    procedure GetSample(var MainRecord: RecordRef; var Values: JsonObject):Boolean
    begin
        exit(false);
    end;
    /// <summary>Research implementation.</summary>
    procedure HasSetupPage(SetupCode: Code[20]):Boolean
    begin
        exit(false);
    end;
    /// <summary>Research implementation.</summary>
    procedure OpenSetup(SetupCode: Code[20])
    begin

    end;
    /// <summary>Research implementation.</summary>
    procedure GetSummary(SetupCode: Code[20]):Text
    begin
        exit('');
    end;
    /// <summary>Research implementation.</summary>
    procedure CheckMatch(SetupCode: Code[20]; MainRecord: RecordRef; Values: JsonObject; var IsMatch: Boolean)
    begin

    end;
    /// <summary>Research implementation.</summary>
    procedure GetSettings(SetupCode: Code[20]; var Settings: JsonObject)
    begin

    end;
    /// <summary>Research implementation.</summary>
    procedure SetSettings(SetupCode: Code[20]; Settings: JsonObject)
    begin

    end;
    /// <summary>Research implementation.</summary>
    procedure DeleteSettings(SetupCode: Code[20])
    begin

    end;
}
```

## prototype/src/ResearchProbe.Codeunit.al

SHA-256: `830330915d960dba810ed7b50899cc47cedad27e7566da603dc3a0443acdaabc`

```al
namespace Origo.Bifrost.Orchestrator;
/// <summary>Calls every method through both enum interfaces.</summary>
codeunit 50161 "X433 Interface Probe ori"
{
    /// <summary>Returns all observable results, including unknown ordinal handling.</summary>
    procedure RunAll(Ordinal: Integer): Text
    var
        EventType: Enum "X433 Event Type ori";
        EventContract: Interface "X433 Event ori";
        SetupContract: Interface "X433 Event Setup ori";
        MainRecord: RecordRef;
        Values: JsonObject;
        Data: JsonObject;
        Settings: JsonObject;
        Definitions: JsonArray;
        Result: JsonObject;
        IsMatch: Boolean;
        Output: Text;
    begin
        EventType := Enum::"X433 Event Type ori".FromInteger(Ordinal);
        EventContract := EventType;
        SetupContract := EventType;
        Result.Add('table', EventContract.GetMainTableId('X433'));
        Result.Add('sync', EventContract.IsSyncAllowed('X433'));
        EventContract.GetValueDefinitions('X433', Definitions);
        Result.Add('definitions', Definitions);
        EventContract.BuildRequest(MainRecord, Values, Data);
        Result.Add('data', Data);
        Result.Add('sample', EventContract.GetSample(MainRecord, Values));
        Result.Add('hasSetup', SetupContract.HasSetupPage('X433'));
        SetupContract.OpenSetup('X433');
        Result.Add('summary', SetupContract.GetSummary('X433'));
        IsMatch := true;
        SetupContract.CheckMatch('X433', MainRecord, Values, IsMatch);
        Result.Add('match', IsMatch);
        SetupContract.GetSettings('X433', Settings);
        SetupContract.SetSettings('X433', Settings);
        SetupContract.DeleteSettings('X433');
        Result.Add('settings', Settings);
        Result.Add('methodsCalled', 12);
        Result.WriteTo(Output);
        exit(Output);
    end;
}
```

## prototype/src/ResearchTests.Codeunit.al

SHA-256: `5818f04f23cd37e7f3e7ac510dc56a549dd60a5da78192ed1cbd51e5b31005f7`

```al
namespace Origo.Bifrost.Orchestrator;
using System.Threading;
using System.TestLibraries.Security.AccessControl;
/// <summary>Restrictive control: success is required before permission claims.</summary>
codeunit 50155 "X433 Permission Tests ori"
{
    Subtype = Test;
    TestPermissions = Restrictive;
    [Test]
    procedure ControlNoJobQueueRights()
    var
        Entry: Record "Job Queue Entry";
        Lower: Codeunit "Library - Lower Permissions";
        Mock: Codeunit "Permissions Mock";
        Assert: Codeunit Assert;
    begin
        Mock.Start();
        Lower.SetOutsideO365Scope();
        Mock.Set('X433 BASE ori');
        Assert.IsFalse(Entry.WritePermission(), 'Q4_CONTROL: Job Queue Entry.WritePermission=true after lowering.');
        asserterror Codeunit.Run(Codeunit::"X433 Direct Insert ori");
        Assert.IsTrue(GetLastErrorText() <> '', 'Q4_CONTROL: direct insert was not refused.');
        Mock.Stop();
    end;
    [Test]
    procedure A_NoAppHelp()
    var
        Entry: Record "Job Queue Entry";
        Mock: Codeunit "Permissions Mock";
    begin
        ControlNoJobQueueRights();
        Mock.Start();
        Mock.Set('X433 BASE ori');
        asserterror Codeunit.Run(50157, Entry);
        Mock.Stop();
    end;

    [Test]
    procedure B_PropertyNoIndirect()
    var
        Entry: Record "Job Queue Entry";
        Mock: Codeunit "Permissions Mock";
    begin
        ControlNoJobQueueRights();
        Mock.Start();
        Mock.Set('X433 BASE ori');
        asserterror Codeunit.Run(50158, Entry);
        Mock.Stop();
    end;

    [Test]
    procedure C_IndirectPlainRefused()
    var
        Entry: Record "Job Queue Entry";
        Mock: Codeunit "Permissions Mock";
    begin
        ControlNoJobQueueRights();
        Mock.Start();
        Mock.Set('X433 IND ori');
        asserterror Codeunit.Run(50157, Entry);
        Mock.Stop();
    end;

    [Test]
    procedure D_IndirectPropertyRefused()
    var
        Entry: Record "Job Queue Entry";
        Mock: Codeunit "Permissions Mock";
    begin
        ControlNoJobQueueRights();
        Mock.Start();
        Mock.Set('X433 IND ori');
        asserterror Codeunit.Run(50158, Entry);
        Mock.Stop();
    end;

    [Test]
    procedure E_DirectPlain()
    var
        Entry: Record "Job Queue Entry";
        Mock: Codeunit "Permissions Mock";
    begin
        ControlNoJobQueueRights();
        Mock.Start();
        Mock.Set('X433 DIR ori');
        Codeunit.Run(50157, Entry);
        Mock.Stop();
        Entry.CancelTask();
        Entry.Delete();
    end;

    [Test]
    procedure F0_MissingTable0()
    var
        Entry: Record "Job Queue Entry";
        Mock: Codeunit "Permissions Mock";
    begin
        ControlNoJobQueueRights();
        Mock.Start();
        Mock.Set('X433 M0 ori');
        asserterror Codeunit.Run(50158, Entry);
        Mock.Stop();
    end;

    [Test]
    procedure F1_MissingTable1()
    var
        Entry: Record "Job Queue Entry";
        Mock: Codeunit "Permissions Mock";
    begin
        ControlNoJobQueueRights();
        Mock.Start();
        Mock.Set('X433 M1 ori');
        asserterror Codeunit.Run(50158, Entry);
        Mock.Stop();
    end;

    [Test]
    procedure F2_MissingTable2()
    var
        Entry: Record "Job Queue Entry";
        Mock: Codeunit "Permissions Mock";
    begin
        ControlNoJobQueueRights();
        Mock.Start();
        Mock.Set('X433 M2 ori');
        asserterror Codeunit.Run(50158, Entry);
        Mock.Stop();
    end;

    [Test]
    procedure F3_MissingTable3()
    var
        Entry: Record "Job Queue Entry";
        Mock: Codeunit "Permissions Mock";
    begin
        ControlNoJobQueueRights();
        Mock.Start();
        Mock.Set('X433 M3 ori');
        asserterror Codeunit.Run(50158, Entry);
        Mock.Stop();
    end;
    [Test]
    procedure Mixed_MIX()
    var
        Entry: Record "Job Queue Entry";
        Mock: Codeunit "Permissions Mock";
    begin
        ControlNoJobQueueRights();
        Mock.Start();
        Mock.Set('X433 MIX ori');
        Codeunit.Run(50157, Entry);
        Mock.Stop();
        Entry.CancelTask();
        Entry.Delete();
    end;
    [Test]
    procedure Mixed_DROP0()
    var
        Entry: Record "Job Queue Entry";
        Mock: Codeunit "Permissions Mock";
    begin
        ControlNoJobQueueRights();
        Mock.Start();
        Mock.Set('X433 DROP0 ori');
        asserterror Codeunit.Run(50157, Entry);
        Mock.Stop();
    end;
    [Test]
    procedure Mixed_DROP1()
    var
        Entry: Record "Job Queue Entry";
        Mock: Codeunit "Permissions Mock";
    begin
        ControlNoJobQueueRights();
        Mock.Start();
        Mock.Set('X433 DROP1 ori');
        asserterror Codeunit.Run(50157, Entry);
        Mock.Stop();
    end;
    [Test]
    procedure Mixed_DROP2()
    var
        Entry: Record "Job Queue Entry";
        Mock: Codeunit "Permissions Mock";
    begin
        ControlNoJobQueueRights();
        Mock.Start();
        Mock.Set('X433 DROP2 ori');
        asserterror Codeunit.Run(50157, Entry);
        Mock.Stop();
    end;
    [Test]
    procedure Mixed_DROP3()
    var
        Entry: Record "Job Queue Entry";
        Mock: Codeunit "Permissions Mock";
    begin
        ControlNoJobQueueRights();
        Mock.Start();
        Mock.Set('X433 DROP3 ori');
        asserterror Codeunit.Run(50157, Entry);
        Mock.Stop();
    end;

}
/// <summary>Direct insertion has deliberately no Permissions property.</summary>
codeunit 50156 "X433 Direct Insert ori"
{
    trigger OnRun()
    var
        Entry: Record "Job Queue Entry";
    begin
        Entry.ID := CreateGuid();
        Entry.Description := 'X433 permission control';
        Entry.Insert(false);
    end;
}
/// <summary>Execute-only control set; intentionally no Job Queue tabledata writes.</summary>
permissionset 50155 "X433 BASE ori"
{
    Assignable = true;
    Permissions = codeunit "X433 Permission Tests ori" = X,
                  codeunit "X433 Direct Insert ori" = X,
                  table "Job Queue Entry" = X,
                  tabledata "Job Queue Entry" = R;
}
```

## prototype/src/ResearchWatch.Codeunit.al

SHA-256: `c3ff1c1ecd85b5d78fc3ca08b7b7b162b7bd5f8f2fc00c8a74af202fa88fb2db`

```al
namespace Origo.Bifrost.Orchestrator;
using System.Environment;
/// <summary>Counts actual database callbacks and rereads the previous stored value.</summary>
codeunit 50151 "X433 Watch ori"
{
    SingleInstance = true;
    var
        CallbackCount: Integer;
        SetupCount: Integer;
        OldValues: Text;
        FilterCount: Integer;
        SetupTrace: Text;
        Measurement: Text;
        RollbackTask: Guid;
        OldCount: Integer;
    /// <summary>Clears the per-session observation counters.</summary>
    procedure Reset()
    begin
        CallbackCount := 0;
        SetupCount := 0;
        FilterCount := 0;
        OldValues := '';
        OldCount := 0;
        SetupTrace := '';
    end;
    /// <summary>Returns only synthetic measurement data.</summary>
    procedure Snapshot(): Text
    begin
        exit(StrSubstNo('callbacks=%1;setup=%2;matches=%3;old=%4', CallbackCount, SetupCount, FilterCount, OldValues + SetupTrace));
    end;
    /// <summary>Returns callback count.</summary>
    procedure Count(): Integer
    begin
        exit(CallbackCount);
    end;
    /// <summary>Stores a measurement across the deliberately failed transaction.</summary>
    procedure SetMeasurement(Value: Text)
    begin
        Measurement := Value;
    end;
    /// <summary>Returns the completed measurement only.</summary>
    procedure GetMeasurement(): Text
    begin
        exit(Measurement);
    end;
    /// <summary>Stores the rolled-back task identity without persisting it.</summary>
    procedure SaveRollbackTask(Id: Guid)
    begin
        RollbackTask := Id;
    end;
    /// <summary>Checks platform task absence after the failed transaction.</summary>
    procedure RollbackTaskAbsent(): Boolean
    begin
        exit(not TaskScheduler.TaskExists(RollbackTask));
    end;
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Global Triggers", 'GetDatabaseTableTriggerSetup', '', false, false)]
    local procedure Setup(TableId: Integer; var OnDatabaseInsert: Boolean; var OnDatabaseModify: Boolean; var OnDatabaseDelete: Boolean; var OnDatabaseRename: Boolean)
    var
        Config: Record "X433 Config ori";
    begin
        if not (TableId in [100433, 37, 18]) then
            exit;
        SetupCount += 1;
        SetupTrace += StrSubstNo(' table=%1 incoming=%2/%3/%4/%5;', TableId, OnDatabaseInsert, OnDatabaseModify, OnDatabaseDelete, OnDatabaseRename);
        if not Config.Get(1) then
            exit;
        if ((Config.Mode = 1) and (TableId = 18)) or ((Config.Mode in [2, 3, 4]) and (TableId in [100433, 37])) then begin
            OnDatabaseInsert := true;
            OnDatabaseModify := true;
            OnDatabaseDelete := true;
            OnDatabaseRename := true;
        end;
    end;
    [EventSubscriber(ObjectType::Codeunit, Codeunit::GlobalTriggerManagement, 'OnAfterOnDatabaseModify', '', false, false)]
    local procedure Modified(RecRef: RecordRef)
    var
        Stored: RecordRef;
        Config: Record "X433 Config ori";
        Fld: FieldRef;
        EventRequest: Record "X433 Request ori";
        Engine: Codeunit "X433 Engine ori";
    begin
        if not (RecRef.Number in [100433, 37]) or RecRef.IsTemporary then
            exit;
        CallbackCount += 1;
        Config.Get(1);
        if (Config.Mode = 4) and (RecRef.Number = 100433) then begin
            EventRequest.Command := 'enqueue';
            Engine.Execute(EventRequest);
            exit;
        end;
        if not (Config.Mode in [2, 3, 4]) then
            exit;
        if (RecRef.Number = 100433) and (OldCount < 3) then begin
            Stored.Open(RecRef.Number);
            Stored.ReadIsolation := IsolationLevel::ReadCommitted;
            if Stored.Get(RecRef.RecordId) then begin
                Fld := Stored.Field(2);
                OldCount += 1;
                OldValues += Format(Fld.Value, 0, 9) + ',';
            end;
            Stored.Close();
        end;
        if Config.Mode = 3 then begin
            begin
                Stored.Open(RecRef.Number);
                Stored.Get(RecRef.RecordId);
                Stored.SetRecFilter();
                if RecRef.Number = 100433 then
                    Fld := Stored.Field(1)
                else
                    Fld := Stored.Field(3);
                Fld.SetFilter('-999999');
                if Stored.IsEmpty() then begin
                    Stored.Close();
                    exit;
                end;
                Stored.Close();
            end;
        end;
        FilterCount += 1;
    end;
    [EventSubscriber(ObjectType::Codeunit, Codeunit::GlobalTriggerManagement, 'OnAfterOnDatabaseInsert', '', false, false)]
    local procedure Inserted(RecRef: RecordRef)
    begin
        if (RecRef.Number in [100433, 37]) and not RecRef.IsTemporary then
            CallbackCount += 1;
    end;
    [EventSubscriber(ObjectType::Codeunit, Codeunit::GlobalTriggerManagement, 'OnAfterOnDatabaseDelete', '', false, false)]
    local procedure Deleted(RecRef: RecordRef)
    begin
        if (RecRef.Number in [100433, 37]) and not RecRef.IsTemporary then
            CallbackCount += 1;
    end;
}
```

## prototype/src/SendProbe.Codeunit.al

SHA-256: `ec0bd8077638202bbed6796d64c00c8846f65845428d8f66b3e2d3c08a508fa1`

```al
namespace Origo.Bifrost.Orchestrator;
using Microsoft.Foundation.Reporting;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Sales.Posting;
/// <summary>Exercises the public sending path with outputs disabled and fixture rollback.</summary>
codeunit 50162 "X433 Send Probe ori"
{
    SingleInstance = true;
    trigger OnRun()
    begin
        Measure();
    end;
    var
        Active: Boolean;
        BeforeCount: Integer;
        AfterCount: Integer;
        SelectionSizes: Text;
        ShipmentBefore: Boolean;
        ShipmentAfter: Boolean;
    [CommitBehavior(CommitBehavior::Ignore)]
    local procedure Measure()
    var
        Shipment: Record "Sales Shipment Header" temporary;
        Profile: Record "Document Sending Profile" temporary;
        Header: Record "Sales Header";
        Line: Record "Sales Line";
        LibrarySales: Codeunit "Library - Sales";
        LibraryERM: Codeunit "Library - ERM";
        Watch: Codeunit "X433 Watch ori";
    begin
        Active := true;
        BeforeCount := 0;
        AfterCount := 0;
        SelectionSizes := '';
        ShipmentBefore := false;
        ShipmentAfter := false;
        Shipment."No." := 'X433-A';
        Shipment.Insert();
        Profile."Electronic Document" := Profile."Electronic Document"::"Through Document Exchange Service";
        Profile."Electronic Format" := 'X433';
        Shipment.SendProfile(Profile);
        Shipment."No." := 'X433-B';
        Shipment.Insert();
        Shipment.Reset();
        Profile."Electronic Document" := Profile."Electronic Document"::"Through Document Exchange Service";
        Profile."Electronic Format" := 'X433';
        Shipment.SendRecords();
        LibrarySales.CreateSalesHeader(Header, Header."Document Type"::Invoice, LibrarySales.CreateCustomerNo());
        LibrarySales.CreateSalesLine(Line, Header, Line.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup(), 1);
        Line.Validate("Unit Price", 0.01);
        Line.Modify(true);
        Codeunit.Run(Codeunit::"Sales-Post and Send", Header);
        Watch.SetMeasurement(StrSubstNo('before=%1;after=%2;selectionSizes=%3;shipmentElectronicBefore=%4;shipmentElectronicClearedAfter=%5;postAndSendCompleted=true', BeforeCount, AfterCount, SelectionSizes, ShipmentBefore, ShipmentAfter));
        Active := false;
        Error('X433 intentional send fixture rollback');
    end;
    [EventSubscriber(ObjectType::Table, Database::"Document Sending Profile", 'OnBeforeGetDefaultSendingProfileForCustomerFromLookup', '', false, false)]
    local procedure TestProfile(CustomerNo: Code[20]; var DocumentSendingProfile: Record "Document Sending Profile"; var IsHandled: Boolean)
    begin
        if Active then begin
            Clear(DocumentSendingProfile);
            DocumentSendingProfile.Code := 'X433';
            DocumentSendingProfile."Electronic Document" := DocumentSendingProfile."Electronic Document"::"Through Document Exchange Service";
            DocumentSendingProfile."Electronic Format" := 'X433';
            IsHandled := true;
        end;
    end;
    [EventSubscriber(ObjectType::Table, Database::"Document Sending Profile", 'OnSendCustomerRecordsOnBeforeLookupProfile', '', false, false)]
    local procedure TestSelection(ReportUsage: Integer; RecordVariant: Variant; CustomerNo: Code[20]; var RecRefToSend: RecordRef; SingleCustomerSelected: Boolean; var ShowDialog: Boolean)
    begin
        if Active then
            ShowDialog := false;
    end;
    [EventSubscriber(ObjectType::Table, Database::"Document Sending Profile", 'OnBeforeSend', '', false, false)]
    local procedure BeforeSend(var Sender: Record "Document Sending Profile"; ReportUsage: Integer; RecordVariant: Variant; DocNo: Code[20]; ToCust: Code[20]; DocName: Text[150]; CustomerFieldNo: Integer; DocumentNoFieldNo: Integer; var IsHandled: Boolean)
    var
        Ref: RecordRef;
    begin
        if not Active then
            exit;
        BeforeCount += 1;
        Ref.GetTable(RecordVariant);
        SelectionSizes += Format(Ref.Count(), 0, 9) + ',';
        if Ref.Number = Database::"Sales Shipment Header" then
            ShipmentBefore := Sender."Electronic Document" <> Sender."Electronic Document"::No;
    end;
    [EventSubscriber(ObjectType::Table, Database::"Document Sending Profile", 'OnAfterSend', '', false, false)]
    local procedure AfterSend(ReportUsage: Integer; RecordVariant: Variant; DocNo: Code[20]; ToCust: Code[20]; DocName: Text[150]; CustomerFieldNo: Integer; DocumentNoFieldNo: Integer; DocumentSendingProfile: Record "Document Sending Profile")
    var
        Ref: RecordRef;
    begin
        if not Active then
            exit;
        AfterCount += 1;
        Ref.GetTable(RecordVariant);
        if Ref.Number = Database::"Sales Shipment Header" then
            ShipmentAfter := DocumentSendingProfile."Electronic Document" = DocumentSendingProfile."Electronic Document"::No;
    end;
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post and Send", 'OnBeforePostAndSend', '', false, false)]
    local procedure NoDialog(var SalesHeader: Record "Sales Header"; var HideDialog: Boolean; var TempDocumentSendingProfile: Record "Document Sending Profile" temporary)
    begin
        if Active then begin
            HideDialog := true;
            Clear(TempDocumentSendingProfile);
        end;
    end;
    [EventSubscriber(ObjectType::Table, Database::"Document Sending Profile", 'OnSendWithReportDistributionManagement', '', false, false)]
    local procedure NoProvider(var DocumentSendingProfile: Record "Document Sending Profile"; var SendWithReportDistributionManagement: Boolean)
    begin
        if Active then
            SendWithReportDistributionManagement := false;
    end;
}
```

## provider/app.json

SHA-256: `27f32138948da6a2dbcc8f5add8ec1cb8dde2fc85f6b0406673c8ec3c1660f1f`

```json
{
  "id": "7bb0fad8-3182-41ee-989f-fad6a74f4335",
  "name": "X433 Provider Worker5",
  "publisher": "Origo",
  "version": "1.0.0.0",
  "platform": "29.0.0.0",
  "application": "29.0.0.0",
  "runtime": "18.0",
  "target": "OnPrem",
  "idRanges": [
    {
      "from": 50200,
      "to": 50209
    }
  ],
  "dependencies": [
    {
      "id": "723db9a8-3ab1-4c51-b6df-ff3d637b4335",
      "name": "X433 Research Worker5",
      "publisher": "Origo",
      "version": "1.0.0.0"
    }
  ],
  "features": [
    "NoImplicitWith"
  ],
  "resourceExposurePolicy": {
    "allowDebugging": true,
    "allowDownloadingSource": true,
    "includeSourceInSymbolFile": true
  }
}
```

## provider/Provider.Codeunit.al

SHA-256: `31ad2de03f4bc8951f811327d40f9e782f23df58ee998bd7d0e4a94109782e56`

```al
namespace Origo.Bifrost.Orchestrator;
/// <summary>Disposable interface implementation.</summary>
codeunit 50200 "X433 Provider Event ori" implements "X433 Event ori"
{
    /// <summary>Research implementation.</summary>
    procedure GetMainTableId(SetupCode: Code[20]):Integer
    begin
        exit(100433);
    end;
    /// <summary>Research implementation.</summary>
    procedure IsSyncAllowed(SetupCode: Code[20]):Boolean
    begin
        exit(true);
    end;
    /// <summary>Research implementation.</summary>
    procedure GetValueDefinitions(SetupCode: Code[20]; var Definitions: JsonArray)
    begin
        Definitions.Add('synthetic');
    end;
    /// <summary>Research implementation.</summary>
    procedure BuildRequest(MainRecord: RecordRef; Values: JsonObject; var Data: JsonObject)
    begin
        Data.Add('called', true);
    end;
    /// <summary>Research implementation.</summary>
    procedure GetSample(var MainRecord: RecordRef; var Values: JsonObject):Boolean
    begin
        Values.Add('sample', true);
        exit(true);
    end;
}
/// <summary>Disposable interface implementation.</summary>
codeunit 50201 "X433 Provider Setup ori" implements "X433 Event Setup ori"
{
    /// <summary>Research implementation.</summary>
    procedure HasSetupPage(SetupCode: Code[20]):Boolean
    begin
        exit(true);
    end;
    /// <summary>Research implementation.</summary>
    procedure OpenSetup(SetupCode: Code[20])
    begin

    end;
    /// <summary>Research implementation.</summary>
    procedure GetSummary(SetupCode: Code[20]):Text
    begin
        exit('synthetic summary');
    end;
    /// <summary>Research implementation.</summary>
    procedure CheckMatch(SetupCode: Code[20]; MainRecord: RecordRef; Values: JsonObject; var IsMatch: Boolean)
    begin
        IsMatch := false;
    end;
    /// <summary>Research implementation.</summary>
    procedure GetSettings(SetupCode: Code[20]; var Settings: JsonObject)
    begin
        Settings.Add('called', true);
    end;
    /// <summary>Research implementation.</summary>
    procedure SetSettings(SetupCode: Code[20]; Settings: JsonObject)
    begin

    end;
    /// <summary>Research implementation.</summary>
    procedure DeleteSettings(SetupCode: Code[20])
    begin

    end;
}
```

## provider/Provider.EnumExt.al

SHA-256: `55e0727176133adee99c5a7d7c5a14df559c49fc5772b8df021c577a863e9843`

```al
namespace Origo.Bifrost.Orchestrator;
/// <summary>Values whose owning app is deliberately uninstalled.</summary>
enumextension 50200 "X433 Provider Values ori" extends "X433 Event Type ori"
{
    value(50200; NoSetup) { Implementation = "X433 Event ori" = "X433 Provider Event ori"; }
    value(50201; WithSetup) { Implementation = "X433 Event ori" = "X433 Provider Event ori", "X433 Event Setup ori" = "X433 Provider Setup ori"; }
}
```
