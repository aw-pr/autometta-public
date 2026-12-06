#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
cd "$root"

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/244-operator-guidance.md
python3 - <<'END_PY'
from pathlib import Path
import re
checks = [
    ('docs/dispatch-contract.md', r'(?=[^\n]*(?:correct|tighten))(?=[^\n]*park)(?=[^\n]*amend)', 'referee guidance must relate the ruling kinds to park'),
    ('skills/autometta-escalations/SKILL.md', r'^## Recovery log$', 'recovery guidance lacks the literal heading example'),
    ('docs/PUBLISH-WORKFLOW.md', r'(?:no release (?:is )?(?:owed|required|due|needed)|no release (?:is )?planned|does not (?:require|need) a release)', 'release checklist lacks the ordinary-merge branch'),
]
for name, pattern, why in checks:
    content = Path(name).read_text()
    if name.endswith('dispatch-contract.md'):
        content = re.sub(r'(?<!\n)\n(?!\n)', ' ', content)
    if not re.search(pattern, content, re.M | re.I):
        raise SystemExit(why)
print('PASS operator guidance')
END_PY
# AUTOMETTA-CONTRACT-END
