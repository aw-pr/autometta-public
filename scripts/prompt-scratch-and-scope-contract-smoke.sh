#!/usr/bin/env bash
# Frozen contract for stage card 333. The worker and verifier prompts, as a
# role receives them, carry five short instructions: a read-only baseline
# recipe, scope limits for supplemental probes, a byte-matched scratch build
# that keeps the state link in place and carries the dependency copy, and a
# rule to try every permitted evidence route before declaring evidence
# missing. Each template stays under a fixed growth limit and tells no role to
# mutate Git or to move, replace or remove the state link.
#
# Both prompts are rendered by the real renderers (spawn-worker.sh's
# render_prompt, lifted out of the script, and spawn-verifier.sh in dry-run).
# Each instruction must sit whole on one line above the per-dispatch block,
# outside HTML comments. The smoke names required elements, not sentences.
#
# Usage: prompt-scratch-and-scope-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 333-prompt-guidance-scratch-builds-and-scope: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/333-prompt-guidance-scratch-builds-and-scope.md
run_case() { [[ -z "$only" || "$only" == "$1" ]]; }
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_DRY_RUN=1
unset AUTOMETTA_VERIFIER_PANEL AUTOMETTA_DISPATCH_LESSONS
mkdir -p "$HOME" "$AUTOMETTA_HOME"

worker_template="$root/templates/worker-prompt.md"
verifier_template="$root/templates/verifier-prompt.md"
[[ -f "$worker_template" && -f "$verifier_template" ]] || fail "a prompt template is missing"

# Growth limits, fixed from the bases of 9606 bytes and 99 lines (worker) and
# 14355 bytes and 92 lines (verifier).
worker_max_bytes=11000
worker_max_lines=104
verifier_max_bytes=16000
verifier_max_lines=100

make_fixture_repo() {  # make_fixture_repo DIR STAGE-ID
  local dir="$1" stage="$2"
  mkdir -p "$dir/stage-cards" "$dir/state/envelopes"
  printf '# Stage card %s\n\n## Metadata\n\n- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>\n- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>\n\n## Acceptance criteria\n\n1. The total is correct.\n\n## Contract test\n\n- **Test file:** None\n' \
    "$stage" > "$dir/stage-cards/$stage.md"
  git -C "$dir" init -q -b dev
  git -C "$dir" add "stage-cards/$stage.md"
  git -C "$dir" -c user.name=fixture -c user.email=fixture@local -c core.hooksPath=/dev/null commit -qm base
}

render_worker() {  # render_worker WORK-DIR CARD STAGE-ID OUTFILE
  local role=worker work="$1" card="$2" stage="$3" out="$4"
  (
    script_dir="$root/scripts"
    eval "$(awk '/^sed_replacement_escape\(\) \{/,/^\}/' "$root/scripts/spawn-worker.sh")"
    eval "$(awk '/^render_prompt\(\) \{/,/^\}/' "$root/scripts/spawn-worker.sh")"
    render_prompt "$work" "$card" 'GPT-6.2 Sol <gpt-6-2-sol@local>' "$stage" fixture-repo "Repository worktree: $work."
  ) > "$out" 2>"$out.err" || fail "the worker render failed: $(tail -n 5 "$out.err")"
  [[ -s "$out" ]] || fail "the worker render is empty"
}

render_verifier() {  # render_verifier WORK-DIR CARD OUTFILE
  local rc=0
  bash "$root/scripts/spawn-verifier.sh" "$2" "$1" >"$3" 2>"$3.err" || rc=$?
  [[ "$rc" == 0 ]] || fail "the verifier render exited $rc: $(tail -n 5 "$3.err")"
  [[ -s "$3" ]] || fail "the verifier render is empty"
}

# prefix FILE: the stable prefix of a prompt, one line each, with HTML comments
# and the per-dispatch block removed.
prefix() {
  awk '
    /^## This dispatch$/ { exit }
    /<!--/ { incomment=1 }
    incomment { if (/-->/) incomment=0; next }
    { print }
  ' "$1"
}

# uncommented FILE: the whole template with HTML comments removed.
uncommented() {
  awk '/<!--/ { incomment=1 } incomment { if (/-->/) incomment=0; next } { print }' "$1"
}

# section FILE HEADING: the lines of the prefix under one level-2 heading.
section() {
  prefix "$1" | awk -v want="$2" '/^## / { insec = ($0 == want); next } insec { print }'
}

# line_has TEXT REGEX...: the single line holds every regex (case-insensitive).
line_has() {
  local line="$1" re; shift
  for re in "$@"; do grep -qiE -- "$re" <<<"$line" || return 1; done
}

