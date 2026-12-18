# Stage card 273: Tickers compare and display a stable seven-character build revision

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/273-ticker-build-revision
- **Proposal:** P-20261211-17c8, P-20261211-a716
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Cross-family pairing from card 268, with medium worker effort for the narrow shell change.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, read-only, 11 December. The aggregate dashboard uses its short revision as vendor metadata, not the fallback comparison. The verifier checks the unknown checkout guard and the editable fit assertions by diff. The fixture requires the normal full Git history.

## Surfacing concern

Card 264's verifier found false build drift when Git grew its automatic abbreviation to eight characters. The checkout ID kept all eight characters while the installed ID was cut to seven. The same fallback comparison appears in the agent, status and fleet tickers. The fit smoke also built its expectations from Git's automatic abbreviation.

## Objective

Display and compare the first seven hexadecimal characters of known build revisions in all three tickers.

## Inputs (read these in your own context)

- `scripts/agent-ticker.sh`, `scripts/status-ticker.sh`, `scripts/attach.sh` (each `refresh_build_status`)
- `scripts/ticker-fit-smoke.sh` and `scripts/offline-smoke-homes-contract-smoke.sh`
- `scripts/ticker-build-revision-contract-smoke.sh` (frozen oracle)

## Deliverables

1. Apply the same fixed seven-character display and comparison to the agent ticker, status ticker and fleet ticker in `attach.sh`. Obtain the real checkout object ID and take its first seven characters. Git's `--short=7` sets a minimum and can still return more characters. Keep the existing unknown fallback and suppress fallback drift when either side is unknown.
2. Update `scripts/ticker-fit-smoke.sh` to derive its seven-character expectations independently of Git's abbreviation setting and retain its existing fit, transcript, warning, refresh and call-count assertions. Use an eight-character matching installed revision in its fixture.

## Constraints

Path claims: `scripts/agent-ticker.sh`, `scripts/status-ticker.sh`, `scripts/attach.sh`, `scripts/ticker-fit-smoke.sh`.

- Preserve the 60-second build-probe cache and the existing checkout and installed-version sources. Keep aggregate dashboard drift and other ticker behaviour as before.
- Preserve frozen blocks. Use offline fixtures and leave live controller data alone.
- Preparation evidence uses `765f92e0572677ac23b04e28d62ca3e49093ae71`. The false drift in the fit smoke and its wrapper is within scope. For an independent baseline failure, record the exact base and candidate commands, statuses and first failing assertion. Candidate-only regressions fail acceptance.

## Checks

- red: bash scripts/ticker-build-revision-contract-smoke.sh
- red: env PYTHONDONTWRITEBYTECODE=1 GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.abbrev GIT_CONFIG_VALUE_0=8 bash scripts/ticker-fit-smoke.sh
- red: env PYTHONDONTWRITEBYTECODE=1 GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.abbrev GIT_CONFIG_VALUE_0=8 bash scripts/offline-smoke-homes-contract-smoke.sh tickers

## Acceptance criteria

1. Both seats run every Check and require exit 0. Each production ticker shows a seven-character checkout ID under forced eight-character Git abbreviation. A matching eight-character installed ID produces no drift. A different eight-character installed ID produces a warning with exactly seven characters on each side. An unknown installed ID produces no fallback warning.
2. The verifier reviews the four-file diff against the dispatch base for fixed slicing of a real checkout ID, preservation of the unknown-checkout guard and cache, and retention of fit smoke assertions and its eight-character matching input. Report unrelated findings separately with reproduction.

## Contract test

- **Test file:** `scripts/ticker-build-revision-contract-smoke.sh`
- **Assertions digest:** `sha256:ad877c437d6a47376c382c0bfc3b3a00a7a5f42c9fb877ad7ae86abe02c78a31`
- **Oracle proof:** On `765f92e0` the default run exits 1 at `agent/match: unexpected build drift`. In individual runs all three matching cases report false drift, all three mismatching cases fail the warning-width assertion, and all three unknown cases fail the checkout header assertion. Nine individual controls with third argument `7` pass on base. The default nine-case sequence also passed together on a disposable stand-in. The fit smoke and ticker-only wrapper both hit `matching builds raised a drift warning` on base. The oracle drives the production one-frame entry points with real HEAD and parent IDs and stubs only `autometta --version`.

- **Preparation receipt:** See `docs/reviews/2026-12-11-run-fixes-and-wave-2.md` for the shared 143/163 baseline, all 20 exclusions and rehearsal method. Reviewed consumers and lessons, reproduced the stated red and checked a disposable positive control. The Checks select regressions for the listed deliverables.

## Out of scope

Dashboard-derived drift rules, launcher version output, attach session management and unrelated baseline failures.

## Budget

- **Preparation allowance:** Measured separately in the shared batch receipt. No runtime cap change.
- **Worker wall-clock:** 40 minutes
- **Verifier wall-clock:** 35 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker and verifier attempt combined. Initial attempt plus up to nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record commands, revision, exit status and output. The verifier records the frozen digest and diff scope.

## Family-specific notes

Use a checkout with a parent commit, as in the build clone. Offline checks use temporary fixtures with Bash, Git and Python 3. Run the wrapper in ticker-only mode.
