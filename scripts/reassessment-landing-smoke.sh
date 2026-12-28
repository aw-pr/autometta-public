#!/usr/bin/env bash
# AUTOMETTA-CONTRACT-NONE reason=regression for atomic reassessment landing
set -euo pipefail
dir="$(cd "$(dirname "$0")" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" AUTOMETTA_HOME="$tmp/controller" AUTOMETTA_ROOT="${dir%/scripts}"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME" "$AUTOMETTA_HOME"
source "$dir/tick.sh"
set -euo pipefail

for fault in reject ref-refusal interrupt charge checkout published chmod conflict unrelated rebase completion; do
  repo="$tmp/$fault"
  stage=01-test
  work="$(worktree_path_for_stage "$repo" "$stage")"
  yaml="$repo/state/state.yaml"
  artefact="state/verifiers/$stage.json"
  git init -qb dev "$repo"
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email test@local
  mkdir -p "$repo"/{stage-cards,memory,state/verifiers}
  if [[ "$fault" == checkout ]]; then
    touch "$repo/memory/facts.jsonl"
  fi
  echo /state > "$repo/.gitignore"
  echo '- **Orchestrator:** Fixture <fixture@local>' > "$repo/stage-cards/$stage.md"
  touch "$repo/memory/.keep"
  git -C "$repo" add .
  git -C "$repo" commit -qm base
  base="$(git -C "$repo" rev-parse HEAD)"
  ensure_run_worktree "$repo" "$stage" dev "$repo/stage-cards/$stage.md"
  echo verified > "$work/output"
  git -C "$work" add output
  git -C "$work" commit -qm candidate
  candidate="$(git -C "$work" rev-parse HEAD)"
  git -C "$repo" branch "wip/$stage" "$candidate"
  jq -n --arg id "$stage" '{stage_id:$id,overall:"PASS",headline:"accepted"}'  > "$repo/$artefact"
  if [[ "$fault" == rebase ]]; then
    echo other > "$repo/other"
    git -C "$repo" add other
    git -C "$repo" commit -qm other
  fi
  landing_parent="$(git -C "$repo" rev-parse HEAD)"
  if [[ "$fault" == checkout ]]; then chmod 600 "$work/memory/facts.jsonl"; fi
  digest="$(git hash-object "$repo/$artefact")"
  archive="state/uat/$stage/reassessments/1"
  mkdir -p "$repo/$archive"
  cp "$repo/stage-cards/$stage.md" "$repo/$archive/card.md"
  echo '{"episode":{"report_sha256":null}}' > "$repo/$archive/decision.json"
  echo evidence > "$repo/$archive/evidence.md"
  echo '{}' > "$repo/$archive/worker.json"
  handoff="$(PYTHONPATH="$dir/lib" python3 -B -c 'from reassessment import *; print(handoff_digest(Path(sys.argv[1])))' "$repo/$archive")"
  card_sha="$(shasum -a 256 < "$repo/$archive/card.md")"
  jq -n --arg archive "$archive" --arg handoff "$handoff" --arg card "${card_sha%% *}" --arg id "$stage" --arg base "$base" --arg c "$candidate" \
    '{current_stage:$id,stages:[{id:$id,status:"in_progress",worker:"Worker <worker@local>",
      verifier:"Verifier <verifier@local>",base_branch:"dev",dispatch_base_tip:$base,verifier_attempts:2,reassessment:{candidate:$c,archive:$archive,card_sha256:$card,
      handoff_sha256:$handoff,verifier_floor:1}}]}' > "$yaml"
  echo '{"tokens_spent":0,"consecutive_failures":0,"consecutive_failure_cap":2}' > "$repo/state/budget.json"
  mkdir -p "$repo/state/logs"
  echo 'Total tokens: 17' > "$repo/state/logs/$stage-verifier.log"
  facts_line "$stage" verified-by 'Earlier <earlier@local>' "$artefact" "$stage" run > "$(facts_pending_path "$repo")"
  hooks="$repo/.git/hooks"
  export LANDING_FAULT="$fault"
  cat > "$hooks/pre-commit" <<'HOOK'
#!/bin/sh
git diff --cached --name-only | grep -qx output || exit 1
git show :memory/facts.jsonl | grep -q earlier@local || exit 1
case "$LANDING_FAULT" in
  reject) exit 1 ;;
  interrupt) kill -KILL "$PPID"; exit 1 ;;