# any_line SOURCE-LINES REGEX...: one line of the stream holds every regex.
any_line() {
  local lines="$1" line; shift
  while IFS= read -r line; do
    line_has "$line" "$@" && return 0
  done <<<"$lines"
  return 1
}

hard_rules='## Hard rules for every dispatch'
step4='## Step 4: Stay inside scope'

# Required elements of each instruction.
check_baseline() {  # worker, under the hard rules
  any_line "$(section "$1" "$hard_rules")" \
    'git archive' 'HEAD|dispatch revision|dispatch base' 'mktemp -d' 'fixture' '[[:space:]]own[[:space:]]' 'orchestrator' 'notes'
}
check_probe_scope() {  # worker, under Step 4
  any_line "$(section "$1" "$step4")" \
    'probe' 'sample' 'card' 'scope|limit' 'live|published|corpus' 'skip' 'notes'
}
check_worker_scratch() {  # worker, under the hard rules
  any_line "$(section "$1" "$hard_rules")" \
    'scratch' '`state`' 'link' 'node_modules' '(real|full|private|own) cop(y|ied)[^.]{0,40}node_modules|node_modules[^.]{0,40}(real|full|private|own) cop' 'diff -r|byte' 'in place' '(never|do not) (move|replace|remove)' 'base' 'candidate' 'log'
}
check_verifier_scratch() {  # verifier, anywhere in the prefix
  any_line "$(prefix "$1")" \
    'scratch' '`state`' 'link' 'node_modules' '(real|full|private|own) cop(y|ied)[^.]{0,40}node_modules|node_modules[^.]{0,40}(real|full|private|own) cop' 'diff -r|byte' 'in place' '(never|do not) (move|replace|remove)' 'base' 'candidate' 'log'
}
check_routes() {  # verifier, anywhere in the prefix
  any_line "$(prefix "$1")" \
    'FAIL' 'NOT JUDGED' 'before[^.]*missing[^.]*(each|every|all)[^.]*route[^.]*permit' 'record[^.]*obstacle|obstacle[^.]*record'
}

# A mutating Git verb may appear in a prompt only on a line that forbids it.
mutating_git='git (worktree|stash|checkout|switch|reset|clean|prune|add|commit|restore|rebase|merge|branch|tag|cherry-pick|apply|am|mv|rm)([^a-z-]|$)'
unforbidden_git_mutation() {
  prefix "$1" | grep -iE -- "$mutating_git" | grep -viE '(do not|never|must not|not run)' || true
}
state_link_command='(^|[^[:alnum:]_])(mv|rm|unlink|ln)([[:space:]]+[^[:space:]]+)*[[:space:]]+[^[:space:]]*state'
state_link_commands() { prefix "$1" | grep -iE -- "$state_link_command" || true; }

repo="$scratch/repo"
make_fixture_repo "$repo" 90-fixture
worker_prompt="$scratch/worker.txt"
verifier_prompt="$scratch/verifier.txt"
render_worker "$repo" "$repo/stage-cards/90-fixture.md" 90-fixture "$worker_prompt"
render_verifier "$repo" "$repo/stage-cards/90-fixture.md" "$verifier_prompt"
grep -q '^## This dispatch$' "$worker_prompt" || fail "the rendered worker prompt has no This dispatch block"
grep -q '^## This dispatch$' "$verifier_prompt" || fail "the rendered verifier prompt has no This dispatch block"

if run_case baseline-recipe; then
  check_baseline "$worker_prompt" \
    || fail "baseline-recipe: no single line under '$hard_rules' gives a baseline recipe: an archive of the dispatch revision into an isolated temporary directory with fixture state of its own, and a return to the orchestrator, recorded in notes, when the test needs repository history"
  printf 'PASS baseline-recipe\n'
fi

if run_case probe-scope; then
  check_probe_scope "$worker_prompt" \
    || fail "probe-scope: no single line under '$step4' tells the worker that supplemental probes, samples and full test runs obey the card's scope limits (live, published or corpus content), and to skip a probe that would break one and record it in notes"
  printf 'PASS probe-scope\n'
fi

if run_case worker-scratch-build; then
  check_worker_scratch "$worker_prompt" \
    || fail "worker-scratch-build: no single line under '$hard_rules' gives a byte-matched scratch build with a real copy of node_modules and no state link, keeps the state link in place and never moves, replaces or removes it, reproduces the base failure and names both logs"
  printf 'PASS worker-scratch-build\n'
fi

if run_case verifier-scratch-build; then
  check_verifier_scratch "$verifier_prompt" \
    || fail "verifier-scratch-build: no single line of the verifier prompt gives a byte-matched scratch build of base and candidate with a real copy of node_modules and no state link, keeps the state link in place and never moves, replaces or removes it, and keeps both logs"
  printf 'PASS verifier-scratch-build\n'
fi

