/// <summary>
/// Shared logic of the Orchestrator.CopyMapping.* and Orchestrator.CopyRun.Get message types (#285): owner-only
/// resolution, one isolated Codeunit.Run around the copy engine, and JSON built from counts, codes and field names.
/// No source or target value, key or SystemId is ever read into a response.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.IO;
using System.Reflection;

codeunit 10035488 "Copy Msg Common ori"
{
    Access = Internal;
    SingleInstance = true;
    Permissions =
        tabledata "Copy Table Mapping ori" = R,
        tabledata "Copy Table Run ori" = R,
        tabledata "Copy Table Run Issue ori" = R,
        tabledata "Copy Field Rule ori" = R,
        tabledata Field = R;

    trigger OnRun()
    var
        Engine: Codeunit "Internal Copy Table ori";
        Locked: Boolean;
    begin
        case WorkOp of
            1:
                Engine.CheckSchema(WorkMappingId);
            2:
                begin
                    Engine.Preview(WorkMappingId, WorkTrial, WorkOmitCommit, WorkInserted, WorkModified, WorkSkipped, TempWorkIssues);
                    TempWorkIssues.SetRange(Code, TempWorkIssues.Code::RecordLocked);
                    Locked := not TempWorkIssues.IsEmpty();
                    // This codeunit is single instance: the filter must not outlive the call, also when it is refused.
                    TempWorkIssues.Reset();
                    if Locked then
                        RaiseCode('RecordLocked', '');
                end;
            3:
                Engine.Execute(WorkMappingId, WorkResumeId, WorkOmitCommit, WorkRun);
            4:
                WorkJobId := Engine.EnqueueConfirmed(WorkMappingId, WorkVersion);
        end;
    end;

    /// <summary>
    /// Finds the caller's own mapping by code or id; a missing and a foreign mapping answer identically. A code wins over an id.
    /// RunLookup is true for Orchestrator.CopyRun.Get, where a run can also be named.
    /// </summary>
    internal procedure ResolveMapping(var Argument: Record "Message Argument ori"; RequestJson: JsonObject; var Mapping: Record "Copy Table Mapping ori"; RunLookup: Boolean): Boolean
    var
        MappingCheck: Codeunit "Copy Mapping Check ori";
        MappingCode: Text;
        IdText: Text;
        MappingGuid: Guid;
        Found: Boolean;
    begin
        MappingCode := ReadKey(RequestJson, 'code');
        if MappingCode = '' then
            IdText := ReadKey(RequestJson, 'id');
        if (MappingCode = '') and (IdText = '') then begin
            if RunLookup then
                Argument.RespondWithError("Bifrost Error Code ori"::MissingParameter, MissingCodeErr, 'code', '', CodeExpectedTok, MissingRunKeyNextTok)
            else
                Argument.RespondWithError("Bifrost Error Code ori"::MissingParameter, MissingCodeErr, 'code', '', CodeExpectedTok, MissingCodeNextTok);
            exit(false);
        end;
        if MappingCode <> '' then begin
            Mapping.SetRange(SystemModifiedBy, MappingCheck.GetCallerUserSecurityId());
            Mapping.SetRange(Code, CopyStr(MappingCode, 1, MaxStrLen(Mapping.Code)));
            Found := Mapping.FindFirst();
        end else begin
            if not Evaluate(MappingGuid, IdText) then begin
                Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, IdNotGuidErr, 'id', IdText, IdExpectedTok, IdNextTok);
                exit(false);
            end;
            Found := Mapping.Get(MappingGuid);
        end;
        if Found then
            Found := Mapping.SystemModifiedBy = MappingCheck.GetCallerUserSecurityId();
        if not Found then begin
            if IdText <> '' then
                Argument.RespondWithError("Bifrost Error Code ori"::RecordNotFound, NotFoundErr, 'id', IdText, OwnIdExpectedTok, NotFoundNextTok)
            else
                RespondNotFound(Argument);
            exit(false);
        end;
        exit(true);
    end;

    /// <summary>The text of a lookup key; empty when the key is absent or null. An object or array is returned as its JSON.</summary>
    local procedure ReadKey(RequestJson: JsonObject; KeyName: Text) Value: Text
    var
        Token: JsonToken;
    begin
        if not RequestJson.Get(KeyName, Token) then
            exit('');
        if not Token.IsValue() then begin
            Token.WriteTo(Value);
            exit(Value);
        end;
        if Token.AsValue().IsNull() then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    /// <summary>The errors of the mapping lookup by code or id, for the help of the types that use ResolveMapping.</summary>
    internal procedure AddLookupErrors(var Errors: JsonArray)
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::MissingParameter, 'code or id is missing.', 'Neither code nor id is sent, or both are empty.', 'Send the code of your own copy mapping in code, or its ID in id.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, 'id: not a GUID.', 'id is sent without code and its value is not a GUID.', 'Send the mapping ID as a GUID in id, or send code.');
    end;

    /// <summary>#551: the refusals that the start checks of Preview, Run and Enqueue share, for the help. SetupModeRequired and ForegroundOnly have another fix for Enqueue, so each type adds them itself.</summary>
    internal procedure AddStartErrors(var Errors: JsonArray)
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        SourceFilterErrorLbl: Label 'sourceFilter: missing, not allowed or not in the right form.', Locked = true;
        SourceFilterCauseLbl: Label 'A mapping with the source kind Data Exchange Line has no sourceFilter, or its sourceFilter is not an object with exactly one key, dataExchEntryNo, holding a whole number from 1 to 2147483647. Or sourceFilter was sent for a mapping with a table source.', Locked = true;
        SourceFilterFixLbl: Label 'For a Data Exchange Line mapping send {"dataExchEntryNo": n}. For a table source leave sourceFilter out.', Locked = true;
        EntryErrorLbl: Label 'sourceFilter: the Data Exchange entry was not found.', Locked = true;
        EntryCauseLbl: Label 'The entry does not exist, another user created it, or it belongs to another definition than the mapping. The answer is the same as for a mapping that was not found.', Locked = true;
        EntryFixLbl: Label 'Send the number of an entry that you imported yourself with the definition of the mapping.', Locked = true;
        ClassificationErrorLbl: Label 'ClassificationFailed: the protection check failed.', Locked = true;
        ClassificationCauseLbl: Label 'The check that decides whether the tables and fields of the mapping are protected ended with an error.', Locked = true;
        ClassificationFixLbl: Label 'Ask the administrator of the app that owns the table.', Locked = true;
        RuleErrorLbl: Label 'ParameterUnknown: a stored field rule with a parameter is not valid.', Locked = true;
        RuleCauseLbl: Label 'A field rule with Value Source Parameter also has a Source Field ID, or its parameter name is empty, longer than 100 characters or has other characters than letters, digits and underscore. The parameters in the request are not the cause. Preview and Run answer this only for a child mapping or a route target; a rule of the mapping itself gives InvalidParameter with ParameterType there.', Locked = true;
        RuleFixLbl: Label 'Correct the field rule with Data.Records.Set and send the call again.', Locked = true;
        FailedErrorLbl: Label 'Failed: the operation ended with an error that has no name of its own.', Locked = true;
        FailedCauseLbl: Label 'Business Central stopped the operation, for example because of a missing permission. The reason is left out because it can contain values from a row.', Locked = true;
        FailedFixLbl: Label 'Check your permissions and the mapping with a Preview at level schema. Contact the administrator if the error stays.', Locked = true;
    begin
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, SourceFilterErrorLbl, SourceFilterCauseLbl, SourceFilterFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::RecordNotFound, EntryErrorLbl, EntryCauseLbl, EntryFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, ClassificationErrorLbl, ClassificationCauseLbl, ClassificationFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, RuleErrorLbl, RuleCauseLbl, RuleFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, FailedErrorLbl, FailedCauseLbl, FailedFixLbl);
    end;

    /// <summary>#551: the setup mode refusals of Preview and Run, for the help.</summary>
    internal procedure AddForegroundErrors(var Errors: JsonArray)
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        SetupErrorLbl: Label 'SetupModeRequired: the mapping is restricted and setup mode is off.', Locked = true;
        SetupCauseLbl: Label 'The mapping reads a protected source or writes a restricted target, itself or through a mapping that belongs to it, and setup mode is off.', Locked = true;
        SetupFixLbl: Label 'Turn on setup mode and send the same call again.', Locked = true;
        ForegroundErrorLbl: Label 'ForegroundOnly: setup mode is on and the call runs in a background session.', Locked = true;
        ForegroundCauseLbl: Label 'While setup mode is on, a copy mapping is checked and copied in a foreground session only. A job queue entry is a background session.', Locked = true;
        ForegroundFixLbl: Label 'Send the call from a foreground session, or turn off setup mode if the mapping is not restricted.', Locked = true;
    begin
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, SetupErrorLbl, SetupCauseLbl, SetupFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, ForegroundErrorLbl, ForegroundCauseLbl, ForegroundFixLbl);
    end;

    /// <summary>
    /// #354 (ruling 7806172738 point 4): reads sourceFilter with a dedicated reader and sets the engine's entry, then runs the header-only
    /// owner and Def Code check before any Data Exch. Field read. A Data Exchange Line mapping needs exactly {"dataExchEntryNo": 1..2147483647};
    /// a table mapping takes no sourceFilter at all. Returns false after answering (InvalidParameter or RecordNotFound).
    /// </summary>
    internal procedure ReadSourceFilter(var Argument: Record "Message Argument ori"; RequestJson: JsonObject; Mapping: Record "Copy Table Mapping ori"; var EntryNo: Integer): Boolean
    var
        MappingCheck: Codeunit "Copy Mapping Check ori";
        Engine: Codeunit "Internal Copy Table ori";
        Token: JsonToken;
        Present: Boolean;
    begin
        EntryNo := 0;
        Engine.SetDataExchEntry(0);
        Present := RequestJson.Get('sourceFilter', Token);
        if not MappingCheck.IsDataExch(Mapping) then begin
            if Present then begin
                Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, SourceFilterTableErr, SourceFilterTok, '', SourceFilterTableExpectedTok, SourceFilterTableNextTok);
                exit(false);
            end;
            exit(true);
        end;
        if not Present then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, SourceFilterMissingErr, SourceFilterTok, '', SourceFilterExpectedTok, SourceFilterNextTok);
            exit(false);
        end;
        if not TryReadEntryNo(Token, EntryNo) then begin
            EntryNo := 0;
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, SourceFilterShapeErr, SourceFilterTok, '', SourceFilterExpectedTok, SourceFilterNextTok);
            exit(false);
        end;
        Engine.SetDataExchEntry(EntryNo);
        if not Engine.DataExchEntryAccessible(Mapping) then begin
            Engine.SetDataExchEntry(0);
            RespondNotFound(Argument);
            exit(false);
        end;
        exit(true);
    end;

    /// <summary>#354: true only for an object with exactly one key dataExchEntryNo holding an unquoted JSON integer from 1 to 2147483647.</summary>
    local procedure TryReadEntryNo(Token: JsonToken; var EntryNo: Integer): Boolean
    var
        Filter: JsonObject;
        Value: JsonToken;
        Written: Text;
        Digit: Integer;
        Big: BigInteger;
    begin
        if not Token.IsObject() then
            exit(false);
        Filter := Token.AsObject();
        if (Filter.Keys().Count() <> 1) or not Filter.Get(EntryNoKeyTok, Value) then
            exit(false);
        if not Value.IsValue() then
            exit(false);
        if Value.AsValue().IsNull() then
            exit(false);
        Value.WriteTo(Written);
        if (StrLen(Written) < 1) or (StrLen(Written) > 10) then
            exit(false);
        for Digit := 1 to StrLen(Written) do
            if not (Written[Digit] in ['0' .. '9']) then
                exit(false);
        if Written[1] = '0' then
            exit(false);
        if not Evaluate(Big, Written, 9) then
            exit(false);
        if (Big < 1) or (Big > 2147483647) then
            exit(false);
        EntryNo := Big;
        exit(true);
    end;

    /// <summary>
    /// #354 (ruling 7806172738 point 3): the confirmed version. A table mapping uses its Version; a Data Exchange Line mapping binds the
    /// entry too: ((Version - 1) * 1000000007 + EntryNo) mod 2147483647 + 1, so a Preview of one entry never confirms a Run of another.
    /// </summary>
    internal procedure ScopedVersion(Mapping: Record "Copy Table Mapping ori"; EntryNo: Integer): Integer
    var
        MappingCheck: Codeunit "Copy Mapping Check ori";
        Value: BigInteger;
    begin
        if not MappingCheck.IsDataExch(Mapping) then
            exit(Mapping.Version);
        Value := Mapping.Version;
        Value := ((Value - 1) * 1000000007 + EntryNo) mod 2147483647 + 1;
        exit(Value);
    end;

    /// <summary>#353 (ruling 7781981424 point 1): help note shared by Preview, Run and Enqueue on how Data Exchange Line column values reach the rules.</summary>
    internal procedure DataExchangeNotes(): Text
    begin
        exit(' ' + DataExchangeHelpTok + ' ' + AtomicHelpTok + ' ' + LineSamplesLbl + ' ' + RouteIssueHelpTok + ' ' + CalculatedSourceHelpTok);
    end;

    internal procedure RespondNotFound(var Argument: Record "Message Argument ori")
    begin
        Argument.RespondWithError("Bifrost Error Code ori"::RecordNotFound, NotFoundErr, 'code', '', CodeExpectedTok, NotFoundNextTok);
    end;

    /// <summary>Returns a stable value-free refusal for classifier failures before the native-write boundary.</summary>
    internal procedure CheckClassification(var Argument: Record "Message Argument ori"; Mapping: Record "Copy Table Mapping ori"): Boolean
    begin
        WorkFailure := '';
        ClearLastError();
        if TryClassify(Mapping) then
            exit(true);
        ClearLastError();
        RespondCode(Argument, ClassifierCode());
        exit(false);
    end;

    [TryFunction]
    local procedure TryClassify(Mapping: Record "Copy Table Mapping ori")
    var
        MappingCheck: Codeunit "Copy Mapping Check ori";
    begin
        MappingCheck.IsRestrictedMapping(Mapping);
    end;

    /// <summary>#498: the code of a protection check that did not answer: a lock, or a failed check.</summary>
    local procedure ClassifierCode(): Text
    begin
        if WorkFailure = 'RecordLocked' then
            exit(WorkFailure);
        exit('ClassificationFailed');
    end;

    /// <summary>#498: true for the platform codes of a deadlock and a lock timeout, recorded with two sessions on BC 29. The code is not translated; the error text is never read.</summary>
    internal procedure IsLockCode(ErrorCode: Text): Boolean
    begin
        exit(ErrorCode in ['NDBCS:Deadlock', 'NDBCS:LockTimeout']);
    end;

    /// <summary>#498: the next step of a run that a lock ended; empty for every other run.</summary>
    internal procedure LockNextStep(CopyRun: Record "Copy Table Run ori"): Text
    begin
        if (CopyRun."Issue Code" <> CopyRun."Issue Code"::RecordLocked) or not (CopyRun.Status in [CopyRun.Status::Stopped, CopyRun.Status::Failed]) then
            exit('');
        if CopyRun.Atomic then
            exit(LockedAtomicNextTok);
        exit(StrSubstNo(LockedResumeNextTok, Format(CopyRun.ID, 0, 4)));
    end;

    /// <summary>#498: the next step of a job that a lock stopped before its run began.</summary>
    internal procedure LockedJobNextStep(): Text
    begin
        exit(LockedJobNextTok);
    end;

    /// <summary>Classifies the queue decision and answers every classifier failure with its stable code.</summary>
    internal procedure CheckQueueClassification(var Argument: Record "Message Argument ori"; Mapping: Record "Copy Table Mapping ori"): Boolean
    var
        SetupMode: Codeunit "Bifrost Setup Mode ori";
        Restricted: Boolean;
    begin
        WorkFailure := '';
        ClearLastError();
        if not TryQueueClassification(Mapping, Restricted) then begin
            ClearLastError();
            RespondCode(Argument, ClassifierCode());
            exit(false);
        end;
        if not Restricted then
            exit(true);
        if SetupMode.IsActive() then
            RespondCode(Argument, 'ForegroundOnly')
        else
            RespondCode(Argument, 'SetupModeRequired');
        exit(false);
    end;

    [TryFunction]
    local procedure TryQueueClassification(Mapping: Record "Copy Table Mapping ori"; var Restricted: Boolean)
    var
        MappingCheck: Codeunit "Copy Mapping Check ori";
    begin
        Restricted := MappingCheck.IsRestrictedMapping(Mapping);
    end;

    /// <summary>Next step of a clean Preview (#349, ruling 7692003213 point 3): Run up to the foreground cap; above it Enqueue for an open mapping, the slice text for a restricted one.</summary>
    internal procedure CleanPreviewNextStep(Mapping: Record "Copy Table Mapping ori"; Children: List of [Guid]; ExpectedCount: Integer): Text
    begin
        if ExpectedCount <= ForegroundCap() then
            exit('Orchestrator.CopyMapping.Run');
        if IsRestrictedOrUnknown(Mapping, Children) then
            exit(SliceNextTok);
        exit('Orchestrator.CopyMapping.Enqueue');
    end;

    /// <summary>Run above the foreground cap: UseEnqueue; the next step names Enqueue only for an open mapping, else the slice text.</summary>
    internal procedure RespondTooManyRows(var Argument: Record "Message Argument ori"; Mapping: Record "Copy Table Mapping ori")
    var
        NoChildren: List of [Guid];
    begin
        if IsRestrictedOrUnknown(Mapping, NoChildren) then
            Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(RefusedErr, 'UseEnqueue'), 'code', 'UseEnqueue', '', SliceNextTok)
        else
            RespondCode(Argument, 'UseEnqueue');
    end;

    /// <summary>Most restrictive class over the mapping and its children; a classifier failure counts as restricted (fail closed).</summary>
    local procedure IsRestrictedOrUnknown(Mapping: Record "Copy Table Mapping ori"; Children: List of [Guid]): Boolean
    var
        Restricted: Boolean;
    begin
        ClearLastError();
        if not TryClassifyTree(Mapping, Children, Restricted) then begin
            ClearLastError();
            exit(true);
        end;
        exit(Restricted);
    end;

    [TryFunction]
    local procedure TryClassifyTree(Mapping: Record "Copy Table Mapping ori"; Children: List of [Guid]; var Restricted: Boolean)
    var
        Child: Record "Copy Table Mapping ori";
        MappingCheck: Codeunit "Copy Mapping Check ori";
        ChildId: Guid;
    begin
        Restricted := MappingCheck.IsRestrictedMapping(Mapping);
        foreach ChildId in Children do
            if not Restricted then
                if Child.Get(ChildId) then
                    Restricted := MappingCheck.IsRestrictedMapping(Child);
    end;

    /// <summary>Checks effective posting options and delete permission before Preview or Run can enter any write path.</summary>
    internal procedure CheckPosting(var Argument: Record "Message Argument ori"; Mapping: Record "Copy Table Mapping ori"): Boolean
    var
        Code: Text;
    begin
        ClearRaisedCode();
        if TryCheckPosting(Mapping) then
            exit(true);
        Code := RaisedCode();
        ClearLastError();
        if Code = '' then
            Code := 'Policy';
        RespondCode(Argument, Code);
        exit(false);
    end;

    [TryFunction]
    local procedure TryCheckPosting(Mapping: Record "Copy Table Mapping ori")
    var
        PostingCheck: Codeunit "Copy Mapping Check ori";
    begin
        PostingCheck.CheckPostingConfiguration(Mapping);
    end;

    /// <summary>Validates request parameters without writes and reports only the offending name.</summary>
    internal procedure ReadParameters(var Argument: Record "Message Argument ori"; Request: JsonObject; MappingId: Guid): Boolean
    var
        Parameters: Codeunit "Copy Parameters ori";
        Name: Text;
        Code: Text;
        ParameterErr: Label '%1: parameter %2 was refused; nothing was written.', Comment = '%1 = code, %2 = parameter name, is-IS=%1: viðfangi %2 var hafnað; engu var skrifað.';
        ParameterNextLbl: Label 'Supply exactly the named scalar parameters with the types required by their transformations and target fields.', Comment = 'is-IS=Sendu nákvæmlega skráð einföld viðföng með þeim tegundum sem umbreytingar og markreitir krefjast.';
    begin
        if TryReadParameters(Request, MappingId) then
            exit(true);
        ClearLastError();
        Code := Parameters.GetFailure(Name);
        if Code = '' then
            Code := 'ParameterType';
        Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(ParameterErr, Code, Name), Name, '', '', ParameterNextLbl);
        Parameters.Reset();
        exit(false);
    end;

    [TryFunction]
    local procedure TryReadParameters(Request: JsonObject; MappingId: Guid)
    var
        Parameters: Codeunit "Copy Parameters ori";
    begin
        Parameters.Load(Request, MappingId);
        Parameters.ValidateAssignments(MappingId);
    end;

    /// <summary>Posting contract shared by Preview and Run, including the member-local parameter boundary.</summary>
    internal procedure PostingNotes(): Text
    var
        PostingLbl: Label 'Posting uses Delete Source After Copy on an atomic Table mapping. Source Read Isolation Default means UpdLock; weaker isolation is refused at save and run time. The caller needs delete permission and protected tables stay refused. Preview returns wouldDelete and never deletes or holds update locks; Enqueue and Data Exchange sources cannot delete. Run accepts parameters, an object of named text, number, boolean or ISO yyyy-MM-dd date strings. Names are case-insensitive identifiers; duplicates differing only by case and unused names are ParameterUnknown, missing names ParameterMissing, and assignment or transformation failures ParameterType. Refusals name the parameter, never its value. Playbook references and inputs resolve when each member request is built; validation finishes before that member writes, and a failure rolls earlier members back. Put parent mappings before child mappings in one Commit After Step group. Copies finish first, then copied source rows are deleted in reverse member order with Delete(true) before the one group commit. A missing row or changed SystemRowVersion fails with SourceChanged. Direct atomic Run may delete before its own commit. Omit Commit requires the group runner to own the pending-delete registry. Posting requires Validate Fields and both write triggers, with no field rule disabling validation. Fields validate in mapping order. A Commit in another app subscriber is outside the transaction guarantee: rows written before that commit remain if a later operation fails.', Comment = 'is-IS=Bókun notar Eyða uppruna eftir afritun í heildarkeyrslu úr töflu. Sjálfgefin einangrun er UpdLock; veikari einangrun er hafnað við vistun og keyrslu. Kallandi þarf eyðingarheimild og vernduðum töflum er áfram hafnað. Forskoðun skilar wouldDelete og eyðir aldrei eða heldur uppfærslulásum; biðraðakeyrsla og gagnaskiptauppruni geta ekki eytt. Keyrsla tekur parameters, hlut með nefndum texta-, tölu-, rökgildis- eða ISO yyyy-MM-dd dagsetningargildum. Heiti eru auðkenni án tillits til hástafa; tvítekin eða ónotuð heiti gefa ParameterUnknown, vantar heiti gefur ParameterMissing og röng umbreyting eða úthlutun gefur ParameterType. Höfnun nefnir viðfangið en aldrei gildið. Tilvísanir keðju og inntök leysast þegar beiðni hvers hluta er búin til; sannprófun lýkur áður en sá hluti skrifar og villa bakfærir fyrri hluta. Settu foreldravarpanir á undan barnavörpunum í einum hópi með Bóka eftir skref. Allri afritun lýkur fyrst, síðan er afrituðum upprunafærslum eytt í öfugri röð hluta með Delete(true) fyrir eina staðfestingu hópsins. Vöntun eða breytt SystemRowVersion gefur SourceChanged. Bein heildarkeyrsla má eyða fyrir sína staðfestingu. Omit Commit krefst þess að hópkeyrir eigi eyðingarskrána. Bókun krefst Sannprófa reiti og beggja skrifkveikja og reitaregla má ekki slökkva á sannprófun. Reitir eru sannprófaðir í röð vörpunar. Commit í áskrifanda annars apps er utan færslutryggingarinnar: áður skrifaðar færslur verða eftir ef síðari aðgerð bregst.';
    begin
        exit(PostingLbl);
    end;

    /// <summary>Largest source row count for one foreground Run.</summary>
    internal procedure ForegroundCap(): Integer
    begin
        exit(5000);
    end;

    /// <summary>Returns a bound refusal with a next action suitable for the source kind. #486: atomic:false is suggested only where it is accepted.</summary>
    internal procedure RespondAtomicLimit(var Argument: Record "Message Argument ori"; Mapping: Record "Copy Table Mapping ori")
    var
        MappingCheck: Codeunit "Copy Mapping Check ori";
        NextStep: Text;
        LimitErr: Label 'The filtered source exceeds Atomic Max Rows.', Comment = 'is-IS=Síaðar upprunafærslur fara yfir hámark heildarkeyrslu.';
        TableNextLbl: Label 'Narrow the source filter or send atomic:false to commit per batch.', Comment = 'is-IS=Þrengdu upprunasíuna eða sendu atomic:false til að staðfesta hverja lotu.';
        ExchangeNextLbl: Label 'Split the import or contact the administrator. Data Exchange runs cannot opt out of atomicity.', Comment = 'is-IS=Skiptu innflutningnum eða hafðu samband við kerfisstjóra. Gagnaskiptakeyrslur verða að vera allt eða ekkert.';
    begin
        NextStep := TableNextLbl;
        if MappingCheck.IsDataExch(Mapping) then
            NextStep := ExchangeNextLbl
        else
            if MustStayAtomic(Argument, Mapping) then
                NextStep := NarrowFilterNextTok;
        Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, LimitErr, 'atomic', 'AtomicLimit', '', NextStep);
    end;

    /// <summary>#486: answers the code the engine raised for a Run. The engine checks Atomic Max Rows again, so AtomicLimit can also come from here when rows were added after the first check.</summary>
    internal procedure RespondRunCode(var Argument: Record "Message Argument ori"; Mapping: Record "Copy Table Mapping ori"; IssueCodeName: Text)
    begin
        if (IssueCodeName = 'AtomicLimit') and MustStayAtomic(Argument, Mapping) then
            Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(RefusedErr, IssueCodeName), 'code', IssueCodeName, '', NarrowFilterNextTok)
        else
            RespondCode(Argument, IssueCodeName);
    end;

    /// <summary>#496: refuses a changed version. When the request resumes the caller's own run and the mapping changed after that run began, a new Preview cannot help, so the next step says how to copy the remaining rows.</summary>
    internal procedure RespondVersionChanged(var Argument: Record "Message Argument ori"; Mapping: Record "Copy Table Mapping ori"; ResumeId: Guid)
    var
        CopyRun: Record "Copy Table Run ori";
        MappingCheck: Codeunit "Copy Mapping Check ori";
        IssueCodeName: Text;
    begin
        IssueCodeName := 'VersionChanged';
        if not IsNullGuid(ResumeId) then
            if CopyRun.Get(ResumeId) then
                if (CopyRun."Mapping ID" = Mapping.ID) and (CopyRun.SystemModifiedBy = MappingCheck.GetCallerUserSecurityId()) and (CopyRun.Version <> Mapping.Version) then begin
                    Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(RefusedErr, IssueCodeName), 'code', IssueCodeName, '', NoResumeNextTok);
                    exit;
                end;
        RespondCode(Argument, IssueCodeName);
    end;

    /// <summary>#499: the next step of a run whose session has ended. It names resume only when the run can be resumed.</summary>
    internal procedure EndedRunNextStep(CopyRun: Record "Copy Table Run ori"; Mapping: Record "Copy Table Mapping ori"): Text
    begin
        if CopyRun.Atomic then
            exit(EndedAtomicNextTok);
        if CopyRun.Version <> Mapping.Version then
            exit(NoResumeNextTok);
        exit(StrSubstNo(EndedResumeNextTok, Format(CopyRun.ID, 0, 4)));
    end;

    /// <summary>True for a table mapping whose atomic:false is refused: it deletes its source, or the Run is in a Commit After Step group (Omit Commit).</summary>
    local procedure MustStayAtomic(Argument: Record "Message Argument ori"; Mapping: Record "Copy Table Mapping ori"): Boolean
    begin
        exit(Mapping."Delete Source After Copy" or Argument."Omit Commit");
    end;

    /// <summary>Answers a refused request with the aggregate engine code; the text never carries a value.</summary>
    internal procedure RespondCode(var Argument: Record "Message Argument ori"; IssueCodeName: Text)
    begin
        if IssueCodeName = 'NotFound' then begin
            RespondNotFound(Argument);
            exit;
        end;
        if IssueCodeName = 'ClassificationFailed' then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, ClassificationFailedResponseErr, 'code', IssueCodeName, '', NextStepFor(IssueCodeName));
            exit;
        end;
        if IssueCodeName = 'RecordLocked' then begin
            Argument.RespondWithError("Bifrost Error Code ori"::Retryable, RecordLockedErr, 'code', IssueCodeName, '', NextStepFor(IssueCodeName));
            exit;
        end;
        Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(RefusedErr, IssueCodeName), 'code', IssueCodeName, '', NextStepFor(IssueCodeName));
    end;

    local procedure NextStepFor(IssueCodeName: Text): Text
    begin
        case IssueCodeName of
            'AtomicLimit':
                exit(AtomicLimitNextTok);
            'ClassificationFailed':
                exit(ClassificationFailedNextTok);
            'ForegroundOnly':
                exit(ForegroundOnlyNextTok);
            'SetupModeRequired':
                exit(SetupModeNextTok);
            'Blocked':
                case WorkBlockedCause of
                    WorkBlockedCause::ActiveRun:
                        exit(ActiveRunNextTok);
                    WorkBlockedCause::Resume:
                        exit(ResumeNextTok);
                    else
                        exit(BlockedNextTok);
                end;
            'VersionChanged':
                exit(VersionNextTok);
            'OpenTransaction':
                exit(OpenTxNextTok);
            'NoFieldRules':
                exit(NoRulesNextTok);
            'UseEnqueue':
                exit(UseEnqueueNextTok);
            'RecordLocked':
                exit(RecordLockedNextTok);
            else
                exit(GenericNextTok);
        end;
    end;

    /// <summary>Runs one engine operation in its own Codeunit.Run scope. Returns the aggregate code name, or '' on success.</summary>
    local procedure RunOp(Op: Integer): Text
    var
        Mapping: Record "Copy Table Mapping ori";
        MappingCheck: Codeunit "Copy Mapping Check ori";
        Prefix: Text;
    begin
        Clear(WorkBlockedCause);
        // Keep classifier errors outside the aggregate native-write error boundary.
        MappingCheck.CheckExecutionOwner(WorkMappingId);
        Mapping.Get(WorkMappingId);
        WorkFailure := '';
        if not TryClassify(Mapping) then begin
            ClearLastError();
            exit(ClassifierCode());
        end;
        WorkOp := Op;
        WorkFailure := '';
        ClearLastError();
        if Codeunit.Run(Codeunit::"Copy Msg Common ori") then
            exit('');
        // Z2/G2: the failure text is never read. The raising code stored its coded name before Error(); nothing else is trusted.
        // #498: a lock is known by the platform code, whatever phase it hit.
        Prefix := WorkFailure;
        if IsLockCode(GetLastErrorCode()) then
            Prefix := 'RecordLocked';
        WorkFailure := '';
        ClearLastError();
        if Prefix = '' then
            exit('Failed');
        exit(Prefix);
    end;

    /// <summary>Stores the aggregate code name and raises the coded failure. The raw error text is never read back.</summary>
    /// <summary>Starts a fresh nested refusal boundary, including for native UI callers.</summary>
    internal procedure ClearRaisedCode()
    begin
        WorkFailure := '';
    end;

    /// <summary>Returns a nested coded refusal before the engine falls back to its aggregate phase code.</summary>
    internal procedure RaisedCode(): Text
    begin
        exit(WorkFailure);
    end;

    /// <summary>Preserves the active-run cause through nested coded refusal boundaries.</summary>
    internal procedure RaiseActiveRunBlocked()
    begin
        WorkBlockedCause := WorkBlockedCause::ActiveRun;
        RaiseCode('Blocked', '');
    end;

    /// <summary>Preserves the unusable-resume cause through nested coded refusal boundaries.</summary>
    internal procedure RaiseResumeBlocked()
    begin
        WorkBlockedCause := WorkBlockedCause::Resume;
        RaiseCode('Blocked', '');
    end;

    /// <summary>Answers an unusable resume in a Commit After Step group without raising an engine error.</summary>
    internal procedure RespondResumeBlocked(var Argument: Record "Message Argument ori")
    begin
        WorkBlockedCause := WorkBlockedCause::Resume;
        RespondCode(Argument, 'Blocked');
    end;

    internal procedure RaiseCode(IssueName: Text; Detail: Text)
    begin
        WorkFailure := IssueName;
        if Detail = '' then
            Error(CopyCodeErr, IssueName);
        Error(CopyCodeDetailErr, IssueName, Detail);
    end;

    internal procedure Check(MappingId: Guid; AllowBlocked: Boolean): Text
    var
        Engine: Codeunit "Internal Copy Table ori";
        Result: Text;
    begin
        WorkMappingId := MappingId;
        Engine.SetPreviewAllowsBlocked(AllowBlocked);
        Result := RunOp(1);
        Engine.SetPreviewAllowsBlocked(false);
        exit(Result);
    end;

    /// <summary>Limits the rows evaluated by the next PreviewRows (0 = all).</summary>
    internal procedure PreviewRows(MappingId: Guid; Trial: Boolean; OmitCommit: Boolean; Sample: Integer; var Inserted: Integer; var Modified: Integer; var Skipped: Integer; var Issues: Record "Copy Table Run Issue ori" temporary): Text
    var
        Engine: Codeunit "Internal Copy Table ori";
        Result: Text;
    begin
        WorkMappingId := MappingId;
        WorkTrial := Trial;
        WorkOmitCommit := OmitCommit;
        Engine.SetPreviewAllowsBlocked(true);
        Engine.SetPreviewSample(Sample);
        Result := RunOp(2);
        Engine.SetPreviewAllowsBlocked(false);
        Engine.SetPreviewSample(0);
        Inserted := WorkInserted;
        Modified := WorkModified;
        Skipped := WorkSkipped;
        Issues.Reset();
        Issues.DeleteAll();
        if TempWorkIssues.FindSet() then
            repeat
                TempWorkIssues.CalcFields("Target Details");
                Issues := TempWorkIssues;
                Issues.Insert();
            until TempWorkIssues.Next() = 0;
        exit(Result);
    end;

    internal procedure Execute(MappingId: Guid; ResumeId: Guid; OmitCommit: Boolean; var CopyRun: Record "Copy Table Run ori"): Text
    var
        Result: Text;
    begin
        WorkMappingId := MappingId;
        WorkResumeId := ResumeId;
        WorkOmitCommit := OmitCommit;
        Clear(WorkRun);
        Result := RunOp(3);
        CopyRun := WorkRun;
        exit(Result);
    end;

    internal procedure Enqueue(MappingId: Guid; ConfirmedVersion: Integer; var JobId: Guid): Text
    var
        Result: Text;
    begin
        WorkMappingId := MappingId;
        WorkVersion := ConfirmedVersion;
        Clear(WorkJobId);
        Result := RunOp(4);
        JobId := WorkJobId;
        exit(Result);
    end;

    /// <summary>Counts the source rows in scope; used as expectedCount for Run and Enqueue. #354: a Data Exchange Line mapping counts the distinct lines of the entry set by ReadSourceFilter.</summary>
    internal procedure SourceCount(Mapping: Record "Copy Table Mapping ori"): Integer
    var
        MappingCheck: Codeunit "Copy Mapping Check ori";
        Engine: Codeunit "Internal Copy Table ori";
        Source: RecordRef;
    begin
        if MappingCheck.IsDataExch(Mapping) then
            exit(Engine.AtomicSourceCount(Mapping));
        if not Mapping.GetRecRefWithFilters(Source) then
            exit(0);
        exit(Source.Count());
    end;

    /// <summary>Reads an optional integer; false (after answering) when the value is not a whole number.</summary>
    internal procedure ReadInteger(var Argument: Record "Message Argument ori"; RequestJson: JsonObject; KeyName: Text; var Value: Integer; var Present: Boolean): Boolean
    var
        Token: JsonToken;
        Written: Text;
    begin
        Present := false;
        if not RequestJson.Get(KeyName, Token) then
            exit(true);
        if Token.IsValue() then
            if Token.AsValue().IsNull() then
                exit(true);
        Token.WriteTo(Written);
        if not Token.IsValue() or not TryParseInteger(Written, Value) then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(NotIntegerErr, KeyName), KeyName, '', WholeNumberTok, StrSubstNo(NotIntegerNextTok, KeyName));
            exit(false);
        end;
        Present := true;
        exit(true);
    end;

    /// <summary>Reads a JSON number as an integer, independently of the session format. False for a fraction, a value outside the Integer range and a value that is not a number.</summary>
    local procedure TryParseInteger(Written: Text; var Value: Integer): Boolean
    var
        Number: Decimal;
    begin
        // JSON writes 61.0 and 7e1 with a decimal point, so the number is read as a decimal first.
        if not Evaluate(Number, Written, 9) then
            exit(false);
        if (Number < -2147483647) or (Number > 2147483647) then
            exit(false);
        if Number <> Round(Number, 1) then
            exit(false);
        Value := Number;
        exit(true);
    end;

    internal procedure ReadText(RequestJson: JsonObject; KeyName: Text): Text
    var
        Token: JsonToken;
    begin
        if RequestJson.Get(KeyName, Token) and Token.IsValue() then
            if not Token.AsValue().IsNull() then
                exit(Token.AsValue().AsText());
        exit('');
    end;

    /// <summary>Aggregate issues with bounded Data Exchange line samples and column names; table sources retain their aggregate shape.</summary>
    internal procedure IssuesJson(var Issues: Record "Copy Table Run Issue ori"; Mapping: Record "Copy Table Mapping ori"): JsonArray
    var
        Result: JsonArray;
        Details: JsonObject;
        TargetKey: Text;
        TargetId: Guid;
    begin
        if Issues.FindSet() then
            repeat
                // #410: an issue of a router is answered once per route target, with that target's count and lines.
                Clear(TargetId);
                Details := Issues.TargetDetails();
                if Details.Keys().Count() = 0 then
                    Result.Add(IssueJson(Issues, Mapping, TargetId, Issues."Count", Issues."Sample Lines"));
                foreach TargetKey in Details.Keys() do begin
                    Evaluate(TargetId, TargetKey);
                    Result.Add(IssueJson(Issues, Mapping, TargetId, Details.GetObject(TargetKey).GetInteger('count'), Details.GetObject(TargetKey).GetText('lines')));
                end;
            until Issues.Next() = 0;
        exit(Result);
    end;

    local procedure IssueJson(Issues: Record "Copy Table Run Issue ori"; Mapping: Record "Copy Table Mapping ori"; TargetId: Guid; RowCount: Integer; Lines: Text) Item: JsonObject
    var
        ColumnDef: Record "Data Exch. Column Def";
        TargetMapping: Record "Copy Table Mapping ori";
        Samples: JsonArray;
        Column: JsonObject;
        Sample: Text;
        LineNo: Integer;
        Routes: JsonArray;
        RouteNo: Integer;
        TargetTableNo: Integer;
    begin
        Item.Add('code', CodeName(Issues.Code));
        // #410: a route target writes its own table, so the field name comes from there and not from the router's table.
        TargetTableNo := Mapping."Destination Table ID";
        if not IsNullGuid(TargetId) then begin
            TargetTableNo := 0;
            TargetMapping.SetLoadFields(Code, "Destination Table ID");
            if TargetMapping.Get(TargetId) then begin
                TargetTableNo := TargetMapping."Destination Table ID";
                Item.Add('targetMapping', TargetMapping.Code);
            end;
        end;
        if Issues."Target Field No." <> 0 then begin
            Item.Add('targetFieldNo', Issues."Target Field No.");
            Item.Add('targetField', FieldName(TargetTableNo, Issues."Target Field No."));
        end;
        if Mapping."Source Kind" = Mapping."Source Kind"::"Data Exchange Line" then begin
            if Issues."Source Field No." <> 0 then begin
                Clear(Column);
                Column.Add('columnNo', Issues."Source Field No.");
                ColumnDef.SetLoadFields(Name);
                if ColumnDef.Get(Mapping."Data Exch. Def Code", Mapping."Data Exch. Line Def Code", Issues."Source Field No.") then
                    Column.Add('name', ColumnDef.Name)
                else
                    Column.Add('name', '');
                Item.Add('sourceColumn', Column);
            end;
            Clear(Samples);
            if Lines <> '' then
                foreach Sample in Lines.Split(',') do begin
                    Evaluate(LineNo, Sample, 9);
                    Samples.Add(LineNo);
                end;
            Item.Add('sampleLines', Samples);
            // #410: a refused route names the entry and, when several matched, the route numbers; never a value.
            if Issues."Data Exch. Entry No." <> 0 then
                Item.Add('dataExchEntryNo', Issues."Data Exch. Entry No.");
            if Issues."Route Nos." <> '' then begin
                Clear(Routes);
                foreach Sample in Issues."Route Nos.".Split(',') do begin
                    Evaluate(RouteNo, Sample, 9);
                    Routes.Add(RouteNo);
                end;
                Item.Add('routes', Routes);
            end;
        end else
            if Issues."Source Field No." <> 0 then begin
                Item.Add('sourceFieldNo', Issues."Source Field No.");
                Item.Add('sourceField', FieldName(Mapping."Source Table ID", Issues."Source Field No."));
            end;
        Item.Add('count', RowCount);
    end;

    internal procedure CodeName(Code: Enum "Copy Issue Code ori"): Text
    begin
        exit(Code.Names().Get(Code.Ordinals().IndexOf(Code.AsInteger())));
    end;

    internal procedure StatusName(Status: Enum "Copy Run Status ori"): Text
    begin
        exit(Status.Names().Get(Status.Ordinals().IndexOf(Status.AsInteger())));
    end;

    local procedure FieldName(TableNo: Integer; FieldNo: Integer): Text
    var
        FieldRec: Record Field;
    begin
        FieldRec.SetLoadFields(FieldName);
        if FieldRec.Get(TableNo, FieldNo) then
            exit(FieldRec.FieldName);
        exit('');
    end;

    /// <summary>Per-field metadata of the rules: field numbers, names and whether the field is read-restricted. Never values.</summary>
    internal procedure FieldsJson(var Argument: Record "Message Argument ori"; Mapping: Record "Copy Table Mapping ori"): JsonArray
    var
        Rule: Record "Copy Field Rule ori";
        MappingCheck: Codeunit "Copy Mapping Check ori";
        Result: JsonArray;
        Item: JsonObject;
    begin
        Rule.SetRange("Mapping ID", Mapping.ID);
        if Rule.FindSet() then
            repeat
                Clear(Item);
                Item.Add('targetFieldNo', Rule."Destination Field ID");
                Item.Add('targetField', FieldName(Mapping."Destination Table ID", Rule."Destination Field ID"));
                if Rule."Source Field ID" <> 0 then begin
                    Item.Add('sourceFieldNo', Rule."Source Field ID");
                    Item.Add('sourceField', FieldName(Mapping."Source Table ID", Rule."Source Field ID"));
                end;
                Item.Add('sensitive', MappingCheck.IsSensitive(Mapping."Source Table ID", Rule."Source Field ID") or MappingCheck.IsSensitive(Mapping."Destination Table ID", Rule."Destination Field ID") or
                    MappingCheck.IsSensitiveField(Mapping."Source Table ID", Rule."Source Field ID") or MappingCheck.IsSensitiveField(Mapping."Destination Table ID", Rule."Destination Field ID"));
                Result.Add(Item);
            until Rule.Next() = 0;
        exit(Result);
    end;

    var
        TempWorkIssues: Record "Copy Table Run Issue ori" temporary;
        WorkRun: Record "Copy Table Run ori";
        WorkMappingId: Guid;
        WorkResumeId: Guid;
        WorkJobId: Guid;
        WorkVersion: Integer;
        AtomicHelpTok: Label 'New mappings are atomic by default. atomic overrides the mapping for this run only; Data Exchange always stays atomic. An atomic run first trials every row without triggers or validation, then writes all batches in one transaction. Trial cannot find trigger or Validate errors; a failure in the write pass still rolls back every target row and reports one aggregate issue. Stored SkipRow is ignored; explicit onError:SkipRow is refused. Atomic Max Rows bounds the filtered source count; atomic:false keeps per-batch commits and resume for table sources. Atomic runs cannot resume. Under Omit Commit only an atomic run that is a Commit After Step group member is allowed; a non-atomic run is refused.', Comment = 'is-IS=Nýjar varpanir eru sjálfgefið allt eða ekkert. atomic yfirskrifar vörpunina aðeins fyrir þessa keyrslu; gagnaskipti eru alltaf allt eða ekkert. Heildarkeyrsla prófar fyrst allar færslur án kveikja eða sannprófunar og skrifar síðan allar lotur í einni færslu. Prófun finnur ekki kveikju- eða Validate-villur; villa í skriftarskrefi afturkallar samt allar viðtökufærslur og skilar einni safnvillu. Vistað SkipRow er hunsað; onError:SkipRow er hafnað ef það er sent. Atomic Max Rows takmarkar fjölda síaðra upprunafærslna; atomic:false heldur lotustaðfestingum og áframhaldi fyrir töfluuppruna. Ekki er hægt að halda heildarkeyrslum áfram. Með Omit Commit er aðeins heildarkeyrsla sem er hluti af Commit After Step hóp leyfð; keyrsla með atomic:false er hafnað.';
        NarrowFilterNextTok: Label 'Narrow the source filter.', Comment = 'is-IS=Þrengdu upprunasíuna.';
        AtomicLimitNextTok: Label 'Narrow the source filter or send atomic:false for a table source. For Data Exchange, split the import or contact the administrator.', Comment = 'is-IS=Þrengdu upprunasíuna eða sendu atomic:false fyrir töfluuppruna. Fyrir gagnaskipti skaltu skipta innflutningnum eða hafa samband við kerfisstjóra.';
        WorkOp: Integer;
        WorkBlockedCause: Option Mapping,ActiveRun,Resume;
        WorkFailure: Text;
        CopyCodeErr: Label 'ORI-COPY-%1', Locked = true;
        CopyCodeDetailErr: Label 'ORI-COPY-%1: %2', Locked = true;
        WorkInserted: Integer;
        WorkModified: Integer;
        WorkSkipped: Integer;
        WorkTrial: Boolean;
        WorkOmitCommit: Boolean;
        NotFoundErr: Label 'The copy mapping or run was not found.', Comment = 'is-IS=Afritunarvörpun eða keyrsla fannst ekki.';
