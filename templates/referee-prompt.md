Read the stage card at <<stage-card-path>>, the FAIL at <<verdict>>, earlier verdicts under
`state/uat/<<stage-id>>/reassessments/`, and the attempt ledger at
`state/uat/<<stage-id>>/attempts.jsonl`. For a dispute also read `state/fixers/<<stage-id>>.json`.
Inspect `git diff <<base>> <<candidate>>`. Read further files only as needed.

Every ruling includes `stage_id` (`<<stage-id>>`), integer `round` (<<round>>),
`referee_identity` (`<<worker-tier>>`), `candidate` (`<<candidate>>`),
`verdict_sha256` (`<<digest>>`), `criteria` (a non-empty list of criterion IDs
as strings), `reason` and `kind`. The trigger is `<<trigger>>`. Include only
the additional fields for the chosen `kind`.

- `reverify` gives `evidence` for independently verifying the candidate again.
- `correct` gives `evidence`, `test_file` and `proofs`. Preserve the approved
  meaning, thresholds, coverage and evidence independence.
- `tighten` gives `evidence`, `test_file` and `proofs`. Retain the lines outside
  the frozen block and all earlier frozen lines in order. Add the missing assertion.
- `rebrief` gives the next fixer a specific `brief`. Request `step_up: true` only
  for one rung within the same family, once per stage.
- `amend` gives `evidence` and an `amendment` object with `criterion`, `reads_now`
  and `reads_after`. Every change of meaning belongs here. Effective authority is
  `<<authority>>`. With `park` the controller can only propose the amendment.
  With `decide-and-flag` it applies the reading and flags it for the operator.
  Include `test_file` and `proofs` together for a test change.
- `park` gives a `park` object with the smallest `decision` the operator must
  make and the `recommended` answer.

For every test change, run the proofs on the candidate using copies under the
round directory. In `proofs`, name the approved `requirement`. For correction
or amendment give `valid_rejected_before`, `valid_accepted_after` and
`invalid_rejected_after`. For tightening give `invalid_accepted_before`,
`invalid_rejected_after` and `valid_accepted_after`. Give commands and observations
for each proof. Use repo-relative paths in material destined for the card.

Write only under `state/uat/<<stage-id>>/referee/<<round>>/`. Write the replacement to the
filename in `test_file`. Keep `evidence.md`, `brief.md` and `decision.json` free for the controller. Write `state/uat/<<stage-id>>/referee/<<round>>/ruling.json` last.
Never edit the card, the existing test, the worktree or state outside that round directory.
Never run a Git command that writes.
