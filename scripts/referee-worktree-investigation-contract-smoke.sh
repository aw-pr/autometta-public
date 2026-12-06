#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
cd "$root"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/238-referee-worktree-investigation.md
python3 - <<'END_PY'
from pathlib import Path
import re
p = Path('docs/reviews/referee-worktree-investigation.md')
if not p.is_file():
    raise SystemExit('missing review report')
report = p.read_text()
for heading in ['Revision evidence', 'Two episodes', 'Reproduction', 'Recommendation']:
    match = re.search(r'^## ' + re.escape(heading) + r'\s*$([\s\S]*?)(?=^## |\Z)', report, re.M)
    if not match or not match[1].strip():
        raise SystemExit('missing report section: ' + heading)
for phrase in ['3dddd19', '8da9e33', '--dry-run', 'referee']:
    if phrase.lower() not in report.lower():
        raise SystemExit('missing review evidence: ' + phrase)
print('PASS review deliverable')
END_PY
# AUTOMETTA-CONTRACT-END
