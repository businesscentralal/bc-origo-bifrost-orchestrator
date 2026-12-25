# Bifrost Orchestrator: big picture for story writers

> Draft 05.12.2026. Read with the portfolio page kept in the private support repository. Lines marked
> `UNVERIFIED (from architect memory, <date>)` were not found in this repo's `.claude/CLAUDE.md`, `AGENTS.md` or
> `README.md` on 05.12.2026.

## Purpose
Job queue supervision with automatic restart and failure notifications, scheduled tasks, and playbooks that chain
Bifröst message types with data flow, iteration and branching (README, public docs data).

## In scope
- Playbook runner, verify, scheduling, monitoring; Tools for Power Users ports (Table Data, Transform). The Copy Plan
  port is Obsolete Pending since 28.0.9 ([#286](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/286)) and replaced by Copy Table Mapping.
- Posting and other multi-step work for apps that must not post in AL (such apps run their posting through
  playbooks or agents).

## Out of scope
- New message types for the Tools for Power Users features (Table Data, Transform): they work inside existing pages,
  enums, Verify and runner code and Foundation's `Data.Records.Get/Set`. The exception for table copying is exactly
  `Orchestrator.CopyMapping.Preview`, `.Run`, `.Enqueue` and `Orchestrator.CopyRun.Get`; any other new type needs Gunnar's decision
  (03.12.2026, [#285](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/285), [decision on #282](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/282#issuecomment-7381070800)).
- Isolated Storage Lookup and the VLE/ILE data-update reports, not ported without Gunnar. UNVERIFIED (from architect memory, 22.11.2026).

## Neighbours and ownership
- Depends on the Foundation version in [app/app.json](../app/app.json). Calls Bifrost Language Models types as playbook steps.
- Writes go through Foundation's guards: no skip-validation, no elevated base-table permissions.
  UNVERIFIED (from architect memory, 22.11.2026).

## Standing design rules
| Rule | Date | Source |
|---|---|---|
| Table Data matches Tools for Power Users in UI and behaviour, UsageCategory = None, Foundation serializer. Copy Plan is Obsolete Pending since 28.0.9 and replaced by Copy Table Mapping | 22.11.2026 | UNVERIFIED (memory, orchestrator#261/#262); Copy Plan: [#286](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/286) |
| No message types for Tools for Power Users features (Table Data, Transform). The exception for table copying is exactly `Orchestrator.CopyMapping.Preview`, `.Run`, `.Enqueue` and `Orchestrator.CopyRun.Get`. Any other new type needs Gunnar's decision | 03.12.2026 | [#285](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/285) (Gunnar's rulings), [decision on #282](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/282#issuecomment-7381070800) |
| Playbooks and Tools stay on Bifrost Setup and are added (copied, not moved) to the Bifröst page | 27.11.2026 | CLAUDE.md lists the actions (verified); freeze rule UNVERIFIED (memory) |
| Pausing a scheduled playbook = block its scheduled entry; never write Job Queue Entry directly | 05.12.2026 | UNVERIFIED (memory) |
| Two object ID ranges: 10035485–10035634, on main since 06.12.2026, and 10035105–10035134, on main since 25.12.2026 | 03.12.2026, 24.12.2026 | [Ruling on #463](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/463#issuecomment-8049473990) (second range), [#287](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/287), [PR #300](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/pull/300), [app/app.json](../app/app.json) |
| New types need Gunnar's decision; three-part names | 06.11 / 16.10.2026 | UNVERIFIED in this repo |

## Current direction and sequencing
- Released on AppSource (28.0.7 public). Use only IDs inside [app/app.json](../app/app.json): two ranges, 10035485–10035634 (decided
  03.12.2026, [#287](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/issues/287); on main since 06.12.2026, [PR #300](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/pull/300)) and 10035105–10035134 (since 25.12.2026, [PR #484](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/pull/484)).

## A story here must always state
1. Affected message types and playbook step types, with effect; whether any type is new (Gunnar decision link).
2. Impact on existing playbooks (step references, Verify results, failure routing) and an upgrade path for stored playbooks.
3. Which Foundation guards the write path passes through; no elevated permissions.
4. Permission sets touched; job queue behaviour (created, recreated, blocked).
