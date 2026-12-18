# Machine dependencies

This repo ships prose, templates, and bash. It assumes a machine already
carries a working set of vendor CLIs, Homebrew tools, one 1Password service
account, and a handful of the operator's own scripts that live outside this
tree entirely. None of that arrives with a fresh clone.

## Credential symlinks

`check-deps` refuses any symlink in the checkout that resolves into the Codex,
Autometta, or 1Password configuration directories, or to `auth.json`,
`.credentials.json`, or an `op-refs` script. It reports the link and the
credential category only; it never reads the target. Keep local links to
operator configuration under `~/.config/autometta/symlinked-config`, outside
the checkout, rather than recreating the former `symlinked-config/` directory
here.

## Python packages

`scripts/requirements-core.txt` lists the two packages the scripts import
outside the SDK verifier route: PyYAML and `jsonschema`. Install them into the
interpreter the scripts run, which is the first `python3` on `PATH`. This is
guidance for the operator; nothing here installs it:

```sh
python3 -m pip install -r scripts/requirements-core.txt
```

`scripts/requirements-sdk.txt` is the broader list for the SDK verifier route.
It pins `jsonschema` as well, so the install hint `validate-verifier-artefacts.sh`
prints still works; the core list is the narrower option for a host that does
not use the SDK route. Any bound on `jsonschema` in the core list admits the SDK
pin, so installing both lists does not conflict.

`check-deps` starts `PATH` `python3` once, honouring `PYTHONPATH` as the
consumers do, and imports `yaml` and `Draft202012Validator` from `jsonschema`
independently, so one broken package does not hide the other. It writes no
bytecode, prints no traceback, searches for no other interpreter and installs
nothing. A missing package is a WARN, not a MISSING, and leaves the exit status
alone; a missing `python3` is still MISSING and skips the package rows.

A `jsonschema` CLI on `PATH` does not count as the import. `check-deps` only
looks it up, never runs it, and then mentions `fix-collect` in the warning as a
possible fallback for that consumer alone. Verifier artefact validation imports
`Draft202012Validator` in `PATH` `python3` and has no CLI path, so a CLI cannot
satisfy it, and the SDK verifier route needs the package in the same
interpreter as its other modules.

## Discovery method

Grep each file under `scripts/` and `bin/autometta` for `command -v`, for
literal `$HOME` / `~/` path fragments, and for named external binaries
(`op-fetch`, `ollama`, `brew`, `tmux`, `yq`, `jq`). Read only the lines the
grep points at, plus the surrounding function, to see how the script reacts
when the thing is missing: does it call a `pass` / `missing` / `warn`
function (`scripts/check-deps.sh`), guard with its own `if` and degrade, or
assume success and let the shell fail bare. Cross-check `docs/setup.md` for
the operator-facing install steps that name a dependency `check-deps` does
not probe. Repeat this sweep whenever `scripts/` gains a new `command -v` or
a new `$HOME`-rooted path; the two greps below are the whole method:

```sh
grep -rnoE 'command -v [a-zA-Z0-9_-]+' scripts/ bin/
grep -rnoE 'HOME[a-zA-Z_/.~]*|~/[A-Za-z0-9._/-]+' scripts/ bin/ templates/
```

## Inventory

