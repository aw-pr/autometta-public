# Stage card 335: An escalations census verb for the weekly review

## Metadata

- **Authored:** 2026-12-18
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/335-escalations-census
- **Source:** Weekly review, 18 December 2026.
- **Proposal:** P-20261117-046c
- **Capabilities:** orchestration
- **Depends on:** 334-escalation-recovery-display
- **Dispatch:** stacked
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 adds one read-only verb to a shell script and replaces a skill snippet. Opus 5.5 checks the output grammar and the skill wording independently from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 18 December 2026, pool-b.review, read-only without execution. Resolved that the grammar binds beyond the frozen cases, that the window reads creation time, and froze field hygiene (tabs, invalid JSON, repeated keys, impossible stamps), the usage bounds and directory creation.
- **Scope:** scripts/escalations.sh, skills/autometta-weekly-review/SKILL.md, docs/tick-loop.md, scripts/escalations-census-contract-smoke.sh

## Surfacing concern

The weekly review tallies the week's processed escalations with an inline `awk` loop in its skill. It has no test, and a change to the escalation file shape would make it drop rows without a word.

## Objective

`scripts/escalations.sh census --days N` prints the processed escalations of the last N days in a fixed, tested grammar, and the weekly review skill runs the verb instead of its own loop.

## Inputs (read these in your own context)

- `scripts/escalations.sh`, `escalations_dir`, `escalation_write` (the file shape it writes) and `escalations_main` (verbs and usage).
- `skills/autometta-weekly-review/SKILL.md`, procedure step 1, the census snippet and the sentence after it.
- `docs/tick-loop.md`, the `### Escalations` section, where the other verbs are listed.
- `scripts/escalations-census-contract-smoke.sh`, this card's frozen test.

## Deliverables

1. Add a `census` verb to `scripts/escalations.sh` with this grammar:

| Element | Rule |
|---|---|
| Invocation | `escalations.sh census --days N`. N is a decimal integer from 1 to 9999 with no sign. Anything else (no `--days`, no N, 0, above 9999, a leading `+` or `-`, letters, another flag, an extra argument) prints a usage line naming `census` to stderr, nothing to stdout, and exits 2. |
| Folder | `processed/*.md` directly under `escalations_dir` (so `AUTOMETTA_ESCALATIONS`, else `$AUTOMETTA_HOME/escalations`). `pending/` is never read. A missing folder prints nothing and exits 0. |
| Window | The id's leading `YYYYMMDDTHHMMSSZ` stamp, read as UTC. This is the escalation's creation time, as the snippet it replaces used; acknowledgement time is not read. A file is in the window when that time is at or after now minus N days. A file whose name has no such stamp, or a stamp that is not a real date and time, is malformed whatever N is. Out-of-window files are not parsed. |
| Front matter | Line 1 is `---`; it ends at the next `---` line. Each line is `key: value`; a value starting with `"` is decoded as JSON, otherwise taken as written after trimming. A quoted value that is not valid JSON, or a key that appears twice, makes the file malformed. `kind` and `repo` must be non-empty. |
| Headline | The first non-blank line after the closing `---`, as written. |
| Proposal ids | Matches of `P-[0-9]{8}-[0-9a-f]{4}` in the ack note only: the lines after the last line starting `acked: `. Each id once, in order of first mention, joined by `,`. No ack line, or no id in the note, gives `-`. Ids in the body never count. |
| Row | `kind`, repo basename (trailing `/` ignored), headline, id (file name without `.md`), proposal ids: five fields joined by a tab, one line per file. A tab inside kind, repo or headline is written as one space, so every row has exactly five fields. |
| Order | Rows sorted as whole lines by byte value (`LC_ALL=C sort`). |
| Malformed | An in-window file with no front matter, a quoted value that is not valid JSON, a repeated key, no `kind` or `repo`, or no headline, an unreadable file, or a name with no valid stamp: one stderr line starting `census: malformed <id>` and continuing with a reason, no stdout row. Valid rows still print. Exit 1 when any file was malformed, otherwise 0. |
| Effects | Read only. No file or directory under the escalations folder is created, changed or removed. Permissions and timestamps are judged from the verifier's reading of the diff. |

