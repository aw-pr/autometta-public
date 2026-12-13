# Stage card 307: Declare and probe core Python dependencies

## Metadata

- **Authored:** 2026-12-13
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/307-python-dependencies
- **Proposal:** P-20261211-3650
- **Capabilities:** shell, python
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Opus 5.5 handles shell and Python import diagnostics. Sol 6.1 independently checks the offline cases and fallback boundaries. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, read-only (reviewA.review, 307). No execution by reviewer. Clarified missing interpreter output, import path and SDK guidance. Strengthened shim handling, stdout, bytecode, CLI, exception and pin checks. Approval and admission handled centrally.
- **Path claims:** scripts/requirements-core.txt, scripts/check-deps.sh, docs/machine-dependencies.md

## Surfacing concern

A successful command lookup can hide a broken import until run summary or fix collection. A hard failure in global preflight would stop every tick, including hosts where the separate jsonschema CLI can still collect a fix. A module can be discoverable and fail to import.

## Objective

Give operators one core requirements file and report actual import readiness on the same PATH python3 the scripts use.

## Inputs (read these in your own context)

- `scripts/check-deps.sh`, `scripts/init-host.sh` and `scripts/tick.sh` for status and callers.
- `scripts/run-summary.sh` and `scripts/lib/run_history.py` for yaml.
- `scripts/lib/reassessment.py` and `scripts/validate-verifier-artefacts.sh` for the validator and CLI boundary.
- `scripts/requirements-sdk.txt`, `scripts/spawn-verifier.sh` and `docs/machine-dependencies.md` for SDK pins, route selection and current gaps.

## Deliverables

1. `scripts/requirements-core.txt` lists only PyYAML and jsonschema, one plain distribution per line, optional version bounds compatible with the existing SDK pin. No SDK dependency.
2. `scripts/check-deps.sh` reports both imports independently with the existing status helpers.
3. `docs/machine-dependencies.md` updates both package rows and gap 6 with the core install command, statuses, affected consumers and fallback limits.

## Constraints

Keep the global exit policy. Missing python3 remains mandatory. Missing packages are advisory because tick and init-host both gate on this command. Use PATH python3 directly and honour PYTHONPATH as the consumers do. Do not use -I or -E. Prefer a single interpreter start per tick with independent import handling. No interpreter search, environment activation, installs, network calls or writes by the probe. Suppress import tracebacks and bytecode writes. Keep SDK requirements, dispatch, validators and their existing fallbacks unchanged.

## Checks

- red: bash scripts/python-dependencies-contract-smoke.sh
- red: bash scripts/python-dependencies-contract-smoke.sh declarations
- green: bash scripts/python-dependencies-contract-smoke.sh regression

## Acceptance criteria

1. On PATH python3, actually import yaml and Draft202012Validator from jsonschema. Print one stdout row per package, `PASS PyYAML` and `PASS jsonschema` when available. Replace only the affected status with WARN on failure and include `scripts/requirements-core.txt` on each warning. Exercise both present, broken yaml alone (separate ImportError and RuntimeError cases), jsonschema lacking the validator with and without a CLI on PATH, and both modules absent. All six exit 0 on otherwise complete fixtures. Mention `fix-collect` on the jsonschema warning only when the CLI is found, as a possible fallback for that consumer alone. Never count it as an import or execute it. The complete fixture passes preflight and removing python3 yields `MISSING python3` and exit 1 with no package rows. Keep stderr empty in all fixtures.
2. The core list contains exactly PyYAML and jsonschema. Any jsonschema bounds must admit the SDK pin 4.23.0. Both package rows name WARN. Document `python3 -m pip install -r scripts/requirements-core.txt` as guidance only. Correct the old gap text and explain why CLI availability cannot satisfy artefact validation. The existing validator hint for the SDK list stays valid because that broader list also includes jsonschema. Explain the narrower core option in the dependency guide.
3. The independent verifier runs `nl -ba scripts/check-deps.sh`, `cat scripts/requirements-{core,sdk}.txt docs/machine-dependencies.md` and reviews the dispatch-base diff against Inputs. Cite lines for the interpreter and real imports, stdout and warning handling, absence of probe side effects, retained required-command and credential checks, compatible package declarations and accurate consumer guidance including the fix-only CLI fallback. Reject contradictory or missing evidence. No actual installation.

## Contract test

- **Test file:** `scripts/python-dependencies-contract-smoke.sh`
- **Assertions digest:** `sha256:ac25948624fe9e62678ee9247719dd8d441bd61045909c1ff4584e38ad67d7be`
- **Oracle proof:** On `7e2ac418` in the preparation worktree, host Bash exited 1 on the absent PASS PyYAML row after successful preflight, 1 on missing core requirements and 0 on the complete and missing-interpreter regression.
- **Residual risk:** The isolated PATH exercises import behaviour, not package resolution. Criterion 3 checks the documentation, compatibility and probe boundaries independently.

- **Preparation receipt:** Harness class. Claims traced, focused base Checks rehearsed and independent read-only review addressed. Shared baseline on `7e2ac418` with 163/190 green. See `docs/reviews/2026-12-13-batch-300-308-baseline.md` for the full comparison and exclusions. Admission records the exact replay revision, seat results and separate preparation usage.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair following stage 297. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks at the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The verifier checks the frozen digest and full diff against the recorded dispatch base. Only the three claimed files may change. Missing evidence, skips or scope drift fail acceptance. The listed cases are exhaustive. Record unrelated findings in `additional_findings`.

## Family-specific notes

Use the offline fixtures in the frozen smoke. They isolate HOME, PATH and Python modules in a disposable checkout skeleton. Each seat records the printed PATH and resolved interpreter pair. The wrapper resolves sys.executable before isolating PATH and uses -S to exclude host packages. The declarations Check parses bounds offline with packaging or the copy bundled with pip. Report an environment gap if neither is available. No installs, controller, providers or GUI.