SourceFilterTok: Label 'sourceFilter', Locked = true;
        EntryNoKeyTok: Label 'dataExchEntryNo', Locked = true;
        SourceFilterMissingErr: Label 'Parameter "sourceFilter" is required for a mapping with the source kind Data Exchange Line.', Comment = 'is-IS=Færibreytan "sourceFilter" er nauðsynleg fyrir vörpun með upprunategundina gagnaskiptalína.';
        SourceFilterShapeErr: Label 'Parameter "sourceFilter" must be an object with exactly one key, dataExchEntryNo, holding a whole number from 1 to 2147483647.', Comment = 'is-IS=Færibreytan "sourceFilter" verður að vera hlutur með nákvæmlega einum lykli, dataExchEntryNo, sem geymir heila tölu frá 1 til 2147483647.';
        SourceFilterExpectedTok: Label '{"dataExchEntryNo": <your Data Exch. entry number>}', Comment = 'is-IS={"dataExchEntryNo": <færslunúmer þinnar gagnaskiptafærslu>}';
        SourceFilterNextTok: Label 'Send sourceFilter {"dataExchEntryNo": n} with the entry number of your own imported Data Exch. entry of the mapping''s definition. No other key is supported.', Comment = 'is-IS=Sendu sourceFilter {"dataExchEntryNo": n} með færslunúmeri þinnar eigin innfluttu gagnaskiptafærslu fyrir skilgreiningu vörpunarinnar. Enginn annar lykill er studdur.';
        SourceFilterTableErr: Label 'Parameter "sourceFilter" applies only to a mapping with the source kind Data Exchange Line.', Comment = 'is-IS=Færibreytan "sourceFilter" á aðeins við vörpun með upprunategundina gagnaskiptalína.';
        SourceFilterTableExpectedTok: Label 'no sourceFilter for a table source', Comment = 'is-IS=engin sourceFilter fyrir töfluuppruna';
        SourceFilterTableNextTok: Label 'Leave sourceFilter out for a mapping with the source kind Table; its Source Table View sets the rows.', Comment = 'is-IS=Slepptu sourceFilter fyrir vörpun með upprunategundina tafla; Source Table View hennar ákvarðar færslurnar.';
        RouteIssueHelpTok: Label 'Router mappings: RouteUnmatched and RouteAmbiguous issues also carry dataExchEntryNo, and RouteAmbiguous carries routes, the numbers of the matching routes. An issue raised while a route target writes carries targetMapping, the code of that target, and targetField is a field of its table. A lookup condition compares the raw column value as a constant; its optional Lookup Table View narrows the records searched.', Locked = true;
        LineSamplesLbl: Label 'Data Exchange issues report the exact count of failing lines and sampleLines: the first 20 distinct stored Line No. values in ascending order. sourceColumn contains columnNo and the definition name when the column is known. Only the first failing rule of a line is reported. For flat files, Line No. = file line minus the definition''s header lines; for query results it is the stored 1-based row position. No cell values are returned. Table-source issues remain aggregate only.', Comment = 'is-IS=Villur í gagnaskiptum sýna nákvæman fjölda lína sem brugðust og sampleLines: fyrstu 20 ólíku vistuðu línunúmerin í hækkandi röð. sourceColumn inniheldur columnNo og heiti dálks úr skilgreiningu þegar dálkurinn er þekktur. Aðeins fyrsta regla sem bregst í hverri línu er sýnd. Í flötum skrám er línunúmer jafnt skráarlínu að frádregnum hauslínum skilgreiningar; í fyrirspurnaniðurstöðum er það vistuð raðstaða frá einum. Engin reitagildi eru birt. Villur úr töfluuppruna eru áfram aðeins samantekt.';
        CalculatedSourceHelpTok: Label 'Calculated source fields (#407): a rule''s Source Field ID may be a FlowField of the source table, for example Remaining Amount of a vendor ledger entry. Every distinct mapped FlowField is registered with SetAutoCalcFields on each source record reference before its first read, so the value arrives without a CalcFields call per row. One FlowField may feed several targets. A FlowField is never a destination. FlowFilters (for example Date Filter, with Net Change for a balance at a date) are saved in the mapping''s Source Table Filter, applied to the record reference that reads the values, and listed in the Preview checks as calculatedSourceFields and sourceFlowFilters. Without a FlowFilter the FlowField is calculated unfiltered. A Source Table Filter on a FlowField is applied by the database with the filter.', Locked = true;
        DataExchangeHelpTok: Label 'Data Exchange Line mappings (#353): the source is one imported Data Exchange entry, read line by line. A rule''s Source Field ID is a Column No. of the line definition, never a field number of a table. Column values reach the rules through the engine''s internal column buffer (Text up to 2048 characters plus a Blob for longer values), not through SourceRecRef.Field(n). A missing column reads as empty text; a value over 2048 characters for a target that is not a Blob is a Conversion issue and is never truncated. Copy events keep their signatures: for these mappings SourceRecRef is the line''s first Data Exch. Field row (table 1221), and its SystemId is the line identity. Preview, Run and Enqueue need sourceFilter {"dataExchEntryNo": n} (#354): one of your own entries of the mapping''s definition, and only that entry''s lines are read. A missing, foreign or deleted entry, or one of another definition, answers RecordNotFound. For these mappings version also covers the entry, so send it unchanged from Preview with the same sourceFilter.', Comment = 'is-IS=Gagnaskiptalínuvarpanir (#353): uppruninn er ein innflutt gagnaskiptafærsla sem er lesin línu fyrir línu. Source Field ID reglu er dálkanúmer (Column No.) í línuskilgreiningunni, aldrei reitarnúmer í töflu. Dálkagildi berast til reglnanna um innri dálkabiðminni vélarinnar (Text allt að 2048 stafir auk Blob fyrir lengri gildi), ekki um SourceRecRef.Field(n). Dálkur sem vantar er lesinn sem tómur texti; gildi lengra en 2048 stafir fyrir áfangareit sem er ekki Blob er Conversion villa og er aldrei stytt. Afritunaratburðir halda undirskriftum sínum: fyrir þessar varpanir er SourceRecRef fyrsta Data Exch. Field lína línunnar (tafla 1221) og SystemId hennar er auðkenni línunnar. Preview, Run og Enqueue þurfa sourceFilter {"dataExchEntryNo": n} (#354): ein af þínum eigin færslum fyrir skilgreiningu vörpunarinnar, og aðeins línur þeirrar færslu eru lesnar. Færsla sem vantar, er í eigu annars, hefur verið eytt eða tilheyrir annarri skilgreiningu svarar RecordNotFound. Fyrir þessar varpanir nær version einnig yfir færsluna, svo sendu hana óbreytta úr Preview með sömu sourceFilter.';
        NotFoundNextTok: Label 'Send the code of a mapping that you saved yourself, or the runId of one of your own runs.', Comment = 'is-IS=Sendu kóða vörpunar sem þú vistaðir sjálf/ur, eða keyrslukenni þinnar eigin keyrslu.';
        CodeExpectedTok: Label 'the code of one of your own copy mappings', Comment = 'is-IS=kóði einnar af þínum eigin afritunarvörpunum';
        MissingCodeErr: Label 'Parameter "code" or "id" is required.', Comment = 'is-IS=Færibreytan "code" eða "id" er nauðsynleg.';
        MissingCodeNextTok: Label 'Send the code of the copy mapping in data.code, or its ID in data.id.', Comment = 'is-IS=Sendu kóða afritunarvörpunarinnar í data.code eða auðkenni hennar í data.id.';
        MissingRunKeyNextTok: Label 'Send data.code or data.id of the copy mapping, or data.runId or data.jobQueueEntryId of a run.', Comment = 'is-IS=Sendu data.code eða data.id afritunarvörpunarinnar, eða data.runId eða data.jobQueueEntryId keyrslu.';
        IdNotGuidErr: Label 'Parameter "id" is not a GUID.', Comment = 'is-IS=Færibreytan "id" er ekki GUID.';
        IdExpectedTok: Label 'a GUID', Comment = 'is-IS=GUID';
        IdNextTok: Label 'Send the ID of your copy mapping as a GUID in data.id, or its code in data.code.', Comment = 'is-IS=Sendu auðkenni afritunarvörpunarinnar sem GUID í data.id eða kóða hennar í data.code.';
        OwnIdExpectedTok: Label 'the ID of one of your own copy mappings', Comment = 'is-IS=auðkenni einnar af þínum eigin afritunarvörpunum';
        NoResumeNextTok: Label 'This run cannot be resumed, because the mapping changed after the run began. To copy the remaining rows, start a new run: if Conflict Mode is InsertOnly, first set it to SkipExisting, so that the rows already copied are left alone. Then run Orchestrator.CopyMapping.Preview and send Orchestrator.CopyMapping.Run without resume.', Comment = 'is-IS=Ekki er hægt að halda þessari keyrslu áfram því vörpunin breyttist eftir að keyrslan hófst. Til að afrita færslurnar sem eftir eru skaltu hefja nýja keyrslu: ef árekstrarhamur er Aðeins stofna (InsertOnly) skaltu fyrst breyta honum í Sleppa fyrirliggjandi (SkipExisting), svo að færslur sem þegar hafa verið afritaðar haldist óbreyttar. Keyrðu síðan Orchestrator.CopyMapping.Preview og sendu Orchestrator.CopyMapping.Run án resume.';
        EndedResumeNextTok: Label 'The session of this run has ended. The finished batches are kept. To copy the remaining rows, run Orchestrator.CopyMapping.Preview, then send Orchestrator.CopyMapping.Run with its version and expectedCount, atomic false and resume %1.', Comment = '%1 = run ID, is-IS=Lotu þessarar keyrslu er lokið. Afritaðar runur haldast. Til að afrita færslurnar sem eftir eru skaltu keyra Orchestrator.CopyMapping.Preview og senda síðan Orchestrator.CopyMapping.Run með version og expectedCount þaðan, atomic false og resume %1.';
        EndedAtomicNextTok: Label 'The session of this run has ended and nothing was saved. Run Orchestrator.CopyMapping.Preview and start a new run.', Comment = 'is-IS=Lotu þessarar keyrslu er lokið og ekkert var vistað. Keyrðu Orchestrator.CopyMapping.Preview og hefðu nýja keyrslu.';
        RefusedErr: Label '%1: the request was refused and nothing was written.', Comment = '%1 = aggregate issue code, is-IS=%1: beiðninni var hafnað og engu var skrifað.';
        RecordLockedErr: Label 'RecordLocked: another session holds a lock on the same records. Nothing was written.', Comment = 'is-IS=RecordLocked: önnur lota heldur lás á sömu færslum. Engu var skrifað.';
        RecordLockedNextTok: Label 'Send the same call again after a moment.', Comment = 'is-IS=Sendu sama kall aftur eftir smástund.';
        LockedAtomicNextTok: Label 'Another session held a lock on the same records. Nothing was written. Run the copy again after a moment.', Comment = 'is-IS=Önnur lota hélt lás á sömu færslum. Engu var skrifað. Keyrðu afritunina aftur eftir smástund.';
        LockedResumeNextTok: Label 'Another session held a lock on the same records. The finished batches are kept. To copy the rest, send Orchestrator.CopyMapping.Run with the same code, expectedCount and version, atomic false and resume %1.', Comment = '%1 = run ID, is-IS=Önnur lota hélt lás á sömu færslum. Loknar lotur haldast. Til að afrita afganginn skaltu senda Orchestrator.CopyMapping.Run með sama code, expectedCount og version, atomic false og resume %1.';
        LockedJobNextTok: Label 'Another session held a lock on the same records. Nothing was copied. Send the same Orchestrator.CopyMapping.Enqueue call again after a moment.', Comment = 'is-IS=Önnur lota hélt lás á sömu færslum. Ekkert var afritað. Sendu sama Orchestrator.CopyMapping.Enqueue kall aftur eftir smástund.';
        ClassificationFailedResponseErr: Label 'ClassificationFailed: the protection check failed. No further data was written; any earlier committed mappings or batches remain.', Comment = 'is-IS=ClassificationFailed: verndarskoðun mistókst. Engin frekari gögn voru skrifuð; varpanir eða runur sem þegar hafa verið staðfestar haldast.';
        ClassificationFailedNextTok: Label 'The protection check of the app that owns the table failed. Ask that app''s administrator.', Comment = 'is-IS=Verndarskoðun appsins sem á töfluna mistókst. Leitaðu til stjórnanda þess apps.';
        ForegroundOnlyNextTok: Label 'Setup mode is on. Turn it off to queue the copy, or run the copy in the foreground with Orchestrator.CopyMapping.Run.', Comment = 'is-IS=Kveikt er á uppsetningarham. Slökktu á honum til að setja afritun í biðröð eða keyrðu hana í forgrunni með Orchestrator.CopyMapping.Run.';
        SetupModeNextTok: Label 'Copy Table runs only in setup mode. Turn on setup mode to import data.', Comment = 'is-IS=Copy Table keyrist aðeins í uppsetningarham. Kveiktu á uppsetningarham til að flytja inn gögn.';
        ActiveRunNextTok: Label 'Another run of this mapping is still active. Wait until it has finished; Orchestrator.CopyRun.Get with the mapping code shows the status of your own runs. Then run Orchestrator.CopyMapping.Preview again and send the new version and expectedCount.', Comment = 'is-IS=Önnur keyrsla þessarar vörpunar er enn virk. Bíddu þar til henni er lokið; Orchestrator.CopyRun.Get með kóða vörpunarinnar sýnir stöðu þinna eigin keyrslna. Keyrðu síðan Orchestrator.CopyMapping.Preview aftur og sendu nýju gildin fyrir version og expectedCount.';
        ResumeNextTok: Label 'resume cannot be used here. Only a Stopped or Failed run in batches can be resumed, with atomic false and outside a Commit After Step group. Otherwise leave resume out: run Orchestrator.CopyMapping.Preview and send Orchestrator.CopyMapping.Run without resume.', Comment = 'is-IS=Ekki er hægt að nota resume hér. Aðeins er hægt að halda áfram keyrslu í runum með stöðuna Stopped eða Failed, með atomic false og utan hóps með Bóka eftir skref. Annars skaltu sleppa resume: keyrðu Orchestrator.CopyMapping.Preview og sendu Orchestrator.CopyMapping.Run án resume.';
        BlockedNextTok: Label 'The mapping is Blocked. Clear Blocked with Data.Records.Set when the copy may run, then Preview again.', Comment = 'is-IS=Vörpunin er lokuð. Hreinsaðu Blocked með Data.Records.Set þegar afritun má keyra og forskoðaðu aftur.';
        VersionNextTok: Label 'The mapping changed after Preview. Run Orchestrator.CopyMapping.Preview again and send the new version.', Comment = 'is-IS=Vörpunin breyttist eftir forskoðun. Keyrðu Orchestrator.CopyMapping.Preview aftur og sendu nýju útgáfuna.';
        OpenTxNextTok: Label 'This request needs its own transaction. Call it outside a rollback chain (Omit Commit off).', Comment = 'is-IS=Þessi beiðni þarf eigin færslu. Kallaðu á hana utan afturkallanlegrar keðju (Omit Commit slökkt).';
        NoRulesNextTok: Label 'Add at least one field rule with Data.Records.Set (table Copy Field Rule) or the Copy Fields Mapping page.', Comment = 'is-IS=Bættu við að minnsta kosti einni reitareglu með Data.Records.Set (taflan Copy Field Rule) eða síðunni Copy Fields Mapping.';
        UseEnqueueNextTok: Label 'Too many source rows for a foreground run. Use Orchestrator.CopyMapping.Enqueue.', Comment = 'is-IS=Of margar upprunafærslur fyrir keyrslu í forgrunni. Notaðu Orchestrator.CopyMapping.Enqueue.';
        SliceNextTok: Label 'Too many source rows for one foreground run. Narrow the mapping''s source filter to at most 5000 rows, run Orchestrator.CopyMapping.Preview again, then run Orchestrator.CopyMapping.Run in setup mode with that preview''s version and expectedCount. Repeat for each part.', Comment = 'is-IS=Of margar upprunafærslur fyrir eina keyrslu í forgrunni. Þrengdu upprunasíu vörpunarinnar í mest 5000 færslur, keyrðu Orchestrator.CopyMapping.Preview aftur og keyrðu svo Orchestrator.CopyMapping.Run í uppsetningarham með version og expectedCount úr þeirri forskoðun. Endurtaktu fyrir hvern hluta.';
        GenericNextTok: Label 'Run Orchestrator.CopyMapping.Preview with level schema to see the aggregate issues.', Comment = 'is-IS=Keyrðu Orchestrator.CopyMapping.Preview með level schema til að sjá samantektarvillur.';
        NotIntegerErr: Label 'Parameter "%1" is not a whole number.', Comment = '%1 = parameter name, is-IS=Færibreytan "%1" er ekki heil tala.';
        WholeNumberTok: Label 'a whole number', Comment = 'is-IS=heil tala';
        NotIntegerNextTok: Label 'Send %1 as a JSON integer, or leave the key out.', Comment = '%1 = parameter name, is-IS=Sendu %1 sem JSON-heiltölu, eða slepptu lyklinum.';
}
