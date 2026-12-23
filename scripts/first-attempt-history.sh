#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

usage() {
  printf 'usage: %s <repo_root> [--json] [--since <n>]\n' "$(basename "$0")" >&2
}

if [[ $# -lt 1 ]]; then
  usage
  exit 2
fi

repo_root="$1"
shift
json_out=false
since=''
while [[ $# -gt 0 ]]; do
  case "$1" in
    --json)
      [[ "$json_out" == false ]] || { usage; exit 2; }
      json_out=true
      shift
      ;;
    --since)
      [[ -z "$since" && $# -ge 2 && "$2" =~ ^[0-9]+$ ]] || { usage; exit 2; }
      since="$2"
      shift 2
      ;;
    *)
      usage
      exit 2
      ;;
  esac
done

if ! git -C "$repo_root" rev-parse --git-dir >/dev/null 2>&1; then
  printf 'first-attempt-history: %s is not a git repository\n' "$repo_root" >&2
  exit 1
fi

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
python3 -IB - "$repo_root" "$json_out" "$since" "$script_dir" <<'PY'
import json
import re
import subprocess
import sys
from pathlib import Path

repo, json_out, since, script_dir = sys.argv[1:]
sys.path.insert(0, str(Path(script_dir) / 'lib'))
from attempt_ledger import read

record_format = '%H%x1f%ct%x1f%s%x1f%B%x1e'
result = subprocess.run(
    ['git', '-C', repo, 'log', '--all', '--reverse', '--date-order',
     f'--format={record_format}'],
    text=True,
    stdout=subprocess.PIPE,
    stderr=subprocess.PIPE,
)
if result.returncode:
    sys.stderr.write(result.stderr)
    sys.exit(result.returncode)

stage_subject = re.compile(r'^([0-9]+[a-z]?-[a-z0-9-]+): ')
wip_subject = re.compile(r'^wip\(([0-9]+[a-z]?-[a-z0-9-]+)\): attempt ([0-9]+)')
worker_trailer = re.compile(r'^Autometta-Worker:', re.MULTILINE)
tokens_trailer = re.compile(r'^Autometta-Tokens:[ \t]*(.*)$', re.MULTILINE)
referee_subject = re.compile(r'^referee round ([0-9]+) \(')
landings = {}
wip_attempts = {}
controller_rebriefs = {}
referee_changes = {}

for record in result.stdout.split('\x1e'):
    record = record.lstrip('\n')
    if not record:
        continue
    sha, timestamp, subject, body = record.rstrip('\n').split('\x1f', 3)
    match = stage_subject.match(subject)
    if match:
        stage_id = match.group(1)
        if subject.startswith(f'{stage_id}: phat-controller re-brief'):
            controller_rebriefs.setdefault(stage_id, []).append(sha)
        elif worker_trailer.search(body) and stage_id not in landings:
            tokens = tokens_trailer.search(body)
            landings[stage_id] = {'sha': sha, 'timestamp': int(timestamp),
                                  'tokens': tokens.group(1) if tokens else None}
        referee = referee_subject.match(subject[match.end():])
        if referee:
            referee_changes.setdefault(stage_id, []).append((sha, int(referee.group(1))))
    match = wip_subject.match(subject)
    if match:
        wip_attempts.setdefault(match.group(1), set()).add(match.group(2))

def card_rebriefs(stage_id, landing_sha=None):
    for relative in (Path('stage-cards') / f'{stage_id}.md',
                     Path('docs/stages') / f'{stage_id}.md'):
        if landing_sha is not None:
            card = subprocess.run(
                ['git', '-C', repo, 'show', f'{landing_sha}:{relative}'],
                text=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
            )
            if card.returncode:
                continue
            contents = card.stdout
        else:
            path = Path(repo) / relative
            if not path.is_file():
                continue
            contents = path.read_text()
        return sum(line.startswith('## Re-brief') for line in contents.splitlines())
    return 0

def is_ancestor(sha, landing_sha):
    result = subprocess.run(
        ['git', '-C', repo, 'merge-base', '--is-ancestor', sha, landing_sha],
        stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True,
    )
    if result.returncode not in (0, 1):
        sys.stderr.write(result.stderr)
        sys.exit(result.returncode)
    return result.returncode == 0

def local_dispatches(stage_id):
    if not (Path(repo) / 'state' / 'uat' / stage_id / 'attempts.jsonl').is_file():
        return None
    events = list(read(repo, stage_id))
    return {
        'verifier_dispatches': sum(row.get('event') == 'verifier_started' for row in events),
        'referee_dispatches': sum(row.get('event') == 'referee_dispatched' for row in events),
    }

stages = []
for stage_id, landing in landings.items():
    leading_number = int(re.match(r'^[0-9]+', stage_id).group())
    if since and leading_number < int(since):
        continue
    sha = landing['sha']
    rebrief_commits = controller_rebriefs.get(stage_id, [])
    if landing['tokens'] is not None:
        evidence = 'landing'
        attempts_match = re.search(r'\b([0-9]+) attempts?\b', landing['tokens'])
        rounds_match = re.search(r'\b([0-9]+) fixer rounds?\b', landing['tokens'])
        attempts = max(0, int(attempts_match.group(1)) - 1) if attempts_match else 0
        fixer_rounds = int(rounds_match.group(1)) if rounds_match else 0
        referee_rounds = len({round_number for commit, round_number in referee_changes.get(stage_id, [])
                              if is_ancestor(commit, sha)})
        rebriefs = card_rebriefs(stage_id, sha)
        controller_rebriefs_count = sum(is_ancestor(commit, sha) for commit in rebrief_commits)
    else:
        evidence = 'wip'
        attempts = len(wip_attempts.get(stage_id, set()))
        fixer_rounds = referee_rounds = None
        rebriefs = card_rebriefs(stage_id)
        controller_rebriefs_count = len(rebrief_commits)
    clean = not any((attempts, rebriefs, controller_rebriefs_count, fixer_rounds, referee_rounds))
    stages.append({
        'stage_id': stage_id,
        'landed_commit': landing['sha'],
        'wip_attempts': attempts,
        'rebriefs': rebriefs,
        'controller_rebriefs': controller_rebriefs_count,
        'fixer_rounds': fixer_rounds,
        'referee_changes': referee_rounds,
        'evidence': evidence,
        'local': local_dispatches(stage_id),
        'first_attempt_clean': clean,
        '_timestamp': landing['timestamp'],
    })

stages.sort(key=lambda stage: stage['_timestamp'])
for stage in stages:
    del stage['_timestamp']

clean = sum(stage['first_attempt_clean'] for stage in stages)
landed = len(stages)
if json_out == 'true':
    print(json.dumps({
        'landed': landed,
        'clean': clean,
        'rate': clean / landed if landed else None,
        'stages': stages,
    }, separators=(',', ':')))
    sys.exit(0)

print('stage_id\tlanded_commit\twip_attempts\trebriefs\tcontroller_rebriefs\tfirst_attempt_clean')
for stage in stages:
    print('\t'.join((
        stage['stage_id'],
        stage['landed_commit'],
        str(stage['wip_attempts']),
        str(stage['rebriefs']),
        str(stage['controller_rebriefs']),
        'yes' if stage['first_attempt_clean'] else 'no',
    )))
rate = 'n/a' if not landed else f'{round(100 * clean / landed):.0f}%'
print(f'first-attempt clean: {clean} of {landed} landed stages ({rate})')

for evidence, label in (('landing', 'the landing commit'), ('wip', 'local wip/ refs')):
    judged = [stage for stage in stages if stage['evidence'] == evidence]
    count = sum(stage['first_attempt_clean'] for stage in judged)
    rate = f'{round(100 * count / len(judged)):.0f}%' if judged else 'n/a'
    print(f'judged from {label}: {count} of {len(judged)} clean ({rate})')

portable = [stage for stage in stages if stage['evidence'] == 'landing']
fixed = sum(stage['fixer_rounds'] > 0 for stage in portable)
refereed = sum(stage['referee_changes'] > 0 for stage in portable)
retried = sum(stage['wip_attempts'] > 0 for stage in portable)
print(f'landing commits record: {fixed} stages with a fixer round, {refereed} with a referee change, '
      f'{retried} with a further worker attempt')
local = [stage['local'] for stage in stages if stage['local'] is not None]
reverified = sum(row['verifier_dispatches'] > 1 for row in local)
refereed = sum(row['referee_dispatches'] > 0 for row in local)
print(f'this checkout only: {len(local)} stages with an attempt ledger, '
      f'{reverified} needed another verifier, {refereed} a referee')
PY
