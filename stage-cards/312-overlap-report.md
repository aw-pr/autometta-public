# Stage card 312: Report historical role overlap and idle time offline

## Metadata

- **Authored:** 2026-12-14
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/312-overlap-report
- **Source:** Operator request, 14 December 2026.
- **Capabilities:** orchestration
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 handles the bounded change. Opus 5.5 independently checks the evidence and the limits of the conclusions. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, 14 December 2026, read-only (read2.review, 312). No execution by reviewer. Revised zero and historical rows, interruption flags, attempts, input errors and timing evidence.
- **Path claims:** scripts/overlap-report.py

## Surfacing concern

Role durations include reap latency. Adding concurrent durations double counts busy time. A gap alone says nothing about dependencies, headroom or whether another dispatch was possible.

## Objective

Measure observed worker and verifier concurrency from one exported repo history and keep timing-only opportunities separate.

## Inputs (read these in your own context)

- `docs/cost-log.md`, timestamp and wall clock semantics.
- `scripts/cost-log.sh`, emitted JSONL fields and zero fallback.
- `scripts/tick.sh`, worker, verifier and interrupted dispatch accounting.
- `scripts/phat-controller.sh`, fixer and referee elapsed seconds and collection.

## Deliverables

1. `scripts/overlap-report.py` provides a standalone standard-library command. Document the input, fields, limitations and example invocation in its module docstring.

## Constraints

Run `python3 -IB scripts/overlap-report.py FILE` with one explicit UTF-8 cost-log JSONL slice from one repo and observation period. Read only that file. Never discover a checkout, query live state, write files, call providers, spawn processes or change policy. No CLI wiring. For missing or unreadable files, invalid UTF-8 or more than one distinct non-empty repo string across parsed objects, exit non-zero with a diagnostic on stderr and empty stdout. Otherwise emit one JSON object to stdout and exit 0. Preserve separate attempts. Ignore blank lines and unrelated fields.

## Checks

- red: bash scripts/overlap-report-contract-smoke.sh
- green: bash scripts/cost-log-smoke.sh

## Acceptance criteria

1. Read the producer's UTC `ts` (real YYYY-MM-DDTHH:MM:SSZ) and `wall_clock_s` in whole seconds. Count retired `phat-controller` objects as ignored before timing validation. Otherwise require a non-empty string repo and stage_id, worker, verifier, fixer or referee role, valid timestamp and non-negative integer duration. Count otherwise valid zero-second rows as ignored because zero can also represent missing timing. Neither ignored class affects the observation window. Count malformed JSON, non-objects and invalid rows as rejected, including negative, boolean, floating-point and string durations.
   - Count positive usable rows as valid. Count the subset whose `result` is exactly `aborted` or `refused` as interrupted. Keep their observed time including measured overlaps. Elapsed time can include a provider refusal or unsuccessful attempt. Other or absent results do not flag an interruption.
   - Output exactly basis="reap_estimate", integer counts valid, ignored, rejected and interrupted, boolean incomplete (any rejection or no valid rows), span_s (earliest start to latest end), busy_s (union of all four roles), idle_s (span minus busy), overlap_s, measured and hypothetical. Use half-open intervals ending at ts and starting wall_clock_s seconds earlier. Keep valid-row measurements on partial input. With none, all four durations are null and both lists empty. Explain collection delays, zero fallback and why even clean logs cannot prove coverage, useful work or exact process times.
2. For every positive intersection of verifier and different-stage worker emit [verifier stage, worker stage, seconds] in measured. Only these two roles qualify. Each valid row represents one attempt. Retain duplicate triples for separate pairs. overlap_s is the union of these intersections. For each uninterrupted verifier without such overlap, take the earliest uninterrupted different-stage worker starting at or after its end, breaking ties by ascending worker stage then ascending worker duration. If present, emit the same triple in hypothetical with the shorter duration as a possible overlap ceiling. Suppress all hypotheses on incomplete input. Sort both lists lexicographically by triple. No inferred dispatch mode, eligibility, cause or guaranteed savings. The unordered fixture and reverse both yield 29 seconds span, 25 busy, 4 idle and 4 overlap despite measured entries of 4 and 2. The B to D ceiling is 4. Same-stage concurrency and touching endpoints contribute zero measured overlap.
3. Both Checks pass including mixed, unusable and empty evidence and unchanged fixture bytes, modification time and directory contents. The verifier runs `nl -ba scripts/overlap-report.py` and traces file access, imports, interval arithmetic and documentation against Inputs and the diff. Cite producer and candidate lines for UTC seconds and zero fallback, both interrupted results, and the delay between elapsed sampling and collection for fixer and referee. Trace missing result, unreadable input and repeated attempts. Verify that a fixer cannot substitute for a worker, that refusal cannot supply a hypothetical tail and that equal worker start and stage select the shorter duration. Cite read-only paths and limits of hypothetical timing. Reject unsupported claims or external effects.

## Contract test

- **Test file:** `scripts/overlap-report-contract-smoke.sh`
- **Assertions digest:** `sha256:9163b335882be5276612512df2799a2c2f3ff6b40077c57d50b4996247d2c043`
- **Oracle proof:** At `aab38a85` with the revised smoke on 14 December, host shell with isolated HOME, Check 1 exited 1 with `FAIL: 312-overlap-report: missing offline report entry point`. Check 2 exited 0. No skipped Checks.
- **Residual risk:** No production entry point exists on base. Canned JSON exercises assertion reachability only. Criterion 3 requires independent inspection alongside real candidate runs.
- **Preparation receipt:** Harness class. Claims checked and focused regressions rehearsed. Shared baseline at `71d7ea3b` (181/200 green) with named exclusions in `docs/reviews/2026-12-14-batch-309-318-baseline.md`. Admission records the exact replay commit, both seats and separate preparation usage.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2.0M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Only `scripts/overlap-report.py` may change. Missing evidence, skipped Checks or changes outside scope fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

Independent root. Claims allow pipeline consideration. Keep the configured pairing rule and all gates. If paired, land head first on success, hold the order link through awaiting integration and check actual file disjointness before replay or landing. Stall conflicts, release the tail on head failure and keep recovery serial for that pair.

## Family-specific notes

Offline shell and Python 3 only. Use disposable fixtures, with no live state, providers, network or GUI.
