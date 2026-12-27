#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

# failures-history.sh: the failures history as a command, not a pane
# (card 63). scripts/repo-ticker.sh's live view carries only the SPEND AND
# LOSS summary (today, today's loss, 7d loss, cap); the itemised list of
# every non-pass dispatch and every terminal-status stage lives here,
# on-demand, so it stops competing for space in a bounded pane. Card 66
# extends the same command to cover the fleet, so the fleet page's live view
# can drop FAILURES entirely rather than fork a second itemised list.
#
# Args: (<repo_root> | --fleet) [--json]
#
# Both modes take outstanding failures and lost spend from the ticker's
# aggregator. Recovered failures also use the repository's dispatch history
# and verdict ledger.

if [[ $# -lt 1 || $# -gt 2 ]]; then
  printf 'usage: %s (<repo_root> | --fleet) [--json]\n' "$(basename "$0")" >&2
  exit 1
fi

target="$1"
json_out=false
if [[ "${2:-}" == "--json" ]]; then
  json_out=true
fi

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./alert-statuses.sh
. "$script_dir/alert-statuses.sh"
alert_statuses_json="$(alert_stage_statuses_json)"

is_fleet=false
[[ "$target" != --fleet ]] || is_fleet=true

recovered_stages() {
  python3 -IB - "$script_dir" "$is_fleet" 3<&0 <<'PY'
import json
import os
import sys
from collections import defaultdict
from datetime import datetime, timedelta, timezone
from pathlib import Path

script_dir, fleet_arg = sys.argv[1:]
sys.path.insert(0, str(Path(script_dir) / 'lib'))
from attempt_ledger import cost_rows, read

with os.fdopen(3) as stream:
    snapshot = json.load(stream)
fleet = fleet_arg == 'true'
cutoff = (datetime.now(timezone.utc).replace(hour=0, minute=0, second=0, microsecond=0)
          - timedelta(days=6)).strftime('%Y-%m-%dT%H:%M:%SZ')

def failed_verifier(row):
    return row.get('role') == 'verifier' and row.get('result') == 'fail'

def failure_details(repo, stage, rows):
    failed_count = sum(failed_verifier(row) for row in rows)
    causes = []
    if failed_count:
        verdicts = [row for row in read(repo, stage)
                    if row.get('event') == 'verdict' and row.get('verdict') == 'FAIL']
        if len(verdicts) == failed_count:
            for verdict in verdicts:
                classes = sorted({criterion['failure_class'] for criterion in verdict.get('failed') or []
                                  if criterion.get('failure_class') in
                                  ('card', 'environment', 'implementation', 'oracle')})
                causes.append(classes or ['unclassified'])
        else:
            causes = [['unrecorded']] * failed_count
    verdict_classes = iter(causes)
    return [
        {'role': row.get('role'), 'result': row.get('result'),
         'classes': next(verdict_classes) if failed_verifier(row) else None}
        for row in rows if row.get('result') != 'pass'
    ]

recovered = []
for repo in snapshot.get('repos', []) if fleet else [snapshot]:
    if fleet and not repo.get('enabled'):
        continue
    completed = {stage['id'] for stage in repo.get('stages', [])
                 if stage.get('status') == 'completed'}
    grouped = defaultdict(list)
    for row in cost_rows(repo['repo_path']):
        if row.get('stage_id') in completed:
            grouped[row['stage_id']].append(row)
    for stage, rows in grouped.items():
        event_at = max((row['ts'] for row in rows
                        if (row.get('result') != 'pass' or row.get('role') in ('fixer', 'referee'))
                        and isinstance(row.get('ts'), str)), default='')
        if event_at < cutoff:
            continue
        last_dispatch = {row['role']: index for index, row in enumerate(rows)
                         if row.get('role') in ('worker', 'verifier')}
        extra = [row for index, row in enumerate(rows) if index not in last_dispatch.values()]
        entry = {
            'id': stage,
            'event_at': event_at,
            'failures': failure_details(repo['repo_path'], stage, rows),
            'fixer_rounds': sum(row.get('role') == 'fixer' for row in rows),
            'referee_rounds': sum(row.get('role') == 'referee' for row in rows),
            'extra_tokens': sum(row.get('total_tokens') or 0 for row in extra),
            'unread_rows': sum(row.get('total_tokens') is None for row in extra),
        }
        if fleet:
            entry['repo'] = repo['name']
        recovered.append(entry)
recovered.sort(key=lambda row: row['event_at'], reverse=True)
print(json.dumps(recovered))
PY
}

if "$is_fleet"; then
  # shellcheck source=resolve-root.sh
  . "$script_dir/resolve-root.sh"
  controller_home="$(autometta_controller_home)"
  data_path="$controller_home/dashboard/data.json"
  "$script_dir/aggregate-dashboard.sh" >/dev/null || {
    printf 'failures-history: the fleet aggregator failed\n' >&2
    exit 1
  }
  aggregate="$(cat "$data_path")"
  payload="$(printf '%s' "$aggregate" | jq -c --argjson statuses "$alert_statuses_json" '{
    name:"fleet", repo_path:null,
    stage_failures: [.repos[]? | select(.enabled) as $r | $r.stages[]? |
      select(.status as $s | $statuses | index($s)) |
      {repo:$r.name, id, status, verifier_attempts, wip_branch, wip_commit, stall_marker,
       event_at:(.completed_at // .started_at)}],
    dispatch_failures: (.spend.failures // [])
  }')"
else
  aggregate="$("$script_dir/aggregate-dashboard.sh" --repo "$target" 2>/dev/null)" || {
    printf 'failures-history: %s is not an enabled subscriber, or the aggregator failed\n' "$target" >&2
    exit 1
  }
  payload="$(printf '%s' "$aggregate" | jq -c --argjson statuses "$alert_statuses_json" '{
    name, repo_path,
    stage_failures: [.stages[]? | select(.status as $s | $statuses | index($s)) |
      {id, status, verifier_attempts, wip_branch, wip_commit, stall_marker, event_at:(.completed_at // .started_at)}],
    dispatch_failures: (.spend.failures // [])
  }')"
fi

recovered="$(printf '%s' "$aggregate" | recovered_stages)"
payload="$(printf '%s\n%s\n' "$payload" "$recovered" | jq -cs '.[0] + {recovered_stages: .[1]}')"

if "$json_out"; then
  printf '%s\n' "$payload"
  exit 0
fi

if "$is_fleet"; then
  printf 'Failures history: fleet\n\n'
else
  name="$(printf '%s' "$payload" | jq -r '.name')"
  printf 'Failures history: %s (%s)\n\n' "$name" "$target"
fi

# Fleet mode carries a leading repo column throughout; per-repo mode omits it,
# since the header line above already names the one repo every row is about.
repo_field=''; repo_fmt=''
"$is_fleet" && { repo_field='.repo,'; repo_fmt='%-24s '; }

printf 'STAGE FAILURES (terminal: %s)\n' "$(printf '%s' "$alert_statuses_json" | jq -r 'join(", ")')"
stage_rows="$(printf '%s' "$payload" | jq -r "
  .stage_failures[]? | [$repo_field .id, .status, (.verifier_attempts // 0), (.wip_branch // \"-\"), (.event_at // \"-\")] | @tsv")"
if [[ -z "$stage_rows" ]]; then
  printf '  (none)\n'
elif "$is_fleet"; then
  printf '%s\n' "$stage_rows" | while IFS=$'\t' read -r repo id status attempts wip at; do
    printf "  ${repo_fmt}%-40s %-16s attempts:%-3s wip:%-50s %s\n" "$repo" "$id" "$status" "$attempts" "$wip" "$at"
  done
else
  printf '%s\n' "$stage_rows" | while IFS=$'\t' read -r id status attempts wip at; do
    printf '  %-40s %-16s attempts:%-3s wip:%-50s %s\n' "$id" "$status" "$attempts" "$wip" "$at"
  done
fi

printf '\nDISPATCH FAILURES (non-pass, last 6 days, tokens lost)\n'
dispatch_rows="$(printf '%s' "$payload" | jq -r "
  .dispatch_failures[]? | [$repo_field .ts, .stage_id, .role, .result, .tokens_lost, .cost_usd_est] | @tsv")"
if [[ -z "$dispatch_rows" ]]; then
  printf '  (none)\n'
elif "$is_fleet"; then
  printf '%s\n' "$dispatch_rows" | while IFS=$'\t' read -r repo ts stage_id role result tokens_lost cost; do
    printf "  ${repo_fmt}%-21s %-34s %-9s %-9s tokens:%-10s \$%.2f\n" "$repo" "$ts" "$stage_id" "$role" "$result" "$tokens_lost" "$cost"
  done
else
  printf '%s\n' "$dispatch_rows" | while IFS=$'\t' read -r ts stage_id role result tokens_lost cost; do
    printf '  %-21s %-34s %-9s %-9s tokens:%-10s $%.2f\n' "$ts" "$stage_id" "$role" "$result" "$tokens_lost" "$cost"
  done
fi

lost_sum="$(printf '%s' "$payload" | jq -r '[.dispatch_failures[]?.tokens_lost] | add // 0')"
printf '\nTotal tokens lost (6d): %s\n' "$lost_sum"

printf '\nRECOVERED FAILURES (landed later, last 6 days, extra tokens)\n'
printf '%s' "$payload" | jq -r --argjson fleet "$is_fleet" '
  .recovered_stages |
  if length == 0 then "  (none)"
  else .[] |
    (.failures | map("\(.role) \(.result)" +
      (if .classes == null then "" else " (\(.classes | join("+")))" end)) | join(", ")) as $causes |
    "  " + (if $fleet then .repo + " " else "" end) +
    "\(.id) \($causes) fixer:\(.fixer_rounds) referee:\(.referee_rounds) tokens:\(.extra_tokens)" +
    (if .unread_rows > 0 then "+" else "" end) + " \(.event_at)"
  end'
printf '%s' "$payload" | jq -r '
  [.recovered_stages[].failures[] | select(.classes != null) | .classes | join("+")] |
  if length > 0 then
    "Failed verdicts by cause: " + (group_by(.) | map("\(.[0]) \(length)") | join(", "))
  else empty end'
printf '%s' "$payload" | jq -r '
  .recovered_stages | "Total tokens spent on recovered failures (6d): \(map(.extra_tokens) | add // 0)" +
  (if any(.[]; .unread_rows > 0) then "+" else "" end)'
