#!/usr/bin/env bash
# Frozen contract for stage card 266. The rendered worker prompt tells the
# worker four things it was not told before: write the dispatch envelope with
# a command of its own and retry it alone if refused; assemble contract marker
# text in any smoke it writes and run the contract gate's --verify-card step;
# abort scratch fixtures on a failed directory change and check the resolved
# path before a state write (state is a symlink to the live subscriber state);
# build a guard-blocked fixture literal from parts and never bypass a hook.
#
# The worker prompt is rendered by the real render_prompt of
# scripts/spawn-worker.sh, lifted out of that script as card 213's oracle does,
# because the script has no dry-run switch and runs its main on load. Each rule
# must sit whole on one line inside the section the card names; HTML comments,
# the per-dispatch block and the wrong step do not count.
#
# Usage: worker-prompt-guidance-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 266-worker-prompt-envelope-and-fixtures: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/266-worker-prompt-envelope-and-fixtures.md
run_case() { [[ -z "$only" || "$only" == "$1" ]]; }
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export AUTOMETTA_HOME="$scratch/home" PHAT_CONTROLLER_HOME="$scratch/home"
mkdir -p "$AUTOMETTA_HOME"
gate_none="AUTOMETTA-CONTRACT-""NONE"

make_fixture_repo() {  # make_fixture_repo DIR STAGE-ID
  local dir="$1" stage="$2"
  mkdir -p "$dir/stage-cards"
  git -C "$dir" init -q -b dev
  printf '# Stage card %s\n\n## Metadata\n\n- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>\n- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>\n\n## Contract test\n\n- **Test file:** None\n' \
    "$stage" > "$dir/stage-cards/$stage.md"
}

render_worker() {  # render_worker WORK-DIR CARD IDENTITY STAGE-ID OUTFILE
  local role=worker work="$1" card="$2" identity="$3" stage="$4" out="$5"
  (
    script_dir="$root/scripts"
    eval "$(awk '/^sed_replacement_escape\(\) \{/,/^\}/' "$root/scripts/spawn-worker.sh")"
    eval "$(awk '/^render_prompt\(\) \{/,/^\}/' "$root/scripts/spawn-worker.sh")"
    render_prompt "$work" "$card" "$identity" "$stage" fixture-repo "Repository worktree: $work."
  ) > "$out" 2>"$out.err" || fail "the worker render failed: $(tail -n 5 "$out.err")"
  [[ -s "$out" ]] || fail "the worker render is empty"
}

# section FILE HEADING: the lines under one exact level-2 heading, up to the
# next level-2 heading, with every HTML comment removed first.
section() {
  awk -v want="$2" '
    /<!--/ { incomment=1 }
    incomment { if (/-->/) incomment=0; next }
    /^## / { insec = ($0 == want); next }
    insec { print }
  ' "$1"
}

# rule_line FILE HEADING TERM...: exit 0 when one line of that section holds
# every term (fixed strings, case-insensitive).
rule_line() {
  local file="$1" heading="$2"; shift 2
  local line term ok
  while IFS= read -r line; do
    ok=1
    for term in "$@"; do
      grep -qiF -- "$term" <<<"$line" || { ok=0; break; }
    done
    [[ "$ok" == 1 ]] && return 0
  done < <(section "$file" "$heading")
  return 1
}

envelope_heading='## Step 6: Write the dispatch envelope'
deliverables_heading='## Step 3: Produce the deliverables'
check_heading='## Step 5: Check your own output'
rules_heading='## Hard rules for every dispatch'

check_envelope() { rule_line "$1" "$envelope_heading" 'of its own' 'chain' 'refused' 'alone' 'approval'; }
# The gate accepts only a shell comment: `# <NONE marker> reason=<text>`.
check_markers()  { rule_line "$1" "$deliverables_heading" 'smoke' 'assemble' "# $gate_none reason="; }
check_verify()   { rule_line "$1" "$check_heading" 'scripts/check-contract-test-gate.sh --verify-card' 'contract-gate: combined card and worktree check PASS' 'worktree'; }
check_fixtures() { rule_line "$1" "$rules_heading" 'fixture' 'abort' 'resolved' 'symlink' 'live'; }
check_guard()    { rule_line "$1" "$rules_heading" 'fixture' 'guard' 'from parts' '--no-verify'; }
promises_hook_run() { grep -Eq 'git hook run|\.git/hooks|core\.hooksPath' "$1"; }

