# Stage card 324: Reconcile a supplied billing export against dispatch costs offline

## Metadata

- **Authored:** 2026-12-17
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/324-reconcile-costs
- **Source:** Operator request, 17 December 2026.
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 321-dispatch-economics
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 implements the offline reader. Opus 5.5 independently checks attribution, evidence and scope. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5 on 17 December 2026, review 2 at 6e026a9a. Read only. Reconciled advisor semantics and defined malformed inputs and unknown routes.

## Surfacing concern

A subscription equivalent, a batch discount applied twice or an advisor-inclusive total can each distort the apparent difference from a bill. Replayed lines and incomplete coverage can hide that error.

## Objective

For one provider and UTC period, show supplied subscription fees, overages and API charges separately and compare only API charges with recorded metered dispatch estimates.

## Inputs (read these in your own context)

- `docs/cost-log.md` and `scripts/cost-log.sh` for ledger rows, optional dispatch IDs and the fields from 321-dispatch-economics (upstream 319-usage-pricing).
- `scripts/models.sh` for agent_family_for_identity.
- `scripts/reconcile-costs-contract-smoke.sh` for synthetic examples and the frozen command.

## Deliverables

1. Add `scripts/reconcile-costs.py`, a read-only standard library CLI. Require all five arguments in the example below.
2. Add `docs/reconcile-costs.md` with a runnable synthetic example, both input formats, result and exit semantics, duplicate keys, attribution limits and how to interpret incomplete coverage.

## Constraints

```sh
python3 scripts/reconcile-costs.py --billing bill.jsonl --ledger ledger.jsonl --provider openai --start 2026-11-01T00:00:00Z --end 2026-12-01T00:00:00Z
```

Use only the two supplied local JSONL files. No provider, credential, network, subprocess, live state discovery, repricing, ledger writes or real invoices. All money is USD. Use decimal arithmetic on source numbers and emit JSON numbers or null.

- Scope is `openai` or `anthropic`, start inclusive and end exclusive. Require valid UTC seconds `YYYY-MM-DDTHH:MM:SSZ` and start before end. Empty files are valid.
- Normalised billing lines carry provider, start, end, nonblank string `id`, `kind` (subscription_fee, overage or api), finite non-negative numeric `amount_usd` and `coverage` (complete or partial). Each line is a distinct charge allocated to its stated period. Select exact provider and period matches only. Ignore other periods even if overlapping. No proration. Sum each kind separately. Coverage describes API completeness on api lines. Fee and overage sums are supplied subtotals only.
- Select ledger rows by reap `ts` in range and `auth_route=api`. Use the identity rule in agent_family_for_identity (GPT or Codex maps to openai, Claude to anthropic). Ignore local and subscription rows. Unattributable in-period API identities are errors. Use only `metered_api_usd_est` as recorded, already adjusted for service tier. Ignore advisor, total, equivalent and savings fields. Count a finite non-negative numeric amount with `pricing.pricing_status` exact or partial as known. Missing or null estimates, absent pricing and unknown status contribute no amount.
- After selection reject repeated billing IDs, repeated (repo, dispatch_id) where the ID is present and nonblank, and identical parsed objects among ID-less ledger rows. Refuse both identical and conflicting repeats of a key. Distinct rows can share stage and role.
- Exit 0 with one JSON object containing exactly provider, start, end, `subscription_fee_usd`, `overage_usd`, `billed_api_usd`, `metered_api_usd_est`, `api_coverage` and `api_delta_usd`. Use null for each absent subtotal, preserve explicit zero. Coverage is missing when either API subtotal is absent, else partial if any selected API charge is partial or any selected API dispatch lacks a known exact estimate, else complete. Only complete has a numeric delta (billed minus estimated), otherwise null. Completeness describes the supplied data. The operator must align account, period and ledger scope.
- Input errors including unreadable files, malformed JSON, invalid scope, invalid billing lines, malformed non-null amounts or duplicates exit 2 with empty stdout and a concise stderr reason naming the field or duplicate. No traceback.

The recorded metered field is authoritative, already including any advisor charged by 321. Ignore separate advisor fields to prevent double counting. Synthetic batch inputs exercise externally supplied adjusted estimates. Reject non-object lines, invalid timestamps and invalid billing format before filtering. Validate selected amounts and duplicates after filtering. In-period unknown or missing routes prevent complete API coverage (partial if both amounts present, otherwise missing). Unattributable API identities in period fail with exit 2 regardless of requested provider. As a bill audit, reject duplicates even when a separate operational summary can collapse identical copies.

## Checks

- red: bash scripts/reconcile-costs-contract-smoke.sh

## Acceptance criteria

1. Both seats run the Check. Require both provider reports, UTC boundaries, separate charge sums, route filtering, batch and advisor handling, signed delta, explicit zero, missing sides, partial export, partial price, mixed legacy and unknown-only results. All five refusals must identify the cause. Input bytes must survive each case.
2. The verifier runs `nl -ba scripts/reconcile-costs.py` and cites lines for offline read-only operation, decimal arithmetic, exact period selection, identity mapping, duplicate keys and error handling. Trace reversed dates, overlapping periods, invalid JSON, unreadable files, unknown API identity and boolean amounts through the stated rules. Missing or contradictory evidence fails.
3. The verifier runs `cat docs/reconcile-costs.md` and replays its example with disposable synthetic files. Cite the observed report, check the guidance against deliverable 2 and confirm it explains the risk of other account traffic, reap timing and advisor costs already included in recorded estimates.

## Contract test

- **Test file:** `scripts/reconcile-costs-contract-smoke.sh`
- **Assertions digest:** `sha256:ba36222710c9ce0cd5b73249c09ffe08bd3b5fd7e9e32c1a43977b69f71fa982`
- **Oracle proof:** On 5943d643628e9a96e68cefc9f37351668d8281fb with the draft smoke, the literal Check exited 1 on the author lane with `FAIL: 324-reconcile-costs: missing scripts/reconcile-costs.py`. The direct target assertion precedes fixture construction and uses no prerequisite code. Neither upstream stage supplies this file. Keep red after 321.
- **Residual risk:** The embedded Python compiled and a fixture-only probe enumerated nine reports and five refusals. No candidate exists for execution witnesses. Empty inputs succeed with missing coverage while invalid charges and duplicate keys refuse independently. Both seats must record the candidate result and the verifier must supply criteria 2 and 3.
- **Preparation receipt:** Harness draft. Claims checked against the ledger writer and identity resolver. Parent owns independent cold read, regression baseline and exclusions, exact-head admission replay on both seats and preparation usage.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Run the Check from the checkout root. Require exit 0 on the candidate. Record revision, command, status and observations. The independent verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Only the two deliverable files may change. Serial dependency cards omit Path claims under the admission rules. Missing evidence, skipped criteria or altered frozen blocks fail acceptance. The listed cases and diff checks are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Both seats use synthetic local files. No GUI, provider access or special permissions needed.
