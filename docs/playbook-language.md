# Playbook execution language

`Orchestrator.Playbook.Run` executes every message step with the effective caller
language (`lcid` in the Bifröst request envelope). This includes steps in a commit
group. A direct request and the same request as a playbook step therefore receive
the same translated catalogue, refusal and next-step text. Help chapters remain
English.

`Orchestrator.Playbook.Enqueue` saves that language in the job's JQ Parameter row,
including when `initialRequest` is omitted. The job uses it when it runs later,
even if its background session uses another language. An empty request still
falls back to the playbook's initial request template. Execution restores the
background session language when it finishes or raises an error.

Recurring runs have no saved caller language. They use the language of the Job
Queue background session. Existing queued jobs whose Language ID is zero, or
which have no parameter row, use that same rule. Bifröst Setup's default language
does not override the Job Queue session for individual playbook steps.
