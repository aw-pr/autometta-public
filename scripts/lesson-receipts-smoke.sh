#!/usr/bin/env bash
# lesson-receipts-smoke.sh - writer paths of scripts/lesson-receipts.sh on
# disposable state: replay, torn line, concurrent writers, attempt isolation,
# panel artefacts ignored, unreported feedback and unknown ids. No provider spend.
set -euo pipefail
# AUTOMETTA-CONTRACT-NONE reason=writer-path regression smoke; the frozen outcomes contract is scripts/lesson-outcomes-contract-smoke.sh
root="$(cd "$(dirname "$0")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export AUTOMETTA_ROOT="$root"
L="$root/scripts/lesson-receipts.sh"
repo="$tmp/repo"
mkdir -p "$repo/state/verifiers" "$repo/state/envelopes"
ev="$repo/state/lesson-receipts/events.jsonl"
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
WD=""
stage() {
  if [[ -n "${4:-}" && "${4:-}" != null ]]; then WD="worker:$1:$4"; fi
  cat >"$repo/state/state.yaml" <<YAML
stages:
  - id: s1
    run_id: run-20261126-100000
    started_at: "$1"
    worker_pid: ${4:-null}
    worker_dispatch_id: "$WD"
    verifier_attempts: $2
    verifier_started_at: "$3"
YAML
}
# The tick binds the worker while its pid is still in state, then clears the pid.
bind() { stage "$1" 0 "" "$2"; "$L" bind-worker "$repo" s1 "$2"; }
block=$'\n\n## Prior lessons (evidence only)\n- P-20261125-1234: "check x"\n- P-20261125-abcd: "check y"\n\n'
rows() { "$root/bin/autometta" lessons outcomes "$repo" --json; }

# Attempt 1: worker reports one shown id, one unknown id; a worker PASS alone yields no verdict.
stage 2026-11-26T10:00:00Z 0 ""
printf '%s' "$block" | "$L" dispatch "$repo" s1 worker --pid 11
printf '%s' "$block" | "$L" dispatch "$repo" s1 worker --pid 11
bind 2026-11-26T10:00:00Z 11
stage 2026-11-26T10:00:00Z 0 ""
printf '{"status":"pass","notes":"ok\\nUSED-LESSON: P-20261125-1234\\nUSED-LESSON: P-20261125-9999\\nnot USED-LESSON: P-20261125-abcd"}' >"$repo/state/envelopes/s1.json"
"$L" worker-applied "$repo" s1 "$repo/state/envelopes/s1.json"
rows | jq -e 'length==2 and ([.[]|select(.verdict==null)]|length==2)
  and (map(select(.lesson_id=="P-20261125-1234"))[0].application=="applied")
  and (map(select(.lesson_id=="P-20261125-abcd"))[0].application=="unreported")' >/dev/null || fail "worker PASS must leave the verdict null"

# Verifier dispatch 1 FAILs; replay of the consumption changes nothing.
stage 2026-11-26T10:00:00Z 1 2026-11-26T10:30:00Z
printf '%s' "$block" | "$L" dispatch "$repo" s1 verifier
printf '{"overall":"FAIL","additional_findings":"USED-LESSON: P-20261125-1234"}' >"$repo/state/verifiers/s1.json"
"$L" consume "$repo" s1 state/verifiers/s1.json
before="$(wc -l <"$ev")"
"$L" consume "$repo" s1 state/verifiers/s1.json
[[ "$(wc -l <"$ev")" == "$before" ]] || fail "replayed consumption appended lines"

# Attempt 2: a later PASS cannot rewrite attempt 1; the verifier's report is not credited to the worker.
stage 2026-11-26T11:00:00Z 1 2026-11-26T11:30:00Z
printf '%s' "$block" | "$L" dispatch "$repo" s1 worker --pid 22
bind 2026-11-26T11:00:00Z 22
stage 2026-11-26T11:00:00Z 1 2026-11-26T11:30:00Z
printf '%s' "$block" | "$L" dispatch "$repo" s1 verifier
printf '{"overall":"PASS","additional_findings":""}' >"$repo/state/verifiers/s1.json"
"$L" consume "$repo" s1 state/verifiers/s1.json
rows | jq -e '
  ([.[]|select(.role=="worker" and .attempt==1)]|length==2 and all(.verdict=="FAIL"))
  and ([.[]|select(.role=="worker" and .attempt==2)]|length==2 and all(.verdict=="PASS" and .application=="unreported"))
  and ([.[]|select(.role=="verifier" and .lesson_id=="P-20261125-1234" and .attempt==1)][0].application=="applied")
  and ([.[]|select(.role=="verifier" and .attempt==2)]|all(.application=="unreported"))' >/dev/null || fail "attempt isolation"

