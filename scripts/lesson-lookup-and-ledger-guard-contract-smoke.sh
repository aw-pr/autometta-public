#!/usr/bin/env bash
# Frozen contract test for stage card 268: live lesson lookup reads the stock
# template's decorated Inputs heading, and proposals.sh refuses to write a
# ledger that sits outside a git checkout unless PROPOSALS_LEDGER_PATH is set.
# Offline; every ledger it writes lives in a temporary directory.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"

# Copy the working files without the live ledger or runtime state. Keep the
# cleanup trap outside the subshell whose frozen block sets its own trap.
fixture_tree="$(mktemp -d)"
trap 'rm -rf "$fixture_tree"' EXIT
(
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE
cp -R "$root/bin" "$root/docs" "$root/schemas" "$root/scripts" "$root/skills" \
  "$root/templates" "$root/CLAUDE.md" "$root/MANUAL.md" "$root/README.md" "$fixture_tree/"
root="$(cd "$fixture_tree" && pwd -P)"
mkdir "$root/memory"
: >"$root/memory/proposals.jsonl"
git init -q "$root"
cd "$root" || exit 1
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/268-lesson-lookup-and-ledger-guard.md
fail() { echo "FAIL: 268-lesson-lookup-and-ledger-guard: $1: $2" >&2; exit 1; }

tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
export AUTOMETTA_HOME="$tmp/home" PHAT_CONTROLLER_HOME="$tmp/home"
export AUTOMETTA_AGENT='Fixture Reviewer <fixture@local>'
unset PROPOSALS_LEDGER_PATH AUTOMETTA_ROOT
mkdir -p "$AUTOMETTA_HOME/subscribers" "$tmp/sample/src"
printf 'version: 1\n' >"$AUTOMETTA_HOME/config.yaml"
printf 'repo_path: "%s"\nenabled: true\n' "$tmp/sample" >"$AUTOMETTA_HOME/subscribers/sample.yaml"
touch "$tmp/sample/src/chart.js" "$tmp/sample/src/other.js"

live_ledger="$root/memory/proposals.jsonl"
file_sum() { if [[ -e "$1" ]]; then cksum <"$1"; else echo absent; fi; }
live_before="$(file_sum "$live_ledger")"

stock_heading='## Inputs (read these in your own context)'

# card HEADING INPUT [DELIVERABLES-HEADING DELIVERABLE [EXTRA-HEADING EXTRA-ITEM]]
card() {
  printf '# Stage card 04-chart: fixture\n\n## Metadata\n\n- **Dispatch:** serial\n\n'
  printf '## Objective\n\nKeep the chart accessible.\n\n%s\n\n' "$1"
  printf '<!--\nPaths are relative to repo root, not absolute. -->\n\n- `%s`\n\n' "$2"
  printf 'Do not read anything else unless you need to; keep your context lean.\n\n'
  printf '%s\n\nAll files listed here must be created or modified.\n\n' "${3:-## Deliverables}"
  printf '1. %s\n\n## Constraints\n\n- None.\n' "${4:-Keep the chart accessible.}"
  if [[ -n "${5:-}" ]]; then printf '\n%s\n\n- `%s`\n' "$5" "$6"; fi
}

# add_lesson LEDGER APPLIES-TO; prints the new id
add_lesson() {
  PROPOSALS_LEDGER_PATH="$1" "$root/scripts/proposals.sh" add --title 'Check the chart capture' --kind skill \
    --target templates/verifier-prompt.md --applies-to "$2" --change 'Fixture lesson for the lookup contract.' \
    --evidence 'fixture-note#1' --repo sample --advice 'The worker saves the chart capture first.'
}

# ids LEDGER CARD ROLE; prints the matched ids, one per line
ids() {
  PROPOSALS_LEDGER_PATH="$1" "$root/bin/autometta" lessons match "$tmp/sample" "$2" --role "$3" --json \
    | jq -r '.[].id'
}

lessons="$tmp/lessons.jsonl"
lesson="$(add_lesson "$lessons" src/chart.js)"
[[ "$lesson" =~ ^P-[0-9]{8}-[0-9a-f]{4}$ ]] || fail setup "fixture lesson was not recorded: [$lesson]"

case_plain_heading_control() {
  card '## Inputs' src/chart.js >"$tmp/plain.md"
  [[ "$(ids "$lessons" "$tmp/plain.md" worker)" == "$lesson" ]] \
    || fail plain_heading_control "a plain Inputs heading no longer matches the fixture lesson"
}

case_stock_heading() {
  local role got tpl
  card "$stock_heading" src/chart.js >"$tmp/stock.md"
  for role in author worker verifier; do
    got="$(ids "$lessons" "$tmp/stock.md" "$role")"
    [[ "$got" == "$lesson" ]] || fail stock_heading "--role $role --json under '$stock_heading': got [${got:-<empty>}], want [$lesson]"
  done
  got="$(PROPOSALS_LEDGER_PATH="$lessons" "$root/bin/autometta" lessons match "$tmp/sample" "$tmp/stock.md" --role worker)"
  grep -Fq "$lesson" <<<"$got" || fail stock_heading "--role worker text block does not name $lesson"
  tpl="$(grep -m1 '^## Inputs' "$root/templates/stage-card.md" || true)"
  [[ -n "$tpl" ]] || fail stock_heading "templates/stage-card.md has no Inputs heading"
  card "$tpl" src/chart.js >"$tmp/template.md"
  got="$(ids "$lessons" "$tmp/template.md" worker)"
  [[ "$got" == "$lesson" ]] || fail stock_heading "the template's own heading '$tpl' does not match: got [${got:-<empty>}]"
}

case_decorated_deliverables() {
  local got
  card '## Inputs' src/other.js '## Deliverables (every file here changes)' '`src/chart.js`: keep it accessible.' >"$tmp/deliv.md"
  got="$(ids "$lessons" "$tmp/deliv.md" worker)"
  [[ "$got" == "$lesson" ]] || fail decorated_deliverables "a decorated Deliverables heading does not match: got [${got:-<empty>}], want [$lesson]"
}

case_other_sections_ignored() {
  local got
  card "$stock_heading" src/other.js '## Deliverables' 'Keep the chart accessible.' '## Out of scope (do not read)' src/chart.js >"$tmp/oos.md"
  got="$(ids "$lessons" "$tmp/oos.md" worker)"
  [[ -z "$got" ]] || fail other_sections_ignored "a path under a decorated Out of scope heading matched: got [$got]"
}

# ---- ledger guard fixtures --------------------------------------------------

# A Homebrew-like install: the keg sits inside a git repository (the prefix)
# without being the top level of a work tree.
keg="$tmp/prefix/Cellar/autometta/9.9.9/libexec"
mkdir -p "$keg/memory"
git init -q "$tmp/prefix"
cp -R "$root/scripts" "$root/schemas" "$root/bin" "$keg/"
seed="$keg/memory/proposals.jsonl"
seed_add() {
  PROPOSALS_LEDGER_PATH="$seed" "$keg/scripts/proposals.sh" add --title "$1" --kind script --target scripts/x.sh \
    --change 'Seeded proposal for the ledger guard contract.' --evidence 'fixture-note#2'
}
p_open="$(seed_add 'Open proposal one')"
p_other="$(seed_add 'Open proposal two')"
p_approved="$(seed_add 'Approved proposal')"
PROPOSALS_LEDGER_PATH="$seed" "$keg/scripts/proposals.sh" approve "$p_approved" --note 'fixture approval' >/dev/null
keg_lesson="$(PROPOSALS_LEDGER_PATH="$seed" "$keg/scripts/proposals.sh" add --title 'Keg lesson' --kind skill \
  --target templates/verifier-prompt.md --applies-to src/chart.js --change 'Fixture lesson stored in the keg ledger.' \
  --evidence 'fixture-note#3' --repo sample --advice 'Read the chart input before judging.')"
[[ "$(grep -c . "$seed")" == 5 ]] || fail setup "seeded keg ledger should hold five lines"

memory_sum() { ( cd "$1" && find memory | LC_ALL=C sort && find memory -type f -exec cksum {} + | LC_ALL=C sort ); }

write_cmds=(
  "add --title Unwritten --kind script --target scripts/x.sh --change Twenty-plus-characters-of-change --evidence fixture-note#4"
  "approve $p_open --note fixture"
  "reject $p_open --note fixture"
  "merge $p_open --into $p_other"
  "card $p_approved --stage 01-fixture"
  "land $p_approved --commit abc1234"
  "dismiss --repo sample --evidence state/verifiers/01-fixture.json --note fixture"
)

# refused WHERE LABEL CMD... : the command exits non-zero, names the override,
# and leaves the keg's memory directory byte-identical.
refused() {
  local where="$1" label="$2"; shift 2
  local before status=0
  before="$(memory_sum "$keg")"
  "$@" >"$tmp/out" 2>"$tmp/err" || status=$?
  [[ $status -ne 0 ]] || fail "$where" "$label exited 0 and wrote outside a checkout"
  [[ $status -eq 1 ]] || fail "$where" "$label refused with exit $status, want 1"
  [[ "$(grep -c . "$tmp/err")" == 1 ]] || fail "$where" "$label refusal is not one stderr line: $(head -n3 "$tmp/err" | tr '\n' '|')"
  grep -Fq PROPOSALS_LEDGER_PATH "$tmp/err" \
    || fail "$where" "$label refusal does not name PROPOSALS_LEDGER_PATH: $(head -n1 "$tmp/err")"
  grep -Fq 'autometta_root' "$tmp/err" \
    || fail "$where" "$label refusal does not name autometta_root: $(head -n1 "$tmp/err")"
  grep -Fq "$keg/memory/proposals.jsonl" "$tmp/err" \
    || fail "$where" "$label refusal does not name the ledger path: $(head -n1 "$tmp/err")"
  [[ "$(memory_sum "$keg")" == "$before" ]] || fail "$where" "$label changed the keg ledger"
}

case_keg_refuses_writes() {
  local line i=0 args ovr
  for line in "${write_cmds[@]}"; do
    IFS=' ' read -r -a args <<<"$line"
    refused keg_refuses_writes "proposals.sh ${args[0]}" "$keg/scripts/proposals.sh" "${args[@]}"
    i=$((i + 1))
    ovr="$tmp/override-$i.jsonl"
    cp "$seed" "$ovr"
    PROPOSALS_LEDGER_PATH="$ovr" "$keg/scripts/proposals.sh" "${args[@]}" >/dev/null 2>"$tmp/err" \
      || fail keg_refuses_writes "proposals.sh ${args[0]} with PROPOSALS_LEDGER_PATH set failed: $(head -n1 "$tmp/err")"
    [[ "$(grep -c . "$ovr")" == 6 ]] || fail keg_refuses_writes "proposals.sh ${args[0]} did not append to the override ledger"
  done
  IFS=' ' read -r -a args <<<"${write_cmds[0]}"
  refused keg_refuses_writes "autometta proposals add" "$keg/bin/autometta" proposals "${args[@]}"
  refused keg_refuses_writes "proposals.sh add with an empty PROPOSALS_LEDGER_PATH" \
    env PROPOSALS_LEDGER_PATH= "$keg/scripts/proposals.sh" "${args[@]}"
  ovr="$tmp/override-launcher.jsonl"
  cp "$seed" "$ovr"
  PROPOSALS_LEDGER_PATH="$ovr" "$keg/bin/autometta" proposals "${args[@]}" >/dev/null 2>"$tmp/err" \
    || fail keg_refuses_writes "autometta proposals add with PROPOSALS_LEDGER_PATH set failed: $(head -n1 "$tmp/err")"
  [[ "$(grep -c . "$ovr")" == 6 ]] || fail keg_refuses_writes "autometta proposals add did not append to the override ledger"
}

# A real checkout to point at: a copy whose top level is a git work tree.
checkout="$tmp/checkout"
mkdir -p "$checkout"
cp -R "$root/scripts" "$root/schemas" "$root/bin" "$checkout/"
git init -q "$checkout"

case_root_override_refuses() {
  local args
  IFS=' ' read -r -a args <<<"${write_cmds[0]}"
  refused root_override_refuses "proposals.sh add with AUTOMETTA_ROOT at a checkout" \
    env AUTOMETTA_ROOT="$checkout" "$keg/scripts/proposals.sh" "${args[@]}"
  [[ ! -e "$checkout/memory/proposals.jsonl" ]] \
    || fail root_override_refuses "the keg's writer wrote the AUTOMETTA_ROOT checkout's ledger"
}

case_checkout_writes() {
  local id wt
  id="$("$checkout/scripts/proposals.sh" add --title 'Checkout write' --kind script --target scripts/x.sh \
    --change 'A checkout keeps its own ledger as before.' --evidence 'fixture-note#5' 2>"$tmp/err")" \
    || fail checkout_writes "add in a git checkout failed: $(head -n1 "$tmp/err")"
  grep -Fq "\"id\":\"$id\"" "$checkout/memory/proposals.jsonl" \
    || fail checkout_writes "add in a git checkout did not reach its memory/proposals.jsonl"
  "$checkout/scripts/proposals.sh" approve "$id" --note fixture >/dev/null 2>"$tmp/err" \
    || fail checkout_writes "approve in a git checkout failed: $(head -n1 "$tmp/err")"
  git -C "$checkout" add -A >/dev/null
  git -C "$checkout" -c user.name=fixture -c user.email=fixture@local commit -qm fixture
  wt="$tmp/linked"
  git -C "$checkout" worktree add -q --detach "$wt"
  id="$("$wt/scripts/proposals.sh" add --title 'Worktree write' --kind script --target scripts/x.sh \
    --change 'A linked worktree is a checkout too.' --evidence 'fixture-note#6' 2>"$tmp/err")" \
    || fail checkout_writes "add in a linked worktree failed: $(head -n1 "$tmp/err")"
  grep -Fq "\"id\":\"$id\"" "$wt/memory/proposals.jsonl" \
    || fail checkout_writes "add in a linked worktree did not reach its memory/proposals.jsonl"
}

case_reads_anywhere() {
  local before role got verb
  before="$(memory_sum "$keg")"
  card '## Inputs' src/chart.js >"$tmp/keg-card.md"
  for verb in list lint unlifted; do
    "$keg/scripts/proposals.sh" "$verb" >/dev/null 2>"$tmp/err" \
      || fail reads_anywhere "proposals.sh $verb outside a checkout failed: $(head -n1 "$tmp/err")"
  done
  "$keg/scripts/proposals.sh" show "$p_open" >/dev/null 2>"$tmp/err" \
    || fail reads_anywhere "proposals.sh show outside a checkout failed: $(head -n1 "$tmp/err")"
  for role in author worker verifier; do
    got="$("$keg/scripts/proposals.sh" match "$tmp/sample" "$tmp/keg-card.md" --role "$role" --json 2>"$tmp/err")" \
      || fail reads_anywhere "proposals.sh match --role $role outside a checkout failed: $(head -n1 "$tmp/err")"
    [[ "$(jq -r '.[].id' <<<"$got")" == "$keg_lesson" ]] \
      || fail reads_anywhere "match --role $role outside a checkout lost the keg lesson: got [$got]"
  done
  "$keg/bin/autometta" lessons match "$tmp/sample" --role orchestrator --json >/dev/null 2>"$tmp/err" \
    || fail reads_anywhere "autometta lessons match --role orchestrator outside a checkout failed: $(head -n1 "$tmp/err")"
  got="$("$keg/bin/autometta" lessons match "$tmp/sample" "$tmp/keg-card.md" --role worker 2>"$tmp/err")" \
    || fail reads_anywhere "autometta lessons match outside a checkout failed: $(head -n1 "$tmp/err")"
  grep -Fq "$keg_lesson" <<<"$got" || fail reads_anywhere "autometta lessons match text block lost the keg lesson"
  [[ "$(memory_sum "$keg")" == "$before" ]] || fail reads_anywhere "a read verb changed the keg ledger"
}

case_skill_text() {
  local skill="$root/skills/autometta-learning-log/SKILL.md" bullet
  bullet="$(awk '/^- \*\*Which ledger\.\*\*/{on=1; print; next} on && /^- \*\*/{exit} on' "$skill")"
  [[ -n "$bullet" ]] || fail skill_text "the learning-log skill has no 'Which ledger.' bullet"
  if grep -Fq 'writes into its own' <<<"$bullet"; then
    fail skill_text "the 'Which ledger.' bullet still says the Homebrew copy writes into its own libexec"
  fi
  grep -Fq 'refuses' <<<"$bullet" || fail skill_text "the 'Which ledger.' bullet does not say the writer refuses"
}

case_live_ledger_untouched() {
  [[ "$(file_sum "$live_ledger")" == "$live_before" ]] || fail live_ledger_untouched "memory/proposals.jsonl changed during the run"
}

cases=(plain_heading_control stock_heading decorated_deliverables other_sections_ignored
  keg_refuses_writes root_override_refuses checkout_writes reads_anywhere skill_text live_ledger_untouched)
if [[ $# -gt 0 ]]; then
  [[ " ${cases[*]} " == *" $1 "* ]] || fail "$1" "unknown case"
  cases=("$1" live_ledger_untouched)
fi
for c in "${cases[@]}"; do "case_$c"; done
# AUTOMETTA-CONTRACT-END
echo "PASS: 268-lesson-lookup-and-ledger-guard"
)
