#!/usr/bin/env bash
# Frozen contract for stage card 352. The worker prompt, as a worker receives
# it, tells the worker to capture the output behind any raw record its card
# asks for and to check, before it writes the dispatch envelope, that each
# record is there verbatim and not summarised.
#
# The prompt is rendered by the real render_prompt of scripts/spawn-worker.sh,
# lifted out of that script because it runs its main on load. The instruction
# must sit whole on one line under Step 5 or Step 6, outside HTML comments and
# above the per-dispatch block. The smoke names required elements, not a
# sentence.
#
# Usage: worker-returns-requested-raw-records-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 352-worker-returns-requested-raw-records: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/352-worker-returns-requested-raw-records.md
case "$only" in
  ''|raw-records|controls) ;;
  *) fail "unknown case $only" ;;
esac
run_case() { [[ -z "$only" || "$only" == "$1" ]]; }
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
unset AUTOMETTA_DISPATCH_LESSONS
mkdir -p "$HOME" "$AUTOMETTA_HOME"

step5='## Step 5: Check your own output'
step6='## Step 6: Write the dispatch envelope'
hard_rules='## Hard rules for every dispatch'

make_fixture_repo() {  # make_fixture_repo DIR
  mkdir -p "$1/stage-cards" "$1/templates"
  printf '# Stage card 90-fixture\n\n## Metadata\n\n- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>\n\n## Contract test\n\n- **Test file:** None\n' \
    > "$1/stage-cards/90-fixture.md"
  git -C "$1" init -q -b dev
}

render_worker() {  # render_worker REPO OUTFILE: a repo's own template wins
  local role=worker
  (
    script_dir="$root/scripts"
    eval "$(awk '/^sed_replacement_escape\(\) \{/,/^\}/' "$root/scripts/spawn-worker.sh")"
    eval "$(awk '/^render_prompt\(\) \{/,/^\}/' "$root/scripts/spawn-worker.sh")"
    render_prompt "$1" "$1/stage-cards/90-fixture.md" 'GPT-6.2 Sol <gpt-6-2-sol@local>' 90-fixture fixture-repo "Repository worktree: $1."
  ) > "$2" 2>"$2.err" || fail "the worker render failed: $(tail -n 5 "$2.err")"
  [[ -s "$2" ]] || fail "the worker render is empty"
}

# section FILE HEADING: the lines under one level-2 heading, with HTML comments
# and the per-dispatch block removed.
section() {
  awk -v want="$2" '
    /^## This dispatch$/ { exit }
    /<!--/ { incomment=1 }
    incomment { if (/-->/) incomment=0; next }
    /^## / { insec = ($0 == want); next }
    insec { print }
  ' "$1"
}

# has_rule FILE: one line under Step 5 or Step 6 holds every element.
has_rule() {
  local line re ok
  while IFS= read -r line; do
    ok=1
    for re in 'card' 'raw' 'record|line' 'captur|cop(y|ied)|sav(e|ed)' 'output|stdout' 'before' 'envelope' 'verbatim' '(not|never|rather than|instead of)[^.]{0,30}(summar|paraphras|prose)' '`notes`'; do
      grep -qiE -- "$re" <<<"$line" || { ok=0; break; }
    done
    if [[ "$ok" == 1 ]]; then return 0; fi
  done < <(section "$1" "$step5"; section "$1" "$step6")
  return 1
}

if run_case raw-records; then
  repo="$scratch/repo"
  make_fixture_repo "$repo"
  cp "$root/templates/worker-prompt.md" "$repo/templates/worker-prompt.md"
  render_worker "$repo" "$scratch/worker.txt"
  for heading in "$step5" "$step6" '## This dispatch'; do
    grep -qxF -- "$heading" "$scratch/worker.txt" || fail "raw-records: the rendered prompt has no '$heading' heading"
  done
  has_rule "$scratch/worker.txt" \
    || fail "raw-records: no single line under Step 5 or Step 6 tells the worker to capture the output behind each raw record the card asks for and to check, before writing the envelope, that it is in \`notes\` verbatim and not summarised"
  printf 'PASS raw-records\n'
fi

if run_case controls; then
  # The sample passes in the right place, through the real renderer, and is
  # refused when misplaced, split over two lines or missing one element. The
  # skeleton is fixed here, so an edit to the live template cannot disturb it.
  sample='- When the card wants raw records, save the command output and, before the envelope, check each is in `notes` verbatim, never a summary.'
  ctl="$scratch/controls"
  make_fixture_repo "$ctl"
  render_sample() {  # render_sample HEADING TEXT
    cat > "$scratch/skeleton.md" <<TEMPLATE
<!--
Skeleton. -->

## Step 4: Stay inside scope

Filler.

$step5

Filler.

$step6

Filler.

$hard_rules

- Filler.

<!--
COMMENT
Everything below this line is the per-dispatch block. -->

## This dispatch

- Stage id: \`<<stage-id>>\`
TEMPLATE
    want="$1" add="$2" awk '{ print } $0 == ENVIRON["want"] { print ""; print ENVIRON["add"] }' "$scratch/skeleton.md" > "$ctl/templates/worker-prompt.md"
    render_worker "$ctl" "$scratch/control.txt"
    grep -qF -- "$(tail -n 1 <<<"$2")" "$scratch/control.txt" || fail "controls: the sample at '$1' did not reach the render"
  }
  refuse() {  # refuse LABEL HEADING TEXT
    render_sample "$2" "$3"
    if has_rule "$scratch/control.txt"; then fail "controls: the check accepts $1"; fi
  }
  for heading in "$step5" "$step6"; do
    render_sample "$heading" "$sample"
    has_rule "$scratch/control.txt" || fail "controls: the check rejects its sample under '$heading'"
  done
  refuse 'the rule under Step 4' '## Step 4: Stay inside scope' "$sample"
  refuse 'the rule under the hard rules' "$hard_rules" "$sample"
  refuse 'the rule inside a comment' 'COMMENT' "$sample"
  refuse 'the rule in the per-dispatch block' '## This dispatch' "$sample"
  refuse 'a rule split over two lines' "$step6" "${sample/ check each/$'\n'check each}"
  refuse 'a rule that does not say verbatim' "$step6" "${sample/ verbatim/}"
  refuse 'a rule that allows a summary' "$step6" "${sample/, never a summary/}"
  refuse 'a rule with no capture step' "$step6" "${sample/save the command output and, /}"
  refuse 'a rule with no order against the envelope' "$step6" "${sample/before the envelope, /}"
  refuse 'a rule that names no place for the records' "$step6" "${sample/ in \`notes\`/ there}"
  printf 'PASS controls\n'
fi
# AUTOMETTA-CONTRACT-END
printf 'PASS: 352 worker returns requested raw records\n'