# Panel: member artefacts are ignored; a panel verdict writes nothing and joins nothing.
stage 2026-11-26T12:00:00Z 1 2026-11-26T12:30:00Z
printf '%s' "$block" | "$L" dispatch "$repo" s1 worker --pid 33
bind 2026-11-26T12:00:00Z 33
stage 2026-11-26T12:00:00Z 1 2026-11-26T12:30:00Z
printf '{"additional_findings":"USED-LESSON: P-20261125-abcd"}' >"$tmp/p1.json"
jq -n --arg b "$tmp/p1.json" '{overall:"PASS",additional_findings:"[Panel synthesis] x",
  panellists:[{id:1,artefact_path:$b}]}' >"$repo/state/verifiers/s1.json"
before="$(shasum "$ev" | cut -d' ' -f1)"; ls "$repo/state/lesson-receipts/consumed" >"$tmp/consumed.before"
"$L" consume "$repo" s1 state/verifiers/s1.json
[[ "$(shasum "$ev" | cut -d' ' -f1)" == "$before" ]] || fail "panel artefact changed the ledger"
ls "$repo/state/lesson-receipts/consumed" | cmp -s - "$tmp/consumed.before" || fail "panel artefact pinned a consumption"
rows | jq -e '[.[]|select(.attempt==3 and .role=="worker")] | length==2 and all(.verdict==null)' >/dev/null || fail "panel verdict joined a worker exposure"

# Torn final line and two concurrent writers: no lost or doubled exposures.
printf '{"event":"shown","run_id":"x"' >>"$ev"
stage 2026-11-26T13:00:00Z 1 2026-11-26T13:30:00Z
( printf '%s' "$block" | "$L" dispatch "$repo" s1 worker --pid 44 ) &
( printf '%s' "$block" | "$L" dispatch "$repo" s1 worker --pid 45 ) &
wait
rows | jq -e '[.[]|select(.role=="worker" and .attempt>=4)] | length==4 and (map(.attempt)|unique==[4,5])' >/dev/null || fail "concurrent writers"
# Two starts in one second: only the pid the tick bound is joined to the verdict.
bind 2026-11-26T13:00:00Z 45
stage 2026-11-26T13:00:00Z 1 2026-11-26T13:30:00Z
printf '%s' "$block" | "$L" dispatch "$repo" s1 verifier
printf '{"overall":"FAIL","additional_findings":""}' >"$repo/state/verifiers/s1.json"
"$L" consume "$repo" s1 state/verifiers/s1.json
rows | jq -e '[.[]|select(.role=="worker" and .attempt>=4)] | length==4
  and ([.[]|select(.dispatch_id|endswith(":45"))]|length==2 and all(.verdict=="FAIL"))
  and ([.[]|select(.dispatch_id|endswith(":44"))]|length==2 and all(.verdict==null))' >/dev/null || fail "same-second binding"
dups="$(jq -R 'fromjson? | select(.event=="started" and .role=="worker") | .dispatch_id' "$ev" | sort | uniq -d)"
[[ -z "$dups" ]] || fail "duplicate start: $dups"

# A worker start that was never recorded must not let a verdict join an older attempt,
# even one in the same second as a recorded start.
stage 2026-11-26T13:00:00Z 0 "" 99
"$L" bind-worker "$repo" s1 99
stage 2026-11-26T13:00:00Z 2 2026-11-26T13:40:00Z
printf '%s' "$block" | "$L" dispatch "$repo" s1 verifier
printf '{"overall":"PASS","additional_findings":""}' >"$repo/state/verifiers/s1.json"
"$L" consume "$repo" s1 state/verifiers/s1.json
rows | jq -e '[.[]|select(.dispatch_id|endswith(":45"))] | all(.verdict=="FAIL")' >/dev/null || fail "unrecorded replacement rewrote a verdict"
stage 2026-11-26T14:00:00Z 1 2026-11-26T14:30:00Z
printf '%s' "$block" | "$L" dispatch "$repo" s1 verifier
printf '{"overall":"PASS","additional_findings":""}' >"$repo/state/verifiers/s1.json"
"$L" consume "$repo" s1 state/verifiers/s1.json
rows | jq -e '[.[]|select(.role=="worker" and .attempt>=4)] | length==4
  and ([.[]|select(.dispatch_id|endswith(":44"))]|all(.verdict==null))
  and ([.[]|select(.dispatch_id|endswith(":45"))]|all(.verdict=="FAIL"))' >/dev/null || fail "cross-attempt join"

