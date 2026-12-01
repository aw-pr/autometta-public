#!/usr/bin/env bash
# Frozen contract for stage card 213. A seat that rehearses a documented
# user-setup command (a shell alias, a PATH line, a startup-file edit) must do
# it with HOME and ZDOTDIR pointed at a disposable directory, and must be told
# what to do when a step cannot be rehearsed that way. The verifier, worker
# and fixer prompts say so, in the rendered prompt each seat actually reads.
#
# The verifier prompt is rendered by the real scripts/spawn-verifier.sh in
# dry-run mode. The worker and fixer prompts are rendered by the real
# render_prompt of scripts/spawn-worker.sh, lifted out of that script because
# the script has no dry-run switch and runs its main on load.
#
# Usage: no-operator-dotfiles-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 213-no-operator-dotfiles: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/213-no-operator-dotfiles.md
run_case() { [[ -z "$only" || "$only" == "$1" ]]; }
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
unset AUTOMETTA_DRY_RUN AUTOMETTA_VERIFIER_PANEL
mkdir -p "$AUTOMETTA_HOME"

repo="$scratch/repo"
card="$repo/stage-cards/90-fixture.md"
mkdir -p "$repo/stage-cards"
git -C "$repo" init -q -b dev
printf '# Stage card 90: fixture\n\n## Metadata\n\n- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>\n- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>\n\n## Contract test\n\n- **Test file:** None\n' > "$card"
git -C "$repo" add -A
git -C "$repo" -c user.name=fixture -c user.email=fixture@local -c core.hooksPath=/dev/null commit -q -m base

# The seat-facing prompts, rendered once.
verifier_prompt="$scratch/verifier.txt"
( cd "$repo" && AUTOMETTA_DRY_RUN=1 bash "$root/scripts/spawn-verifier.sh" "$card" "$repo" ) > "$verifier_prompt" 2>"$scratch/verifier.err" \
  || fail "the verifier dry-run render failed: $(tail -n 5 "$scratch/verifier.err")"

render_seat() {  # render_seat ROLE OUTFILE
  local role="$1" out="$2"
  (
    script_dir="$root/scripts"
    export AUTOMETTA_FIX_VERDICT=verdict AUTOMETTA_FIX_BASE=base AUTOMETTA_FIX_START=start AUTOMETTA_FIX_ROUND=1
    eval "$(awk '/^sed_replacement_escape\(\) \{/,/^\}/' "$root/scripts/spawn-worker.sh")"
    eval "$(awk '/^render_prompt\(\) \{/,/^\}/' "$root/scripts/spawn-worker.sh")"
    render_prompt "$repo" "$card" 'GPT-6.2 Sol <gpt-6-2-sol@local>' 90-fixture fixture-repo None
  ) > "$out" 2>"$scratch/$role.err" || fail "the $role render failed: $(tail -n 5 "$scratch/$role.err")"
}
worker_prompt="$scratch/worker.txt"
fixer_prompt="$scratch/fixer.txt"
render_seat worker "$worker_prompt"
render_seat fixer "$fixer_prompt"

# rule_line FILE: the one line that carries the rule, found by ZDOTDIR
rule_line() { grep -m1 -F 'ZDOTDIR' "$1" || true; }
# check_rule LABEL FILE RECORD-WORD: the rule is whole on one line and says what the card asks
check_rule() {
  local label="$1" file="$2" record="$3" line term
  line="$(rule_line "$file")"
  [[ -n "$line" ]] || fail "$label: the rendered prompt has no rule about a disposable home (no line names ZDOTDIR)"
  for term in HOME ZDOTDIR .zshrc .bashrc 'mktemp -d' inside "$record"; do
    [[ "$line" == *"$term"* ]] || fail "$label: the rule does not say [$term]: $line"
  done
  grep -qiF 'never' <<<"$line" || fail "$label: the rule does not say never write the operator's real startup files: $line"
}

if run_case verifier-rule; then
  check_rule verifier-rule "$verifier_prompt" additional_findings
  printf 'PASS verifier-rule\n'
fi

if run_case worker-rule; then
  check_rule worker-rule "$worker_prompt" notes
  printf 'PASS worker-rule\n'
fi

if run_case fixer-rule; then
  check_rule fixer-rule "$fixer_prompt" envelope
  printf 'PASS fixer-rule\n'
fi

if run_case cacheable-prefix; then
  for pair in "verifier:$verifier_prompt" "worker:$worker_prompt" "fixer:$fixer_prompt"; do
    label="${pair%%:*}" file="${pair#*:}"
    marker_line="$(grep -n -m1 '^## This dispatch' "$file" | cut -d: -f1)"
    rule_at="$(grep -n -m1 -F 'ZDOTDIR' "$file" | cut -d: -f1 || true)"
    [[ -n "$marker_line" ]] || fail "cacheable-prefix: $label prompt has no 'This dispatch' block"
    [[ -n "$rule_at" && "$rule_at" -lt "$marker_line" ]] || fail "cacheable-prefix: the $label rule is not in the stable prefix above 'This dispatch'"
  done
  printf 'PASS cacheable-prefix\n'
fi

if run_case render-clean; then
  for pair in "verifier:$verifier_prompt" "worker:$worker_prompt" "fixer:$fixer_prompt"; do
    label="${pair%%:*}" file="${pair#*:}"
    grep -q '^## This dispatch' "$file" || fail "render-clean: $label prompt has no 'This dispatch' block"
    ! grep -Eq '<<(stage-id|stage-card-path|artefact-path|verifier-tier|worker-tier|project-name|orchestrator-identity|family-specific-notes-or-none|established-facts-section|verdict|brief|base|start|round)>>' "$file" \
      || fail "render-clean: the $label prompt still has an unfilled placeholder"
  done
  second="$repo/stage-cards/91-second.md"
  sed 's/Stage card 90/Stage card 91/' "$card" > "$second"
  ( cd "$repo" && AUTOMETTA_DRY_RUN=1 bash "$root/scripts/spawn-verifier.sh" "$second" "$repo" ) > "$scratch/verifier-second.txt" 2>/dev/null \
    || fail "render-clean: the second verifier render failed"
  prefix() { sed '/^## This dispatch/,$d' "$1"; }
  [[ "$(prefix "$verifier_prompt")" == "$(prefix "$scratch/verifier-second.txt")" ]] || fail "render-clean: the verifier prefix differs between two stages"
  printf 'PASS render-clean\n'
fi
# AUTOMETTA-CONTRACT-END
