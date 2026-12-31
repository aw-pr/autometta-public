# Deployment model

Autometta should be easy to update across adopter repos without turning the
project into a packaged runtime. The default deployment model is:

1. Keep one canonical Autometta checkout on the machine.
2. Initialise `${AUTOMETTA_HOME:-$HOME/.autometta}` from that checkout.
3. Subscribe adopter repos to that host controller.
4. Keep repo-local stage cards and `state/`.
5. Resolve shared loop scripts from the selected install root; explicitly
   refresh the contract files vendored into each subscriber.

This replaces copy-first pass-2 adoption. Copying remains useful for one-off
pass-1 dispatches where the adopter wants to own the templates locally.

## Why not just copy or symlink?

Copying is simple, but every adopter freezes at the version it copied. Fixing a
headless gotcha then means finding and patching every copied script.

Symlinks keep one source of truth on one machine, but they break easily after a
clone, VM restore, or path change. They also hide the fact that an adopter
depends on a host-level install.

The central-install model makes the dependency explicit. The source checkout has
ordinary git history, so updates are auditable with `git log`. Adopter repos
keep their local queue, state, optional overrides and a stamped copy of the
dispatch contract. That vendored copy is refreshed separately from the CLI.

## Default model: Homebrew-local CLI plus local manifest

Install the local CLI from the canonical checkout:

```sh
scripts/install-homebrew-local.sh
```

Then initialise an adopter repo:

```sh
autometta init /path/to/repo
```

The installed `autometta` command wraps the shell scripts from the packaged
checkout. The core subcommands are:

- `autometta init-host`
- `autometta init <repo>`
- `autometta add-stage <repo> <card>`
- `autometta status`
- `autometta attach <repo>`
- `autometta tick`

among others (`phat-controller`, `dashboard`, `tui`, `auth`, `drain`,
`failures`, the LaunchAgent installers); `autometta --help` lists the full set
and `MANUAL.md` section 2 describes each one.

The installer renders a local Homebrew formula outside this repo. The committed
formula template contains placeholders only; machine paths are written into the
local tap and archive when the operator runs the installer.

The host controller config records the installed Autometta root. When run from a
checkout, this is the source checkout; when run through Homebrew-local, this is
the packaged install root:

```yaml
version: 1
autometta_root: /path/to/autometta
max_per_fire: 20
default_weight: 100
log_level: info
token_cap_total: 100000000
```

`token_cap_total` is the daily token cap a subscribed repo inherits when its
own `state/budget.json` sets none. `init-host` asks for it on a terminal, or
takes `AUTOMETTA_HOST_TOKEN_CAP`, and defaults to 100,000,000. It also
installs `phat-controller-mandate.yaml` beside the config when none exists;
that file carries the provider-window reserve. `init-host` runs `check-deps`
first and stops if a required command is missing. See
[machine setup](setup.md#2-one-time-machine-setup).

`max_per_fire` is a legacy configuration field written by `init-host`; the
tick does not enforce it and visits every enabled subscriber. Do not use it
as a concurrency or spend control.

Five optional keys set how heavy test runs share the host
([one queue for heavy test runs](dispatch-contract.md#one-queue-for-heavy-test-runs)):

```yaml
heavy_slots_sweep: 1                    # runs that start many tests at once
heavy_slots_single: 1                   # runs that start one test at a time
heavy_slot_wait_seconds: 3600           # then run without a slot, and say so
heavy_slot_verifier_wait_seconds: 900   # how long a sweep gives way to a verifier
heavy_slot_busy_load: 12                # one-minute load above which it gives way
```

Those are the defaults, `heavy_slot_busy_load` being the number of cores.
Zero slots removes that limit. Each key has an
`AUTOMETTA_<KEY>` override in upper case, and `AUTOMETTA_HEAVY_SLOT=off`
skips the queue for one call.

Each subscribed repo may also carry a gitignored local manifest:

```yaml
version: 1
autometta_root: /path/to/autometta
state_dir: state
stage_card_globs:
  - stage-cards/*.md
templates_mode: upstream
```

The manifest is local-machine configuration. It can contain absolute paths and
therefore should not be committed. Portable repos that need committed provenance
should use a submodule instead.

## Portable alternative: pinned submodule (untested)

Nothing in `scripts/` or `bin/autometta` resolves an Autometta root from a
submodule path; the manifest's `autometta_root` is the only resolution the
scripts know. Treat this section as a design option that has not been
exercised, not a supported route.

Use a Git submodule when an adopter repo must be cloneable and reproducible
without pre-existing machine setup:

```sh
git submodule add <autometta-remote> vendor/autometta
```

The repo then pins a specific Autometta commit. Updates are explicit:

```sh
git -C vendor/autometta fetch
git -C vendor/autometta checkout <new-commit>
git add vendor/autometta
git commit -m "Update Autometta contract"
```

This gives the strongest git audit trail inside the adopter repo, at the cost of
submodule ceremony.

## Escape hatches

- **Copy:** best for a single pass-1 dispatch or when the target repo wants to
  fork the templates.
- **Subtree:** acceptable when submodules are banned, but conflict handling is
  noisier.
- **npm package:** possible later, but not the current shape. Homebrew-local is
  a better first fit for shell scripts on macOS.

## Update rule

Update the canonical checkout first, rerun `scripts/install-homebrew-local.sh`,
then check which root the installed scheduler and existing sessions resolve.
The root-resolution rule may select a configured checkout, whose uncommitted
script edits are exposed on the next tick. If a script
change is incompatible with older subscriber state, add an explicit compatibility
check before dispatching workers.

For an existing subscribed repo, the normal update is:

```sh
cd /path/to/autometta
git pull --ff-only
scripts/install-homebrew-local.sh
autometta --version
autometta check-build
autometta status
```

CLI installation does not refresh a subscriber's vendored prompts and
contracts. At a queue gap, inspect and apply that separate update:

```sh
autometta refresh-repo /path/to/repo --dry-run
autometta refresh-repo /path/to/repo
git -C /path/to/repo status --short
```

Review and commit the refreshed contract files before resuming dispatch. The
refresh refuses dirty vendored paths and in-flight work. See
[subscriber refresh](dispatch-contract.md#pushing-a-release-to-the-subscribers)
for the stamp and compatibility checks, and
[root resolution](dispatch-contract.md#which-autometta-runs-root-resolution)
for the installed-build/checkout distinction.

`brew update` alone does not refresh Autometta in the current local formula
model, because the formula and archive are rendered from the checkout. Rerun the
installer after updating the checkout.
