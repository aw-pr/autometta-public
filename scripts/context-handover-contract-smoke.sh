#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/299-context-handover.md
python3 -I - <<'PY'
import re
from pathlib import Path

def require(text, pattern, message):
    if not re.search(pattern, text):
        raise SystemExit('FAIL: 299-context-handover: '+message)

def flat(text):
    return ' '.join(text.lower().replace('**','').replace('`','').split())

for name in ('yolo','autometta-escalations'):
    skill = Path('skills',name,'SKILL.md').read_text()
    sections = re.split(r'(?m)^#{2,} +', skill)
    section = next((s for s in sections if s.splitlines()[0].strip().lower() == 'context handover'), '')
    require(section, r'\n\s*\S', name+' missing Context handover guidance')
    body = flat(section.partition('\n')[2])
    for pattern in (r'compact|los[et]|lost|context pressure|cannot recall',
                    r'optional|consider|may |can (?:suggest|offer|hand over)',
                    r'fresh chat', r'stage boundar', r'in[ -]flight|still running',
                    r'verifier', r'verdict', r'run log', r'evidence (?:paths?|links?)|paths? to (?:the )?evidence',
                    r'attempts?', r'caps?|ceilings?', r'stop time', r'paus', r'next (?:action|step)',
                    r'(?:check|confirm|reconcile|verify|read).{0,80}live state'):
        require(body, pattern, name+' missing '+pattern)
    if name == 'yolo':
        require(body, r'multi-day|hand over a long attendance', 'missing existing handover rule reference')
        text = flat(skill)
        for rule in ('second compaction or after eight hours of attendance in this chat, whichever comes first',
                     'inherits the existing standing authority and stop time',
                     'original --lease-until stop time', 'leave a live owner in place',
                     'a stricter limit on the card still wins', 'a hold extends neither the stop time nor the wake-up lease'):
            require(text, re.escape(rule), 'lost yolo limit '+rule)
    else:
        require(body, r'\byolo\b', 'missing unattended cross-reference')
PY
# AUTOMETTA-CONTRACT-END
echo 'PASS: 299-context-handover'
