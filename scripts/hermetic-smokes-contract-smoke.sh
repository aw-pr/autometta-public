#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 211-hermetic-smokes: %s\n' "$*" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/211-hermetic-smokes.md
run_case() (
  set -eu
  name="$1"
  dir="$scratch/$name"
  mkdir -p "$dir"
  cd "$dir"
  dir="$(pwd -P)"
  export HOME="$dir/home" AUTOMETTA_HOME="$dir/ambient" PHAT_CONTROLLER_HOME="$dir/legacy"
  export TMPDIR="$dir/tmp" AI_QUOTA_DIR="$dir/quota" PYTHONDONTWRITEBYTECODE=1
  export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$dir/gitconfig" GIT_ALLOW_PROTOCOL=file
  unset GIT_DIR GIT_COMMON_DIR GIT_WORK_TREE GIT_INDEX_FILE AUTOMETTA_ROOT AUTOMETTA_ESCALATIONS
  export AUTOMETTA_NOTIFY=0
  mkdir -p "$HOME" "$AUTOMETTA_HOME" "$PHAT_CONTROLLER_HOME" "$AI_QUOTA_DIR" "$TMPDIR"
  git config --global user.name Fixture
  git config --global user.email fixture@local
  case "$name" in
    home-*)
      # Observe the environment of a child at first library load. Stopping
      # here also prevents an unisolated base smoke from writing any events.
      cp -R "$root/scripts" scripts
      for lib in tick budget; do
        cat > "scripts/$lib.sh" <<'PROBE'
bash -c 'printf "%s\n" "AUTOMETTA_HOME=${AUTOMETTA_HOME-}" "PHAT_CONTROLLER_HOME=${PHAT_CONTROLLER_HOME-}"' > "$PROBE_ENV"
exit 0
PROBE
      done
      export PROBE_ENV="$dir/env"
      bash "scripts/${name#home-}-smoke.sh"
      a="$(sed -n 's/^AUTOMETTA_HOME=//p' "$PROBE_ENV")"
      b="$(sed -n 's/^PHAT_CONTROLLER_HOME=//p' "$PROBE_ENV")"
      [[ "$a" == "$TMPDIR/"* && "$a" == "$b" ]] || fail "$name inherited a controller home at library load"
      ;;
    reactor-*)
      mkdir bin
      for tool in dig host getent; do
        printf '#!/bin/sh\necho called >> "$DNS_CALLS"\nexit 1\n' > "bin/$tool"
        chmod +x "bin/$tool"
      done
      export DNS_CALLS="$dir/dns"
      rc=0
      PATH="$dir/bin:$PATH" bash "$root/scripts/${name#reactor-}-smoke.sh" > output 2>&1 || rc=$?
      [[ ! -s "$DNS_CALLS" ]] || fail "$name reached the ambient resolver"
      if (( rc )); then tail -5 output >&2; fail "$name exited $rc"; fi
      if [[ "$name" == reactor-envelope-migration ]]; then
        for form in new-path stale-subscriber; do
          grep -Fq "PASS: a $form worker completes normally through the full" output || fail "$name missed $form"
        done
      else
        grep -Fq 'PASS: pipeline pair queue parsing' output || fail "$name missed ordered landing"
      fi
      ;;
    guard-*)
      git init -q -b dev main
      git -C main commit -q --allow-empty -m fixture
      git -C main worktree add -q -b linked "$dir/linked"
      mkdir linked/scripts
      case "$name" in
        guard-clean) action='git init -q --bare "$TMPDIR/local.git"' ;;
        guard-change) action='git config --local core.bare true' ;;
        guard-other-key) action='git config --local fixture.sentinel changed' ;;
        guard-homes) action='test "$AUTOMETTA_HOME" = "$PHAT_CONTROLLER_HOME" && test "$AUTOMETTA_HOME" != "$OUTER_HOME" && test "$AUTOMETTA_HOME" != "$OUTER_LEGACY" && test -d "$AUTOMETTA_HOME"' ;;
        guard-exit) action='exit 7' ;;
      esac
      printf '#!/bin/sh\ntouch "$RAN"\n%s\n' "$action" > linked/scripts/sample-smoke.sh
      chmod +x linked/scripts/sample-smoke.sh
      export RAN="$dir/ran" OUTER_HOME="$AUTOMETTA_HOME" OUTER_LEGACY="$PHAT_CONTROLLER_HOME"
      rc=0
      ( source "$root/scripts/phat-controller.sh"; pc_run_offline_smokes "$dir/linked" "$dir/log" ) || rc=$?
      [[ -f "$RAN" ]] || fail "$name did not run the fixture"
      case "$name" in
        guard-change|guard-other-key)
          (( rc != 0 )) || fail "$name accepted a shared config mutation"
          grep -Ei 'config' log | grep -qi 'sample-smoke' || fail "$name did not attribute the config change"
          ;;
        guard-homes) (( rc == 0 )) || fail "$name inherited the caller homes" ;;
        guard-clean)
          [[ "$rc" == 0 && -f "$TMPDIR/local.git/HEAD" ]] || fail "$name rejected an isolated bare init"
          [[ "$(git -C main config --local core.bare)" == false ]] || fail "$name changed the caller"
          ;;
        guard-exit) (( rc != 0 )) || fail "$name lost the smoke failure" ;;
      esac
      ;;
    headless-delivery)
      # Model the process table even on hosts that disallow ps. The fixture
      # under test must supply its own interactive ancestry for delivery.
      mkdir bin
      printf '#!/bin/sh\necho "1 /bin/codex exec fixture"\n' > bin/ps
      chmod +x bin/ps
      PATH="$dir/bin:$PATH" python3 "$root/scripts/lib/test-escalation-context.py" \
        EscalationContextTests.test_each_family_gets_changes_once_without_acknowledging \
        EscalationContextTests.test_headless_command_detection \
        EscalationContextTests.test_headless_parent_is_suppressed > output 2>&1 || {
          tail -10 output >&2
          fail "$name failed delivery or suppression"
        }
      grep -q 'Ran 3 tests' output && grep -qx OK output || fail "$name did not exercise three cases"
      ;;
    *) fail "unknown case $name" ;;
  esac
  echo "PASS: $name"
)
cases=(home-pipeline-pair home-envelope-migration home-budget-cap home-idle-tick home-landing-dispatch home-state-branch
       guard-change guard-other-key guard-homes guard-clean guard-exit headless-delivery reactor-envelope-migration reactor-pipeline-pair)
if [[ $# -gt 0 ]]; then cases=("$@"); fi
for name in "${cases[@]}"; do run_case "$name"; done
# AUTOMETTA-CONTRACT-END
