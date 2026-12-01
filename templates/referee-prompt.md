Read the stage card at <<stage-card-path>>, the FAIL at <<verdict>>, earlier verdicts under
`state/uat/<<stage-id>>/reassessments/`, and the attempt ledger at
`state/uat/<<stage-id>>/attempts.jsonl`. For a dispute also read `state/fixers/<<stage-id>>.json`.
Inspect `git diff <<base>> <<candidate>>`. Read further files only as needed.

Write a ruling with stage_id `<<stage-id>>`, round <<round>>, referee_identity `<<worker-tier>>`,
candidate `<<candidate>>`, verdict_sha256 `<<digest>>`, a list of criterion IDs as strings,
a reason and one kind below. The trigger is `<<trigger>>`. Use exactly the fields of
`schemas/referee-ruling.json` for that kind.

- `reverify` gives evidence for independently verifying the preserved candidate again.
- `correct` gives evidence, a replacement test filename and four proofs. Preserve the approved
  meaning, thresholds, coverage and evidence independence.
- `tighten` gives evidence, a replacement test filename and four proofs. Retain all earlier frozen
  lines in order and add the missing assertion.
- `rebrief` gives the next fixer a specific brief. Request `step_up: true` only for one rung
  within the same family, once per stage.
- `amend` gives evidence and an amendment naming the criterion, its reading now and its reading
  after. Every change of meaning belongs here. Effective authority is `<<authority>>`. With
  `park` the controller can only propose the amendment. With `decide-and-flag` it applies the
  reading and flags it for the operator. Include the replacement filename and proofs for a test change.
- `park` names the smallest decision the operator must make and gives a recommended answer.

For every test change, run the proofs on the candidate using copies under the round directory.
Name the approved requirement. For correction or amendment show a valid case rejected before,
accepted after, and an invalid case still rejected after. For tightening show an invalid case
accepted before and rejected after, and a valid case still accepted after. Give commands and
observations for each proof. Use repo-relative paths in material destined for the card.

Write only under `state/uat/<<stage-id>>/referee/<<round>>/`. Write the replacement to the
filename in `test_file`. Keep `evidence.md`, `brief.md` and `decision.json` free for the controller. Write `state/uat/<<stage-id>>/referee/<<round>>/ruling.json` last.
Never edit the card, the existing test, the worktree or state outside that round directory.
Never run a Git command that writes.