# Canonical one-line forms, used only by the placement controls below.
sample_envelope='Write the envelope with a command of its own; never chain it after another command, and if it is refused, retry the write alone and do not stop to ask for approval.'
sample_markers="A smoke you write must assemble any marker text it writes, and a new smoke that is not the card's oracle carries a \`# $gate_none reason=<why>\` line."
sample_verify='From the repository worktree run `bash scripts/check-contract-test-gate.sh --verify-card <card>` and expect `contract-gate: combined card and worktree check PASS`.'
sample_fixtures='- A scratch fixture must abort on a failed directory change and check the resolved path before any state write, because state is a symlink to the live subscriber state.'
sample_guard='- A test fixture builds a guard-blocked literal from parts and never uses --no-verify.'

# inject TEMPLATE HEADING LINE OUT: copy TEMPLATE with LINE added as the first
# line after HEADING. TOP puts it inside the opening comment and TAILCOMMENT
# inside the comment that closes the stable prefix.
inject() {
  awk -v want="$2" -v add="$3" '
    want == "TOP" && NR == 2 { print add }
    want == "TAILCOMMENT" && /^Everything below this line/ { print add }
    { print }
    $0 == want { print ""; print add }
  ' "$1" > "$4"
}

# The controls start from this fixed skeleton, not the live template, so a
# correct implementation in templates/worker-prompt.md cannot disturb them.
control_template="$scratch/control-template.md"
cat > "$control_template" <<'TEMPLATE'
<!--
Control skeleton. -->

## Step 1: Read the stage card

Read the card.

## Step 3: Produce the deliverables

Write the files.

## Step 5: Check your own output

Check the files.

## Step 6: Write the dispatch envelope

As your final action, write the envelope.

## Hard rules for every dispatch

- Read the card before writing anything.

<!--
Everything below this line is the per-dispatch variable block. -->

## This dispatch

- Worker: <<worker-tier>>
- Stage id: `<<stage-id>>`
- Family-specific notes: <<family-specific-notes-or-none>>
TEMPLATE

base_template="$root/templates/worker-prompt.md"
[[ -f "$base_template" ]] || fail "templates/worker-prompt.md is missing"

repo="$scratch/repo"
make_fixture_repo "$repo" 90-fixture
worker_prompt="$scratch/worker.txt"
render_worker "$repo" "$repo/stage-cards/90-fixture.md" 'GPT-6.2 Sol <gpt-6-2-sol@local>' 90-fixture "$worker_prompt"
grep -q '^## This dispatch$' "$worker_prompt" || fail "the rendered worker prompt has no This dispatch block"

if run_case envelope-own-command; then
  check_envelope "$worker_prompt" \
    || fail "envelope-own-command: no line under '$envelope_heading' says to write the envelope with a command of its own, never chained, retried alone if refused, without stopping to ask for approval"
  section "$worker_prompt" "$envelope_heading" | grep -qiF 'final action' \
    || fail "envelope-own-command: the envelope step no longer says the envelope is the final action"
  printf 'PASS envelope-own-command\n'
fi

if run_case smoke-markers; then
  check_markers "$worker_prompt" \
    || fail "smoke-markers: no line under '$deliverables_heading' tells a worker to assemble marker text in a smoke it writes and to declare '# $gate_none reason=' on a new smoke"
  printf 'PASS smoke-markers\n'
fi

if run_case verify-card; then
  check_verify "$worker_prompt" \
    || fail "verify-card: no line under '$check_heading' names 'scripts/check-contract-test-gate.sh --verify-card', its PASS line and the worktree to run it from"
  printf 'PASS verify-card\n'