2. In `skills/autometta-weekly-review/SKILL.md` step 1, replace the `cutoff=` and `for f in ...` snippet with `scripts/escalations.sh census --days 7`, and rewrite the sentence after it to describe the five columns and the malformed report. Keep the rest of step 1 ("Open every halt, and every kind that repeats on one repo, and read its ack note" onwards) as it is.
3. In `docs/tick-loop.md`, the `### Escalations` section names `scripts/escalations.sh census --days N` beside the other verbs, in one sentence.

## Constraints

Do not change `list`, `show`, `ack`, `escalation_write`, `escalations_scan` or the file shape. Do not read the operator's escalations in any test. No new card-time check in any skill. Only the Scope paths may change.

## Checks

- red: bash scripts/escalations-census-contract-smoke.sh
- green: bash scripts/escalations-smoke.sh
- red/green after 334-escalation-recovery-display: bash scripts/escalation-recovery-display-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check. All exit zero on the candidate. The first Check judges deliverables 1 to 3; its twelve cases are the frozen coverage. The Deliverables grammar binds beyond them.
2. The independent verifier runs `git diff <dispatch-base-sha> HEAD --name-only` with the recorded dispatch base and requires only the Scope paths. It reads the diff of `skills/autometta-weekly-review/SKILL.md` and confirms only the snippet and the sentence describing its output changed, and that the sentence names the five columns and the malformed report. A Deliverables row the candidate violates fails the stage when the verifier shows it with a reproducing command. Anything else goes in `additional_findings` and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/escalations-census-contract-smoke.sh`
- **Assertions digest:** `sha256:7778597dbdb8a6d20762b3f80c6cc7e91970b28f398d90edb7a55e48bd3af202`
- **Oracle proof:** At lane HEAD `0df3db90` (base `69c2a725` plus the card 334 commit, `scripts/escalations.sh` unchanged) the smoke exits 1 at case `rows`: `exit 2, stderr [Usage: escalations.sh list | show <id> | ack <id> [note]]`, because the verb does not exist. Run by name, every case except `read-only` fails for its own reason (`tabs` at `exit 2`, `usage` at its first invalid call, whose usage line does not name `census`); `read-only` passes on the base by design. A scratch stand-in built on the 334 stand-in passed all twelve cases, and twenty-three single-gate mutants each failed their case: whole-file ids, no dedupe, exit 0 on malformed, silent malformed, no window, pending counted, unsorted, full repo path, hard-coded folder, missing folder as error, N of 0 accepted, a write into the folder, the old loop left in the skill, the doc sentence missing, invalid JSON taken raw, a repeated key overwriting, an impossible stamp accepted, tabs kept, N of 10000 accepted, a leading `+` accepted, an extra argument ignored, a usage line without `census`, and a directory created under the folder.
- **Residual risk:** The window boundary itself is not frozen, because a fixture on it would race the clock; fixtures sit at least twelve hours from every boundary used.
- **Preparation receipt:** Harness card. Claims closure: no script or smoke reads the weekly review snippet; `docs/learning-log.md` mentions the census in prose only. Rehearsal against the stand-in is listed in the parent report. `scripts/session-start-escalations-smoke.sh` is left out of Checks: it asserts a one-second hook timing that failed on a loaded host and in the sandbox during card-test, and it does not exercise the census. Cold read and seat replays by the parent.

## Out of scope

`autometta-learning-log`, `docs/learning-log.md` (its prose does not quote the snippet), the TUI, the fleet watch, and any change to how escalations are written or acknowledged.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and loop allowance.

## Dispatch envelope

Record each command, exit status, revision and observation. The verifier checks the frozen digest and the full diff against the recorded dispatch base. Missing evidence fails. Put unrelated findings in `additional_findings`.

## Family-specific notes

Both seats use a disposable controller home and escalations folder built by the smoke. No network, provider or live controller access.
