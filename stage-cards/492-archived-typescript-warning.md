# Stage card 492: Worktree readiness warns when TypeScript can reach archived sources

## Metadata

- **Authored:** 2026-12-28
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/492-archived-typescript-warning
- **Source:** Weekly review, 28 December 2026. Operator, asked whether to approve the fourteen proposals listed by id: "yes approve those 14".
- **Proposal:** P-20261226-3951
- **Capabilities:** orchestration
- **Path claims:** scripts/worktree-readiness.sh, docs/setup.md, scripts/archived-typescript-warning-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** The operator asked for the stronger models while quota is plentiful (P-20261222-7aa8), which answers the frontier-tier note. Astra 6.3 at medium effort adds one check to one script. Opus 5.6 judges from the other family that it blocks nothing.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 28 December 2026, at ff29cf44; findings folded in

## Surfacing concern

A run worktree's `state` is a link to the subscriber's own `state` directory, and TypeScript follows links when it expands `include`. In promo-flow card 130 the linked `state/uat/106` and `state/uat/107` held old sources with 17 missing imports. They broke the ordinary type check and the worker's build, and both roles repeated their validation. Prompt guidance for this landed earlier (card 333), and card 130 still paid for it.

promo-flow's `tsconfig.json` includes `**/*.ts` and excludes only `node_modules` and `docs/**`. One more entry under `exclude` ends the problem for that repository. Nobody is told so before the dispatch.

## Objective

Checking or queueing a card for a repository whose `tsconfig.json` can reach `state/uat` prints one warning that says how to exclude it.

## Inputs (read these in your own context)

- `scripts/archived-typescript-warning-contract-smoke.sh` (frozen). Read it first: its two tables are the rule.
- `scripts/worktree-readiness.sh`: `worktree_readiness_main` and the functions it calls.
- `docs/setup.md`: the section "Worktree dependencies".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/worktree-readiness.sh`: `worktree-readiness.sh REPO CARD` reads `REPO/tsconfig.json` and prints one line to stderr when that config can reach TypeScript sources under `state/uat`. The line names `tsconfig.json` and `state/uat`, and advises adding an `exclude` entry for `state`. It may also mention a build in a copy without `state`. `add-stage.sh` already runs this command and passes its stderr on, so it needs no change.
2. `docs/setup.md`, "Worktree dependencies": one or two sentences on what the warning means and what to do.
3. `scripts/archived-typescript-warning-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

**When it warns.** This is a bounded diagnostic, not a full account of what TypeScript would compile. It asks one question of the root `tsconfig.json`: would its `include` take a `.ts`, `.tsx`, `.mts` or `.cts` file at `state/uat/<stage>/<directory>/`, where the stage and directory have names the config does not mention? It does not matter whether the archive holds one today. The table lists what it reads.

| Part of the config | How it counts |
| --- | --- |
| `include` | Patterns as TypeScript reads them: `*`, `?` and `**`, and a plain directory name means everything below it. Absent, it is everything, unless `files` is present |
| `include` for particular file names, such as `**/*.spec.ts` | Read: the file asked about has a name that the pattern fits |
| `files` | An entry under `state/uat` is a deliberate choice and earns no warning |
| `exclude` | A pattern that matches a file or any directory above it removes the file. Excluding one stage's directory leaves the others in reach |
| `exclude` absent | `compilerOptions.outDir` is excluded, as TypeScript does |
| `extends` | One relative path or a list, with or without `.json`. `files`, `include` and `exclude` are inherited one by one, and their paths are relative to the config that states them. A base named as a package counts as setting none of them |
| Comments and trailing commas | Allowed |
| Cannot be read: invalid text, wrong shape, a missing relative base, a cycle | No warning, but one line saying that `tsconfig.json` could not be checked |
| No `tsconfig.json` at the root of REPO | Nothing printed |

Not read, so no warning: a config passed with `-p`, a project named under `references`, an `include` that names one stage or directory of the archive, sources elsewhere under `state/`, and JavaScript taken in by `allowJs`.

- The check is a diagnostic. It never changes the exit status, stdout or the existing messages, whatever the config holds.
- It reads files only. It writes nothing in REPO, runs no `tsc` or `node` and needs no network. Python's standard library is enough.
- No change to `scripts/add-stage.sh`, `scripts/tick.sh`, `scripts/card-test.sh` or an existing frozen test.
- British English in prose, no em dashes.

## Checks

