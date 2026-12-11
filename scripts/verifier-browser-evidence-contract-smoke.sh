#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap 'rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 286-verifier-browser-evidence: %s\n' "$1" >&2; exit 1; }
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/286-verifier-browser-evidence.md
export HOME="$scratch/home" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export AUTOMETTA_ROOT="$root" AUTOMETTA_WAKEUPS=0 AUTOMETTA_NOTIFY=0
export AUTOMETTA_CODEX_LIVE_READ=0 AUTOMETTA_CLAUDE_LIVE_READ=0 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
unset AUTOMETTA_VERIFIER_PANEL AUTOMETTA_DISPATCH_LESSONS
repo="$scratch/repo"
mkdir -p "$HOME" "$repo"/{stage-cards,templates}
cp "$root/templates/verifier-prompt.md" "$repo/templates/verifier-prompt.md"
for id in 90-cli 91-visual 92-video; do
  card="$repo/stage-cards/$id.md"
  {
    printf '# Stage card %s: fixture\n\n## Metadata\n\n' "$id"
    printf '%s\n' '- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>' '- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>'
    [[ "$id" != 92-video ]] || printf '%s\n' '- **Requires GUI:** yes'
    printf '\n## Acceptance criteria\n\n'
    case "$id" in
      90-cli) printf '%s\n' '1. The CLI prints the fixture total.' ;;
      91-visual) printf '%s\n' '1. The visual total is legible in a screenshot.' ;;
      92-video) printf '%s\n' '1. Record a headed browser video and explicitly play it back.' ;;
    esac
  } >"$card"
done
git -C "$repo" init -qb dev
git -C "$repo" add .
git -C "$repo" -c user.name=Fixture -c user.email=fixture@local commit -qm seed
for id in 90-cli 91-visual 92-video; do
  (cd "$repo"; AUTOMETTA_DRY_RUN=1 bash "$root/scripts/spawn-verifier.sh" "$repo/stage-cards/$id.md" "$repo")     >"$scratch/$id.out" 2>"$scratch/$id.err" || fail "$id render failed: $(tail -n 2 "$scratch/$id.err")"
  grep -Fq "$id.md" "$scratch/$id.out" || fail "$id card absent from dispatch"
done
python3 -IB - "$scratch" <<'PY'
import re
import sys
from pathlib import Path

folder = Path(sys.argv[1])
prefixes = []
for fixture in ("90-cli", "91-visual", "92-video"):
    result = (folder / (fixture + ".out")).read_text()
    start = result.index("## Required method")
    end = result.index("## This dispatch", start)
    prefixes.append(result[start:end])


def need(condition, detail):
    if not condition:
        sys.exit(f"FAIL: 286-verifier-browser-evidence: {detail}")


need(prefixes[0] == prefixes[1] == prefixes[2], "rubric varies before the dispatch breakpoint")
rubric = " ".join(prefixes[0].lower().replace("**", "").split())
need("requires gui" in rubric and re.search(r"visual (criterion|criteria|requirement)", rubric)
     and re.search(r"(irrelevant|no (browser|gui|visual)|neither).{0,160}(cannot|must not|does not|never|do not).{0,60}(fail|affect|verdict)", rubric),
     "no applicable-only browser rule")
need(re.search(r"headless.{0,60}default|default.{0,60}headless", rubric)
     and re.search(r"frozen.{0,120}headed|headed.{0,120}frozen", rubric)
     and "never attach" in rubric and "isolat" in rubric and "profile" in rubric,
     "missing isolated headed exception with headless default")
need(re.search(r"timestamped.{0,40}(sequence|frames)", rubric)
     and "recording interval" in rubric and re.search(r"inspect(ed|ion)", rubric),
     "missing timestamped playback review evidence")
need(re.search(r"video playback.{0,200}(fail|missing evidence)", rubric),
     "missing fail-closed rule for required video playback")
need(re.search(r"malformed.{0,130}(stop|fail|do not retry)", rubric)
     and re.search(r"retry.{0,180}(transient|lock)", rubric)
     and re.search(r"\b(cap|bound|deadline|limit|at most)\b.{0,80}\b[1-9][0-9]* seconds?\b", rubric),
     "missing bounded transient-lock-only retry policy")
PY
# AUTOMETTA-CONTRACT-END
printf '%s\n' 'PASS: 286 verifier browser evidence'
