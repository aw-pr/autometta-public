#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ledger="$script_dir/lib/attempt_ledger.py"

case "${1:-}" in
  show)
    if [[ $# -eq 3 ]]; then
      printf 'SEQ\tUTC\tATTEMPT\tEVENT\tSOURCE\tDETAIL\n'
      python3 -B "$ledger" read "$2" "$3" | jq -r '
        (if .event == "worker_started" or .event == "verifier_started" then .identity
         elif .event == "verdict" then .verdict
         elif .event == "requeued" then .by
         elif .event == "reassessed" then .route
         elif .event == "fixer_round" then (.outcome // .result)
         elif .event == "landed" then .commit
         else empty end) as $detail |
        [.seq, .ts, .attempt, .event, .source, $detail] | @tsv'
      printf '\nStage total\n'
      exec python3 -B "$ledger" total "$2" "$3"
    fi
    ;;
  backfill)
    exec python3 -B "$ledger" "$@"
    ;;
esac
printf 'usage: %s show <repo> <stage> | backfill <repo> [<stage>] [--write]\n' "${0##*/}" >&2
exit 2
