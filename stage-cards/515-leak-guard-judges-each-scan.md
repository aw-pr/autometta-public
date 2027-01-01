# Stage card 515: The leak guard asks each scan on its own what is new

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/515-leak-guard-judges-each-scan
- **Source:** P-20261231-b009, approved by the operator on 31 December 2026, after a small follow-up card was recommended for the two gaps: "okay take you recoendation and run yolo".
- **Proposal:** P-20261231-b009
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 502-rulings-commit-past-base-text
- **Scope:** scripts/lib/leak_guard.py, docs/dispatch-contract.md, scripts/leak-guard-judges-each-scan-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** As card 501: the change decides what a publish guard lets through, so Astra 6.3 builds it and Opus 5.6 judges from the other family.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 31 December 2026, read-only at e9f398e9, no blockers. Two gaps, both now named verifier probes in criterion 5

## Surfacing concern

Card 501's verifier found two ways for a candidate to add guarded text and still reach its verifier. Both ran through the tick.

- `private/n.md` is exempt from the personal scan alone and holds a strict and a personal phrase. The candidate renames it to `pub.md`. The hook refuses the old lines at the old path for the strict phrase, so the personal phrase counts as old too.
- `big.txt` has 60 KB of text and then a NUL byte. The scanner's `grep -I` reads it as text. The comparison sees a NUL, marks the added lines as binary, and the scanner skips them.

## Objective

Text that leaves a path exempt from one scan is new to that scan, and the comparison calls a file binary only when the hook's own strict scanner skips it.

## Inputs (read these in your own context)

- `scripts/leak-guard-judges-each-scan-contract-smoke.sh` (frozen). Read it first.
- `scripts/lib/leak_guard.py`: only the functions behind the `added-lines` command.
- `scripts/git-hooks/pre-commit` and `scripts/publish-guard-strict-scan.sh`: the two scans, their exemptions and `grep -I`.
- `docs/dispatch-contract.md`: the paragraph that begins "Before each verifier start, the tick also runs the subscriber's leak guard".

Do not read anything else unless you need to; keep your context lean.

## Rules

The hook stays the only judge, and its output is not parsed. To ask one scan alone, offer the hook a tree with that scan's pattern file and not the other's.

**Renamed files.** The lines a renamed file keeps are judged for each configured pattern file on its own:

| That scan alone, on the kept lines at the old path | At the new path | Outcome |
| --- | --- | --- |
| refuses | not needed | old to that scan |
| accepts | accepts | nothing to find |
| accepts | refuses | a finding the candidate adds |

If the hook refuses the old path with no pattern file at all, for example because of its name, that refusal is not a scan's. The scan then counts as accepting the old path. A finding for either scan is enough. Files are still judged one at a time.

**Binary files.** A file is binary if the strict scanner skips it, and text if the scanner reads it, NUL bytes or not. This is asked of the whole file, for the base's version and the candidate's.

| Base's version | Candidate's version | Lines judged |
| --- | --- | --- |
| text | text | The added lines, and the scanner reads every one, whatever NUL bytes they or the file hold |
| binary | text | Every line, as today |
| either | binary | The added lines, still skipped by the scanner, as today |

A hint: a pattern file whose one pattern matches any line shows whether the scanner reads a file, without copying its rule. `grep -I` on macOS looks only near the start of a file; other versions differ.

## Deliverables

