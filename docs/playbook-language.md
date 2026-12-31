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

When a failed step returns an `errors` array, its stored Error Text includes the
headline, the first non-blank problem and the number of other entries. The count
includes duplicates and entries without text. An object supplies `error`, or
`message` when `error` is absent; a plain text entry supplies its own text. Entry
values, `parameter` and `nextStep` are available in Response Received and are not
added to the summary. A problem already in the headline is not repeated.

The same summary applies when a Success answer fails an Action's Success
condition. A Check that answers no and a successful step keep an empty Error
Text, unless the step called a playbook that failed: Error Text then holds the
error of that playbook. Missing, empty, malformed or unreadable lists leave the existing text
unchanged. Runner-authored failures, such as retry limits, keep their own text.

When a step runs another playbook that fails and the step's Success condition
does not hold, its Error Text names the condition first and then the error of
the called playbook. The end of the called error is cut first when the text is
too long. This also applies to each item of a repeating step. A stop by the
author of the called playbook keeps exactly the author's text.

The first problem is shortened to keep the headline and remaining-entry count
within the 2048-character step and run fields, reserving room for the run's step
prefix. A headline that fills the field is cut at the end. The workspace error
keeps its separate 500-character limit. The summary is stored in the run's
language, including `(1 more)` in English or `(1 til viðbótar)` in Icelandic;
reading it later in another language does not translate it. Run, Resume,
GetRun and the run card return that stored text.