esac
HOOK
  printf '%s\n' '#!/bin/sh' 'echo "Hook-Receipt: tested" >> "$1"' > "$hooks/commit-msg"
  chmod +x "$hooks/pre-commit" "$hooks/commit-msg"
  crash_tick() {
    kill -KILL "$tick_pid"
    sh -c 'kill -KILL "$PPID"'
  }
  if [[ "$fault" == ref-refusal ]]; then
    cat > "$hooks/reference-transaction" <<'HOOK'
#!/bin/sh
if [ "$1" = prepared ] && grep -q 'refs/heads/autometta/' ; then exit 1; fi
exit 0
HOOK
    chmod +x "$hooks/reference-transaction"
  fi
  git() {
    local -a args=("$@")
    local index=0
    while (( index < $# )); do
      case "${args[$index]}" in
        -C|-c) index=$((index + 2)) ;;
        -*) index=$((index + 1)) ;;
        *) break ;;
      esac
    done
    local subcommand="${args[$index]:-}" ref="${args[$((index + 1))]:-}"
    if [[ "$subcommand" == update-ref && "$ref" == HEAD ]]; then
      case "$LANDING_FAULT" in checkout|chmod|conflict|unrelated) crash_tick ;; esac
    fi
    command git "$@" || return $?
    if [[ "$subcommand" == update-ref && "$ref" == HEAD && "$LANDING_FAULT" == published ]] ||
       [[ "$subcommand" == rebase && "$LANDING_FAULT" == rebase ]]; then
      crash_tick
    fi
  }
  land() { consume_verifier_artefact "$repo" "$yaml" "$stage" "$artefact" ""; }
  (
    tick_pid="$(sh -c 'echo "$PPID"')"
    if [[ "$fault" == charge ]]; then
      eval "$(declare -f budget_record_dispatch_charge | sed '1s/budget_record_dispatch_charge/store_charge/')"
      budget_record_dispatch_charge() {
        store_charge "$@"
        sh -c 'kill -KILL "$PPID"'
      }
    fi
    if [[ "$fault" == completion ]]; then
      eval "$(declare -f state_apply_json | sed '1s/state_apply_json/write_state/')"
      state_apply_json() {
        [[ "$2" != *'.status = "completed"'* ]] || return 1
        write_state "$@"
      }
    fi
    land
  ) & child=$!
  result=0
  wait "$child" || result=$?
  if [[ "$fault" != charge ]]; then
    [[ "$(wc -l < "$repo/state/cost-log.jsonl" | tr -d ' ')" == 1 ]] || { echo "FAIL: $fault: the first landing did not log exactly one cost line" >&2; exit 1; }
  fi
  spent="$(jq -r '.tokens_spent' "$repo/state/budget.json")"
  [[ "$spent" == 17 ]] || { echo "FAIL: $fault: the first landing did not charge 17 tokens once" >&2; exit 1; }
  if [[ "$fault" == interrupt || "$fault" == reject || "$fault" == ref-refusal ]]; then
    reassessment_tree_matches "$repo" "$stage" "$candidate"
    [[ "$(yq -r '.stages[0].status' "$yaml")" == verifier_failed ]] || { echo "FAIL: $fault: a landing that failed did not end at verifier_failed" >&2; exit 1; }
    [[ "$(git hash-object "$repo/$artefact")" == "$digest" && -s "$(facts_pending_path "$repo")" ]] || { echo "FAIL: $fault: a landing that failed lost its verdict or its pending facts" >&2; exit 1; }
    rm -f "$hooks/reference-transaction"
    "$dir/requeue-stage.sh" --keep-budget "$repo" "$stage" >/dev/null
    [[ "$(yq -r '.stages[0].status' "$yaml")" == pending ]] || { echo "FAIL: $fault: an authorised requeue did not return the stage to pending" >&2; exit 1; }
    [[ "$(git hash-object "$repo/$archive/landing-pass.json")" == "$digest" ]] || { echo "FAIL: $fault: the requeue did not archive the verdict that passed" >&2; exit 1; }
    [[ "$(jq -r '.consecutive_failures' "$repo/state/budget.json")" == 1 ]] || { echo "FAIL: $fault: the requeue changed the failure count" >&2; exit 1; }
    [[ "$(git -C "$repo" rev-parse "wip/$stage")" == "$candidate" ]] || { echo "FAIL: $fault: the requeue moved the preserved candidate" >&2; exit 1; }
    echo "PASS $fault and authorised requeue"
    continue
  fi
  if [[ "$result" == 0 || ! -d "$work" ]]; then
    echo "FAIL $fault: the fault did not fire"
    exit 1
  fi
  LANDING_FAULT=none
  case "$fault" in
    chmod) chmod 700 "$work/memory/facts.jsonl" ;;
    unrelated) echo operator > "$work/operator" ;;
    conflict)
      blob="$(git -C "$work" rev-parse :memory/facts.jsonl)"
      git -C "$work" update-index --force-remove -- memory/facts.jsonl
      printf '100644 %s 2\tmemory/facts.jsonl\n100644 %s 3\tmemory/facts.jsonl\n' "$blob" "$blob" |
        git -C "$work" update-index --index-info
      ;;
  esac
  if [[ "$fault" == checkout ]]; then
    [[ "$(reassessment_file_mode "$work/memory/facts.jsonl")" == 600 ]] || { echo "FAIL: $fault: the index lost the operator's file mode" >&2; exit 1; }
  fi
  before="$(git -C "$work" ls-files --stage)"
  land
  case "$fault" in chmod|conflict|unrelated)
    [[ "$(git -C "$work" ls-files --stage)" == "$before" ]] || { echo "FAIL: $fault: a refused retry changed the index" >&2; exit 1; }
    [[ "$(git -C "$work" rev-parse HEAD)" == "$candidate" && "$(git -C "$repo" rev-parse HEAD)" == "$base" ]] || { echo "FAIL: $fault: a refused retry moved the candidate or dev" >&2; exit 1; }
    [[ "$(yq -r '.stages[0].status' "$yaml")" == stalled ]] || { echo "FAIL: $fault: a refused retry did not stall the stage" >&2; exit 1; }
    case "$fault" in
      chmod) [[ "$(reassessment_file_mode "$work/memory/facts.jsonl")" == 700 ]] || { echo "FAIL: $fault: a refused retry changed the operator's file mode" >&2; exit 1; } ;;
      unrelated) [[ "$(cat "$work/operator")" == operator ]] || { echo "FAIL: $fault: a refused retry lost the operator's file" >&2; exit 1; } ;;
    esac
    [[ "$(wc -l < "$repo/state/cost-log.jsonl" | tr -d ' ')" == 1 ]] || { echo "FAIL: $fault: a refused retry did not log exactly one cost line" >&2; exit 1; }
    echo "PASS preserved $fault"
    continue
  esac
  [[ "$(jq -r '.tokens_spent' "$repo/state/budget.json")" == "$spent" ]] || { echo "FAIL: $fault: the retry charged the tokens again" >&2; exit 1; }
  [[ "$(git -C "$repo" show -s --format=%P)" == "$landing_parent" ]] || { echo "FAIL: $fault: the retry did not land one commit on the landing parent" >&2; exit 1; }
  [[ "$(git -C "$repo" rev-parse "wip/$stage")" == "$candidate" ]] || { echo "FAIL: $fault: the retry moved the preserved candidate" >&2; exit 1; }
  [[ "$(git hash-object "$repo/$artefact")" == "$digest" && ! -s "$(facts_pending_path "$repo")" ]] || { echo "FAIL: $fault: the retry changed the verdict or left facts pending" >&2; exit 1; }
  git -C "$repo" diff --exit-code "$candidate" HEAD -- . ':(exclude)other' ':(exclude)memory/facts.jsonl'
  [[ -z "$(git -C "$repo" status --porcelain)" ]] || { echo "FAIL: $fault: the retry left the checkout dirty" >&2; exit 1; }
  git -C "$repo" log -1 --format=%B | grep -qx 'Hook-Receipt: tested'
  jq -se '[.[] | select(.predicate == "verified-by")] | length == 2' "$repo/memory/facts.jsonl" >/dev/null
  if [[ "$fault" == rebase ]]; then
    [[ "$(yq -r '.stages[0].integration.rebased_tip' "$yaml")" == "$(git -C "$repo" rev-parse HEAD)" ]] || { echo "FAIL: $fault: integration.rebased_tip is not the landed head" >&2; exit 1; }
    [[ "$(yq -r '.stages[0].integration.rebased_tip' "$yaml")" == "$(yq -r '.stages[0].commit' "$yaml")" ]] || { echo "FAIL: $fault: integration.rebased_tip is not the stage's commit" >&2; exit 1; }
  fi
  [[ "$(wc -l < "$repo/state/cost-log.jsonl" | tr -d ' ')" == 1 ]] || { echo "FAIL: $fault: the retry logged the cost again" >&2; exit 1; }
  [[ "$(git -C "$repo" worktree list --porcelain | grep -c '^worktree ')" == 1 ]] || { echo "FAIL: $fault: the run worktree is still registered" >&2; exit 1; }
  echo "PASS $fault and retry"
done