# An earlier bound worker with no verdict yet stays unknown when a same-second replacement
# with no start receipt is bound and then passes.
stage 2026-11-26T17:00:00Z 0 "" 77
printf '%s' "$block" | "$L" dispatch "$repo" s1 worker --pid 77
"$L" bind-worker "$repo" s1 77
stage 2026-11-26T17:00:00Z 0 "" 78
"$L" bind-worker "$repo" s1 78
stage 2026-11-26T17:00:00Z 1 2026-11-26T17:30:00Z
printf '%s' "$block" | "$L" dispatch "$repo" s1 verifier
printf '{"overall":"PASS","additional_findings":""}' >"$repo/state/verifiers/s1.json"
"$L" consume "$repo" s1 state/verifiers/s1.json
rows | jq -e '[.[]|select(.dispatch_id|endswith(":77"))] | length==2 and all(.verdict==null)' >/dev/null || fail "same-second replacement joined the earlier worker"
rows | jq -e '[.[]|select(.dispatch_id|startswith("1:2026-11-26T17:30:00Z"))] | all(.verdict=="PASS")' >/dev/null || fail "replacement verifier exposure lost its verdict"

# A dry run records nothing.
before="$(shasum "$ev" | cut -d' ' -f1)"
printf '%s' "$block" | AUTOMETTA_DRY_RUN=1 "$L" dispatch "$repo" s1 worker --pid 88
[[ "$(shasum "$ev" | cut -d' ' -f1)" == "$before" ]] || fail "dry run wrote receipts"

# Partial group: the ledger loses its tail after a consumption was pinned; reading restores it.
stage 2026-11-26T15:00:00Z 0 "" 66
printf '%s' "$block" | "$L" dispatch "$repo" s1 worker --pid 66
"$L" bind-worker "$repo" s1 66
stage 2026-11-26T15:00:00Z 1 2026-11-26T15:30:00Z
printf '%s' "$block" | "$L" dispatch "$repo" s1 verifier
printf '{"overall":"PASS","additional_findings":""}' >"$repo/state/verifiers/s1.json"
"$L" consume "$repo" s1 state/verifiers/s1.json
full="$(rows)"
jq -e 'any(.[]; .dispatch_id|endswith(":66")) and all(.[]|select(.dispatch_id|endswith(":66")); .verdict=="PASS")' <<<"$full" >/dev/null || fail "pinned group not applied"
grep -v '"event": "outcome".*"verifier_dispatch_id": "1:2026-11-26T15:30:00Z"' "$ev" >"$tmp/ev.cut" && printf '{"event":"outcome","run_id"' >>"$tmp/ev.cut" && cp "$tmp/ev.cut" "$ev"
stage 2026-11-26T16:00:00Z 0 ""   # the stage has moved on before the restart
seen="$(jq -R 'fromjson? | select(.event=="outcome" and (.dispatch_id|endswith(":66")))' "$ev")"
! grep -q . <<<"$seen" || fail "fixture did not cut the group"
[[ "$(rows)" == "$full" ]] || fail "reader did not restore the pinned group"
seen="$(jq -R 'fromjson? | select(.event=="outcome" and (.dispatch_id|endswith(":66")))' "$ev")" && grep -q . <<<"$seen" || fail "reconcile did not persist the group"
"$L" reconcile "$repo"
[[ "$(rows)" == "$full" ]] || fail "reconcile changed the rows"
[[ "$(jq -R 'fromjson? | select(.event=="outcome")' "$ev" | jq -s 'map([.dispatch_id,.lesson_id]|tostring)|length-(unique|length)')" == 0 ]] || fail "doubled outcomes"
# Unwritable receipts never fail a dispatch.
chmod 500 "$repo/state/lesson-receipts"
printf '%s' "$block" | "$L" dispatch "$repo" s1 worker --pid 55 || fail "observational failure leaked"
chmod 700 "$repo/state/lesson-receipts"
echo 'PASS: lesson receipt writers are replay-safe, attempt-bound and fail open'
