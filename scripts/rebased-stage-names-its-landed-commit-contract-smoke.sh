#!/usr/bin/env bash
# Frozen contract for stage card 472. After a mechanical rebase a stage's
# `commit` is the commit that landed, and integration.head keeps the head from
# before the rebase. Runs the real landing in throwaway repositories, offline.
#
# Usage: rebased-stage-names-its-landed-commit-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 472-rebased-stage-names-its-landed-commit: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/472-rebased-stage-names-its-landed-commit.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller" AUTOMETTA_NOTIFY=0
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME" "$AUTOMETTA_HOME"
case "$only" in ''|rebased|awaiting|interrupted|no-order-link|not-rebased|owners) ;; *) fail "no case named $only" ;; esac
script_dir="$root/scripts"
source "$root/scripts/tick.sh"

field() { state_json "$repo/state/state.yaml" | jq -r ".stages[0]$1 // empty"; }
tip() { git -C "$repo" rev-parse "$1"; }
want() { [[ -n "$3" && "$2" == "$3" ]] || fail "$1: got [$2], want [$3]"; }
# landing NAME BASE-CHANGE: a verified change to work.txt meets a base that
# has gained a commit to BASE-CHANGE, or none.
landing() {
  repo="$scratch/$1" stage="11-$1"
  work="$(worktree_path_for_stage "$repo" "$stage")"
  mkdir -p "$repo/state/verifiers"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Smoke
  git -C "$repo" config user.email smoke@local
  printf 'state/\n' >"$repo/.gitignore"
  printf 'one\ntwo\nthree\n' | tee "$repo/work.txt" >"$repo/other.txt"
  git -C "$repo" add .
  git -C "$repo" commit -qm fixture
  dispatched="$(tip dev)"
  printf '{"current_stage":"%s","stages":[{"id":"%s","status":"in_progress","worker":"Codex Smoke <codex-smoke@local>","verifier":"Claude Smoke <claude-smoke@local>","base_branch":"dev","dispatch_base_tip":"%s"}]}\n' \
    "$stage" "$stage" "$dispatched" >"$repo/state/state.yaml"
  printf '{"consecutive_failures":0}\n' >"$repo/state/budget.json"
  git -C "$repo" worktree add -q -b "autometta/$stage" "$work" dev
  printf 'verified\n' >>"$work/work.txt"
  if [[ -n "$2" ]]; then
    printf 'base moved\n' >>"$repo/$2"
    git -C "$repo" commit -qam base-moves
  fi
  moved="$(tip dev)"
  jq -n '{overall:"PASS",headline:"fixture",criteria:[]}' >"$repo/state/verifiers/$stage.json"
}
land() {
  _process_verifier_artefact "$repo" "$repo/state/state.yaml" "$stage" "state/verifiers/$stage.json" "" >"$scratch/log" 2>&1 \
    || fail "$1: setup: the landing failed: $(tail -n 1 "$scratch/log")"
  want "$1: setup: status" "$(field .status)" completed
}
# The head from before the rebase sits on the dispatch base, without the base's
# later commit.
head_is_pre_rebase() {
  want "$1: the parent of integration.head" "$(git -C "$repo" rev-parse "$(field .integration.head)^")" "$dispatched"
  want "$1: integration.rebased" "$(field .integration.rebased)" true
}

if [[ -z "$only" || "$only" == rebased ]]; then
  landing rebased other.txt
  land rebased
  want "rebased: setup: integration" "$(field .integration.state)" merged
  want "rebased: setup: the parent of the landed commit" "$(tip dev^)" "$moved"
  want "rebased: commit" "$(field .commit)" "$(tip dev)"
  want "rebased: integration.rebased_tip" "$(field .integration.rebased_tip)" "$(tip dev)"
  head_is_pre_rebase rebased
  printf 'PASS rebased\n'
fi