| Dependency | Source | Failure mode | Already probed |
| --- | --- | --- | --- |
| `bash` 3.2+ | ships with macOS | fail-closed, named, via the bash version check in `check-deps.sh` | yes, `check-deps` |
| `git` | Xcode CLT / Homebrew | fail-closed, named, via the `for cmd in ...` loop in `check-deps.sh` | yes, `check-deps` |
| `jq` | Homebrew formula | fail-closed, named, via the `for cmd in ...` loop in `check-deps.sh`; also probed inline by `spawn-verifier.sh` before it reads an envelope | yes, `check-deps` |
| `yq` | Homebrew formula | fail-closed, named, via the `for cmd in ...` loop in `check-deps.sh`; every manifest-reading script re-checks (`ensure_yq_or_halt` in `tick.sh`, `main` in `spawn-worker.sh`) | yes, `check-deps` |
| `python3` | ships with macOS / Homebrew | fail-closed, named, via the `for cmd in ...` loop in `check-deps.sh`; also required directly by `claude-token-log.sh` and `facts-lint.sh` | yes, `check-deps` |
| PyYAML (Python package) | `python3 -m pip install -r scripts/requirements-core.txt` | mixed: `lib/run_history.py` imports it unguarded, so for a repo that opted into run history `observe_run_history` in `tick.sh` logs `run history: observation failed` and carries on; `run-summary.sh` fails bare on the import; `lib/lifecycle_events.py` guards its import and silently leaves a notice without its run id | yes, `check-deps` imports `yaml` on `PATH` `python3`: `PASS PyYAML`, or WARN naming `scripts/requirements-core.txt` (advisory, exit unchanged) |
| `jsonschema` (Python package) | `python3 -m pip install -r scripts/requirements-core.txt`, or the broader `scripts/requirements-sdk.txt`, which pins it too | fail-closed, named: `validate-verifier-artefacts.sh` exits 2 with the SDK install command, which stays valid; `fix-collect` (`validate_fix_schema` in `lib/reassessment.py`) exits unless the package or a `jsonschema` CLI is present; `spawn-verifier.sh` falls back from an SDK route to the `claude -p` or `codex exec` transport | yes, `check-deps` imports `Draft202012Validator` on `PATH` `python3`: `PASS jsonschema`, or WARN naming `scripts/requirements-core.txt` (advisory, exit unchanged); the WARN mentions `fix-collect` only when a `jsonschema` CLI is on `PATH` |
| `node` | Homebrew formula or vendor installer | smoke-only: the dashboard and live-token smokes (`dashboard-liveness`, `dashboard-clock`, `agent-burn`, `live-stage-tokens`, `run-totals`, `fleet-live-tokens` and others that load `dashboard.js`) need it. Four fail with a named `node is required` message, `dashboard-liveness` and `dashboard-clock` print `SKIP` and exit 0, and the rest call `node` unguarded and fail bare. No dispatch path uses it | **no** |
| `codex` (Codex CLI) | vendor installer | fail-closed, named, via the `for cmd in ...` loop in `check-deps.sh` | yes, `check-deps` |
| `claude` (Claude Code CLI) | vendor installer | fail-closed, named, via the `for cmd in ...` loop in `check-deps.sh` | yes, `check-deps` |
| `agent-whoami` | operator's own script, symlinked onto `PATH` from mcp-hub | fail-closed, named, via its own named check in `check-deps.sh`; `facts-backfill.sh` falls back to an env var instead | yes, `check-deps` |
| `op-fetch` | operator's own script, typically `~/Scripts/op-fetch` | fail-closed, named, via its own named check in `check-deps.sh`; every spawn (`main` in `spawn-worker.sh` and `spawn-verifier.sh`) checks for it again | yes, `check-deps` |
| `op` (1Password CLI) | vendor installer | fail-closed, named, via its own named check in `check-deps.sh` | yes, `check-deps` |
| `tmux` | Homebrew formula | warns and continues; `report_orphans` and the viewer creation in `attach.sh` degrade to no live viewer | yes, `check-deps` (warn only) |
| Cat Herdr (`cat-herdr`) | separate project, `brew install aw-pr/cat-herdr/cat-herdr`; needs `tmux` and `yq` version 4 | not a dependency: the recommended day-to-day view of chats and runs. Without it the built-in viewer, terminal UI and dashboard are the whole surface, and nothing here calls it | no, and nothing should |
| Fleet launchers (`tcl`, `tclf`, `tcls`, `tcxs`, `tcxt`, `tcxl`, `tcxa`) | operator's own scripts on `PATH`, not published; the contract is in [setup](setup.md#optional-launchers-for-fleet-start-up) | fail-closed, named, but only for fleet start-up: `plan` in `scripts/lib/fleet_spinup.py` reports `launcher <name> is not on PATH` and exits 2 before anything is launched | **no**, absent from `check-deps`; nothing but `fleet-spinup.sh` needs them |
| `git-push-check` | operator's own script, symlinked from mcp-hub | silent refusal to push, logged but non-fatal: `pc_push` in `phat-controller.sh` journals a refusal and returns 3 if absent | **no** |
| `ollama` | Homebrew formula or vendor installer | fail-closed, named, but only at the moment a `local` route is dispatched: `codex_local_preflight` in `models.sh`, the opening check in `candidate-viability.sh` | **no**, absent from `check-deps` |
| `brew` (Homebrew) | vendor installer | fail-closed, named, but only inside `install-homebrew-local.sh`; `check-installed-build.sh` degrades to skipping the brew-drift check | **no** |
| `realpath` | ships with modern macOS/coreutils | silent degradation: `resolve_path` in `attach.sh` falls back to a `python3` one-liner | no, but the fallback makes this low-risk |
| `gzip` | ships with macOS | silent degradation: `sweep_repo_retention` in `tick.sh` skips worker-log compaction if absent | no, low-risk |
| `xdg-open` | Linux desktop convention, absent on macOS | silent degradation: `open_page` in `dashboard.sh` prints a manual-open message | no, expected absent on macOS |
| `launchctl` / `plutil` | ship with macOS | silent degradation: `label_is_loaded` in `check-installed-build.sh` and the LaunchAgent check in `health-check.sh` skip the LaunchAgent liveness check | no |
| XDG op-refs file (`~/.config/autometta/op-refs.local.sh`) | operator-authored, from `templates/op-refs.local.sh.tpl` | fail-closed, named: `auth.sh` and `auth-route.sh` report `placeholder` and refuse to dispatch (`cmd_check` in `auth.sh`) | yes, `auth check` |
| 1Password service-account env (`~/.config/op/service-account.env` or `$OP_SERVICE_ACCOUNT_ENV`) | operator-provisioned 1Password vault | fail-closed only indirectly: `op-fetch` itself refuses, this repo just reports whatever `op-fetch --print` returns (`cmd_check` in `auth.sh`) | partial, `auth check` (via `op-fetch --print`) |
| Sibling `CODEX_HOME` (`~/.codex-api-only`) | operator-provisioned via `codex login --with-api-key` | fail-closed, named: `cmd_check` in `auth.sh`, and `spawn-worker.sh` both refuse codex-api dispatch without it | yes, `auth check codex` |
| LaunchAgent plists (`~/Library/LaunchAgents/*.plist`) | rendered from `templates/launchagent.plist.tpl` by `install-launchagent.sh` | silent degradation: no automated tick ever runs, `tick_jobs` in `health-check.sh` and the launchd-dirs walk in `check-installed-build.sh` are the only surfacing points and neither runs unprompted | partial, `health-check.sh` (manual invocation only) |

