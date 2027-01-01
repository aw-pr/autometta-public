# Measurements from an orchestration chat

Use a terminal chat when the verifier's seat cannot measure a criterion reliably.
For example, a background process may report different frame times from a
terminal on the same host. Read the commands before running them. They execute
with the chat user's permissions.

## Declare commands

Put one line per command in the card's Metadata section.

```markdown
## Metadata

- **Chat evidence:** criterion 2: npm run measure-frames
- **Chat evidence:** criteria 2, 3: npm run browser-check
```

Use the exact field name and lower-case `criterion` for one positive number
or `criteria` for two or more different positive numbers separated by commas.
The command occupies the rest of the line after the colon. Leave off surrounding
backticks and replace every `<<placeholder>>`. Outer whitespace and spaces around
commas and the colon are trimmed. Spaces inside commands are preserved.
Several commands may serve the same criterion. Never repeat a command.

Fenced examples, HTML comments and other sections do not count. Any malformed
field line invalidates the declaration, even alongside a good one. Card lint
reports the parser's reason or lists each missing criterion number. The tick
waits on malformed declarations. A verifier started by hand
records a card FAIL for every readable criterion number across these lines.
For each line without a positive number after the keyword, it adds one card
FAIL after the last criterion and quotes the line in `breaks`.

## Answer an evidence request

The tick raises `evidence-wanted` once per waiting attempt and candidate.
The orchestration chat checks the current card and stage, then uses
`autometta chat-evidence run REPO STAGE` from a terminal. Without a chat
the stage and queue wait indefinitely. Acknowledging the request alone
does not release the verifier.

The next eligible tick settles the request and starts verification on a
valid receipt, even when a measurement missed its target. A missing, stale,
partial, altered or unreadable result keeps the wait open. If a fixer changes
the candidate, the loop stays open and the chat measures the new candidate.
A reassessment can reuse a valid result for the same candidate and attempt.
The tick settles the old request when the candidate changes, the attempt
ends or the declaration is removed.

## Run from the chat

```sh
autometta chat-evidence run REPO STAGE [--check N --criterion C] [--again REASON] [--timeout SECS]
autometta chat-evidence check REPO STAGE
```

Give the subscriber checkout as REPO. The stage needs its run worktree, a
returned pass or partial worker envelope and status `in_progress`,
`verifier_failed` or `stalled`. Wait for its worker, verifier, fixer and
referee to exit. Only one run can hold the worktree lock.

The chat runs each declared command once in card order with `bash -c` at
the run worktree root. Later commands still run after a failure. Each command
has 1800 seconds by default. A timeout ends the process group and records
exit 124. Interrupting the run ends the active group and publishes nothing.
A changed candidate or worker attempt also prevents publication.

Run exits 0 if all commands succeeded, 1 for a recorded miss and 2 for a
refusal, including missing or malformed declarations. It prints the receipt
path. A valid standing receipt returns its previous result without repeating
the commands. To repeat a suspect reading use, for example,
`--again "a backup was running"`. Earlier receipts remain available.

For a `verifier_failed` stage where the report marks criterion C as an
environment FAIL, use `--check N --criterion C` to run only Check N, counting
from 1. This works even without a declaration. Supply the receipt as evidence
for reassessment of that candidate. For an environment-reverify ruling, keep
the round's decision unchanged. The next verifier sees the supplied result.

## Read the result

Receipts live in `state/uat/<stage>/chat-evidence/<n>/receipt.json` beside
the full combined output of each command. Each records the actor
(`AUTOMETTA_ACTOR` or `unknown`), UTC times, elapsed seconds, timeout, commands,
criteria, exits, output digests and any repeat reason.

The read-only check prints JSON with `status`, `reason`, `candidate_tree`,
`receipt` and `supplied`. The last lists each valid supplied Check with its
criterion and path. Supplied Checks never replace a declaration. Only the
highest numbered receipt for each kind counts, separately for each Check.
Damage makes a receipt count against every kind because the kind itself may
have changed. The first applicable row decides the declared result.

| Status | Exit | Meaning |
| --- | --- | --- |
| malformed | 2 | A declaration breaks the grammar |
| none | 3 | No declaration |
| absent | 1 | No declared receipt |
| altered | 1 | Receipt or output missing, unreadable, truncated or edited |
| stale | 1 | Different stage, run, worker start or candidate Git tree |
| partial | 1 | Commands or criteria differ in content or order |
| valid | 0 | The receipt matches, including when it records a miss |

The first three statuses give a null receipt. Reassessment accepts only the
newest valid receipt of its kind for the decision's candidate. The tree
includes untracked files and excludes state and ignored files. Preserving
the same files in a commit keeps the measurement valid.

Judge named criteria from valid receipts alone. Do not rerun those commands.
A non-zero exit or a figure over the limit is an implementation FAIL. Missing
valid evidence for a declared command is an environment FAIL. Judge the
remaining criteria independently. Without declarations or supplied evidence,
verification proceeds as usual.

## What a receipt does not prove

A receipt binds a result to a candidate and exposes careless edits. Any
process running as this user could write one. Refusing while a stage role
is live keeps its worker and verifier from using the verb during dispatch.
It cannot prevent a process writing files directly. The receipt does not
cover ignored files such as `node_modules` or prove that the host was idle.