# An operator's edit in the checkout stops the fast-forward after the rebase.
if [[ -z "$only" || "$only" == awaiting ]]; then
  landing awaiting other.txt
  printf 'operator edit\n' >"$repo/work.txt"
  land awaiting
  want "awaiting: setup: integration" "$(field .integration.state)" awaiting
  want "awaiting: setup: dev" "$(tip dev)" "$moved"
  want "awaiting: commit" "$(field .commit)" "$(tip "autometta/$stage")"
  head_is_pre_rebase awaiting
  git -C "$repo" checkout -q -- work.txt
  "$root/scripts/phat-controller.sh" merge-awaiting "$repo" "$stage" >"$scratch/log" 2>&1 || fail "awaiting: setup: merge-awaiting refused: $(tail -n 1 "$scratch/log")"
  want "awaiting: setup: integration after the merge" "$(field .integration.state)" merged
  git -C "$repo" merge-base --is-ancestor "$(field .commit)" dev || fail "awaiting: commit is not on dev after merge-awaiting"
  printf 'PASS awaiting\n'
fi

# A reassessed landing dies between the rebase and the record, and the next tick
# completes it. The fixture is the `rebase` fault of the reassessment smoke,
# which prints its row and the two bases here.
if [[ -z "$only" || "$only" == interrupted ]]; then
  mkdir "$scratch/tree"
  cp -R "$root/scripts" "$root/templates" "$root/schemas" "$scratch/tree/"
  python3 -I - "$scratch/tree/scripts/reassessment-landing-smoke.sh" <<'PY' || fail "interrupted: setup: the reassessment smoke is not as this test expects"
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
text, loops = re.subn(r"^for fault in [a-z -]*\brebase\b[a-z -]*; do$", "for fault in rebase; do", text, flags=re.M)
seen = '  echo "PASS $fault and retry"\n'
row = """  yq -o=json '.stages[0]' "$yaml" | jq -r --arg base "$base" --arg tip "$(git -C "$repo" rev-parse HEAD)" \\
    --arg parent "$(git -C "$repo" rev-parse "$(yq -r '.stages[0].integration.head' "$yaml")^")" \\
    '"ROW", .commit, .integration.rebased_tip, .integration.head, $parent, $base, $tip'
"""
if loops != 1 or text.count(seen) != 1:
    sys.exit(1)
