namespace Origo.Bifrost.Orchestrator;

/// <summary>Enforces step ownership for every persisted child write, including Insert/Modify without table triggers.</summary>
codeunit 10035491 "Playbook Integrity Events ori"
{
    Access = Internal;

    [EventSubscriber(ObjectType::Table, Database::"Playbook Condition ori", 'OnBeforeInsertEvent', '', false, false)]
    local procedure ConditionInsert(var Rec: Record "Playbook Condition ori"; RunTrigger: Boolean)
    var
        Integrity: Codeunit "Playbook Integrity ori";
    begin
        if not Rec.IsTemporary() then
            Integrity.AssertStep(Rec."Playbook Code", Rec."Step No.");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Playbook Condition ori", 'OnBeforeModifyEvent', '', false, false)]
    local procedure ConditionModify(var Rec: Record "Playbook Condition ori"; var xRec: Record "Playbook Condition ori"; RunTrigger: Boolean)
    begin
        ConditionInsert(Rec, RunTrigger);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Playbook Condition ori", 'OnBeforeRenameEvent', '', false, false)]
    local procedure ConditionRename(var Rec: Record "Playbook Condition ori"; var xRec: Record "Playbook Condition ori"; RunTrigger: Boolean)
    begin
        ConditionInsert(Rec, RunTrigger);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Playbook Transform ori", 'OnBeforeInsertEvent', '', false, false)]
    local procedure TransformInsert(var Rec: Record "Playbook Transform ori"; RunTrigger: Boolean)
    var
        Integrity: Codeunit "Playbook Integrity ori";
    begin
        if not Rec.IsTemporary() then
            Integrity.AssertStep(Rec."Playbook Code", Rec."Step No.");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Playbook Transform ori", 'OnBeforeModifyEvent', '', false, false)]
    local procedure TransformModify(var Rec: Record "Playbook Transform ori"; var xRec: Record "Playbook Transform ori"; RunTrigger: Boolean)
    begin
        TransformInsert(Rec, RunTrigger);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Playbook Transform ori", 'OnBeforeRenameEvent', '', false, false)]
    local procedure TransformRename(var Rec: Record "Playbook Transform ori"; var xRec: Record "Playbook Transform ori"; RunTrigger: Boolean)
    begin
        TransformInsert(Rec, RunTrigger);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Playbook Step ori", 'OnAfterRenameEvent', '', false, false)]
    local procedure StepRename(var Rec: Record "Playbook Step ori"; var xRec: Record "Playbook Step ori"; RunTrigger: Boolean)
    var
        Integrity: Codeunit "Playbook Integrity ori";
    begin
        Integrity.Renumber(Rec, xRec);
    end;
}