if run_case evidence-routes; then
  check_routes "$verifier_prompt" \
    || fail "evidence-routes: no single line of the verifier prompt requires every route the card permits to be tried, or the concrete obstacle recorded, before FAIL or NOT JUDGED for missing evidence"
  printf 'PASS evidence-routes\n'
fi

if run_case growth-limit; then
  wb="$(wc -c < "$worker_template" | tr -d ' ')"; wl="$(wc -l < "$worker_template" | tr -d ' ')"
  vb="$(wc -c < "$verifier_template" | tr -d ' ')"; vl="$(wc -l < "$verifier_template" | tr -d ' ')"
  (( wb <= worker_max_bytes )) || fail "growth-limit: the worker template is $wb bytes, over the limit of $worker_max_bytes"
  (( wl <= worker_max_lines )) || fail "growth-limit: the worker template is $wl lines, over the limit of $worker_max_lines"
  (( vb <= verifier_max_bytes )) || fail "growth-limit: the verifier template is $vb bytes, over the limit of $verifier_max_bytes"
  (( vl <= verifier_max_lines )) || fail "growth-limit: the verifier template is $vl lines, over the limit of $verifier_max_lines"
  printf 'PASS growth-limit\n'
fi

if run_case no-contradiction; then
  grep -qF 'Do not run `git commit`, `git add`, or any other git mutation.' "$worker_prompt" \
    || fail "no-contradiction: the worker's ban on git mutations is gone"
  grep -qF 'In a run worktree, `state` is a symlink to the live subscriber state. Never remove or replace it.' "$worker_prompt" \
    || fail "no-contradiction: the worker's rule on the state symlink is gone"
  grep -qF 'Do not cite either against any criterion.' "$verifier_prompt" \
    || fail "no-contradiction: the verifier's state-substitution paragraph is gone"
  for p in "$worker_prompt" "$verifier_prompt"; do
    bad="$(unforbidden_git_mutation "$p")"
    [[ -z "$bad" ]] || fail "no-contradiction: $(basename "$p") tells a role to run a Git mutation: $bad"
    bad="$(state_link_commands "$p")"
    [[ -z "$bad" ]] || fail "no-contradiction: $(basename "$p") tells a role to run a command on the state link: $bad"
  done
  printf 'PASS no-contradiction\n'
fi

if run_case placeholders-intact; then
  [[ "$(uncommented "$worker_template" | grep -o '<<[^>]*>>' | sort -u | tr '\n' ' ')" \
     == '<<family-specific-notes-or-none>> <<orchestrator-identity>> <<project-name>> <<stage-card-path>> <<stage-id>> <<worker-tier>> ' ]] \
    || fail "placeholders-intact: the worker template's placeholders changed"
  [[ "$(uncommented "$verifier_template" | grep -o '<<[^>]*>>' | sort -u | tr '\n' ' ')" \
     == '<<artefact-path>> <<established-facts-section>> <<evidence-directory>> <<family-specific-notes-or-none>> <<orchestrator-identity>> <<stage-card-path>> <<stage-id>> <<verifier-tier>> ' ]] \
    || fail "placeholders-intact: the verifier template's placeholders changed"
  for p in "$worker_prompt" "$verifier_prompt"; do
    ! prefix "$p" | grep -q '<<' || fail "placeholders-intact: an unfilled placeholder reaches a role in $(basename "$p")"
  done
  printf 'PASS placeholders-intact\n'
fi

