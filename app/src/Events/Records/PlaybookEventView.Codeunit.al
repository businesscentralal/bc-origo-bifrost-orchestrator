namespace Origo.Bifrost.Orchestrator;

/// <summary>
/// Tests a table filter on the values of a record that need not be stored. Runs for every change of a watched table, so the
/// last filter and the numbers of its fields are kept, and only those fields are copied.
/// </summary>
codeunit 10035545 "Playbook Event View ori"
{
    Access = Internal;
    SingleInstance = true;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        Snapshot: RecordRef;
        FilterFields: List of [Integer];
        CurrentView: Text;
        CurrentTableNo: Integer;
        IsDirty: Boolean;
        InvalidViewErr: Label 'The stored table filter is not valid.', Comment = 'is-IS=Vistaða töflusían er ekki gild.';

    /// <summary>Whether the values of the record match the filter.</summary>
    procedure Matches(View: Text; MainRecord: RecordRef) IsMatch: Boolean
    var
        FieldNo: Integer;
    begin
        Prepare(View, MainRecord.Number());
        IsDirty := true;
        Snapshot.Init();
        foreach FieldNo in FilterFields do
            Snapshot.Field(FieldNo).Value := MainRecord.Field(FieldNo).Value();
        // The row keeps the SystemId it is given.
        Snapshot.Insert(false, true);
        IsMatch := not Snapshot.IsEmpty();
        Snapshot.Delete(false);
        IsDirty := false;
    end;

    /// <summary>The numbers of the fields that the filter uses.</summary>
    procedure GetFilterFields(View: Text; TableNo: Integer): List of [Integer]
    begin
        Prepare(View, TableNo);
        exit(FilterFields);
    end;

    local procedure Prepare(View: Text; TableNo: Integer)
    var
        FldRef: FieldRef;
        Index: Integer;
    begin
        // An error while a row was tested leaves the flag, and then nothing is reused.
        if not IsDirty and (CurrentTableNo = TableNo) and (CurrentView = View) then
            exit;
        IsDirty := true;
        Clear(Snapshot);
        Clear(FilterFields);
        Snapshot.Open(TableNo, true);
        // tableView validated by the caller
        Snapshot.SetView(View);
        // A field that is gone since the filter was saved is dropped without an error, and then every record would match.
        if Snapshot.GetView(false) <> View then
            Error(InvalidViewErr);
        for Index := 1 to Snapshot.FieldCount() do begin
            FldRef := Snapshot.FieldIndex(Index);
            if FldRef.GetFilter() <> '' then
                FilterFields.Add(FldRef.Number());
        end;
        CurrentTableNo := TableNo;
        CurrentView := View;
        IsDirty := false;
    end;
}
