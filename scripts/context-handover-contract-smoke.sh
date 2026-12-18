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
    advice = (r'\b(?:optional(?:ly)?|consider|may (?:suggest|offer|use|start))\b',
              r'\bfresh chat\b', r'\bstage boundar(?:y|ies)\b')
    if not any(all(re.search(p, sentence) for p in advice) for sentence in re.split(r'[.!?]', body)):
        raise SystemExit('FAIL: 299-context-handover: '+name+' missing optional fresh chat at a stage boundary')
    for pattern in (r'\b(?:compaction|context pressure|lost context|losing track|cannot recall)\b',
                    r'\bin[ -]flight verifier\b', r'\bverdict\b',
                    r'\bstage\b', r'\b(?:evidence (?:paths?|links?)|paths? to (?:the )?evidence)\b',
                    r'\b(?:attempts? (?:used|spent|so far)|attempt count|used attempts)\b',
                    r'\bpauses?\b', r'\bnext (?:action|step)\b',
                    r'\b(?:recheck|check|confirm|reconcile|verify|read)\b[^.!?]{0,80}\blive state\b'):
        require(body, pattern, name+' missing '+pattern)
    if name == 'yolo':
        for term in ('run log', 'caps', 'stop time'):
            require(body, r'\b'+term+r'\b', 'missing attendance field '+term)
        require(body, r'\b(?:no|does not grant|cannot|do not|never)\b[^.!?]{0,70}\b(?:lease|wake-up|wake)\b',
                'optional advice must deny new wake authority')
        require(body, r'multi-day|hand over a long attendance', 'missing existing handover rule reference')
        text = flat(skill)
        for rule in ('second compaction or after eight hours of attendance in this chat, whichever comes first',
                     'inherits the existing standing authority and stop time',
                     'original --lease-until stop time', 'leave a live owner in place',
                     'a stricter limit on the card still wins', 'a hold extends neither the stop time nor the wake-up lease'):
            require(text, re.escape(rule), 'lost yolo limit '+rule)
    else:
        require(body, r'\brecovery log\b', 'ordinary recovery needs the Recovery log')
        require(body, r'\byolo\b[^.!?]{0,65}\bhard stops\b', 'missing yolo hard stops')
PY
# AUTOMETTA-CONTRACT-END
echo 'PASS: 299-context-handover'