fi

if run_case scratch-fixture-state; then
  check_fixtures "$worker_prompt" \
    || fail "scratch-fixture-state: no line under '$rules_heading' tells a scratch fixture to abort on a failed directory change and check the resolved path, naming the live state symlink"
  printf 'PASS scratch-fixture-state\n'
fi

if run_case guard-literal; then
  check_guard "$worker_prompt" \
    || fail "guard-literal: no line under '$rules_heading' tells a test fixture to build a guard-blocked literal from parts and never to use --no-verify"
  ! promises_hook_run "$worker_prompt" \
    || fail "guard-literal: the prompt tells the worker to run a git hook, which this seat cannot run over its own changes"
  printf 'PASS guard-literal\n'
fi

if run_case placement-controls; then
  ctl="$scratch/controls"
  make_fixture_repo "$ctl" 91-control
  mkdir -p "$ctl/templates"
  ctl_card="$ctl/stage-cards/91-control.md"
  ctl_prompt="$scratch/control.txt"
  # Positive control: every sample in its own section, through the real renderer.
  inject "$control_template" "$envelope_heading" "$sample_envelope" "$scratch/t1"
  inject "$scratch/t1" "$deliverables_heading" "$sample_markers" "$scratch/t2"
  inject "$scratch/t2" "$check_heading" "$sample_verify" "$scratch/t3"
  inject "$scratch/t3" "$rules_heading" "$sample_fixtures" "$scratch/t4"
  inject "$scratch/t4" "$rules_heading" "$sample_guard" "$ctl/templates/worker-prompt.md"
  render_worker "$ctl" "$ctl_card" 'GPT-6.2 Sol <gpt-6-2-sol@local>' 91-control "$ctl_prompt"
  for check in check_envelope check_markers check_verify check_fixtures check_guard; do
    "$check" "$ctl_prompt" || fail "placement-controls: $check rejects its sample in the right section"
  done
  # Negative controls: the same samples anywhere else are not enough.
  for place in '## This dispatch' TOP TAILCOMMENT '## Step 1: Read the stage card'; do
    inject "$control_template" "$place" "$sample_envelope" "$scratch/n1"
    inject "$scratch/n1" "$place" "$sample_markers" "$scratch/n2"
    inject "$scratch/n2" "$place" "$sample_verify" "$scratch/n3"
    inject "$scratch/n3" "$place" "$sample_fixtures" "$scratch/n4"
    inject "$scratch/n4" "$place" "$sample_guard" "$ctl/templates/worker-prompt.md"
    render_worker "$ctl" "$ctl_card" 'GPT-6.2 Sol <gpt-6-2-sol@local>' 91-control "$ctl_prompt"
    grep -qF 'of its own; never chain' "$ctl_prompt" || fail "placement-controls: the $place control did not reach the render"
    for check in check_envelope check_markers check_verify check_fixtures check_guard; do
      ! "$check" "$ctl_prompt" || fail "placement-controls: $check accepts its sample placed at $place"
    done
  done
  # A NONE line the gate would refuse (no leading #) does not count.
  bare_markers="A smoke you write must assemble any marker text it writes, and a new smoke that is not the card's oracle carries a line reading $gate_none reason=<why>."
  inject "$control_template" "$deliverables_heading" "$bare_markers" "$ctl/templates/worker-prompt.md"
  render_worker "$ctl" "$ctl_card" 'GPT-6.2 Sol <gpt-6-2-sol@local>' 91-control "$ctl_prompt"
  grep -qF "reading $gate_none reason=" "$ctl_prompt" || fail "placement-controls: the bare NONE control did not reach the render"
  ! check_markers "$ctl_prompt" || fail "placement-controls: check_markers accepts a NONE line without the leading #"
  # A rule split over two lines does not count.
  split_envelope="${sample_envelope/ and if it is refused,/\\nand if it is refused,}"
  inject "$control_template" "$envelope_heading" "$split_envelope" "$ctl/templates/worker-prompt.md"
  render_worker "$ctl" "$ctl_card" 'GPT-6.2 Sol <gpt-6-2-sol@local>' 91-control "$ctl_prompt"
  grep -qF 'and if it is refused, retry' "$ctl_prompt" || fail "placement-controls: the split control did not reach the render"
  ! check_envelope "$ctl_prompt" || fail "placement-controls: check_envelope accepts a rule split over two lines"
  # A prompt that promises a hook run is caught.
  inject "$control_template" "$rules_heading" '- Run git hook run pre-commit before you finish.' "$ctl/templates/worker-prompt.md"
  render_worker "$ctl" "$ctl_card" 'GPT-6.2 Sol <gpt-6-2-sol@local>' 91-control "$ctl_prompt"
  promises_hook_run "$ctl_prompt" || fail "placement-controls: a promised hook run is not detected"
  printf 'PASS placement-controls\n'
