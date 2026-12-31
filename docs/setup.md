# Self-host setup

## 1. Prerequisites

Required commands:

- `bash` 3.2+ (macOS default is fine; the scripts do not use bash 4+ features)
- `jq`
- `git`
- `codex`
- `claude`
- `python3`
- `yq` (required: `scripts/tick.sh` uses it for atomic YAML writes)
- `agent-whoami` (an external helper from `mcp-hub/scripts`, the operator's tooling repo, which is not published). `scripts/spawn-verifier-panel.sh` and `scripts/facts-backfill.sh` use it to resolve agent identities, and `scripts/check-deps.sh` requires it. A public clone needs its own `agent-whoami` on `PATH` that prints a `Name <slug@local>` identity, including for `--model <id>`.
- `op-fetch` (an external credential/environment wrapper) and `op` (the 1Password CLI; every dispatch is wrapped by `op-fetch`, see section 7)

Optional: `tmux`, for the `autometta attach` viewer, and `brew`, which only the Homebrew-local installer needs (running from the checkout is the alternative). `autometta check-deps` fails closed on any required command, warns when `tmux` is missing and does not probe `brew`.

Python packages: the tick's run history, its lifecycle notices and `scripts/run-summary.sh` import PyYAML, which no requirements file lists, and `fix-collect` and `scripts/validate-verifier-artefacts.sh` need `jsonschema` from `scripts/requirements-sdk.txt` as well as the SDK verifier routes do. `check-deps` probes neither; see the [machine dependency inventory](machine-dependencies.md).

Recommended, and separate from this repo: [Cat Herdr](https://github.com/aw-pr/cat-herdr), the day-to-day view of chats and runs (`brew install aw-pr/cat-herdr/cat-herdr`). It needs `tmux` and `yq` version 4, both already in this list. Nothing in Autometta depends on it.

`agent-whoami` and `op-fetch` are not bundled with this clone. Provision them
on `PATH` before using the loop; installing the vendor CLIs alone is not
enough. The [machine dependency inventory](machine-dependencies.md) records
their sources and the checks that detect missing configuration.

macOS install hints with Homebrew:

```sh
brew install jq git python yq
# bash 3.2 ships with macOS; bash 4+ is not required
# codex and claude install via your normal team path
```

Install Codex CLI and Claude Code with your normal team path.

Install or refresh the local CLI from the Autometta checkout:

```sh
scripts/install-homebrew-local.sh
```

Validate dependencies:

```sh
autometta check-deps
```

## 2. One-time machine setup

Initialise the host home once per machine:

```sh
autometta init-host
```

This creates `${AUTOMETTA_HOME:-$HOME/.autometta}` with:

- `subscribers/`
- `log/`
- `config.yaml`
- `subscribers/template.yaml`
- `phat-controller-mandate.yaml`, copied from
  `templates/phat-controller-mandate.yaml.tpl` with mode 0600 when absent

`config.yaml` records the installed Autometta root as `autometta_root`. For a
checkout run, that is the source checkout; for the Homebrew-local install, that
is the packaged install root. The script is idempotent and safe to re-run. It
runs `check-deps` first and stops if a required command is missing.

`config.yaml` also carries `token_cap_total`, the daily token cap every
subscribed repo inherits unless its own `state/budget.json` sets one. On a
terminal `init-host` asks for it (`Daily token cap per repo [100000000]`).
`AUTOMETTA_HOST_TOKEN_CAP` answers without the prompt, and a run with no
terminal takes that value or the default without asking. An existing
`token_cap_total` line is left as it is. The mandate file is what makes the provider-window reserve bind: as
installed it holds new work at a 20% reserve, and `window_reserve.percent: 0`
switches that off.

On an existing host, the first run moves `~/.phat-controller` to
`~/.autometta` when the new home does not yet exist, then leaves the relative
symlink `~/.phat-controller -> .autometta` for one release. `AUTOMETTA_HOME`
overrides the home. `PHAT_CONTROLLER_HOME` remains a deprecated fallback for
the same compatibility window.

For orchestration-chat updates, run mcp-hub's `scripts/sync-all-platforms.sh`.
It installs Claude Code and Codex escalation hooks and enables Codex hooks.
Restart CLI sessions and complete any hook trust review. Without mcp-hub, use
`scripts/install-escalation-hook.sh --family all` from the Autometta checkout
and set Codex's `features.hooks = true`. Verify with
`scripts/install-escalation-hook.sh --check --family all`. These hooks deliver
new or changed escalations and lifecycle notices during active chats. Optional
`scripts/wakeups.sh enable` registration adds native idle wake-ups with batching,
one outstanding message per chat and a 120-second fleet cooldown. The rolling
fleet caps default to 15/hour and 72/day, of which routine wakes may use up to
six/hour and 24/day; one chat may take 24 routine wakes a day and one card
four wakes an hour. `scripts/wakeups.sh limits` prints the bounds in force,
`limits --set NAME=VALUE` changes one within its allowed range and
`limits --clear` returns to the defaults. Confirmed actions get priority and can wait past the 15-minute
routine expiry while the decision and registration remain live. Automatic
registration is limited to the subscriber repo containing the working directory.
With a chat session, `enable` defaults to that repo. Outside a subscriber repo,
specify `--repo <path>` or `--fleet`. Only an explicit `enable --fleet` can claim
the fleet slot. Use `scripts/wakeups.sh release <family> --session <id>` to close
all the session's slots after acknowledging any outstanding wakes.
A registration lasts 48 hours. With a chat session, `enable --lease-until <UTC time>`
sets the expiry up to seven days ahead, and `scripts/wakeups.sh renew` from
an operator terminal renews all live owners without a delivery error.
The host remains off until enabled. Use
`scripts/wakeups.sh disable` to turn it off. The CLI
exposes the same controls as `autometta wake`.
See [Escalations](tick-loop.md#escalations) for scope and delivery semantics.

### Optional: launchers for fleet start-up

`scripts/fleet-spinup.sh` and the `autometta-fleet-run` skill start one
orchestration chat per subscriber. They do not start `claude` or `codex`
themselves. Each chat is started by a launcher command found on `PATH`, and
the launchers are the operator's own scripts. They are not part of this repo,
`autometta check-deps` does not look for them, and nothing else in Autometta
needs them. Without one, the plan stops with `launcher <name> is not on PATH`
and exit 2 before anything is launched.

To use fleet start-up, supply launchers that meet this contract. It is all the
script relies on:

- A launcher is called from the subscriber's repo root as
  `<launcher> <name>-orch --no-attach -e <effort> <prompt>`.
- It starts a durable interactive chat in a detached tmux session, in that
  directory, with the prompt as the chat's first message. The launcher decides
  the model. The prompt names a brief file, so nothing is typed into a pane.
- It names the session `<name>-orch-<suffix>`, where the suffix is the
  launcher's own name without its first character: `tcl` called for `my-repo`
  gives `my-repo-orch-cl`. The plan looks for that session to decide whether a
  chat already exists.
- It exits 0 within 180 seconds and prints the session name as its last line
  of output. With no output the script assumes the name above. A non-zero
  exit is reported as `failed`, with the launcher's stderr as the reason.
- The session still exists after `AUTOMETTA_FLEET_SETTLE_SECONDS` (default 8).
  Otherwise the row is reported as `died`.

The model names an operator can say map to these launcher names:

| Family | Model | Launcher |
| --- | --- | --- |
| `claude` | `opus` (the default) | `tcl` |
| `claude` | `fable` | `tclf` |
| `claude` | `sonnet` | `tcls` |
| `codex` | `sol` | `tcxs` |
| `codex` | `terra` | `tcxt` |
| `codex` | `luna` | `tcxl` |
| `codex` | `astra` (the Codex default) | `tcxa` |

Put scripts with those names on `PATH`, or name your own. Any other value of
`--model`, given together with `--family`, is taken as a launcher name.
`AUTOMETTA_FLEET_CLAUDE_LAUNCHER` and `AUTOMETTA_FLEET_CODEX_LAUNCHER` change
the launcher used when no model is named. A Codex launcher has to start a
socket-backed session for native idle wake-ups to reach the chat. The skill
also mentions `ta`, `pa` and `ags` for attaching to a started session; they
are the operator's shortcuts, and `tmux attach -t <session>` does the same job.

## 3. Per-repo subscription

Subscribe one repository to the tick loop:

```sh
autometta init <path-to-repo>
```

Example:

```sh
autometta init .
```

This creates repo-local state under `state/` and a subscriber file under `${AUTOMETTA_HOME:-$HOME/.autometta}/subscribers/`.
It also creates a gitignored `.autometta.local.yaml` manifest that points back
to the installed Autometta root. If `tmux` is installed, it also starts a
detached read-only viewer named `autometta-<project-name>`.

On macOS, subscription also installs or refreshes the machine's one fleet
LaunchAgent, `com.autometta.tick.fleet` (see [scheduling](#4-scheduling)). Review
configuration, authentication and budget before queueing any work.

Review the generated setup and commit the files intended to be tracked by the
target repo. The subscriber creates queue and budget files if absent, but
only adds ignore rules for logs and the local manifest. Existing subscribers
may also ignore runtime state. Honour that policy: do not force-add ignored
state or `.autometta.local.yaml`. The tick snapshots state onto
`autometta/state` independently of the working branch's ignore rules.

```sh
git status --short
git diff -- .gitignore
git check-ignore state/state.yaml state/budget.json .autometta.local.yaml
```

`git check-ignore` lists excluded paths and returns 1 if none match. Stage the
reviewed setup files explicitly. The tick refuses dirty non-state files, so
finish that commit before dispatch. See [state snapshots](tick-loop.md#j-the-state-snapshot-and-keeping-out-of-the-shared-tree)
for the runtime backup boundary.

### Private run history

In a subscriber checkout, `git config --local autometta.runHistory true` opts future run boundaries into local history. The tick stores card 182's compact reports in the Git ref `refs/autometta/run-history`. Each finished run or attributable budget halt updates `runs/<run-id>.json` in that ref's tree. Read it without switching branches:

```sh
git ls-tree -r --name-only refs/autometta/run-history
git show refs/autometta/run-history:runs/run-20261122-080000.json
git log refs/autometta/run-history -- runs/run-20261122-080000.json
```

The report history has its own root commit. The tick creates it locally and leaves the working branch, real index, checkout files and remotes alone. Normal clones do not fetch custom refs. For an operator-authorised private backup, explicitly transfer this ref to a private remote, then fetch it in another clone:

```sh
git push PRIVATE_REMOTE refs/autometta/run-history:refs/autometta/run-history
git fetch PRIVATE_REMOTE refs/autometta/run-history:refs/autometta/run-history
```

To stop recording, run `git config --local autometta.runHistory false`. Existing history remains readable. The first observation after opt-in establishes a baseline. Runs already terminal at that point are historical.

### Queueing path claims

The card template requires an explicit dispatch choice. Use `Dispatch: serial`
for a serial stage. To make two adjacent cards eligible for a pipeline pair,
give both cards a comma-separated metadata line of repo-relative file or
directory paths:

```markdown
- **Path claims:** scripts/report.sh, docs/report.md
```

`autometta add-stage` stores valid claims in the stage record. Absolute paths,
`.` or `..` segments, empty entries, and characters outside letters, digits,
`.`, `_`, `/` and `-` are refused at queue time. Older cards without claims
remain serial; new cards should declare that choice and pass
`scripts/card-lint.sh --strict` before queueing. `add-stage` validates claims
and the format of a named contract test's digest, but does not run card lint
or prove the digest matches the file. Use the contract gate and card lint for
that check. Strict lint applies the same admission rules, so a card that
passes it is not refused here for its Gate, Path claims, Depends on or
Dispatch line. `add-stage` also warns when the card has no fresh passing
`autometta card-test` receipt. The receipt may be in any worktree of the same
repository. The newest receipt for the target's current commit and the card
bytes being queued decides. A receipt in a separate clone does not count.
`add-stage` ends the preparation meter if one was started for this card.
The receipt warning and the preparation meter do not block insertion. In a
repository with a `.autometta-vendor` stamp, `add-stage` refuses a card while the
committed `templates/verifier-prompt.md` is out of date. Run `autometta refresh-repo REPO`
and commit the refreshed files, then queue the card again. Do this in every
stamped subscriber after an upgrade that changes the prompt. A repository with
no stamp gets a warning and the card is queued. Claims are a dispatch precondition,
not a landing guarantee: after N passes, the tick checks both actual diffs and
escalates rather than rebasing on any file overlap or conflict.

### Worktree dependencies

Add `- **Worktree dependencies:** local-copy` to a card when its tools need a
real `node_modules` inside the run worktree. Omit the line for the usual
worktree setup, which links to the subscriber's dependencies when available.
`local-copy` is the only accepted mode.

From the Autometta checkout, run the read-only check with the subscriber
checkout and the card path:

```sh
scripts/worktree-readiness.sh REPO CARD
```

Exit 0 means the card omits the declaration or the source directory is readable.
Exit 1 asks you to restore `node_modules` in the subscriber checkout and rerun
the check. `add-stage` reports this temporary gap and still queues the card.
Exit 2 identifies invalid metadata or invocation. Correct the declaration
before queueing.

Readiness warns without blocking the queue if the root `tsconfig.json` could
pick up archived TypeScript sources under `state/uat` through the worktree's
`state` link. Add `"state"` to `exclude` in that config to keep them out.

The tick rechecks readiness before starting either an ordinary or pipelined
worker. It clones the dependency files where supported or copies them and
checks the relative symlinks. A relative link may stay inside the copy or be a
workspace link to a directory of the checkout that holds `package.json`. A
workspace link reaches the run worktree's own package. For an unsafe link,
restore the source with a relative link in one of those forms or a file. For a
copy error, check source permissions and free space. The tick logs the cause
and leaves the stage pending without consuming a worker attempt. A complete
copy is moved into place in one step and excluded through Git's local
`info/exclude`. The verifier uses the same run worktree. With `local-copy`,
`autometta card-test` gives each replay clone the same private dependency copy.
The check and copy use local files. The existing network and provider gates
still apply to dispatch.

### Acceptance environment

Use a small capability probe in the judging seat when the acceptance command
depends on its harness, sandbox or worktree. Examples include launching the
required browser, creating and removing a scratch file in the permitted
evidence directory, and running `/bin/ps` against a known process when host
process inspection is part of acceptance. Run dependency-sensitive probes
in a disposable worktree with the declared dependency layout. Use the existing
network and provider checks for connectivity and route availability.

Keep a short receipt with the card evidence. Record the commit, judging role
and harness, worktree and sandbox, probe command, exit status and observed
result. For example, if the browser launch worked at carding and now exits
before the app loads on the same commit, record the runtime error and when it
was observed. A product assertion has a verdict once the probe succeeds and
the assertion actually runs.

### Object store

When checking object-store behaviour, create a scratch tree with
`git worktree add`. A linked worktree shares the repository's object store,
whereas a clone has its own.

Git's automatic maintenance silently skips the repository while a stale
`objects/maintenance.lock` exists. Remove a stale lock only when no Git
process is running in the repository.

## 4. Scheduling

macOS uses one fleet LaunchAgent, `com.autometta.tick.fleet`, installed once per
machine. It runs the tick for every subscriber. `autometta subscribe <repo>`
re-runs the idempotent installer after writing the subscriber yaml.

With no repo argument, the installer uses the canonical
`templates/launchagent.plist.tpl`. With a repo argument, it uses that repo's
`.autometta/launchagent.plist.tpl` (a gitignored, per-machine copy), copying the
canonical template there if it is missing. Both forms replace the same fleet
agent and remove any legacy tick agents. Set the interval in seconds (default
300) with `--interval N`. The installer sets the fleet request directory and
controller home in the rendered plist, including when a subscriber template
predates these settings.

```sh
autometta install-launchagent [<path-to-repo>] [--interval N]
```

New cards and successful verifier resumes or reassessments for enabled
subscribers request a scan via `$AUTOMETTA_HOME/tick-requests` after saving
state and releasing the repo lock. On macOS, a detached observer also
requests a scan when the recorded worker or verifier process exits, including
the aggregate verifier process for a panel. The timer handles a worker exit
observed within 60 seconds of its stage start if no dispatch envelope exists.
A report written while the verifier is still running waits for its exit.
The observer stops at the registered wall-clock allowance plus 50% grace,
using a ten-minute allowance when the registration has none.

The fleet job clears coalesced requests at the start of a scan. Arrivals
during a scan can request another pass. Each scan applies the usual
report, integration and dispatch checks. The configured heartbeat
interval, 300 seconds by default, handles lost requests and hosts
without a supported observer or installed request directory.

To activate after upgrading, reload between fleet ticks. The standard plist uses
`AbandonProcessGroup` so detached workers and verifiers can finish. On an
older install without that setting, wait for those processes to exit first. Save a copy of the existing fleet
plist outside `~/Library/LaunchAgents/`, then rerun the installer with your
usual controller home, subscriber template argument and interval. Check the
loaded job and the rendered plist's `QueueDirectories`, `StartInterval`
and `EnvironmentVariables.AUTOMETTA_HOME`.

To roll back to the saved timer-only plist, use another idle gap. Boot out
`gui/$(id -u)/com.autometta.tick.fleet` with `launchctl bootout`, restore the
saved plist in `~/Library/LaunchAgents/`, and load it with
`launchctl bootstrap "gui/$(id -u)"` followed by the restored plist path.
Move `$AUTOMETTA_HOME/tick-requests` out of the controller home while the job
is unloaded so further admissions use the timer only. If the request directory cannot be cleared, the scheduler continues to scan
at the configured heartbeat interval. Check directory ownership, mode
(`0700`) and contents to restore immediate pickup.

The installed plist is written to `~/Library/LaunchAgents/` and is not committed.
It runs `autometta tick` in the user's Aqua session so CLI credentials stored in
the login keychain are available to workers and verifiers. Standard output and
error go to `$AUTOMETTA_HOME/log/launchagent.out.log` and `launchagent.err.log`
(the default home is `~/.autometta`).

Non-macOS hosts keep the cron heartbeat model. Sample cron entry to run every 5
minutes:

```sh
*/5 * * * * autometta tick >> "$HOME/.autometta/log/cron.log" 2>&1
```

Migration from the old global cron sample:

```sh
crontab -l | grep autometta
```

`autometta install-launchagent` removes the former autometta-managed cron
sample when it finds it (it matches only the `.phat-controller/log/cron.log`
spelling, which the compatibility symlink from section 2 keeps writable), so a
macOS fleet is not double-scheduled. If you
created a hand-written cron line with different paths or logging, remove that
manual entry yourself after confirming the LaunchAgent is listed:

```sh
launchctl list | grep com.autometta.tick.fleet
```

## 5. Verify the install

Check host files:

```sh
ls -la "${AUTOMETTA_HOME:-$HOME/.autometta}"
ls -la "${AUTOMETTA_HOME:-$HOME/.autometta}/subscribers"
```

Check repo state files:

```sh
ls -la state
ls -la state/verifiers state/logs state/envelopes
cat state/state.yaml
cat state/budget.json
```

Check every subscriber at a glance:

```sh
autometta status
```

Check that the installed build matches the checkout:

```sh
autometta check-build
```

Open or create the tmux viewer:

```sh
autometta attach .
```

If Cat Herdr is installed, its Runs view (`r`) appears once the Autometta home exists and lists this repo's runs once a card is queued; it is the recommended day-to-day view, and the viewer above and the terminal UI below are the built-in detail views ([observability](observability.md#what-an-operator-now-has)).

Open the full-screen terminal UI:

```sh
autometta tui .
```

Lint scripts without executing setup actions:

```sh
bash -n bin/autometta scripts/check-deps.sh scripts/init-host.sh scripts/subscribe-repo.sh scripts/install-launchagent.sh scripts/uninstall-launchagent.sh scripts/tick.sh
```

## 6. Publish guard

Autometta ships the canonical `repo-publish-workflow` guard at `scripts/git-hooks/` and `scripts/install-guards.sh`. The shim is committed so any fresh clone can re-arm in one command:

```bash
bash scripts/install-guards.sh
```

That installs the five hooks from `scripts/git-hooks/` (`pre-commit`, `commit-msg`, `pre-merge-commit`, `pre-push`, `reference-transaction`) into `.git/hooks/` and seeds a gitignored `.publish-guard.local` from `.publish-guard.local.example`. The `reference-transaction` hook refuses any move of a protected branch to a commit that no other branch and no remote already holds, so it also covers cherry-pick, rebase and `--no-verify` routes that `pre-commit` never sees. Set the per-repo gate config once (see `docs/PUBLISH-WORKFLOW.md` for the full list of `publishguard.*` keys), then re-run `install-guards.sh` and it writes the `git publish` alias.

Edit `.publish-guard.local` with the machine-specific values (home path, username, email). The pre-commit hook is toothless until that file carries real patterns, so a fresh clone is safe by default but unguarded against operator-specific leaks; never push from an unarmed clone.

The hooks block (a) any commit that contains a personal-pattern string from `.publish-guard.local`, (b) any push to the public remote (matched by `publishguard.publicmatch`) of a branch other than the PR source (`publishguard.prsource`, default `publish`), (c) under the default `publishguard.boundary=pr`, any push of the default branch to the public remote at all, since it advances only by a merge on the forge, and (d) any push whose tree contains a `publishguard.privatefile` path. The `git publish` alias (`PUBLISH_GUARD_OK=1` sentinel, ff-only push of `publish:main`) is the publish path only for repos that opt into `publishguard.boundary=direct`; for this repo the path is the "Normal publish" recipe in `docs/PUBLISH-WORKFLOW.md`. Override any of these with `--no-verify` only if you intend the action.

For a deeper introduction or to retrofit a repo that pre-dates this pattern, use the `repo-publish-workflow` skill directly.

### Backing up preparation branches

Leave the build clone's push guard in place. From the main checkout, run the
following once for each lane branch and repeat after each round of preparation,
with `CLONE` set to the build clone's path and `BRANCH` to the lane branch
name.

```bash
(
    git fetch --no-tags "$CLONE" "refs/heads/$BRANCH" || exit 1
    refspec="FETCH_HEAD:refs/heads/$BRANCH"
    if verdict=$(git-push-check origin "$refspec") && [ "${verdict%%$'\t'*}" = PUSH ]; then
        git push origin "$refspec"
    else
        printf '%s\n' "${verdict:-No verdict from git-push-check}"
    fi
)
```

## 7. Auth routes: subscription, API key and free

Every dispatched agent (worker or verifier) runs on its OAuth subscription session (Claude Pro / ChatGPT plan), its API key (`OPENAI_API_KEY` for Codex, `ANTHROPIC_API_KEY` for Claude), or, codex family only, local Ollama weights with no provider at all. Resolver fallback (no manifest) is `subscription` for both families; the shipped `.autometta.local.yaml.example` recommends `codex: api` + `claude: subscription`. Aligned to the `auth-route-security` skill: every launch goes through `op-fetch`, which exec's the child with `env -i` + an allowlist + named refs only, so no stray API key from your parent shell can accidentally redirect billing.

### One-time setup

1. Install `op-fetch` (typically at `~/Scripts/op-fetch`) and a 1Password service-account token at `~/.config/op/service-account.env` (or wherever `$OP_SERVICE_ACCOUNT_ENV` points). See the auth-route-security skill for details. The service account must have read access to the vaults that hold your Codex / Claude API keys.
2. Plant the real op:// references at `~/.config/autometta/op-refs.local.sh` (gitignored; machine-wide). Use the template:
   ```sh
   mkdir -p ~/.config/autometta
   cp templates/op-refs.local.sh.tpl ~/.config/autometta/op-refs.local.sh
   chmod 600 ~/.config/autometta/op-refs.local.sh
   ```
3. **For Codex API mode**: set up a sibling `CODEX_HOME` once. Codex prefers its `auth.json` over the `OPENAI_API_KEY` env var, so an api-mode dispatch needs an isolated codex dir whose `auth.json` says `auth_mode: "apikey"`:
   ```sh
   mkdir -p ~/.codex-api-only && chmod 700 ~/.codex-api-only
   # Pipe the real key from 1Password into codex's login flow:
   op-fetch --print "$OP_REF_OPENAI_API_KEY" | \
     CODEX_HOME=~/.codex-api-only codex login --with-api-key
   ```
   Override the path globally with `AUTOMETTA_CODEX_HOME=/some/other/dir`. Verify with `cat ~/.codex-api-only/auth.json | python3 -m json.tool | head -3`; `auth_mode` must be `"apikey"`. Your main `~/.codex/auth.json` stays untouched.
4. In the **subscribed repo** (the one whose dispatches you are routing), copy `.autometta.local.yaml.example` to `.autometta.local.yaml` and set the `auth.<family>.mode` per family.

### Local weights (codex family only, `auth.codex.mode: local`)

A third codex route: `codex exec --oss --local-provider=ollama -m <model>` against weights served by a local Ollama install. Zero marginal cost, no rate limits, no provider to exhaust: useful when the week's Codex API budget is gone and cross-family verification (Codex verifying Claude workers) still needs to happen without falling back to same-family verification. It is codex-family only: `auth.claude.mode: local` is refused with a clear message, since a Claude-family local route would be a different CLI and a different piece of work.

One-time host setup:

```sh
# macOS
brew install ollama
brew services start ollama

# Linux: install, then keep `ollama serve` running in another terminal or
# under the host's service supervisor.
curl -fsSL https://ollama.com/install.sh | sh
ollama serve
```

After the server is running:

```sh
ollama pull gpt-oss:120b   # the default; scripts/models.sh:AUTOMETTA_MODEL_CODEX_LOCAL
ollama list                # confirm it shows in the NAME column
```

Keeping the server running is the operator's job, not autometta's: `ollama serve` (or the `brew services` equivalent) must already be up before any dispatch that resolves `local`, and it stays up independently of any tick or worktree. Autometta never starts, stops, or supervises it; a spawn against a stopped server fails closed with a clear message rather than launching one for you. `brew services start ollama` is the lowest-effort way to make that true across reboots on macOS; on Linux, run it under whichever supervisor keeps other long-lived local services alive on that host.

Then set the mode:

```yaml
auth:
  codex:
    mode: local
```

or override at dispatch time with `AUTOMETTA_CODEX_MODE=local`. No `OP_REF_*` and no sibling `CODEX_HOME` are needed: the spawn scripts fetch no key for this route (op-fetch still runs, so any stray `OPENAI_API_KEY` in your shell is stripped rather than silently billing the API). If `ollama` is not on `PATH`, is not serving, or the model is not pulled, the spawn fails closed before launching an agent and names the missing piece; autometta never runs `ollama serve` on your behalf.

#### Splitting the roles: local worker, cloud verifier

`auth.codex.mode` sets the route for both sides of the gate, which on the local
route means the same class of weights writes the code and judges it. A per-role
key sits underneath it:

```yaml
auth:
  codex:
    mode: local            # the family default: both roles, unless overridden
    verifier:
      mode: subscription   # the gate runs on a cloud model
```

Resolution is most-specific-wins: `AUTOMETTA_CODEX_MODE_VERIFIER` (or
`_WORKER`), then `AUTOMETTA_CODEX_MODE`, then `auth.codex.<role>.mode`, then
`auth.codex.mode`, then the `subscription` default. A repo that sets no per-role
key dispatches exactly as it did before.

The pairing this buys is free weights writing the code against a metered model
judging it, which costs verifier tokens only and holds the gate at a tier the
worker cannot reach. It is worth knowing what the free-both-sides arrangement
actually failed at in practice: local weights can write correct code and still
be unable to hold the protocol around it, writing no worker envelope or never
landing an `apply_patch` call, so the stage stalls on plumbing rather than on
the work. A cloud verifier removes that failure from the half of the gate where
it is fatal.

Which cloud model the verifier reaches is the card's business, not this key's:
a role's declared identity names its weights (`Codex GPT-5.6 Terra` dispatches
to `gpt-5.6-terra`), and an identity that `codex_cloud_model_for_identity` in
`scripts/models.sh` does not recognise falls back to `AUTOMETTA_MODEL_CODEX`.

Local weights are a real step down in capability from a frontier verifier. Prefer this route for stages whose acceptance is mechanical (smoke scripts, `bash -n`, fixture comparisons) and keep a frontier verifier for judgement-heavy criteria: a FAIL from a weaker verifier still blocks the merge, but a PASS is only as trustworthy as the acceptance commands it actually ran. `gpt-oss:120b` is the measured default (77% FAIL recall against a 10-stage benchmark, tied for best of eight candidates measured; see `docs/verifier-bake-off.md`); `qwen3-coder:30b` is faster but effectively a rubber stamp (15% FAIL recall) and should not be substituted for the default without accepting that trade. Cold model load is on the order of a minute; warm dispatches are faster.

### Cloud free tier (measured, not a selectable dispatch mode)

A second free route exists at two cloud providers, Groq and OpenRouter, each with a free API tier. It is not wired into `auth-route.sh` or `spawn-verifier.sh`: there is no `auth.<family>.mode: cloud-free` a stage card can select. It is exercised today only by the standalone bake-off harness, `scripts/verifier-bake-off.sh`, which measured it against the same benchmark set as the local candidates (results and methodology in `docs/verifier-bake-off.md`). Run one measured candidate by hand with:

```sh
scripts/verifier-bake-off.sh run \
  --candidate openrouter-nemotron-3-ultra-550b \
  --stage <stage-id>
```

The harness sources `op-refs.sh`, selects the one provider ref and invokes `op-fetch` itself. Do not wrap this command in a second `op-fetch` call.

Plant the two extra refs at the same live file as the paid keys, using the names `op-refs.sh` already declares:

```sh
# in ~/.config/autometta/op-refs.local.sh
export OP_REF_GROQ_API_KEY="op://<your-vault>/groq-api-key/credential"
export OP_REF_OPENROUTER_API_KEY="op://<your-vault>/openrouter-api-key/credential"
```

**Route isolation.** Each cloud candidate's caller (`scripts/verifier-bake-off-caller.py`) reads exactly one `--api-key-env` value; no code path reads `OPENAI_API_KEY`/`ANTHROPIC_API_KEY`. `scripts/verifier-bake-off.sh` resolves exactly one `NAME=ref` pair per candidate and hands it to `op-fetch`, whose `env -i` plus allowlist strips the paid refs from the child even when they are exported in the parent shell. Verified live: with `OPENAI_API_KEY` and `ANTHROPIC_API_KEY` exported in the parent shell, `op-fetch GROQ_API_KEY=$OP_REF_GROQ_API_KEY -- env` showed only `GROQ_API_KEY` in the child. `scripts/verifier-bake-off-route-smoke.sh` turns the same property into an offline, credential-free check (stubbed `op-fetch` capturing argv); run it after touching the harness rather than re-verifying by hand.

**Data-sharing constraint.** Every cloud call ships the stage card and the deliverable files it evaluates to a third party (Groq or OpenRouter). Nothing from `.autometta.local.yaml`, `op-refs.local.sh`, or the controller home directory is included, but the card and diff themselves leave the machine. A repo whose diffs must not reach a third party stays on the local candidates only.

**Measured recommendation.** Of the eight candidates measured (five local, Groq, two OpenRouter), `local-gpt-oss-120b` and `openrouter-nemotron-3-ultra-550b` tie at 77% FAIL recall, the only two that clear a defensible bar. `local-gpt-oss-120b` is the better default (same recall, better artefact discipline, $0 with no daily cap); the cloud candidate is a fallback for when the local machine is busy or a stage's evidence is too large for local wall-clock patience, and only for a repo already cloud-eligible. The one-time $10 OpenRouter unlock (50 to 1,000 requests/day) is not worth taking for this purpose: the free local candidate already matches its FAIL recall at $0. Groq's free tier cannot complete this comparison at all: its 8,000 tokens/minute cap is smaller than this verifier's prompt on most stages, a capacity fact rather than a quality one. Full table and per-candidate evidence: `docs/verifier-bake-off.md`.

A genuine third CLI family (Gemini CLI's free tier) was investigated and stays out of scope: it would need a new spawn branch, a new log format, and a new registry/heartbeat family value.

### Two committed files, one user-config file

```
op-refs.sh                                  # COMMITTED: placeholder refs, sources the override
templates/op-refs.local.sh.tpl              # COMMITTED: template
~/.config/autometta/op-refs.local.sh        # GITIGNORED: your actual op:// references
```

`op-refs.sh` declares `OP_REF_OPENAI_API_KEY`, `OP_REF_ANTHROPIC_API_KEY`, `OP_REF_CLAUDE_CODE_OAUTH_TOKEN`, plus the two cloud free-tier refs `OP_REF_GROQ_API_KEY` and `OP_REF_OPENROUTER_API_KEY` (see "Cloud free tier" above), all with `op://YOUR_VAULT/...` placeholders, then searches for an override in this order: `$AUTOMETTA_LOCAL_REFS`, `~/.config/autometta/op-refs.local.sh` (XDG, recommended), then `<repo-root>/op-refs.local.sh` (dev checkout only). The XDG location is the one location both the brew-installed CLI and the dev checkout can both see.

### Per-repo mode toggle

`.autometta.local.yaml` (gitignored under `*.local`) carries only the mode:

```yaml
auth:
  codex:
    mode: api          # subscription | api | local
  claude:
    mode: subscription  # subscription | api (local is codex-family only)
```

Override at dispatch time without editing the manifest:

```sh
AUTOMETTA_CODEX_MODE=api  autometta tick
AUTOMETTA_CLAUDE_MODE=api autometta tick
```

### Verify before any dispatch

```sh
autometta auth status            # mode + ref provenance per family
autometta auth check codex       # also preflights Ollama when mode=local
autometta auth check claude
autometta auth check codex --role worker
autometta auth check claude --role verifier
```

With `--role`, the check uses dispatch precedence. It checks the role's environment override, then the family environment override, then the role and family manifest keys, and finally the subscription default. A refusal identifies the setting that selected the route. Without `--role`, the check uses family-level settings as before.

In API mode, `auth check` verifies that `op-fetch` can resolve the configured ref and checks the sibling `CODEX_HOME` for Codex. The diagnostic omits the ref and credential. Subscription mode requires no key fetch. Codex local mode runs the spawn's Ollama preflight for the selected role's model. The family-only local check probes both models.

For serial, pipeline and stacked starts, the tick checks both card identities after the existing hold, quota, budget and network gates have cleared. It checks the local model selected by the card identity where applicable. If either role fails preflight, the tick logs the role and reason and leaves the stage pending without creating a run worktree or reserving a worker start.

### How it dispatches

`scripts/spawn-worker.sh` and `scripts/spawn-verifier.sh` source `op-refs.sh`, ask `scripts/auth-route.sh <family> --role <role>` for the NAME=ref pair, then invoke `op-fetch <pairs> -- codex exec ...` / `op-fetch <pairs> -- claude -p ...`. Codex subscription and local routes fetch no key. Claude subscription can fetch the optional OAuth token. The child always receives the sanitised environment. In API mode a single key is fetched and injected. For Codex, the spawn scripts also pass `--print-mode` to choose the `--oss --local-provider=ollama -m <model>` arguments when the route resolves to `local`.

For **codex in api mode**, the spawn script also exports `CODEX_HOME=$AUTOMETTA_CODEX_HOME` (default `~/.codex-api-only`) and passes it through op-fetch via `--pass CODEX_HOME`. Without that isolation, codex prefers `~/.codex/auth.json` (`auth_mode: "chatgpt"`) and silently bills the subscription regardless of the injected `OPENAI_API_KEY`. The spawn fails closed if the sibling CODEX_HOME is missing or has the wrong `auth_mode`.

Fails closed across the surface: missing `op-fetch`, an unset `OP_REF_*`, a placeholder ref, or a missing sibling CODEX_HOME all abort the spawn before any token is spent.

For manual orchestrator dispatches outside the loop, the pattern is:

```sh
source "$autometta_root/op-refs.sh"
auth_pairs="$(REPO_ROOT=$repo scripts/auth-route.sh codex)"

# For codex api mode: pass CODEX_HOME pointing at the sibling so codex reads
# its auth_mode: apikey instead of the chatgpt-mode default at ~/.codex.
CODEX_HOME="${AUTOMETTA_CODEX_HOME:-$HOME/.codex-api-only}" \
  op-fetch $auth_pairs --pass CODEX_HOME -- \
  codex exec -C "$repo" --sandbox workspace-write "$prompt" </dev/null >log 2>&1 &

# Claude has no equivalent: claude -p honours ANTHROPIC_API_KEY directly.
auth_pairs="$(REPO_ROOT=$repo scripts/auth-route.sh claude)"
op-fetch $auth_pairs -- claude -p --dangerously-skip-permissions "$prompt" </dev/null >log 2>&1 &
```

### Verifier transport

The billing route says whose credential a verifier spends; the transport says which harness spends it. `scripts/spawn-verifier.sh` resolves it per family in `resolve_verifier_transport`: the `AUTOMETTA_CLAUDE_TRANSPORT` / `AUTOMETTA_CODEX_TRANSPORT` env override first, then `verifier.<family>.transport` in `.autometta.local.yaml` (`cli`, `sdk` or `agent-sdk`), and with neither set the SDK route by default when its preconditions hold (the SDK script present, the python packages from `scripts/requirements-sdk.txt` importable, a usable credential for the resolved auth mode), otherwise `cli`. Every resolution then passes the route guard in `scripts/models.sh`, which downgrades a surface the credential cannot serve to `cli` rather than dispatching into a provider error. Probe without spending a token:

```sh
pip install -r scripts/requirements-sdk.txt          # once, for the SDK routes, fix-collect and artefact validation
scripts/spawn-verifier.sh --print-transport claude .  # e.g. "sdk (default-sdk)" or "cli (fallback-cli: ...)"
```

Design and the prompt-caching rationale: `docs/sdk-verifier.md`.

## 8. Uninstall

Remove one subscriber and its legacy tick agent, leaving the fleet agent
unaffected (the repo path need not exist; a repo named `fleet` is refused):

```sh
autometta uninstall-launchagent <path-to-repo>
rm "${AUTOMETTA_HOME:-$HOME/.autometta}/subscribers/<repo-slug>.yaml"
```

Remove the whole host setup:

```sh
autometta uninstall-launchagent
rm -rf "${AUTOMETTA_HOME:-$HOME/.autometta}"
```

Without a repo argument, `uninstall-launchagent` removes
`com.autometta.tick.fleet`.

Optional repo cleanup:

```sh
rm -rf state
```
