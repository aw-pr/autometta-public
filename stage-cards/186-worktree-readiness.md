# Stage card 186: Check and provision card-declared worktree dependencies

## Metadata

- **Authored:** 2026-11-25
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/186-worktree-readiness
- **Proposal:** P-20261122-6bc7
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 3
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Depends on:** 185-shared-card-preflight
- **Pairing rationale:** Sol implements worktree provisioning, with Sonnet exercising failure and recovery from a disposable checkout.
- **Open decisions:** none
- **Cold read:** Claude Sonnet reviewed the four cards and frozen fixtures together. Its material findings are incorporated in the criteria. Review used 48,965 cache-inclusive tokens.

## Surfacing concern

Promo Flow worktrees symlink node_modules to the checkout. Turbopack rejected that layout. A host check on the primary tree failed to predict the worker environment.

## Objective

Let an author declare a local dependency copy for a card and let dispatch wait for missing inputs before spending an attempt.

## Inputs

- `scripts/tick.sh`
- `scripts/add-stage.sh`
- `templates/stage-card.md`
- `docs/setup.md`
- `skills/autometta-card-review/SKILL.md`

## Deliverables

1. Support the optional card line `- **Worktree dependencies:** local-copy` and `scripts/worktree-readiness.sh REPO CARD` as a cheap, read-only check at carding or admission. Check the source node_modules directory and explain what to restore when missing. Report a temporary gap at insertion and keep the stage queueable. Reject an unknown declared mode. Preserve current behaviour when omitted.
2. At ordinary and pipelined worker admission, recheck before spending a worker attempt. Provision a private real node_modules in the actual run worktree for a declared card. Prefer filesystem cloning where available and support a safe copy fallback. Ensure copied dependencies are excluded from Git status and the landing diff without editing tracked ignore rules. Refuse or isolate dependency symlinks resolving outside the private copy. Subsequent writes to dependency files must remain local. Handle an interrupted copy without exposing a partial tree as ready. Reuse the worktree for verification. No package installation or network access for this check.
3. Describe the readiness command and diagnostics in `docs/setup.md` and the card-review skill. Explain when a quick capability probe needs the actual judging seat, including browser availability, allowed evidence writes and host process inspection. Reuse the existing network and provider gates. Preserve runtime causes separately from failed product assertions.

## Acceptance criteria

1. Both seats run the frozen worktree fixture and `bash scripts/network-fault-smoke.sh`. Missing source dependencies produce an actionable diagnosis. Restoring them makes the check pass. The real worktree contains an isolated dependency copy excluded from status and landing.
2. In the real ordinary and pipeline dispatch entry points, the verifier uses disposable repos and stubs only the external worker. Exercise missing dependencies, a failed copy and subsequent recovery. Show zero starts, unchanged failure counters, no consumed attempt and an actionable reason for each deferral. A healthy retry dispatches exactly once. Use no real provider during fixture execution.
3. Confirm a card with no dependency declaration retains its previous run-worktree behaviour, including the existing shared link. A declared card does not write through a link to the main dependency tree. Exercise a symlinked dependency that resolves outside the copy and require safe refusal or isolation. Check that the documented receipt can distinguish a stale environment from an implementation defect.

Both seats run `bash scripts/worktree-readiness-contract-smoke.sh` from the candidate checkout. The verifier records commands and observations for every criterion. Use disposable fixtures. The initial frozen positive path is intentionally left to the worker and independent verifier.

## Constraints

Keep the frozen block intact. Preserve historical cards, role boundaries, subscription routes and existing caps. Paths in committed material are repo-relative.

## Contract test

- **Test file:** `scripts/worktree-readiness-contract-smoke.sh`
- **Assertions digest:** `sha256:b0a2b2af1aecc7206f6e315bcca47fb5e49c0f6f77317d110a46e521add93478`
- **Oracle proof:** On 32df27e the temporary card queues, and no readiness command supplies the required dependency diagnostic. The historical worktree uses a symlink. No end-to-end positive reference.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 3M cache-inclusive tokens for one worker and verifier. Four first attempts total 12M, with 12M pooled for diagnosed retries. Recent harness pairs typically used around 2.5M. Track preparation and attendance separately.

## Dispatch envelope

Worker writes `state/envelopes/186-worktree-readiness.json`. Verifier writes `state/verifiers/186-worktree-readiness.json`.