## Gaps

Worst first, ranked by how quietly the absence manifests:

1. **`git-push-check` absent** manifests as work silently never reaching a
   remote. `pc_push` journals a refusal, logs one line and moves on; there is no
   escalation, no red status anywhere an operator is likely to look, and the
   symptom (an unpushed branch) looks identical to "nothing to push yet".
2. **LaunchAgent plists absent or unloaded** manifest as a fleet that simply
   never ticks again after a reboot or a `brew` reinstall wipes
   `~/Library/LaunchAgents/`. Nothing polls for this; `health-check.sh` only
   catches it if an operator thinks to run it.
3. **1Password service-account token missing or expired** manifests as every
   dispatch failing one at a time, discovered only when the next tick's log
   is read, because `check-deps.sh` cannot probe a token it never touches
   directly; the failure surfaces one layer down, inside `op-fetch` itself.
4. **`brew` absent** manifests as `install-homebrew-local.sh` failing loudly,
   but `check-installed-build.sh` silently skips its drift check instead of
   warning that drift can no longer be detected at all.
5. **`ollama` absent or not serving** manifests loudly, but only at the
   moment a `local` route is actually dispatched; a repo that never
   exercises the local route carries this gap invisibly for months, and nothing
   in `check-deps.sh` would tell an operator setting up a new machine that it
   is expected at all.
6. **Python packages absent** still manifest late in the consumers, but
   `check-deps` now names them up front. Without `jsonschema`,
   `validate-verifier-artefacts.sh` exits 2 whether or not a `jsonschema` CLI
   is installed, because it imports `Draft202012Validator` in `PATH` `python3`
   and has no CLI path. `fix-collect` alone can fall back to a `jsonschema` CLI
   on `PATH`; without one it refuses at the moment a fix round is collected,
   which is mid-recovery. Without PyYAML `run-summary.sh` fails on the import,
   a repo that opted into run history loses it with one log line per tick, and
   a lifecycle notice can lose its run id with no line at all. `check-deps`
   imports both on `PATH` `python3` and prints `PASS PyYAML` and
   `PASS jsonschema`, or a WARN for each failure naming
   `scripts/requirements-core.txt`; the remedy is
   `python3 -m pip install -r scripts/requirements-core.txt`, which nothing
   runs for the operator. The `jsonschema` WARN mentions `fix-collect` only
   when it finds the CLI, and never runs it. The warnings are advisory: the
   tick and `init-host.sh` both gate on the exit status, and a host missing
   these packages can still tick, so only a missing `python3` stays
   mandatory. The gap that remains is that a WARN is easy to miss, because
   the tick discards the output of a passing run.

7. **`realpath`, `gzip`, `xdg-open`, `launchctl`, `plutil` absent** each
   degrade a convenience path (path canonicalisation, log compaction, opening
   a browser, LaunchAgent liveness) rather than a dispatch; low risk
   individually, but none of the five is named anywhere in `check-deps.sh`,
   so a Linux port or a minimal container image would silently lose several
   of these without a single line of diagnostic output.