if run_case controls; then
  # Each checker passes a sample of its own in the right place and refuses
  # the same sample placed wrongly, split over two lines, or missing one
  # required element. The samples are built here, not read from a template.
  s_baseline='- Compare with the base by exporting the dispatch revision with `git archive HEAD | tar -x -C "$(mktemp -d)"` and running there with its own fixture state; if the test needs history, leave it to the orchestrator and say so in `notes`.'
  s_probe='Any probe, sample or full run you add obeys the card scope limits, including a ban on live content; skip one that would break a limit and record it in `notes`.'
  s_scratch='- Build in a byte-matched scratch copy of base and candidate with a real copy of `node_modules`, no `state` link and a `diff -r` check; keep the `state` link in place and never move, replace or remove it; keep both logs.'
  s_routes='Before FAIL or NOT JUDGED for missing evidence, try each route the card permits, or record the obstacle.'
  mk() {  # mk OUT HEADING LINE: a skeleton prompt with LINE under HEADING
    cat > "$1" <<EOF
<!-- skeleton -->

## Step 4: Stay inside scope

filler

## Hard rules for every dispatch

- filler

## Elsewhere

filler

## This dispatch

- Stage id: x
EOF
    want="$2" add="$3" awk '{ print } $0 == ENVIRON["want"] { print ""; print ENVIRON["add"] }' "$1" > "$1.n" && mv "$1.n" "$1"
  }
  c="$scratch/ctl.md"
  mk "$c" "$hard_rules" "$s_baseline";  check_baseline "$c" || fail "controls: check_baseline rejects its sample in the right section"
  mk "$c" "$step4" "$s_probe";          check_probe_scope "$c" || fail "controls: check_probe_scope rejects its sample in the right section"
  mk "$c" "$hard_rules" "$s_scratch";   check_worker_scratch "$c" || fail "controls: check_worker_scratch rejects its sample in the right section"
  mk "$c" '## Elsewhere' "$s_scratch";  check_verifier_scratch "$c" || fail "controls: check_verifier_scratch rejects its sample"
  mk "$c" '## Elsewhere' "$s_routes";   check_routes "$c" || fail "controls: check_routes rejects its sample"
  # Wrong section.
  mk "$c" '## Elsewhere' "$s_baseline"; ! check_baseline "$c" || fail "controls: check_baseline accepts its sample outside the hard rules"
  mk "$c" "$hard_rules" "$s_probe";     ! check_probe_scope "$c" || fail "controls: check_probe_scope accepts its sample outside Step 4"
  mk "$c" '## Elsewhere' "$s_scratch";  ! check_worker_scratch "$c" || fail "controls: check_worker_scratch accepts its sample outside the hard rules"
  # Below the per-dispatch block does not count.
  printf '\n## This dispatch\n\n%s\n' "$s_routes" > "$scratch/late.md"
  ! check_routes "$scratch/late.md" || fail "controls: check_routes accepts a line in the per-dispatch block"
  # Inside a comment does not count.
  printf '<!--\n%s\n-->\n' "$s_routes" > "$scratch/comment.md"
  ! check_routes "$scratch/comment.md" || fail "controls: check_routes accepts a line inside a comment"
  # Split over two lines does not count.
  mk "$c" "$hard_rules" "${s_baseline/ and running there/$'\n'and running there}"; ! check_baseline "$c" || fail "controls: check_baseline accepts a recipe split over two lines"
  mk "$c" '## Elsewhere' "${s_scratch/; keep the/$'\n'keep the}"; ! check_verifier_scratch "$c" || fail "controls: check_verifier_scratch accepts a rule split over two lines"
  # A missing element does not count.
  mk "$c" "$hard_rules" "${s_baseline//git archive/git export}"; ! check_baseline "$c" || fail "controls: check_baseline accepts a recipe with no archive"
  mk "$c" "$hard_rules" "${s_baseline//orchestrator/reviewer}";  ! check_baseline "$c" || fail "controls: check_baseline accepts a recipe with no return to the orchestrator"
  mk "$c" "$step4" "${s_probe//skip one that would break a limit and /}"; ! check_probe_scope "$c" || fail "controls: check_probe_scope accepts a rule with no skip"
  mk "$c" "$hard_rules" "${s_scratch//keep the \`state\` link in place and never move, replace or remove it; /}"; ! check_worker_scratch "$c" || fail "controls: check_worker_scratch accepts a rule that does not keep the link in place"
  mk "$c" '## Elsewhere' "${s_scratch//a real copy of \`node_modules\`, /}"; ! check_verifier_scratch "$c" || fail "controls: check_verifier_scratch accepts a rule with no dependency copy"
  mk "$c" '## Elsewhere' "${s_routes//, or record the obstacle/}"; ! check_routes "$c" || fail "controls: check_routes accepts a rule with no recorded obstacle"
  # The contradiction scans see what they should.
  printf -- '- Run `git worktree add "$b" HEAD` to compare.\n' > "$scratch/mut.md"
  [[ -n "$(unforbidden_git_mutation "$scratch/mut.md")" ]] || fail "controls: a worktree command is not detected"
  printf -- '- Do not run `git worktree add`.\n' > "$scratch/ban.md"
  [[ -z "$(unforbidden_git_mutation "$scratch/ban.md")" ]] || fail "controls: a banned worktree command is flagged"
  for cmd in 'mv state state.old' 'rm -rf state' 'ln -sfn x state' 'unlink state'; do
    printf -- '- Run `%s` first.\n' "$cmd" > "$scratch/lnk.md"
    [[ -n "$(state_link_commands "$scratch/lnk.md")" ]] || fail "controls: '$cmd' on the state link is not detected"
  done
  printf -- '- Keep the `state` link in place and never move, replace or remove it.\n' > "$scratch/keep.md"
  [[ -z "$(state_link_commands "$scratch/keep.md")" ]] || fail "controls: a rule that protects the state link is flagged"
  printf 'PASS controls\n'
fi
# AUTOMETTA-CONTRACT-END
printf 'PASS: 333 prompt guidance\n'
