namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Sales.Customer;
using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Diagnostics;
using System.Environment;
using System.Text;
using System.Reflection;
using System.Security.AccessControl;
using System.TestLibraries.Utilities;
using System.Threading;

/// <summary>
/// Unit tests for Orchestrator Data.Records companion hints (#19).
/// One test per owned restricted table. Exercises Foundation's public
/// Message Argument ori hint APIs + RespondWithRestrictedTableError (same
/// shared path Data.Records.Get/Set use). Message ori / Message Task are
/// Foundation-internal and not visible to this test app.
/// </summary>
codeunit 96428 "Data Records Hint Tests"
{
    Subtype = Test;
    RequiredTestIsolation = Disabled;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        JobQueueEntryWriteHintTxt: Label 'Orchestrator.Entry.Register / Orchestrator.Entry.Schedule / Orchestrator.JobQueueEntry.Restart', Locked = true;
        ScheduledTaskWriteHintTxt: Label 'Orchestrator.Status.Restart', Locked = true;
        ReportPresetHintTxt: Label 'Orchestrator.Report.Get / Orchestrator.Report.Run / Orchestrator.Report.SaveAs', Locked = true;
        BifrostFullRoleTok: Label 'BIFROST Full ori', Locked = true;
        GuardCallerRoleTok: Label 'Guard Caller ori', Locked = true;
        OrchestratorAppIdTok: Label '7da3f512-5c19-47cd-bbe4-4c2bc713f1db', Locked = true;
        CustomerViewTok: Label 'WHERE(No.=CONST(%1))', Locked = true;
        TableFieldTok: Label '%1/%2 ', Locked = true;
        CodeunitTok: Label '%1 %2; ', Locked = true;

    local procedure AssertErrorAndHint(ResponseJson: JsonObject; ExpectedError: Text; ExpectedHint: Text)
    var
        StatusToken: JsonToken;
        ErrorToken: JsonToken;
        HintToken: JsonToken;
    begin
        Assert.IsTrue(ResponseJson.Get('status', StatusToken), 'status missing');
        Assert.AreEqual('Error', StatusToken.AsValue().AsText(), 'status');
        Assert.IsTrue(ResponseJson.Get('error', ErrorToken), 'error missing');
        Assert.AreEqual(ExpectedError, ErrorToken.AsValue().AsText(), 'error text');
        Assert.IsTrue(ResponseJson.Get('nextStep', HintToken), 'nextStep missing');
        Assert.AreEqual(ExpectedHint, HintToken.AsValue().AsText(), 'dedicated hint');
    end;

    /// <summary>
    /// Keeps ordinary Job Queue Entry writes denied while exposing Foundation's administrator guidance and direct companion hints.
    /// </summary>
    [Test]
    procedure JobQueueEntry_WriteHint()
    begin
        VerifyJobQueueEntry_WriteHint(1033);
    end;

    /// <summary>
    /// Verifies the same refusal and companion-hint contract in Icelandic.
    /// </summary>
    [Test]
    procedure JobQueueEntry_WriteHint_Icelandic()
    begin
        VerifyJobQueueEntry_WriteHint(1039);
    end;

    local procedure VerifyJobQueueEntry_WriteHint(LanguageId: Integer)
    var
        TempArgument: Record "Message Argument ori" temporary;
        ResponseJson: JsonObject;
        ResponseToken: JsonToken;
        PreviousLanguage: Integer;
        TableName: Text;
        BaseError: Text;
        ExpectedError: Text;
        ExpectedNextStep: Text;
        ExpectedWriteAccess: Text;
        SetupErrorTxt: Label 'Table %1 (%2) is closed for setup writes through this request.', Locked = true;
        SetupErrorIsTxt: Label 'Tafla %1 (%2) er lokuð fyrir uppsetningarskrif með þessari beiðni.', Locked = true;
        SetupNextStepIsTxt: Label 'Biddu stjórnanda að gera þessa uppsetningarbreytingu í Business Central. Tengingar- og auðkennisreitir eru áfram lokaðir fyrir Data.Records.Set.', Locked = true;
        WriteExpectedIsTxt: Label 'tafla sem notandinn má skrifa í með almennu Data-gerðunum', Locked = true;
        SetupNextStepTxt: Label 'Ask an administrator to make this setup change in Business Central. Connection and credential fields stay closed to Data.Records.Set.', Locked = true;
        WriteExpectedTxt: Label 'a table the user may write through the generic data types', Locked = true;
    begin
        // [SCENARIO] Foundation's setup refusal directs callers to an administrator, preserving direct Orchestrator hints.
        // PR #317 alignment | Time: independent of Today/WorkDate | Risk: Foundation #1764 bilingual refusal contract.
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        TempArgument.Init();
        TempArgument.Insert();

        Assert.IsTrue(TempArgument.IsTableWriteRestrictedForDataRecords(Database::"Job Queue Entry", false), 'Job Queue Entry write-restricted');
        Assert.AreEqual(JobQueueEntryWriteHintTxt, TempArgument.GetDedicatedMessageTypeHintForWrite(Database::"Job Queue Entry"), 'write companion hint');
        Assert.AreEqual(JobQueueEntryWriteHintTxt, TempArgument.GetDedicatedMessageTypeHintForField(Database::"Job Queue Entry", 1), 'field companion hint');

        TableName := TempArgument.GetTableName(Database::"Job Queue Entry");
        // The caller's old internal-table text must be replaced by the current setup-write refusal.
        BaseError := BaseRefusal(Database::"Job Queue Entry", TableName, true, LanguageId);
        if LanguageId = 1039 then begin
            ExpectedError := StrSubstNo(SetupErrorIsTxt, Database::"Job Queue Entry", TableName);
            ExpectedNextStep := SetupNextStepIsTxt;
            ExpectedWriteAccess := WriteExpectedIsTxt;
        end else begin
            ExpectedError := StrSubstNo(SetupErrorTxt, Database::"Job Queue Entry", TableName);
            ExpectedNextStep := SetupNextStepTxt;
            ExpectedWriteAccess := WriteExpectedTxt;
        end;
        Assert.AreEqual(ExpectedError, TempArgument.GetRestrictedTableErrorText(Database::"Job Queue Entry", BaseError, true), 'setup-write error has no companion suffix');

        TempArgument.RespondWithRestrictedTableError(Database::"Job Queue Entry", BaseError, true);
        ResponseJson := TempArgument.GetResponseJson();
        AssertErrorAndHint(ResponseJson, ExpectedError, ExpectedNextStep);
        Assert.IsTrue(ResponseJson.Get('code', ResponseToken), 'code missing');
        Assert.AreEqual('PermissionDenied', ResponseToken.AsValue().AsText(), 'ordinary write refusal code');
        Assert.IsTrue(ResponseJson.Get('expected', ResponseToken), 'expected missing');
        Assert.AreEqual(ExpectedWriteAccess, ResponseToken.AsValue().AsText(), 'expected write access');
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>
    /// Verifies Scheduled Task write denial and the Orchestrator.Status.Restart companion hint.
    /// </summary>
    [Test]
    procedure ScheduledTask_WriteHint()
    begin
        VerifyScheduledTask_WriteHint(1033);
    end;

    /// <summary>
    /// Verifies the same refusal and companion-hint contract in Icelandic.
    /// </summary>
    [Test]
    procedure ScheduledTask_WriteHint_Icelandic()
    begin
        VerifyScheduledTask_WriteHint(1039);
    end;

    local procedure VerifyScheduledTask_WriteHint(LanguageId: Integer)
    var
        TempArgument: Record "Message Argument ori" temporary;
        PreviousLanguage: Integer;
        TableName: Text;
        BaseError: Text;
        ExpectedError: Text;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        // [SCENARIO] Scheduled Task write block names Orchestrator.Status.Restart (no generic write)
        TempArgument.Init();
        TempArgument.Insert();

        Assert.IsTrue(TempArgument.IsTableWriteRestrictedForDataRecords(Database::"Scheduled Task", false), 'Scheduled Task write-restricted');
        Assert.AreEqual(ScheduledTaskWriteHintTxt, TempArgument.GetDedicatedMessageTypeHintForWrite(Database::"Scheduled Task"), 'write companion hint');
        Assert.AreEqual(ScheduledTaskWriteHintTxt, TempArgument.GetDedicatedMessageTypeHintForField(Database::"Scheduled Task", 1), 'field companion hint');

        TableName := TempArgument.GetTableName(Database::"Scheduled Task");
        if TableName = '' then
            TableName := 'Scheduled Task';
        BaseError := BaseRefusal(Database::"Scheduled Task", TableName, true, LanguageId);
        ExpectedError := WithCompanion(BaseError, ScheduledTaskWriteHintTxt, LanguageId);
        Assert.AreEqual(ExpectedError, TempArgument.GetRestrictedTableErrorText(Database::"Scheduled Task", BaseError, true), 'error text suffix');

        TempArgument.RespondWithRestrictedTableError(Database::"Scheduled Task", BaseError, true);
        AssertErrorAndHint(TempArgument.GetResponseJson(), ExpectedError, ScheduledTaskWriteHintTxt);
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>
    /// Verifies report preset read and write denials and their dedicated report companion hints.
    /// </summary>
    [Test]
    procedure ReportRequestPreset_ReadWriteHint()
    begin
        VerifyReportRequestPreset_ReadWriteHint(1033);
    end;

    /// <summary>
    /// Verifies the same refusal and companion-hint contract in Icelandic.
    /// </summary>
    [Test]
    procedure ReportRequestPreset_ReadWriteHint_Icelandic()
    begin
        VerifyReportRequestPreset_ReadWriteHint(1039);
    end;

    local procedure VerifyReportRequestPreset_ReadWriteHint(LanguageId: Integer)
    var
        TempArgument: Record "Message Argument ori" temporary;
        TempArgumentWrite: Record "Message Argument ori" temporary;
        PreviousLanguage: Integer;
        TableName: Text;
        BaseRead: Text;
        BaseWrite: Text;
        ExpectedRead: Text;
        ExpectedWrite: Text;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        // [SCENARIO] Report Request Preset ori read/write name Orchestrator.Report.Get/Run/SaveAs
        TempArgument.Init();
        TempArgument.Insert();

        Assert.IsTrue(TempArgument.IsTableReadRestrictedForDataRecords(Database::"Report Request Preset ori"), 'Preset read-restricted');
        Assert.IsTrue(TempArgument.IsTableWriteRestrictedForDataRecords(Database::"Report Request Preset ori", false), 'Preset write-restricted');
        Assert.AreEqual(ReportPresetHintTxt, TempArgument.GetDedicatedMessageTypeHintForRead(Database::"Report Request Preset ori"), 'read companion hint');
        Assert.AreEqual(ReportPresetHintTxt, TempArgument.GetDedicatedMessageTypeHintForWrite(Database::"Report Request Preset ori"), 'write companion hint');
        Assert.AreEqual(ReportPresetHintTxt, TempArgument.GetDedicatedMessageTypeHintForField(Database::"Report Request Preset ori", 1), 'field companion hint');

        TableName := TempArgument.GetTableName(Database::"Report Request Preset ori");
        BaseRead := BaseRefusal(Database::"Report Request Preset ori", TableName, false, LanguageId);
        ExpectedRead := WithCompanion(BaseRead, ReportPresetHintTxt, LanguageId);
        Assert.AreEqual(ExpectedRead, TempArgument.GetRestrictedTableErrorText(Database::"Report Request Preset ori", BaseRead, false), 'read error text suffix');
        TempArgument.RespondWithRestrictedTableError(Database::"Report Request Preset ori", BaseRead, false);
        AssertErrorAndHint(TempArgument.GetResponseJson(), ExpectedRead, ReportPresetHintTxt);

        // Separate temp record: Response Content blob does not reliably replace after
        // GetResponseJson/CalcFields, and a second Insert on the same temp table collides
        // on empty ID PK.
        TempArgumentWrite.Init();
        TempArgumentWrite.Insert();

        BaseWrite := BaseRefusal(Database::"Report Request Preset ori", TableName, true, LanguageId);
        ExpectedWrite := WithCompanion(BaseWrite, ReportPresetHintTxt, LanguageId);
        Assert.AreEqual(ExpectedWrite, TempArgumentWrite.GetRestrictedTableErrorText(Database::"Report Request Preset ori", BaseWrite, true), 'write error text suffix');
        TempArgumentWrite.RespondWithRestrictedTableError(Database::"Report Request Preset ori", BaseWrite, true);
        AssertErrorAndHint(TempArgumentWrite.GetResponseJson(), ExpectedWrite, ReportPresetHintTxt);
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>
    /// Verifies unrelated Customer records have no Orchestrator companion hints.
    /// </summary>
    [Test]
    procedure Customer_NoCompanionHints()
    begin
        VerifyCustomer_NoCompanionHints(1033);
    end;

    /// <summary>
    /// Verifies the same refusal and companion-hint contract in Icelandic.
    /// </summary>
    [Test]
    procedure Customer_NoCompanionHints_Icelandic()
    begin
        VerifyCustomer_NoCompanionHints(1039);
    end;

    local procedure VerifyCustomer_NoCompanionHints(LanguageId: Integer)
    var
        TempArgument: Record "Message Argument ori" temporary;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        // [SCENARIO] Companion hints must not fire for unrelated tables (Customer)
        TempArgument.Init();
        TempArgument.Insert();

        Assert.AreEqual('', TempArgument.GetDedicatedMessageTypeHintForRead(Database::Customer), 'no read companion hint');
        Assert.AreEqual('', TempArgument.GetDedicatedMessageTypeHintForWrite(Database::Customer), 'no write companion hint');
        Assert.AreEqual('', TempArgument.GetDedicatedMessageTypeHintForField(Database::Customer, 1), 'no field companion hint');
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>A caller without any Orchestrator permission set reads an unrelated table (English).</summary>
    [Test]
    procedure AC512_CallerWithoutAppSetsReadsCustomer()
    begin
        VerifyCallerReadsCustomer(1033);
    end;

    /// <summary>A caller without any Orchestrator permission set reads an unrelated table (Icelandic).</summary>
    [Test]
    procedure AC512_CallerWithoutAppSetsReadsCustomer_Icelandic()
    begin
        VerifyCallerReadsCustomer(1039);
    end;

    local procedure VerifyCallerReadsCustomer(LanguageId: Integer)
    var
        Customer: Record Customer;
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        ResponseText: Text;
    begin
        // [SCENARIO #512] The data guards run for every generic read, so they must not need a right from this app.
        // Report Data Restriction ori is single-instance: once a session has created it, Business Central does not check the
        // execute right again. AC512_AutomaticGuardSubscribersHaveInherentExecute does not depend on the test order.
        // [GIVEN] A customer, and a caller who has no execute right on any Orchestrator codeunit from a permission set.
        AssertRoleHasNoAppCodeunit(BifrostFullRoleTok);
        AssertRoleHasNoAppCodeunit(GuardCallerRoleTok);
        Customer.Init();
        Customer."No." := CopyStr(Format(CreateGuid(), 0, 3), 1, MaxStrLen(Customer."No."));
        Customer.Name := 'BIFT-512 guard caller';
        Customer.Insert(false);
        // [WHEN] The caller reads that customer with Data.Records.Get.
        RequestJson.Add('tableName', 'Customer');
        RequestJson.Add('tableView', StrSubstNo(CustomerViewTok, Customer."No."));
        ResponseJson := DispatchAsCaller("Message Type ori"::"Data.Records.Get", RequestJson, BifrostFullRoleTok, LanguageId);
        Customer.Delete(false);
        // [THEN] The record is returned.
        ResponseJson.WriteTo(ResponseText);
        AssertStatus(ResponseJson, 'Success');
        Assert.IsTrue(ResponseText.Contains(Customer."No."), 'The customer is returned: ' + ResponseText);
    end;

    /// <summary>The guards still refuse the closed tables and fields for that caller (English).</summary>
    [Test]
    procedure AC512_GuardsStillRefuseCallerWithoutAppSets()
    begin
        VerifyGuardsRefuseCaller(1033);
    end;

    /// <summary>The guards still refuse the closed tables and fields for that caller (Icelandic).</summary>
    [Test]
    procedure AC512_GuardsStillRefuseCallerWithoutAppSets_Icelandic()
    begin
        VerifyGuardsRefuseCaller(1039);
    end;

    local procedure VerifyGuardsRefuseCaller(LanguageId: Integer)
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        WritePolicy: Codeunit "Write Policy ori";
        TableNo: Integer;
        ClosedTables: List of [Integer];
        NotRefused: Text;
        PreviousLanguage: Integer;
        CustomerIsClosed: Boolean;
    begin
        // [SCENARIO #512] The right to run a guard is not a right to the data it guards.
        // [GIVEN] A caller without any Orchestrator permission set.
        AssertRoleHasNoAppCodeunit(BifrostFullRoleTok);
        AssertRoleHasNoAppCodeunit(GuardCallerRoleTok);
        ClosedTables.AddRange(Database::"Report Request Preset ori", Database::Origo.Bifrost.Orchestrator."Copy Table Run ori", Database::Origo.Bifrost.Orchestrator."Copy Table Run Issue ori", Database::Origo.Bifrost.Orchestrator."Copy Key Map ori");
        // [WHEN] The caller reads a closed table with Data.Records.Get. [THEN] The table is refused.
        foreach TableNo in ClosedTables do
            AssertReadRefused(TableNo, LanguageId);

        // [WHEN] The write policy is asked as that caller.
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        LowerToCaller(LowerPermissions, BifrostFullRoleTok);
        foreach TableNo in ClosedTables do
            if not WritePolicy.IsRecordsSetTableWriteRestricted(TableNo) then
                NotRefused += StrSubstNo(TableFieldTok, TableNo, 0);
        NotRefused += OpenField(WritePolicy, Database::"Scheduled Entry ori", 140);
        NotRefused += OpenField(WritePolicy, Database::"Scheduled Entry ori", 110);
        NotRefused += OpenField(WritePolicy, Database::"Scheduler Setup ori", 40);
        NotRefused += OpenField(WritePolicy, Database::"Copy Table Mapping ori", 22);
        NotRefused += OpenField(WritePolicy, Database::"Copy Value Map ori", 5);
        CustomerIsClosed := WritePolicy.IsFieldWriteRestrictedForDataRecords(Database::Customer, 2);
        RestorePermissions(LowerPermissions);
        GlobalLanguage(PreviousLanguage);
        // [THEN] Every guarded table and field is closed, and an unrelated field is not.
        Assert.AreEqual('', NotRefused, 'Guarded tables and fields stay closed (table/field)');
        Assert.IsFalse(CustomerIsClosed, 'An unrelated field stays open');
    end;

    /// <summary>Help.WhoAmI.Get answers for a caller without any Orchestrator permission set (English).</summary>
    [Test]
    procedure AC512_WhoAmIAnswersCallerWithoutAppSets()
    begin
        VerifyWhoAmIAnswersCaller(1033);
    end;

    /// <summary>Help.WhoAmI.Get answers for a caller without any Orchestrator permission set (Icelandic).</summary>
    [Test]
    procedure AC512_WhoAmIAnswersCallerWithoutAppSets_Icelandic()
    begin
        VerifyWhoAmIAnswersCaller(1039);
    end;

    local procedure VerifyWhoAmIAnswersCaller(LanguageId: Integer)
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        Contract: JsonObject;
        ContractText: Text;
        ResponseText: Text;
    begin
        // [SCENARIO #512] The Telegram field is added to the shared answer and help for every caller.
        // [GIVEN] A Bifrost user without any Orchestrator permission set.
        AssertRoleHasNoAppCodeunit(BifrostFullRoleTok);
        AssertRoleHasNoAppCodeunit(GuardCallerRoleTok);
        // [WHEN] The user asks who they are, and reads the contract of the type.
        ResponseJson := DispatchAsCaller("Message Type ori"::"Help.WhoAmI.Get", RequestJson, BifrostFullRoleTok, LanguageId);
        LowerToCaller(LowerPermissions, BifrostFullRoleTok);
        ContractMgt.GetContract("Message Type ori"::"Help.WhoAmI.Get", Contract);
        RestorePermissions(LowerPermissions);
        // [THEN] Both answer, with the field this app adds.
        AssertStatus(ResponseJson, 'Success');
        ResponseJson.WriteTo(ResponseText);
        Assert.IsTrue(ResponseText.Contains('"telegramChatId"'), 'The answer has the Telegram field');
        Contract.WriteTo(ContractText);
        Assert.IsTrue(ContractText.Contains('"telegramChatId"'), 'The help has the Telegram field');
    end;

    /// <summary>Every automatic subscriber of this app on Message Argument ori can run for any caller.</summary>
    [Test]
    procedure AC512_AutomaticGuardSubscribersHaveInherentExecute()
    var
        EventSubscription: Record "Event Subscription";
        CodeunitMetadata: Record "CodeUnit Metadata";
        Checked: List of [Integer];
        Missing: Text;
    begin
        // [SCENARIO #512] A new guard without the two properties fails here before it blocks a caller.
        // [GIVEN] The installed subscribers of this app on the Foundation table, without the manually bound ones.
        EventSubscription.SetRange("Publisher Object Type", EventSubscription."Publisher Object Type"::Table);
        EventSubscription.SetRange("Publisher Object ID", Database::"Message Argument ori");
        EventSubscription.SetFilter("Subscriber Instance", '<>%1', '*Manual*');
        if EventSubscription.FindSet() then
            repeat
                if not Checked.Contains(EventSubscription."Subscriber Codeunit ID") then
                    if CodeunitMetadata.Get(EventSubscription."Subscriber Codeunit ID") then
                        if CodeunitMetadata."App ID" = OrchestratorAppIdTok then begin
                            Checked.Add(CodeunitMetadata.ID);
                            Missing += MissingInherentExecute(CodeunitMetadata);
                        end;
            until EventSubscription.Next() = 0;
        // [THEN] The known guards were found, and none of them lacks a property.
        Assert.IsTrue(Checked.Contains(Codeunit::"WhoAmI Subscriber ori"), 'WhoAmI Subscriber ori was checked');
        Assert.IsTrue(Checked.Contains(Codeunit::"Report Data Restriction ori"), 'Report Data Restriction ori was checked');
        Assert.IsTrue(Checked.Contains(Codeunit::"Sched Field Restrict ori"), 'Sched Field Restrict ori was checked');
        // The report guard calls this codeunit for every table, so it needs the same right.
        CodeunitMetadata.Get(Codeunit::"Copy Mapping Check ori");
        Missing += MissingInherentExecute(CodeunitMetadata);
        Assert.AreEqual('', Missing, 'Codeunits without InherentPermissions = X and InherentEntitlements = X');
    end;

    local procedure MissingInherentExecute(CodeunitMetadata: Record "CodeUnit Metadata"): Text
    begin
        if CodeunitMetadata.InherentPermissions.Contains('X') and CodeunitMetadata.InherentEntitlements.Contains('X') then
            exit('');
        exit(StrSubstNo(CodeunitTok, CodeunitMetadata.ID, CodeunitMetadata.Name));
    end;

    local procedure OpenField(var WritePolicy: Codeunit "Write Policy ori"; TableNo: Integer; FieldNo: Integer): Text
    begin
        if WritePolicy.IsFieldWriteRestrictedForDataRecords(TableNo, FieldNo) then
            exit('');
        exit(StrSubstNo(TableFieldTok, TableNo, FieldNo));
    end;

    local procedure AssertReadRefused(TableNo: Integer; LanguageId: Integer)
    var
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        RequestJson.Add('tableNumber', TableNo);
        ResponseJson := DispatchAsCaller("Message Type ori"::"Data.Records.Get", RequestJson, BifrostFullRoleTok, LanguageId);
        AssertStatus(ResponseJson, 'Error');
        Assert.IsTrue(ResponseJson.Get('code', Token), 'code missing');
        Assert.AreEqual('PermissionDenied', Token.AsValue().AsText(), 'refusal code');
        Assert.IsTrue(ResponseJson.Get('error', Token), 'error missing');
        // The refusal of the guard names Data.Records.Get. A missing platform right would give another text.
        Assert.IsTrue(Token.AsValue().AsText().Contains('Data.Records.Get'), 'Refused by the guard: ' + Token.AsValue().AsText());
    end;

    local procedure AssertStatus(ResponseJson: JsonObject; Expected: Text)
    var
        Token: JsonToken;
        ResponseText: Text;
    begin
        ResponseJson.WriteTo(ResponseText);
        Assert.IsTrue(ResponseJson.Get('status', Token), 'status missing: ' + ResponseText);
        Assert.AreEqual(Expected, Token.AsValue().AsText(), 'status: ' + ResponseText);
    end;

    local procedure DispatchAsCaller(MessageType: Enum "Message Type ori"; RequestJson: JsonObject; Role: Code[20]; LanguageId: Integer) ResponseJson: JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Dispatch: Codeunit "Orch Dispatch Helper ori";
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(RequestJson);
        LowerToCaller(LowerPermissions, Role);
        Dispatch.ExecuteInLanguage(MessageType, TempArgument, LanguageId);
        RestorePermissions(LowerPermissions);
        ResponseJson := TempArgument.GetResponseJson();
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure LowerToCaller(var LowerPermissions: Codeunit "Library - Lower Permissions"; Role: Code[20])
    begin
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet(Role);
        LowerPermissions.AddPermissionSet(GuardCallerRoleTok);
        LowerPermissions.AddPermissionSet('LOGIN');
    end;

    local procedure RestorePermissions(var LowerPermissions: Codeunit "Library - Lower Permissions")
    begin
        LowerPermissions.StopLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
    end;

    local procedure AssertRoleHasNoAppCodeunit(Role: Code[20])
    var
        ExpandedPermission: Record "Expanded Permission";
    begin
        ExpandedPermission.SetRange("Role ID", Role);
        Assert.IsFalse(ExpandedPermission.IsEmpty(), 'The role exists: ' + Role);
        ExpandedPermission.SetRange("Object Type", ExpandedPermission."Object Type"::Codeunit);
        // Zero is the grant for all codeunits.
        ExpandedPermission.SetFilter("Object ID", '0|10035105..10035134|10035485..10035634');
        Assert.IsTrue(ExpandedPermission.IsEmpty(), 'The role grants no Orchestrator codeunit: ' + Role);
    end;

    local procedure BaseRefusal(TableNo: Integer; TableName: Text; IsWrite: Boolean; LanguageId: Integer): Text
    var
        WriteErr: Label 'Table %1 (%2) cannot be written via Data.Records.Set. This is an internal table.', Locked = true;
        ReadErr: Label 'Table %1 (%2) cannot be read via Data.Records.Get. This is an internal table.', Locked = true;
        WriteIsErr: Label 'Ekki er hægt að skrifa í töflu %1 (%2) með Data.Records.Set. Þetta er innri tafla.', Locked = true;
        ReadIsErr: Label 'Ekki er hægt að lesa töflu %1 (%2) með Data.Records.Get. Þetta er innri tafla.', Locked = true;
    begin
        if LanguageId = 1039 then begin
            if IsWrite then
                exit(StrSubstNo(WriteIsErr, TableNo, TableName));
            exit(StrSubstNo(ReadIsErr, TableNo, TableName));
        end;
        if IsWrite then
            exit(StrSubstNo(WriteErr, TableNo, TableName));
        exit(StrSubstNo(ReadErr, TableNo, TableName));
    end;

    local procedure WithCompanion(BaseError: Text; Hint: Text; LanguageId: Integer): Text
    begin
        if LanguageId = 1039 then
            exit(BaseError + ' Notaðu ' + Hint + '.');
        exit(BaseError + ' Use ' + Hint + '.');
    end;

    /// <summary>#530 AC1: preset BLOB and other-user keys open only in an approved setup window.</summary>
    [Test]
    procedure AC530_PresetActive()
    begin
        VerifySetupWrite530(false, 1);
    end;

    /// <summary>#530 AC2: without a setup window the preset refusal is unchanged.</summary>
    [Test]
    procedure AC530_PresetWithoutWindow()
    begin
        VerifySetupWrite530(false, 0);
    end;

    /// <summary>#530 AC2: an approved source loses preset writes when its window expires.</summary>
    [Test]
    procedure AC530_PresetExpired()
    begin
        VerifySetupWrite530(false, 2);
    end;

    /// <summary>#530 AC2: a source not approved in this window receives the existing preset refusal.</summary>
    [Test]
    procedure AC530_PresetUnapproved()
    begin
        VerifySetupWrite530(false, 3);
    end;

    /// <summary>#530 clarification 7: a Both table restriction still wins in setup mode.</summary>
    [Test]
    procedure AC530_PresetFieldAccess()
    begin
        VerifySetupWrite530(false, 4);
    end;

    /// <summary>#530 AC1/AC2 and clarification 7: exercise the real Data.Records.Set entry point and restore fixtures before assertions.</summary>
    internal procedure VerifySetupWrite530(Recipient: Boolean; Scenario: Integer)
    var
        TempSavedCoverage: Record "Change Log Setup (Table)" temporary;
        Entry: Record "Scheduled Entry ori";
        Preset: Record "Report Request Preset ori";
        CopyLib: Codeunit "Data Copy Tests ori";
        Base64Convert: Codeunit "Base64 Convert";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        KeyJson: JsonObject;
        Fields: JsonObject;
        Request: JsonObject;
        Baseline: JsonObject;
        Approval: JsonObject;
        ApprovalResponse: JsonObject;
        Response: JsonObject;
        Token: JsonToken;
        BaselineToken: JsonToken;
        OtherUser: Guid;
        Actual: Text;
        Written: Text;
        OldValue: Text;
        NewValue: Text;
        TableNo: Integer;
        HadChangeLog: Boolean;
        WasActivated: Boolean;
    begin
        // [GIVEN] A self-owned row and the ordinary refusal as the comparison contract.
        EndWindow530();
        Coverage530(TempSavedCoverage, true, HadChangeLog, WasActivated);
        OldValue := 'X530 original';
        NewValue := 'X530 replacement';
        OtherUser := CreateGuid();
        if Recipient then begin
            OldValue := 'x530-original@example.invalid';
            NewValue := 'x530-replacement@example.invalid';
            Entry."Notification Type" := Entry."Notification Type"::EMail;
            Entry.ID := CreateGuid();
            Entry."Notification Recipient" := CopyStr(OldValue, 1, MaxStrLen(Entry."Notification Recipient"));
            Entry.Insert(false);
            TableNo := Database::"Scheduled Entry ori";
            KeyJson.Add('ID', Format(Entry.ID, 0, 4));
            Fields.Add('NotificationRecipient', NewValue);
        end else begin
            Preset."Report ID" := Report::"Test Process Report";
            Preset."User Security ID" := OtherUser;
            Preset.Description := CopyStr(OldValue, 1, MaxStrLen(Preset.Description));
            Preset.SetRequestPageXml('<ReportParameters/>');
            Preset.Insert(false);
            TableNo := Database::"Report Request Preset ori";
            KeyJson.Add('ReportID', Preset."Report ID");
            KeyJson.Add('UserSecurityID', Format(OtherUser, 0, 4));
            Fields.Add('Description', NewValue);
            Fields.Add('RequestPageXML', Base64Convert.ToBase64('<ReportParameters><X530/></ReportParameters>'));
        end;
        Commit();
        Request := SetRequest530(TableNo, KeyJson, Fields);
        Baseline := CopyLib.MsgDispatchFrom("Message Type ori"::"Data.Records.Set", Request, false, 'X530-UNAPPROVED');
        if Scenario <> 0 then begin
            StartWindow530(Scenario = 2);
            if Scenario <> 3 then begin
                Approval.Add('action', 'Approve');
                ApprovalResponse := CopyLib.MsgDispatchFrom("Message Type ori"::"Session.Source.Approve", Approval, false, 'X530-APPROVED');
            end;
        end;
        if Scenario = 2 then
            Sleep(4000);
        if Scenario = 4 then
            FieldAccess530(TableNo, Recipient, false);
        // [WHEN] Dispatch as the same approved source, or as one never approved in this window.
        if Scenario = 3 then
            Response := CopyLib.MsgDispatchFrom("Message Type ori"::"Data.Records.Set", Request, false, 'X530-UNAPPROVED')
        else begin
            // An actual restricted permission identity, including only the published capability sets.
            if Scenario = 4 then begin
                LowerPermissions.StartLoggingNAVPermissions();
                LowerPermissions.SetExactPermissionSet('BIFROST Full ori');
                LowerPermissions.AddPermissionSet('BIFROST PlaybAdm ori');
                LowerPermissions.AddPermissionSet('BIFROST OrchMgt ori');
                LowerPermissions.AddPermissionSet('LOGIN');
            end;
            Response := CopyLib.MsgDispatchFrom("Message Type ori"::"Data.Records.Set", Request, false, 'X530-APPROVED');
            if Scenario = 4 then
                RestorePermissions(LowerPermissions);
        end;
        EndWindow530();
        if Scenario = 4 then
            FieldAccess530(TableNo, Recipient, true);
        // Restore fixtures before checking any response or read-back value.
        if Recipient then begin
            Entry.Get(Entry.ID);
            Actual := Entry."Notification Recipient";
            Entry.Delete(false);
        end else begin
            Preset.Get(Preset."Report ID", OtherUser);
            Actual := Preset.Description;
            Written := Preset.GetRequestPageXml();
            Preset.Delete(false);
        end;
        Commit();
        Coverage530(TempSavedCoverage, false, HadChangeLog, WasActivated);
        // [THEN] Active setup writes change the row; every refusal leaves the original intact.
        if Scenario = 1 then begin
            CopyLib.MsgAssertSuccess(ApprovalResponse);
            CopyLib.MsgAssertSuccess(Response);
            Assert.AreEqual(NewValue, Actual, 'The ordinary field was written');
            Assert.IsFalse(Response.Contains('nextStep'), 'No dedicated-type refusal hint remains on success');
            if not Recipient then begin
                Assert.AreEqual('<ReportParameters><X530/></ReportParameters>', Written, 'Base64 BLOB was saved for another user');
                Response.WriteTo(Written);
                Assert.IsFalse(Written.Contains('Description') or Written.Contains('RequestPageXML'), 'Read-restricted presets return keys only');
            end;
        end else begin
            AssertStatus(Response, 'Error');
            Assert.AreEqual(OldValue, Actual, 'Refused record is unchanged');
            if not Recipient then
                Assert.AreEqual('<ReportParameters/>', Written, 'Refused BLOB is unchanged');
            if Scenario <> 4 then begin
                Response.Get('code', Token);
                Baseline.Get('code', BaselineToken);
                Assert.AreEqual(BaselineToken.AsValue().AsText(), Token.AsValue().AsText(), 'Same refusal code');
                Response.Get('nextStep', Token);
                Baseline.Get('nextStep', BaselineToken);
                Assert.AreEqual(BaselineToken.AsValue().AsText(), Token.AsValue().AsText(), 'Same refusal hint');
            end else begin
                Response.Get('code', Token);
                Assert.AreEqual('PermissionDenied', Token.AsValue().AsText(), 'Explicit Field Access still wins');
            end;
        end;
    end;

    local procedure SetRequest530(TableNo: Integer; PrimaryKey: JsonObject; Fields: JsonObject) Request: JsonObject
    var
        Row: JsonObject;
        Rows: JsonArray;
    begin
        Row.Add('primaryKey', PrimaryKey);
        Row.Add('fields', Fields);
        Rows.Add(Row);
        Request.Add('tableId', TableNo);
        Request.Add('data', Rows);
    end;

    local procedure StartWindow530(ShortWindow: Boolean)
    var
        Wizard: TestPage "Setup Mode Wizard ori";
        ShortDuration: Duration;
    begin
        Wizard.OpenEdit();
        Wizard.Next.Invoke();
        if ShortWindow then begin
            ShortDuration := 3000;
            // TestPage must receive the duration text in the current server language.
            Wizard.SetupModeDuration.SetValue(Format(ShortDuration));
        end;
        Wizard.Finish.Invoke();
        Commit();
    end;

    local procedure EndWindow530()
    var
        Wizard: TestPage "Setup Mode Wizard ori";
    begin
        Wizard.OpenEdit();
        if Wizard.EndSetupMode.Enabled() then
            Wizard.EndSetupMode.Invoke()
        else
            Wizard.Close();
        Commit();
    end;

    local procedure FieldAccess530(TableNo: Integer; Recipient: Boolean; Remove: Boolean)
    var
        AccessRow: RecordRef;
        UserField: FieldRef;
        TableField: FieldRef;
        NumberField: FieldRef;
        Restriction: FieldRef;
    begin
        AccessRow.Open(10077889);
        UserField := AccessRow.Field(1);
        UserField.SetRange(UserSecurityId());
        TableField := AccessRow.Field(2);
        TableField.SetRange(TableNo);
        NumberField := AccessRow.Field(3);
        if Recipient then
            NumberField.SetRange(110)
        else
            NumberField.SetRange(0);
        if Remove then
            AccessRow.DeleteAll()
        else begin
            AccessRow.Field(1).Value := UserSecurityId();
            AccessRow.Field(2).Value := TableNo;
            if Recipient then
                AccessRow.Field(3).Value := 110
            else
                AccessRow.Field(3).Value := 0;
            Restriction := AccessRow.Field(10);
            if Recipient then
                Evaluate(Restriction, 'Write')
            else
                Evaluate(Restriction, 'Both');
            AccessRow.Insert();
        end;
        AccessRow.Close();
        Commit();
    end;
    /// <summary>#530 AC1: all seven copy mapping tables accept ordinary-field inserts in setup mode.</summary>
    [Test]
    procedure AC530_MappingTablesOrdinaryInserts()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        ValueMap: Record "Copy Value Map ori";
        ValueEntry: Record "Copy Value Map Entry ori";
        Route: Record "Copy Mapping Route ori";
        Condition: Record "Copy Mapping Route Cond ori";
        Target: Record "Copy Mapping Route Target ori";
        CopyLib: Codeunit "Data Copy Tests ori";
        PrimaryKey: JsonObject;
        Fields: JsonObject;
        Approval: JsonObject;
        Responses: List of [JsonObject];
        Response: JsonObject;
        MappingId: Guid;
        ReadBack: List of [Boolean];
        Found: Boolean;
    begin
        // [GIVEN] A fresh approved window; every row is written through Data.Records.Set.
        EndWindow530();
        MappingId := CreateGuid();
        StartWindow530(false);
        Approval.Add('action', 'Approve');
        Responses.Add(CopyLib.MsgDispatchFrom("Message Type ori"::"Session.Source.Approve", Approval, false, 'X530-APPROVED'));
        PrimaryKey.Add('ID', Format(MappingId, 0, 4));
        Fields.Add('Code', 'X530-MAPPING');
        Fields.Add('SourceTableID', Database::"Copy Marker Source ori");
        Fields.Add('DestinationTableID', Database::"Copy Marker Target ori");
        Responses.Add(CopyLib.MsgDispatchFrom("Message Type ori"::"Data.Records.Set", SetRequest530(Database::"Copy Table Mapping ori", PrimaryKey, Fields), false, 'X530-APPROVED'));
        Clear(PrimaryKey);
        Clear(Fields);
        PrimaryKey.Add('MappingID', Format(MappingId, 0, 4));
        PrimaryKey.Add('DestinationFieldID', 1);
        Fields.Add('SourceFieldID', 1);
        Responses.Add(CopyLib.MsgDispatchFrom("Message Type ori"::"Data.Records.Set", SetRequest530(Database::"Copy Field Rule ori", PrimaryKey, Fields), false, 'X530-APPROVED'));
        PrimaryKey.Remove('DestinationFieldID');
        PrimaryKey.Add('Code', 'X530-VALUE');
        Clear(Fields);
        Fields.Add('DefaultBehaviour', 'Fail');
        Responses.Add(CopyLib.MsgDispatchFrom("Message Type ori"::"Data.Records.Set", SetRequest530(Database::"Copy Value Map ori", PrimaryKey, Fields), false, 'X530-APPROVED'));
        PrimaryKey.Add('From', 'X530-FROM');
        Clear(Fields);
        Fields.Add('To', 'X530-TO');
        Responses.Add(CopyLib.MsgDispatchFrom("Message Type ori"::"Data.Records.Set", SetRequest530(Database::"Copy Value Map Entry ori", PrimaryKey, Fields), false, 'X530-APPROVED'));
        Clear(PrimaryKey);
        Clear(Fields);
        PrimaryKey.Add('RouterMappingID', Format(MappingId, 0, 4));
        PrimaryKey.Add('RouteNo_', 1);
        Fields.Add('Description', 'X530 route');
        Responses.Add(CopyLib.MsgDispatchFrom("Message Type ori"::"Data.Records.Set", SetRequest530(Database::"Copy Mapping Route ori", PrimaryKey, Fields), false, 'X530-APPROVED'));
        PrimaryKey.Add('LineNo_', 1);
        Clear(Fields);
        Fields.Add('ColumnNo_', 1);
        Responses.Add(CopyLib.MsgDispatchFrom("Message Type ori"::"Data.Records.Set", SetRequest530(Database::"Copy Mapping Route Cond ori", PrimaryKey, Fields), false, 'X530-APPROVED'));
        PrimaryKey.Remove('LineNo_');
        PrimaryKey.Add('Sequence', 1);
        Clear(Fields);
        Fields.Add('TargetMappingID', Format(MappingId, 0, 4));
        Responses.Add(CopyLib.MsgDispatchFrom("Message Type ori"::"Data.Records.Set", SetRequest530(Database::"Copy Mapping Route Target ori", PrimaryKey, Fields), false, 'X530-APPROVED'));
        EndWindow530();
        // [THEN] Read all seven inserts back in AL and remove the fixtures before assertions.
        ReadBack.Add(Mapping.Get(MappingId));
        ReadBack.Add(Rule.Get(MappingId, 1));
        ReadBack.Add(ValueMap.Get(MappingId, 'X530-VALUE'));
        ReadBack.Add(ValueEntry.Get(MappingId, 'X530-VALUE', 'X530-FROM'));
        ReadBack.Add(Route.Get(MappingId, 1));
        ReadBack.Add(Condition.Get(MappingId, 1, 1));
        ReadBack.Add(Target.Get(MappingId, 1, 1));
        if Mapping.Get(MappingId) then
            Mapping.Delete(true);
        Commit();
        foreach Response in Responses do
            CopyLib.MsgAssertSuccess(Response);
        foreach Found in ReadBack do
            Assert.IsTrue(Found, 'Each ordinary mapping row must be inserted');
    end;

    /// <summary>#530 AC3: run-state tables and owned system fields retain their exact refusal in setup mode.</summary>
    [Test]
    procedure AC530_RunStateAndSystemFieldsStayClosed()
    var
        TempSavedCoverage: Record "Change Log Setup (Table)" temporary;
        Mapping: Record "Copy Table Mapping ori";
        ValueMap: Record "Copy Value Map ori";
        Instance: Record "Playbook Instance ori";
        Entry: Record "Scheduled Entry ori";
        Setup: Record "Scheduler Setup ori";
        CopyLib: Codeunit "Data Copy Tests ori";
        WritePolicy: Codeunit "Write Policy ori";
        TableRef: RecordRef;
        Tables: List of [Integer];
        Baselines: List of [JsonObject];
        Responses: List of [JsonObject];
        CountsBefore: List of [Integer];
        CountsAfter: List of [Integer];
        Requests: List of [JsonObject];
        PrimaryKey: JsonObject;
        Fields: JsonObject;
        Approval: JsonObject;
        ApprovalResponse: JsonObject;
        Response: JsonObject;
        Baseline: JsonObject;
        Request: JsonObject;
        Token: JsonToken;
        BaselineToken: JsonToken;
        TableNo: Integer;
        Index: Integer;
        VersionBefore: Integer;
        VersionAfter: Integer;
        PendingBefore: Boolean;
        PendingAfter: Boolean;
        OwnerBefore: Guid;
        OwnerAfter: Guid;
        InitiatorAfter: Guid;
        EntryUserAfter: Text;
        SetupUserBefore: Text;
        SetupUserAfter: Text;
        SetupCreated: Boolean;
        SystemFieldRestricted: Boolean;
        HadChangeLog: Boolean;
        WasActivated: Boolean;
    begin
        // [GIVEN] Self-owned fixtures and the existing refusal for every closed field/table.
        EndWindow530();
        Coverage530(TempSavedCoverage, true, HadChangeLog, WasActivated);
        Mapping.ID := CreateGuid();
        Mapping.Code := 'X530-CLOSED';
        Mapping.Insert(true);
        ValueMap."Mapping ID" := Mapping.ID;
        ValueMap.Code := 'X530-CLOSED';
        ValueMap.Insert(true);
        Mapping.Get(Mapping.ID);
        VersionBefore := Mapping.Version;
        OwnerBefore := Mapping.SystemModifiedBy;
        PendingBefore := ValueMap."Version Pending";
        Instance.ID := CreateGuid();
        Instance.Insert(false);
        Entry.ID := CreateGuid();
        Entry.Insert(false);
        if not Setup.Get('') then begin
            Setup.Init();
            Setup.Insert(false);
            SetupCreated := true;
        end;
        SetupUserBefore := Setup."Job Queue User ID";
        Commit();
        Tables.AddRange(Database::"Playbook Wait ori", Database::"Playbook Confirm File ori",
            Database::Origo.Bifrost.Orchestrator."Copy Table Run ori", Database::Origo.Bifrost.Orchestrator."Copy Table Run Issue ori",
            Database::Origo.Bifrost.Orchestrator."Copy Key Map ori");
        foreach TableNo in Tables do begin
            TableRef.Open(TableNo);
            CountsBefore.Add(TableRef.Count());
            TableRef.Close();
            Clear(PrimaryKey);
            Clear(Fields);
            PrimaryKey.Add('ID', Format(CreateGuid(), 0, 4));
            Fields.Add('Description', 'X530');
            Requests.Add(SetRequest530(TableNo, PrimaryKey, Fields));
        end;
        AddClosedField530(Requests, Database::"Copy Table Mapping ori", 'ID', Format(Mapping.ID, 0, 4), 'Version', 42);
        // Foundation accepts and ignores system fields in Data.Records.Set; the public write-policy probe below checks the app guard.
        PrimaryKey.Remove('ID');
        PrimaryKey.Add('MappingID', Format(Mapping.ID, 0, 4));
        PrimaryKey.Add('Code', ValueMap.Code);
        Clear(Fields);
        Fields.Add('VersionPending', not PendingBefore);
        Requests.Add(SetRequest530(Database::"Copy Value Map ori", PrimaryKey, Fields));
        AddClosedField530(Requests, Database::"Playbook Instance ori", 'ID', Format(Instance.ID, 0, 4), 'InitiatedBy', Format(CreateGuid(), 0, 4));
        AddClosedField530(Requests, Database::"Scheduled Entry ori", 'ID', Format(Entry.ID, 0, 4), 'JobQueueUserID', 'X530');
        AddClosedField530(Requests, Database::"Scheduler Setup ori", 'PrimaryKey', '', 'JobQueueUserID', 'X530');
        foreach Request in Requests do
            Baselines.Add(CopyLib.MsgDispatchFrom("Message Type ori"::"Data.Records.Set", Request, false, 'X530-APPROVED'));
        StartWindow530(false);
        Approval.Add('action', 'Approve');
        ApprovalResponse := CopyLib.MsgDispatchFrom("Message Type ori"::"Session.Source.Approve", Approval, false, 'X530-APPROVED');
        // [WHEN] Repeat each write as an approved source in this setup window.
        foreach Request in Requests do
            Responses.Add(CopyLib.MsgDispatchFrom("Message Type ori"::"Data.Records.Set", Request, false, 'X530-APPROVED'));
        SystemFieldRestricted := WritePolicy.IsFieldWriteRestrictedForDataRecords(Database::"Copy Table Mapping ori", 2000000004);
        EndWindow530();
        foreach TableNo in Tables do begin
            TableRef.Open(TableNo);
            CountsAfter.Add(TableRef.Count());
            TableRef.Close();
        end;
        Mapping.Get(Mapping.ID);
        VersionAfter := Mapping.Version;
        OwnerAfter := Mapping.SystemModifiedBy;
        ValueMap.Get(Mapping.ID, ValueMap.Code);
        PendingAfter := ValueMap."Version Pending";
        Instance.Get(Instance.ID);
        InitiatorAfter := Instance."Initiated By";
        Instance.Delete(false);
        Entry.Get(Entry.ID);
        EntryUserAfter := Entry."Job Queue User ID";
        Entry.Delete(false);
        Setup.Get('');
        SetupUserAfter := Setup."Job Queue User ID";
        if SetupCreated then
            Setup.Delete(false);
        Mapping.Delete(true);
        Commit();
        Coverage530(TempSavedCoverage, false, HadChangeLog, WasActivated);
        // [THEN] Every refusal has the same code/hint and every seeded value is unchanged.
        CopyLib.MsgAssertSuccess(ApprovalResponse);
        for Index := 1 to Responses.Count() do begin
            Responses.Get(Index, Response);
            Baselines.Get(Index, Baseline);
            AssertStatus(Response, 'Error');
            Response.Get('code', Token);
            if Index in [6, 7, 8] then
                Assert.AreEqual('InvalidParameter', Token.AsValue().AsText(), 'Fields without a dedicated hint retain the existing non-writable-field refusal')
            else
                Assert.AreEqual('PermissionDenied', Token.AsValue().AsText(), 'The guard, not BC validation, refused the write');
            Baseline.Get('code', BaselineToken);
            Assert.AreEqual(BaselineToken.AsValue().AsText(), Token.AsValue().AsText(), 'The existing refusal code is retained');
            Response.Get('nextStep', Token);
            Baseline.Get('nextStep', BaselineToken);
            Assert.AreEqual(BaselineToken.AsValue().AsText(), Token.AsValue().AsText(), 'The existing refusal hint is retained');
        end;
        for Index := 1 to CountsBefore.Count() do
            Assert.AreEqual(CountsBefore.Get(Index), CountsAfter.Get(Index), 'No run-state row was written');
        Assert.AreEqual(VersionBefore, VersionAfter, 'Version unchanged');
        Assert.AreEqual(OwnerBefore, OwnerAfter, 'Mapping owner unchanged');
        Assert.IsTrue(SystemFieldRestricted, 'The mapping system field remains closed by the public write policy');
        Assert.AreEqual(PendingBefore, PendingAfter, 'Version Pending unchanged');
        Assert.IsTrue(IsNullGuid(InitiatorAfter), 'Initiated By unchanged');
        Assert.AreEqual('', EntryUserAfter, 'Entry run-as unchanged');
        Assert.AreEqual(SetupUserBefore, SetupUserAfter, 'Setup run-as unchanged');
    end;

    local procedure AddClosedField530(var Requests: List of [JsonObject]; TableNo: Integer; KeyName: Text; KeyValue: Text; FieldName: Text; Value: Variant)
    var
        PrimaryKey: JsonObject;
        Fields: JsonObject;
    begin
        PrimaryKey.Add(KeyName, KeyValue);
        Fields.Add(FieldName, Format(Value, 0, 9));
        Requests.Add(SetRequest530(TableNo, PrimaryKey, Fields));
    end;
    local procedure Coverage530(var TempSaved: Record "Change Log Setup (Table)" temporary; Enable: Boolean; var HadSetup: Boolean; var WasActivated: Boolean)
    var
        Setup: Record "Change Log Setup";
        Coverage: Record "Change Log Setup (Table)";
        Tables: List of [Integer];
        TableNo: Integer;
    begin
        Tables.AddRange(Database::"Copy Table Mapping ori", Database::"Copy Value Map ori", Database::"Playbook Instance ori",
            Database::"Scheduled Entry ori", Database::"Scheduler Setup ori");
        if Enable then begin
            HadSetup := Setup.Get();
            if not HadSetup then begin
                Setup.Init();
                Setup.Insert(true);
            end;
            WasActivated := Setup."Change Log Activated";
            Setup."Change Log Activated" := true;
            Setup.Modify(true);
            foreach TableNo in Tables do begin
                if Coverage.Get(TableNo) then begin
                    TempSaved := Coverage;
                    TempSaved.Insert();
                end else begin
                    Coverage.Init();
                    Coverage."Table No." := TableNo;
                    Coverage.Insert(true);
                end;
                Coverage."Log Insertion" := Coverage."Log Insertion"::"All Fields";
                Coverage."Log Modification" := Coverage."Log Modification"::"All Fields";
                Coverage.Modify(true);
            end;
        end else begin
            foreach TableNo in Tables do
                if TempSaved.Get(TableNo) then begin
                    Coverage.Get(TableNo);
                    Coverage.TransferFields(TempSaved, false);
                    Coverage.Modify(true);
                end else
                    if Coverage.Get(TableNo) then
                        Coverage.Delete(true);
            Setup.Get();
            if HadSetup then begin
                Setup."Change Log Activated" := WasActivated;
                Setup.Modify(true);
            end else
                Setup.Delete(true);
        end;
        Commit();
    end;
}
