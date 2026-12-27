#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

if [[ "$#" -ne 4 && "$#" -ne 5 ]]; then
  printf 'Usage: readiness-headroom.sh REPO CARD BATCH RETRY [WORK_TICKS] (nonnegative integers; BATCH includes CARD)\n' >&2
  exit 2
fi

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./budget.sh
source "$script_dir/budget.sh"

repo_root="$(CDPATH= cd -- "$1" && pwd -P)" || exit 2
shift
cap="$(budget_effective_token_cap "$repo_root" --read-only)"
python3 - "$(budget_file "$repo_root")" "$cap" "$@" <<'PY'
from datetime import date, datetime, timedelta, timezone
import json
import re
import sys

budget_path, cap_raw, *estimates = sys.argv[1:]


def reject(message):
    print(f"readiness-headroom: {message}", file=sys.stderr)
    sys.exit(2)


def hold_time(value, field):
    if isinstance(value, str) and re.fullmatch(r"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z", value):
        try:
            return datetime.fromisoformat(value[:-1] + "+00:00")
        except ValueError:
            pass
    reject(f"operator_hold.{field} must be a real UTC second (YYYY-MM-DDTHH:MM:SSZ)")


def reported_hold(hold):
    required = {"state", "set_at", "at", "held_at", "cause", "pause_reason"}
    if not isinstance(hold, dict) or not required.issubset(hold):
        reject("operator_hold must be an object with all six fields")
    state = hold["state"]
    at = hold["at"]
    if state == "held":
        hold_time(hold["held_at"], "held_at")
        if at is not None:
            hold_time(at, "at")
        return dict(state=state, cause=hold["cause"], since=hold["held_at"], at=at)
    if state == "scheduled":
        if hold_time(at, "at") <= datetime.now(timezone.utc):
            return dict(state="held", cause="cutoff", since=at, at=at)
    elif state == "armed":
        at = None
    else:
        reject("operator_hold has an unknown state")
    hold_time(hold["set_at"], "set_at")
    return dict(state=state, cause=None, since=hold["set_at"], at=at)


def forecast_ticks(budget, demand):
    cap = budget.get("clock_tick_cap")
    used = budget.get("clock_ticks_used")
    started = budget.get("window_started_at")
    if type(cap) is not int or cap <= 0:
        raise ValueError("clock_tick_cap must be a positive integer")
    if type(used) is not int or used < 0:
        raise ValueError("clock_ticks_used must be a nonnegative integer")
    if not isinstance(started, str) or re.fullmatch(r"[0-9]{4}-[0-9]{2}-[0-9]{2}", started) is None:
        raise ValueError("window_started_at must be a UTC date (YYYY-MM-DD)")
    window = date.fromisoformat(started)
    today = datetime.now(timezone.utc).date()
    if window > today:
        raise ValueError("window_started_at is later than today's UTC date")
    if window < today:
        used = 0

    remaining = max(0, cap - used)
    balance = remaining - demand
    reset_at = (today + timedelta(days=1)).isoformat() + "T00:00:00Z"
    return dict(cap=cap, used=used, remaining=remaining, demand=demand,
                projected_remaining=max(0, balance), shortfall=max(0, -balance),
                reset_at=reset_at)


token_estimates = estimates[:3]
if any(re.fullmatch(r"[0-9]+", value) is None for value in token_estimates):
    reject("CARD, BATCH and RETRY must be nonnegative integer token estimates")
card, batch, retry = map(int, token_estimates)
if batch < card:
    reject("BATCH must include CARD and cannot be smaller than CARD")
demand = None
if len(estimates) == 4:
    work_ticks = estimates[3]
    if re.fullmatch(r"[0-9]+", work_ticks) is None:
        reject("WORK_TICKS must be a nonnegative integer work tick estimate")
    demand = int(work_ticks.lstrip("0") or "0")
if re.fullmatch(r"[0-9]+", cap_raw) is None or int(cap_raw) <= 0:
    reject("effective token cap is unavailable or invalid")

cap = int(cap_raw)
report = dict(cap=cap, spent=None, headroom=None, card_shortfall=None,
              batch_shortfall=None, with_retry_shortfall=None)
if demand is not None:
    report["ticks"] = None
try:
    with open(budget_path, encoding="utf-8") as budget_file:
        budget = json.load(budget_file)
    if isinstance(budget, dict) and budget.get("operator_hold") is not None:
        report["operator_hold"] = reported_hold(budget["operator_hold"])
    spent = budget.get("tokens_spent") if isinstance(budget, dict) else None
    if type(spent) is not int or spent < 0:
        raise ValueError("tokens_spent must be a recorded nonnegative integer")
except (OSError, ValueError) as error:
    print(json.dumps(report))
    print(f"readiness-headroom: recorded spend is unknown: {error}", file=sys.stderr)
    sys.exit(1)

headroom = max(0, cap - spent)
report.update(spent=spent, headroom=headroom,
              card_shortfall=max(0, card - headroom),
              batch_shortfall=max(0, batch - headroom),
              with_retry_shortfall=max(0, batch + retry - headroom))
if demand is not None:
    try:
        report["ticks"] = forecast_ticks(budget, demand)
    except ValueError as error:
        print(json.dumps(report))
        print(f"readiness-headroom: work tick forecast is unavailable: {error}", file=sys.stderr)
        sys.exit(1)
print(json.dumps(report))
PY
