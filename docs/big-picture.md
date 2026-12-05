# Bifrost Orchestrator: big picture for story writers

> Draft 05.12.2026. Read with the portfolio page kept in the private support repository. Lines marked
> `UNVERIFIED (from architect memory, <date>)` were not found in this repo's `.claude/CLAUDE.md`, `AGENTS.md` or
> `README.md` on 05.12.2026.

## Purpose
Job queue supervision with automatic restart and failure notifications, scheduled tasks, and playbooks that chain
Bifröst message types with data flow, iteration and branching (README, public docs data).

## In scope
- Playbook runner, verify, scheduling, monitoring; Tools for Power Users ports (Table Data, Copy Plan, Transform).
- Posting and other multi-step work for apps that must not post in AL (Iceland Treasury runs its posting through
  playbooks or agents).

## Out of scope
- New message types for the Tools for Power Users features: they work inside existing pages, enums, Verify and
  runner code and Foundation's `Data.Records.Get/Set`. UNVERIFIED (from architect memory, 05.11 and 11.11.2026).
- Isolated Storage Lookup and the VLE/ILE data-update reports, not ported without Gunnar. UNVERIFIED (from architect memory, 22.11.2026).

## Neighbours and ownership
- Depends on Foundation 28.0.20 (app.json). Calls Bifrost Language Models types as playbook steps.
- Writes go through Foundation's guards: no skip-validation, no elevated base-table permissions.
  UNVERIFIED (from architect memory, 22.11.2026).

## Standing design rules
| Rule | Date | Source |
|---|---|---|
| Table Data and Copy Plan match Tools for Power Users in UI and behaviour, UsageCategory = None, Foundation serializer | 22.11.2026 | UNVERIFIED (memory, orchestrator#261/#262) |
| Orchestrator keeps its message-type count; no types for power-user tooling | 11.11.2026 | UNVERIFIED (memory) |
| Playbooks and Tools stay on Bifrost Setup and are added (copied, not moved) to the Bifröst page | 27.11.2026 | CLAUDE.md lists the actions (verified); freeze rule UNVERIFIED (memory) |
| Pausing a scheduled playbook = block its scheduled entry; never write Job Queue Entry directly | 05.12.2026 | UNVERIFIED (memory) |
| Object ID range to become one range 10035485–10035634 (orch#287); app.json on main still 10035535–10035634 | 03.12.2026 | UNVERIFIED (memory object-range-rework) |
| New types need Gunnar's decision; three-part names | 06.11 / 16.10.2026 | UNVERIFIED in this repo |

## Current direction and sequencing
- Released on AppSource (28.0.7 public). Use only IDs inside `app/app.json` until orch#287 merges.

## A story here must always state
1. Affected message types and playbook step types, with effect; whether any type is new (Gunnar decision link).
2. Impact on existing playbooks (step references, Verify results, failure routing) and an upgrade path for stored playbooks.
3. Which Foundation guards the write path passes through; no elevated permissions.
4. Permission sets touched; job queue behaviour (created, recreated, blocked).