open(sys.argv[1], "w", encoding="utf-8").write(text.replace(seen, row + seen))
PY
  said="$(bash "$scratch/tree/scripts/reassessment-landing-smoke.sh" 2>"$scratch/log")" || fail "interrupted: setup: $(tail -n 1 "$scratch/log")"
  row=()
  while IFS= read -r line; do row+=("$line"); done < <(sed -n '/^ROW$/,$p' <<<"$said")
  (( ${#row[@]} >= 7 )) || fail "interrupted: setup: the reassessment smoke printed no row"
  want "interrupted: commit" "${row[1]}" "${row[6]}"
  want "interrupted: integration.rebased_tip" "${row[2]}" "${row[6]}"
  [[ "${row[3]}" != "${row[6]}" ]] || fail "interrupted: integration.head is the landed commit"
  want "interrupted: the parent of integration.head" "${row[4]}" "${row[5]}"
  printf 'PASS interrupted\n'
fi

# A pair with no order link: its head landed rebased, on top of another card's
# change to other.txt. The tail changes other.txt too, which is no overlap with
# its head.
if [[ -z "$only" || "$only" == no-order-link ]]; then
  landing no-order-link other.txt
  printf 'head work\n' >"$repo/head.txt"
  git -C "$repo" add head.txt
  git -C "$repo" commit -qm head
  landed="$(tip dev)"
  head_tip="$(git -C "$repo" commit-tree -p "$dispatched" -m head "$(
    export GIT_INDEX_FILE="$scratch/index"
    git -C "$repo" read-tree "$dispatched"
    git -C "$repo" add head.txt
    git -C "$repo" write-tree)")"
  git -C "$work" checkout -q -- work.txt
  printf 'zero\none\ntwo\nthree\n' >"$work/other.txt"
  jq -n --arg tail "$stage" --arg base "$dispatched" --arg landed "$landed" --arg head "$head_tip" \
    '{current_stage:$tail,
      pipeline_pair:{head:"10-head",tail:$tail,base_tip:$base,phase:"workers-overlapped",rebase_required:true},
      stages:[{id:"10-head",status:"completed",base_branch:"dev",dispatch_base_tip:$base,commit:$landed,
               integration:{state:"merged",base_branch:"dev",head:$head,rebased:true,rebased_tip:$landed}},
              {id:$tail,status:"in_progress",base_branch:"dev",dispatch_base_tip:$base}]}' >"$repo/state/state.yaml"
  pipeline_prepare_tail_rebase "$repo" "$repo/state/state.yaml" "$stage" >"$scratch/log" 2>&1 \
    || fail "no-order-link: another card's file counted as the head's: $(jq -r '.stages[1].stall_marker // empty' <<<"$(state_json "$repo/state/state.yaml")")"
  want "no-order-link: the tail's base" "$(tip "autometta/$stage")" "$landed"
  printf 'PASS no-order-link\n'
fi

# Without a rebase, commit and integration.head stay the one verified commit.
if [[ -z "$only" || "$only" == not-rebased ]]; then
  landing unmoved ""
  land not-rebased
  want "not-rebased: setup: integration" "$(field .integration.state)" merged
  want "not-rebased: commit" "$(field .commit)" "$(tip dev)"
  want "not-rebased: integration.head" "$(field .integration.head)" "$(tip dev)"
  want "not-rebased: rebased_tip" "[$(field .integration.rebased_tip)]" "[]"
  landing overlap work.txt
  land not-rebased
  want "not-rebased: setup: overlap" "$(field .integration.state)" awaiting
  want "not-rebased: commit of a parked stage" "$(field .commit)" "$(tip "autometta/$stage")"
  want "not-rebased: head of a parked stage" "$(field .integration.head)" "$(tip "autometta/$stage")"
  printf 'PASS not-rebased\n'
fi

# Card 437's frozen block moves by the one row and the one hash card 472 lists.
if [[ -z "$only" || "$only" == owners ]]; then
  new=sha256:d0d599f8e3f009ed819eea4f021367e9d2754ce59719f4cddf8cf9af733e143f
  got="$(bash "$root/scripts/check-contract-test-gate.sh" print "$root/scripts/reassessment-bare-tests-can-fail-contract-smoke.sh")"
  want "owners: the digest of card 437's test" "$got" "$new"
  python3 -I - "$root/stage-cards/437-reassessment-bare-tests-can-fail.md" "$new" <<'PY' || fail "owners: card 437 does not record the amendment"
import hashlib, re, sys
path, new = sys.argv[1:]
old = "sha256:601e8c28798e4c1fd8fa1ab09872e4a6e2e04fbb490af9212c0ab03f16f0569b"
text = open(path, encoding="utf-8").read()
declared = f"- **Assertions digest:** `{new}`\n"
if text.count(declared) != 1:
    sys.exit("the Assertions digest line does not give the new digest")
parts = re.split(r"\n## Amendment, (\d{1,2} [A-Z][a-z]+ 20\d\d)\n", text)
if len(parts) != 3 or re.search(r"^#", parts[2], re.M):
    sys.exit("no single dated amendment that ends the card")
note = " ".join(parts[2].split())
for word in ("card 472", "reassessment-landing-smoke.sh", "integration.rebased_tip", "integration.head", old, new,
             "yes you can change any frozen tests as you see fir in this run."):
    if word not in note:
        sys.exit(f"the note does not give: {word}")
restored = parts[0].replace(declared, declared.replace(new, old))
if hashlib.sha256(restored.encode()).hexdigest() != "ec7dd272c7fa4ff030b167cfea84affa48bfeb0c94a7da955dd04781ab72a93b":
    sys.exit("card 437 changed beyond the digest and the note")
PY
  printf 'PASS owners\n'
fi
# AUTOMETTA-CONTRACT-END
printf 'PASS: rebased-stage-names-its-landed-commit\n'