1. `scripts/lib/leak_guard.py`: both rules.
2. `docs/dispatch-contract.md`: the paragraph on the comparison says that each scan is asked on its own about a rename, and what makes a file binary.
3. `scripts/leak-guard-judges-each-scan-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- A candidate with no rename and no NUL byte gets the same hook runs in the same order as today. Criterion 5 says how the verifier measures it.
- The command keeps its arguments and its exit codes. A hook exit other than 0 or 1 from any added run is a comparison that cannot judge.
- Hook output still goes only where the caller sends it, and scratch objects stay out of the subscriber's object store.
- No change to the hook, the scanner, `scripts/tick.sh`, how a card is committed, or another frozen test.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/leak-guard-judges-each-scan-contract-smoke.sh
- green: bash scripts/leak-guard-judges-each-scan-contract-smoke.sh controls
- green: bash scripts/leak-guard-compares-findings-contract-smoke.sh
- green: bash scripts/rulings-commit-past-base-text-contract-smoke.sh
- green: bash scripts/preserved-work-and-candidate-leaks-contract-smoke.sh
- green: bash scripts/dispatch-fault-halts-are-labelled-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/owed-prose-truth-ups-contract-smoke.sh
- green: bash scripts/operator-guidance-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **Each scan has its own exemptions (P-20261231-b009).** `phrase-leaves-a-path-one-scan-exempts` and `old-name-refused-by-the-hook-is-not-a-scan`.
2. **The scanner decides what is binary (P-20261231-b009).** `phrase-in-a-file-with-a-late-nul`, `skipped-file-that-is-now-read` and `old-phrase-stays-old-without-the-late-nul`.
3. **Nothing old becomes new.** The controls: `rename-both-scans-read-is-old`, `strict-phrase-was-never-exempt` and `rename-inside-the-exemption-is-old`.
4. **What stays.** Checks 3 to 9 pass, with cards 501's and 502's tests unchanged.
5. **Verifier probes.** Run these in throwaway repos with synthetic patterns, and record each command and what it showed.
   - By reading: the doc paragraph matches the two tables, and an odd hook exit from an added run makes `added-lines` exit 2.
   - A file that is text on the base and that the scanner skips on the candidate, with a guarded phrase in the added lines: the phrase is not reported, as on the base commit.
   - A candidate with no rename and no NUL byte, with a hook that writes one line for each run it gets: the number and order of the lines are the same on the base commit and on the candidate, once for a candidate that adds nothing guarded and once for one that does.
6. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the Scope paths changed.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/leak-guard-judges-each-scan-contract-smoke.sh`
- **Assertions digest:** `sha256:1819bf1892d3bf23ad358aaf195b82e2f3dd58006329fb911af419b317398aa9`
- **Oracle proof:** Red on `d525229e` with a stand-in for card 502, first at `phrase-leaves-a-path-one-scan-exempts`: "a verifier started on a candidate that adds a finding". All five risk cases exit 1 there, each on its own assertion, and the three controls pass. An uncommitted stand-in passes all eight cases. Seven altered stand-ins, one for each rule, turn their case red. The logs are author scratch, not committed.
- **Residual risk:** The late NUL cases need a `grep` that reads past one, as macOS's does. With another they may fail although the candidate is right, but they cannot pass wrongly. A rename costs a few more hook runs for each file.
- **Neighbours left out:** Other smokes read other sections of `docs/dispatch-contract.md`. They are left to the parent's full run on the merged result.
- **Preparation receipt:** Harness card. Seats, base red, stand-in, altered stand-ins, every Check on the stand-in and strict lint done. card-test is the parent's, once card 502 is on the base. Usage recorded by the parent.

## Out of scope

- Exemptions inside the strict scanner, which has no list of its own per repo.
- A phrase that moves between two files.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 5M cache-inclusive tokens per worker/verifier pair. Comparable: 472-rebased-stage-names-its-landed-commit measured 5,673,906 tokens for a change that also reached the tick. First attempt and up to nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the run worktree, and repeat the same call while it exits 3. Keep FILE outside the deliverables, under `state/`. Colours describe the base; the candidate must exit 0 on every Check. Record revision, command, exit and the printed result line for each. A Check that times out on a busy host is run again alone, and both runs are recorded. Leave the change uncommitted. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Bash 3.2, Git, jq, yq and Python 3. Everything runs offline in throwaway repositories with synthetic phrases. The fixtures are read from this repo's Git history. No Check reads the process table or opens a socket.