- red: bash scripts/archived-typescript-warning-contract-smoke.sh
- green: bash scripts/archived-typescript-warning-contract-smoke.sh quiet
- green: bash scripts/worktree-readiness-contract-smoke.sh
- green: bash scripts/card-test-replay-and-codex-rules-contract-smoke.sh
- green: bash scripts/card-test-replay-contract-smoke.sh
- green: bash scripts/reader-traps-follow-on-contract-smoke.sh
- green: bash scripts/small-truth-ups-contract-smoke.sh
- green: bash scripts/run-design-batch-preparation-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **It warns when it should (P-20261226-3951).** `follows` holds nineteen configs that reach the archive, promo-flow's among them. `before_evidence` holds an archive with no TypeScript yet.
2. **It is quiet when it should be.** `stays_out` holds twenty-three configs that do not reach it, after a control that does. `deliberate` covers an archived file listed under `files`. `quiet` covers a repository with no `tsconfig.json` at its root.
3. **It blocks nothing.** `unreadable` covers five configs that cannot be read. `dependencies` keeps the exits 1 and 2 and their messages. `queue` finds the warning in the output of `add-stage.sh`, the card queued, and the evidence and config unchanged.
4. **The guide says so.** `docs`, and the verifier reads the new sentences for truth.
5. **By reading.** The verifier cites the lines that show that no failure of the check reaches the exit status, and that nothing in it writes to REPO or starts `tsc` or `node`.
6. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD` and `git status --short --untracked-files=all`. Outside `state/`, only the Path claims changed.

The named cases and Checks settle criteria 1 to 4. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/archived-typescript-warning-contract-smoke.sh`
- **Assertions digest:** `sha256:d6d47a224fd1049870147ce28d5f5bdd9a09fb0c663a12c1c51c10f1af77fc84`
- **Oracle proof:** At `c9a50f9c` Check 1 exits 1. First failure, `follows: no include: wanted one warning, got []`. Every other case but `quiet` fails because nothing is printed. `quiet` holds where nothing may be printed and passes on the base. All nine cases pass on a disposable stand-in. Eighteen single changes to it each turned a case red, and every case has a change that fails it for its own reason: `quiet` for a nested config, `deliberate` for `files` that count, `before_evidence` for a check that needs an archive, `queue` for touched evidence, `dependencies` for a lost message, and rows of `follows` and `stays_out` for each part of the table. Author scratch, not committed: `run2-mut492.log`.
- **Author evidence:** The verdicts in both tables of the test come from the author's runs of `tsc --listFilesOnly`, TypeScript 5.9.3, with `state` as a link. The smoke does not run a compiler. Where the verifier's host has one, this reproduces three rows, with TSC the path to a `typescript/lib/tsc.js`. It prints 1, 0 and 0. A host without one is not a failure.

  ```sh
  d=$(mktemp -d); mkdir -p "$d/main/uat/10-old/verifier" "$d/tree/src"
  echo 'export const a = 1;' | tee "$d/main/uat/10-old/verifier/arch.ts" >"$d/tree/src/a.ts"
  ln -s ../main "$d/tree/state"
  for c in '{}' '{"exclude":["state"]}' '{"include":["src"]}'; do
    echo "$c" >"$d/tree/tsconfig.json"; (cd "$d/tree" && node "$TSC" --listFilesOnly -p . | grep -c state/uat)
  done
  ```
- **Residual risk:** The forms listed as not read under Constraints can still reach the archive unannounced. The root `tsconfig.json` is the one `tsc` and `next build` use unless told otherwise.
- **Preparation receipt:** Harness card. Checks 3 to 8, `scripts/launchagent-fleet-smoke.sh`, `scripts/tick-stops-leaving-loose-objects-contract-smoke.sh` and `scripts/worker-exit-kicks-a-tick-contract-smoke.sh` exit 0 on the stand-in. They are the smokes that run `scripts/worktree-readiness.sh` or read `docs/setup.md`. No existing smoke has a `tsconfig.json`, so for the others that queue a card the change is one test for a missing file. The other neighbours that lint lists were neither rehearsed nor added for that reason. Usage recorded by the parent.

## Out of scope

- Editing a subscriber's `tsconfig.json`, and removing or moving anything under `state/`.
- JavaScript pulled in by `allowJs`, and other compilers or linters.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 40 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 3.5M cache-inclusive tokens per worker/verifier pair, from 3,479,767 tokens measured for the worker and verifier of card 376, which changed this script and two others. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Record revision, command, exit and the printed result line for each. The verifier checks the frozen digest and the diff independently. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Bash, Git, jq, yq and Python 3. Every repository is a fixture. No Node, network or live credentials.