fi

if run_case prefix-stable; then
  other="$scratch/other repo"
  make_fixture_repo "$other" 92-other
  other_prompt="$scratch/other.txt"
  render_worker "$other" "$other/stage-cards/92-other.md" 'Claude Opus 5.5 <claude-opus-5-5@local>' 92-other "$other_prompt"
  prefix() { sed '/^## This dispatch$/,$d' "$1"; }
  [[ -n "$(prefix "$worker_prompt")" ]] || fail "prefix-stable: the rendered worker prompt has an empty prefix"
  [[ "$(prefix "$worker_prompt")" == "$(prefix "$other_prompt")" ]] \
    || fail "prefix-stable: the worker prompt above 'This dispatch' differs between two dispatches"
  ! prefix "$worker_prompt" | grep -Eq '<<(stage-id|stage-card-path|worker-tier|project-name|orchestrator-identity|family-specific-notes-or-none)>>' \
    || fail "prefix-stable: a per-dispatch placeholder sits in the stable prefix"
  ! prefix "$worker_prompt" | grep -qF -- '90-fixture' \
    || fail "prefix-stable: a per-dispatch value was rendered into the stable prefix"
  printf 'PASS prefix-stable\n'
fi

if run_case structure-kept; then
  expected_steps='## Step 1: Read the stage card
## Step 2: Read the named inputs
## Step 3: Produce the deliverables
## Step 4: Stay inside scope
## Step 5: Check your own output
## Step 6: Write the dispatch envelope
## Step 7: Return a summary'
  [[ "$(grep '^## Step ' "$worker_prompt")" == "$expected_steps" ]] \
    || fail "structure-kept: the seven Step headings changed: $(grep '^## Step ' "$worker_prompt" | tr '\n' '|')"
  [[ "$(grep -c '^## Hard rules for every dispatch$' "$worker_prompt")" == 1 ]] \
    || fail "structure-kept: the Hard rules heading is missing or repeated"
  envelope_json="$(section "$worker_prompt" "$envelope_heading" | awk '/^```json$/{f=1;next} /^```$/{f=0} f')"
  [[ -n "$envelope_json" ]] || fail "structure-kept: the envelope example is missing"
  python3 -I -c 'import json,sys; d=json.loads(sys.stdin.read()); sys.exit(0 if sorted(d)==["deliverables","notes","stage_id","status","worker_identity"] else 1)' <<<"$envelope_json" \
    || fail "structure-kept: the envelope example's keys changed"
  expected_tail='## This dispatch

- Worker: <<worker-tier>>
- Project: <<project-name>>
- Orchestrator: <<orchestrator-identity>>
- Stage card: `<<stage-card-path>>`
- Stage id: `<<stage-id>>`
- Dispatch envelope to write: `state/envelopes/<<stage-id>>.json`
- Family-specific notes: <<family-specific-notes-or-none>>'
  [[ "$(sed -n '/^## This dispatch$/,$p' "$base_template")" == "$expected_tail" ]] \
    || fail "structure-kept: the template's This dispatch block changed"
  printf 'PASS structure-kept\n'
fi
# AUTOMETTA-CONTRACT-END
