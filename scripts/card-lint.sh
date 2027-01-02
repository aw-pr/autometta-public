#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
strict=false
json=false

if [[ "${1:-}" == "--strict" ]]; then
  strict=true
  shift
fi
if [[ "${1:-}" == "--json" ]]; then
  json=true
  shift
fi

if [[ $# -eq 0 ]]; then
  printf 'usage: %s [--strict] <card>...\n' "${0##*/}" >&2
  exit 2
fi

for card in "$@"; do
  [[ ! -f "$card" ]] || python3 -B "$script_dir/lib/prep-meter.py" observe "$(dirname -- "$card")" "$card" --by card-lint >/dev/null 2>&1 || true
done

source "$script_dir/resolve-root.sh"
python3 -I -B - "$strict" "$json" "$script_dir/check-contract-test-gate.sh" "$script_dir/lib/reassessment.py" \
    "$(autometta_controller_home)" "$@" <<'PY'
import json
import os
from pathlib import Path
import re
import shlex
import subprocess
import sys


strict = sys.argv[1] == "true"
json_output = sys.argv[2] == "true"
gate = sys.argv[3]
controller_home = Path(sys.argv[5])
card_arguments = sys.argv[6:]
started_from = os.path.realpath(os.getcwd())
stage_id_pattern = r"[0-9]{2,}[a-z]*-[a-z0-9-]+"
depends_pattern = re.compile(r"- \*\*Depends on:\*\* (.+)")
check_row_pattern = re.compile(rf"- (red|green)(?:/(red|green) after ({stage_id_pattern}))?: (.+)")

for argument in card_arguments:
    if not os.path.isfile(argument):
        print(f"card-lint: no such card: {argument}", file=sys.stderr)
        sys.exit(2)

sys.path.insert(0, str(Path(sys.argv[4]).parent))
import reassessment
from chat_evidence import parse_field


def repository_root(card_path):
    directory = os.path.dirname(os.path.realpath(card_path))
    result = subprocess.run(
        ["git", "-C", directory, "rev-parse", "--show-toplevel"],
        capture_output=True,
        text=True,
    )
    if result.returncode == 0:
        return os.path.realpath(result.stdout.strip())
    return started_from


def sections_from(lines):
    sections = {}
    metadata_rows = []
    current = None
    fence = ""
    comment = False
    for line in lines:
        if not fence and not comment and line.startswith("# "):
            current = None
        elif not fence and not comment and line.startswith("## "):
            current = line[3:].strip()
            sections.setdefault(current, []).append([])
        elif current is not None:
            sections[current][-1].append(line)
            if current == "Metadata" and not fence and not comment:
                metadata_rows.append(line)
        if fence:
            if closing_fence(line, fence):
                fence = ""
        elif not comment and (marker := opening_fence(line)):
            fence = marker[1]
        else:
            _, comment = strip_line_comments(line, comment)
    return sections, metadata_rows


def section_with_prefix(sections, prefix):
    for heading, bodies in sections.items():
        if heading.startswith(prefix):
            return [line for body in bodies for line in body]
    return None


def declared_checks(sections, dependencies):
    bodies = sections.get("Checks", [])
    if len(bodies) > 1:
        return [], "combine duplicate Checks sections"
    checks = []
    for line in bodies[0] if bodies else []:
        if not line.strip():
            continue
        row = check_row_pattern.fullmatch(line)
        if not row or not row[4].strip() or re.fullmatch(r"`+.*`+", row[4].strip()):
            return [], (
                "expected '- red: COMMAND', '- green: COMMAND' or "
                f"'- red/green after STAGE-ID: COMMAND', found {line!r}"
            )
        before, after, dependency, command = row.groups()
        if dependency is None:
            checks.append((before, command))
        elif dependency not in dependencies:
            return [], f"qualified check names {dependency}, which is missing from Depends on"
        else:
            checks.append((before, command, (after, dependency)))
    return checks, None


def declared_seat_gaps(metadata_rows, check_count, findings):
    gaps = {}
    check_numbers = {str(number): number for number in range(1, check_count + 1)}
    label = "- **Seat gap:**"
    for line in metadata_rows:
        if not line.startswith(label):
            continue
        row = re.fullmatch(r"\s*check\s+([0-9]+)\s*:(.*)", line[len(label):])
        if row is None or not (cause := row[2].strip()):
            findings.append(("seat-gap", f"expected '- **Seat gap:** check N: CAUSE', found {line!r}"))
            continue
        number = check_numbers.get(row[1].lstrip("0"))
        if number is None:
            findings.append(("seat-gap", f"check {row[1]} does not name an existing Checks row"))
        elif number in gaps:
            findings.append(("seat-gap", f"check {number} has more than one Seat gap declaration"))
        else:
            gaps[number] = cause
    return [dict(check=number, cause=cause) for number, cause in gaps.items()]


def lint_chat_evidence(card, criteria, findings):
    specs, reason = parse_field(card)
    if reason:
        findings.append(("chat-evidence", reason))
        return
    known = {number for number, _ in criteria}
    for number in dict.fromkeys(n for spec in specs for n in spec["criteria"]):
        if str(number) not in known:
            findings.append(("chat-evidence", f"criterion {number} does not appear in Acceptance criteria"))


def declared_host_access(lines, metadata_rows, findings):
    label = "- **Requires host access:**"
    accepted = label + " verifier"
    declarations = [line for line in lines if line.startswith(label)]
    if not declarations:
        return False
    reason_label = "- **Host access reason:**"
    has_reason = any(line.startswith(reason_label) and line[len(reason_label):].strip()
                     for line in metadata_rows)
    if declarations == [accepted] and accepted in metadata_rows and has_reason:
        return True
    findings.append(("host-access", f"declare exactly one '{accepted}' line in Metadata with a nonblank Host access reason"))
    return False


def outside_fences(lines):
    result = []
    fenced = False
    for line in lines:
        if line.startswith("```"):
            fenced = not fenced
            continue
        if not fenced:
            result.append(line)
    return result


def inline_code_spans(text, *, skip_unmatched=False):
    spans = []
    position = 0
    while position < len(text):
        opener = re.search(r"`+", text[position:])
        if opener is None:
            break
        start = position + opener.start()
        delimiter = opener.group(0)
        cursor = position + opener.end()
        while cursor < len(text):
            closer = re.search(r"`+", text[cursor:])
            if closer is None:
                cursor = len(text)
                break
            close_start = cursor + closer.start()
            close_end = cursor + closer.end()
            if len(closer.group(0)) == len(delimiter):
                spans.append((start, close_end, delimiter, text[start + len(delimiter):close_start]))
                position = close_end
                break
            cursor = close_end
        if cursor >= len(text) and (not spans or spans[-1][0] != start):
            if not skip_unmatched:
                break
            position = start + len(delimiter)
    return spans


def opening_fence(line):
    marker = re.match(r"[ \t]*(`{3,}|~{3,})", line)
    if marker and marker[1].startswith("`"):
        spans = inline_code_spans(line)
        if spans and spans[0][0] == marker.start(1):
            return None
    return marker


def closing_fence(line, fence):
    return re.fullmatch(rf"{fence[0]}{{{len(fence)},}}", line.strip()) is not None


def comment_opener(line):
    opening = line.find("<!--")
    if opening < 0:
        return opening
    for start, end, _, _ in inline_code_spans(line, skip_unmatched=True):
        if opening < start:
            break
        if opening < end:
            opening = line.find("<!--", end)
            if opening < 0:
                break
    return opening


def strip_line_comments(line, comment):
    visible = []
    while line:
        if comment:
            _, closing, line = line.partition("-->")
            comment = not closing
        else:
            opening = comment_opener(line)
            if opening < 0:
                visible.append(line)
                break
            visible.append(line[:opening])
            line = line[opening + len("<!--"):]
            comment = True
    return "".join(visible), comment


def fenced_content(lines):
    # A comment can hide content inside the fence only if it closes there.
    text = re.sub(r"<!--.*?-->", lambda match: "\n" * match[0].count("\n"),
                  "\n".join(lines), flags=re.DOTALL)
    for line in text.splitlines():
        yield True, line


def section_content(lines):
    fence = ""
    fenced = []
    comment = False
    for line in lines:
        if fence:
            if closing_fence(line, fence):
                yield from fenced_content(fenced)
                fence = ""
                fenced = []
            else:
                fenced.append(line)
        elif not comment and (marker := opening_fence(line)):
            fence = marker[1]
            yield True, ""
        else:
            visible, comment = strip_line_comments(line, comment)
            yield False, visible
    yield from fenced_content(fenced)


def criterion_items(lines):
    in_criteria = False
    fence = ""
    comment = False
    number = None
    body = []
    for line in lines:
        if fence:
            if closing_fence(line, fence):
                fence = ""
            continue
        if not comment and (marker := opening_fence(line)):
            fence = marker[1]
            continue
        line, comment = strip_line_comments(line, comment)
        if line.startswith(("# ", "## ")):
            if number is not None:
                yield number, "\n".join(body)
                number = None
                body = []
            in_criteria = line.startswith("## Acceptance criteria")
        elif in_criteria:
            item = re.match(r"^([0-9]+)\. (.*)", line)
            if item:
                if number is not None:
                    yield number, "\n".join(body)
                number, first_line = item.groups()
                body = [first_line]
            elif number is not None:
                body.append(line)
    if number is not None:
        yield number, "\n".join(body)


shell_operators = set(";|&<>()")
named_variable = re.compile(r"\$(?:\{[#!]?)?([A-Za-z_][A-Za-z0-9_]*)")
backtick_body = re.compile(r"((?:\\.|[^`\\])*)`", re.DOTALL)
criterion_runners = set("bash sh zsh python python3 node npm npx pnpm yarn pytest make swift cargo go uv deno bun ruby perl".split())
replay_variables = {"HOME", "PWD", "TMPDIR", "PATH"}


def shell_tokens(command, *, nested_scripts=None):
    # Keep assignment words intact, including substitutions nested inside quotes.
    # Only lexical inspection is needed; nothing is expanded here.
    position = 0
    while position < len(command):
        character = command[position]
        if character.isspace():
            position += 1
            continue
        if character == "#":
            break
        if character in shell_operators:
            yield character, set()
            position += 1
            continue
        start = position
        quote = ""
        substitutions = []
        word_parts = []
        part_start = start
        variables = set()

        while position < len(command):
            character = command[position]
            if not quote and not substitutions and (character.isspace() or character in shell_operators):
                break
            body = None
            opener = position
            if quote == "'":
                if character == quote:
                    quote = ""
            elif character == "\\":
                if nested_scripts is not None and not quote and command.startswith("$(", position + 1):
                    substitutions.append((")", quote, None))
                    position += 3
                    continue
                if (nested_scripts is not None and quote == '"' and not substitutions
                        and command[position + 1:position + 2] in {"$", "`"}):
                    # shlex leaves these backslashes in double-quoted words.
                    word_parts.append(command[part_start:position])
                    part_start = position + 1
                position += 2
                continue
            elif command.startswith("$(", position):
                substitutions.append((")", quote, position))
                quote = ""
                position += 2
                continue
            elif character == "$" and (variable := named_variable.match(command, position)):
                variables.add(variable[1])
            elif not quote and substitutions and character == substitutions[-1][0]:
                closer, quote, opener = substitutions.pop()
                if nested_scripts is not None and closer == ")" and opener is not None and not substitutions:
                    body = command[opener + 2:position]
            elif character == "`":
                match = backtick_body.match(command, position + 1) if nested_scripts is not None else None
                if match is None:
                    substitutions.append(("`", quote, position))
                    quote = ""
                else:
                    if not substitutions:
                        body = re.sub(r"\\([\\$`])", r"\1", match[1])
                    position = match.end() - 1
            elif not quote and substitutions and character == "(":
                substitutions.append((")", quote, None))
            elif character == quote:
                quote = ""
            elif not quote and character in "'\"":
                quote = character
            position += 1
            if body is not None:
                # The parent word receives the output, so only inspect the source separately.
                nested_scripts.append(body)
                word_parts.extend((command[part_start:opener], "SUBSTITUTION"))
                part_start = position
        word_parts.append(command[part_start:position])
        yield "".join(word_parts), variables


def replace_placeholder(match):
    words = match[1].split()
    space_before_close = bool(match[2])
    if len(words) == 1 and not space_before_close:
        return "PLACEHOLDER"

    first = words[0]
    after = match.string[match.end():]
    if (re.search(r"[;|&()]", match[1]) or any(word.startswith("-") for word in words)
            or first.startswith(("$", "'", '"')) or "/" in first
            or re.search(r"\.[A-Za-z0-9][A-Za-z0-9._-]*$", first)
            or (not space_before_close and re.fullmatch(r"[0-9]+", words[-1]))
            or (space_before_close and after and not after[0].isspace()
                and not re.match(r"\.\.(?!/)", after))):
        return match[0]
    return "PLACEHOLDER"


def shell_command_groups(tokens):
    words = []
    for word, _ in tokens:
        if word in shell_operators:
            if words:
                yield words
                words = []
            continue
        try:
            parts = shlex.split(word)
        except ValueError:
            parts = []
        words.append(parts[0] if len(parts) == 1 else word)
    if words:
        yield words


shell_placeholder = re.compile(r"<([^<>\s]+(?:[ \t]+[^<>\s]+)*)([ \t]*)>")


def shell_commands(command):
    yield from shell_command_groups(shell_tokens(shell_placeholder.sub(replace_placeholder, command)))


def command_without_assignments(words):
    for index, word in enumerate(words):
        if not re.match(r"[A-Za-z_][A-Za-z0-9_]*=", word):
            return words[index:]
    return []


shells = {"sh", "bash", "zsh", "dash", "ksh"}
shell_wrappers = {"xargs", "env", "nice", "nohup", "time", "timeout", "command", "exec", "sudo"}
wrapper_duration = re.compile(r"(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)[smhd]")


def shell_scripts(words):
    invocations = [command_without_assignments(words)]
    while invocations:
        args = iter(invocations.pop())
        wrapped = False
        for word in args:
            if wrapped and (word.startswith("-") or re.match(r"[A-Za-z_][A-Za-z0-9_]*=", word)
                            or not re.search(r"[A-Za-z]", word) or wrapper_duration.fullmatch(word)):
                continue
            name = os.path.basename(word)
            if name in shell_wrappers:
                wrapped = True
                continue
            break
        else:
            continue

        if name == "find":
            for word in args:
                if word in {"-exec", "-execdir"}:
                    invocation = []
                    for word in args:
                        if word == ";" or (word == "+" and invocation[-1:] == ["{}"]):
                            break
                        invocation.append(word)
                    invocations.append(command_without_assignments(invocation))
        elif name in shells:
            for option in args:
                if re.fullmatch(r"[-+][A-Za-z]+", option):
                    for flag in option[1:]:
                        if flag in "oO":
                            next(args, None)
                    if option.startswith("-") and option.endswith("c"):
                        script = next(args, None)
                        if script is not None:
                            yield script
                        break
                elif option in {"--", "-", "+"} or not option.startswith(("-", "+")):
                    break


def nested_shell_commands(command):
    pending = [command]
    while pending:
        script = shell_placeholder.sub(replace_placeholder, pending.pop())
        substitutions = []
        for words in shell_command_groups(shell_tokens(script, nested_scripts=substitutions)):
            yield words
            pending.extend(shell_scripts(words))
        pending.extend(substitutions)


def code_commands(text):
    for _, _, _, content in inline_code_spans(text, skip_unmatched=True):
        yield re.sub(r"\s*\n\s*", " ", content).strip()


scope_guidance = "use git diff --name-only HEAD with git status --short --untracked-files=all to check scope"


def criterion_scope_findings(criteria, operator):
    for number, body in criteria:
        if number in operator:
            continue
        commits_only = False
        working_tree = False
        for command in code_commands(body):
            for words in nested_shell_commands(command):
                words = command_without_assignments(words)
                if words[:2] == ["git", "status"]:
                    working_tree = True
                if words[:2] != ["git", "diff"]:
                    continue
                args = words[2:words.index("--")] if "--" in words else words[2:]
                options = {word for word in args if word.startswith("-")}
                revisions = [word for word in args if not word.startswith("-")]
                if options & {"--name-only", "--name-status"} and (
                    revisions[1:2] == ["HEAD"]
                    or any(re.search(r"\.\.\.?(?:HEAD)?$", revision) for revision in revisions)
                ):
                    commits_only = True
                if (len(revisions) <= 1 and not any(".." in revision for revision in revisions)
                        and not options & {"--cached", "--staged"}):
                    working_tree = True
        if commits_only and not working_tree:
            yield "scope-base", f"criterion {number} lists committed changes only. Instead, {scope_guidance}"


def instruction_paragraphs(lines):
    paragraph = []
    for fenced, line in section_content(lines):
        line = "" if fenced else line.strip()
        bullet = re.match(r"(?:[-+*]|\d+[.)])\s+", line)
        heading = re.match(r"#{1,6}(?: |$)", line)
        if paragraph and (not line or bullet or heading):
            yield " ".join(paragraph)
            paragraph = []
        if heading:
            yield line
        elif line:
            paragraph.append(line[bullet.end():] if bullet else line)
    if paragraph:
        yield " ".join(paragraph)


commit_objects = r"the|your|all|both|every|each|it|them|what|only|this|these|those|any|everything"
commit_openers = commit_objects + r"|code|changes|work|files|before|after|on|when|once|with|as|and|then|to|atomically"
commit_actor = r"\b(?:orchestrator|operator|parent|tick|harness|verifier|fixer|referee|lead)s?\b"
commit_actor_or_span = rf"(?:{commit_actor}|\x00a)"
commit_exception = re.compile(r"\b(?:no|not|never|cannot|without|nor|neither|\w+n['’]t)\b|" + commit_actor_or_span)
commit_delegation = re.compile(r"\b(?:by|through)\s+the\s+" + commit_actor_or_span)
commit_instruction = re.compile(
    rf"^(?:(?:then|please)\s+)?commit(?:$|\s+(?:(?:{commit_openers})\b|\x00[agc]))"
    rf"|(?:,\s*|\b(?:and|or|then)\s+)commit\s+(?:{commit_objects})\b"
    r"|\bworkers?\s+(?:must|should|may|can|will|to)\s+(?:(?:then|also)\s+)?commit\b"
    r"|^the\s+worker\s+commits\b"
    rf"|^(?:(?:then|please)\s+)?run\s+(?:\x00g|git\s+commit(?=$|,|\s+(?:-|(?:{commit_openers})\b)))"
)


def instructs_commit(paragraph):
    # Only a whole actor span can excuse a commit instruction.
    text = paragraph.lower()
    for start, end, _, code in reversed(inline_code_spans(text)):
        if re.fullmatch(commit_actor, code):
            kind = "a"
        elif re.fullmatch(r"[0-9a-f]{7,40}", code.strip()):
            kind = "h"
        elif re.match(r"git\s+commit(?:\s|$)", code.strip()):
            kind = "g"
        else:
            kind = "c"
        text = text[:start] + "\x00" + kind + text[end:]
    text = text.replace("**", "").replace("__", "")
    for sentence in re.split(r"[.!?;:](?:\s+|$)", text):
        for match in commit_instruction.finditer(sentence):
            if not commit_exception.search(sentence[:match.start()]) and not commit_delegation.search(sentence, match.end()):
                return True
    return False


def worker_commit_section(sections):
    for heading, bodies in sections.items():
        name = heading.lower()
        if name in {"constraints", "dispatch envelope", "family-specific notes"} or name.startswith("re-brief"):
            if any(instructs_commit(p) for body in bodies for p in instruction_paragraphs(body)):
                return heading
    return None


amendment_subject = re.compile(
    r"\bamended\s+(?:frozen\s+)?(?:(?:contracts?|tests?|smokes?|cases?|assertions?|oracles?|\d+[a-z]*)\b|\x00)"
    r"|\bunit\s+(?:suite|test\s+suite|tests)\b",
    re.IGNORECASE,
)
amendment_admission = re.compile(
    r"\b(?:not|never)\s+(?:yet\s+)?(?:been\s+)?run\b"
    r"(?:\s*$|\s+(?:yet|because|for|before|together)\b"
    r"|\s+(?:on|against)\s+(?:(?:a|the)\s+)?(?:merged\s+)?stand-ins?\b)",
    re.IGNORECASE,
)
amendment_clause_break = re.compile(
    r"[;:]|,(?!\s*(?:\d|\x00))|\b(?:but|while|though|although|whereas)\b"
    r"|\band\s+(?=(?:the|its|no|every|all|other)\b)|$",
    re.IGNORECASE,
)


def unrun_amendments(sections):
    prefixes = ("contract test", "review evidence", "amended frozen contracts")
    for heading, bodies in sections.items():
        if not heading.lower().startswith(prefixes):
            continue
        for body in bodies:
            for paragraph in instruction_paragraphs(body):
                text = paragraph
                # Keep offsets so a finding can quote the original clause.
                for start, end, _, _ in reversed(inline_code_spans(text, skip_unmatched=True)):
                    text = text[:start] + "\x00" * (end - start) + text[end:]
                text = re.sub(r'"(?:\\.|[^"\\])*"|“[^”]*”', lambda match: "\x01" * len(match[0]), text)
                text = text.replace("**", "  ").replace("__", "  ")
                sentence_start = 0
                for sentence in re.split(r"[.!?](?=\s|$)", text):
                    if not re.search(r"\bcoverage\s+exception\b", sentence, re.IGNORECASE):
                        clause_start = 0
                        for boundary in amendment_clause_break.finditer(sentence):
                            clause = sentence[clause_start:boundary.start()]
                            if amendment_subject.search(clause) and amendment_admission.search(clause):
                                yield paragraph[sentence_start + clause_start:sentence_start + boundary.start()].strip()
                            clause_start = boundary.end()
                    sentence_start += len(sentence) + 1


def index_step(deliverables):
    content = list(section_content(deliverables))
    prose = "\n".join(line for fenced, line in content if not fenced)
    commands = [(command, False) for command in code_commands(prose)]
    commands.extend((line.strip(), True) for fenced, line in content if fenced)
    for command, fenced in commands:
        groups = list(nested_shell_commands(command))
        for words in groups:
            for index in range(len(words) - 1):
                if words[index] != "git" or words[index + 1] not in {"rm", "mv", "update-index"}:
                    continue
                if (not fenced and len(groups) == 1 and index == 0
                        and ("--" not in words or words[-1] == "--")
                        and all(word.startswith("-") for word in words[2:])):
                    continue
                return command
    return None


def node_tool_command(checks, criteria):
    check_content = section_content([command for _, command, *_ in checks])
    commands = [(line.strip(), False) for fenced, line in check_content if not fenced]
    commands.extend((command, True) for _, body in criteria for command in code_commands(body))
    for command, criterion in commands:
        for words in shell_commands(command):
            words = command_without_assignments(words)
            if words and os.path.basename(words[0]) in {"npx", "vitest", "vite", "tsc"}:
                if not criterion or len(words) > 1:
                    return command
    return None


def is_criterion_command(tokens, root):
    words = iter(tokens)
    for word, _ in words:
        if not re.match(r"[A-Za-z_][A-Za-z0-9_]*=", word):
            break
    else:
        return False
    try:
        first, = shlex.split(word)
    except ValueError:
        return False
    has_following_word = any(word not in shell_operators for word, _ in words)
    if first in criterion_runners:
        return has_following_word
    if "/" not in first or first.startswith(("/", "~")):
        return False
    if not has_following_word and not first.startswith("./"):
        return False
    try:
        path = os.path.realpath(os.path.join(root, first))
        return inside(root, path) and os.path.isfile(path) and os.access(path, os.X_OK)
    except (OSError, ValueError):
        return False


def criterion_commands(lines, checks, root, card_path):
    seen = {command.strip() for _, command, *_ in checks}
    operator = set(reassessment.operator_criteria(Path(card_path)))
    counts = {}
    for number, body in criterion_items(lines):
        if number in operator:
            continue
        for _, _, _, content in inline_code_spans(body, skip_unmatched=True):
            command = re.sub(r"\s*\n\s*", " ", content).strip()
            if command in seen:
                continue
            tokens = list(shell_tokens(command))
            if not is_criterion_command(tokens, root):
                continue
            seen.add(command)
            counts[number] = counts.get(number, 0) + 1
            placeholder = re.search(r"<[^<>\s]+>|\u2026|(?<!/)\.\.\.", command)
            literal = not placeholder and all(variables <= replay_variables for _, variables in tokens)
            yield dict(check=f"criterion-{number}-command-{counts[number]}", command=command,
                       literal=literal)


def requires_fields(lines):
    enabled = []
    for field in ("Requires GUI", "Requires network", "Requires agent home"):
        label = f"- **{field}:** "
        value = next((line[len(label):] for line in lines if line.startswith(label)), "")
        if value in ("true", "True", "TRUE", "yes", "1"):
            enabled.append(field)
    return enabled


def without_inline_code(text):
    result = []
    position = 0
    for start, end, _delimiter, _content in inline_code_spans(text):
        result.append(text[position:start])
        position = end
    result.append(text[position:])
    return "".join(result)


def metadata_value(lines, name):
    pattern = re.compile(rf"^- \*\*{re.escape(name)}:\*\*\s*(.*)$")
    for index, line in enumerate(lines):
        match = pattern.match(line)
        if match is None:
            continue
        value = match.group(1).strip()
        for continuation in lines[index + 1:]:
            if not continuation[:1].isspace():
                break
            value = f"{value} {continuation.strip()}".strip()
        return value
    return None


def spend_basis_has_source(basis, card_path):
    if re.search(r"\bno comparable card\b", basis, re.IGNORECASE):
        return True

    # The estimate itself cannot serve as the measured figure.
    figure = r"\d+(?:,\d{3})*(?:\.\d+)?"
    reasoning = re.sub(rf"^\s*{figure}\s*[kKmM]?", "", basis, count=1)
    if not re.search(rf"(?<![\w.]){figure}(?:\s*[kKmM]\b|\s+tokens?\b)", reasoning, re.IGNORECASE):
        return False

    number = r"[0-9]{2,}[a-z]*"
    number_reference = rf"{number}(?![\w-]|\.\d)"
    separator = r"(?:\s*,\s*(?:and\s+)?|\s+and\s+)"
    numbers = set()
    for match in re.finditer(rf"\bcards?\s+({number_reference}(?:{separator}{number_reference})*)", basis):
        numbers.update(re.findall(number, match[1]))
    stages = set(re.findall(rf"(?<![\w-]){stage_id_pattern}(?![\w-])", basis))

    current = Path(card_path)
    for sibling in current.parent.glob("*.md"):
        stage = sibling.stem
        if sibling == current or not sibling.is_file() or not re.fullmatch(stage_id_pattern, stage):
            continue
        if stage in stages or stage.split("-", 1)[0] in numbers:
            return True
    return False


def path_token(value):
    value = re.sub(r":\d+(?:-\d+)?$", "", value)
    if "/" not in value or value.startswith(("/", "~")):
        return None
    if any(character in value for character in (" ", "*", "<", ">", "$", "(")):
        return None
    if not (value.endswith("/") or re.search(r"\.[A-Za-z0-9][A-Za-z0-9._-]*$", value)):
        return None
    return value


def path_tokens(lines):
    text = "\n".join(line for fenced, line in section_content(lines) if not fenced)
    bare_text = []
    position = 0
    for start, end, delimiter, value in inline_code_spans(text):
        # Preserve the code-span boundary without exposing words inside the span.
        bare_text.extend((text[position:start], "`"))
        position = end
        if len(delimiter) != 1:
            continue
        token = path_token(value)
        if token is not None:
            yield token
    bare_text.append(text[position:])
    items = []
    continuation = None
    for line in "".join(bare_text).splitlines():
        item = re.match(r"^\s*(?:[-+*]|\d+[.)])(?:\s+(.*)|$)", line)
        if item:
            continuation = [item[1] or ""]
            items.append(continuation)
        elif not line.strip() or not line[0].isspace():
            continuation = None
        elif continuation is not None:
            continuation.append(line.strip())
    for item_lines in items:
        found_path = False
        for word in re.split(r"[\s,]+", " ".join(item_lines).partition("`")[0].lstrip()):
            if found_path and word in ("and", "or"):
                continue
            value = word.rstrip(".,:;!?)]}")
            if re.match(r"[A-Za-z][A-Za-z0-9+.-]*://", value) or value.startswith("www."):
                break
            token = path_token(value)
            if token is None:
                break
            found_path = True
            yield token


def admission_finding(lines, argument):
    # Match add-stage.sh's first refusal using the whole card, including fences and comments.
    gate_line = next((line for line in lines if line.startswith("- **Gate")), None)
    if gate_line is not None and not re.fullmatch(
        rf"- \*\*Gate:\*\* (?:queue-empty|stage-completed: {stage_id_pattern})(?:\.(?:\s.*)?)?",
        gate_line,
    ):
        return f"refusing unparseable Gate line: {gate_line}"

    claims_line = next((line for line in lines if line.startswith("- **Path claims")), None)
    if claims_line is not None:
        match = re.fullmatch(r"- \*\*Path claims:\*\* (.+)", claims_line)
        if match is None:
            return f"refusing unparseable Path claims line: {claims_line}"
        for entry in match[1].split(","):
            claim = entry.strip().rstrip("/")
            if (
                not re.fullmatch(r"[A-Za-z0-9._/-]+", claim)
                or claim.startswith("/")
                or "//" in claim
                or any(segment in (".", "..") for segment in claim.split("/"))
            ):
                return f"refusing unparseable Path claims line: {claims_line}"

    depends_lines = [line for line in lines if line.startswith("- **Depends on:")]
    if len(depends_lines) > 1:
        return f"refusing duplicate Depends on metadata lines in {argument}"
    if depends_lines:
        depends_line = depends_lines[0]
        match = depends_pattern.fullmatch(depends_line)
        if match is None:
            return f"refusing unparseable Depends on line: {depends_line}"
        dependencies = [entry.strip() for entry in match[1].split(",")]
        if any(not re.fullmatch(stage_id_pattern, dependency) for dependency in dependencies):
            return f"refusing unparseable Depends on line: {depends_line}"
        if len(set(dependencies)) != len(dependencies):
            return f"refusing unparseable or duplicate Depends on line: {depends_line}"

    dispatch_lines = [line for line in lines if line.startswith("- **Dispatch")]
    if len(dispatch_lines) > 1:
        return "refusing card with more than one Dispatch line"
    dispatch = dispatch_lines[0] if dispatch_lines else None
    serial = "- **Dispatch:** serial"
    pipeline = "- **Dispatch:** pipeline"
    stacked = "- **Dispatch:** stacked"
    if dispatch == stacked and not depends_lines:
        return f'refusing card with "{stacked}" and no Depends on'
    if depends_lines:
        if gate_line is not None:
            return "refusing dependency card with Gate metadata; Depends on replaces legacy gates"
        if dispatch == pipeline:
            if claims_line is None:
                return f'refusing dependency card with "{pipeline}" and no Path claims'
        elif dispatch != stacked:
            if claims_line is not None:
                return "refusing dependency card with Path claims and no explicit pipeline or stacked dispatch"
            if dispatch != serial:
                return "refusing dependency card without explicit serial, pipeline or stacked dispatch"
    elif claims_line is None and dispatch != serial:
        return f'refusing card without a dispatch declaration: add "- **Path claims:** path/to/file" or "{serial}"'
    return None


def family(identity):
    if identity is None:
        return None
    lowered = identity.lower()
    if "claude" in lowered:
        return "claude"
    if "codex" in lowered or "gpt" in lowered:
        return "codex"
    if "gemini" in lowered:
        return "gemini"
    return None


def contract_test_finding(test_file, declared, root, card_relative, authored):
    if test_file is None:
        return None
    test_path = os.path.join(root, test_file)
    if not os.path.isfile(test_path):
        return f"add the named contract test '{test_file}' or change Test file to its existing path"

    if (re.fullmatch(r"\d{4}-\d{2}-\d{2}", authored) and authored >= "2026-12-24"
            and re.fullmatch(r"scripts/[^/]+-smoke\.sh", test_file)):
        indexed = subprocess.run(
            ["git", "--literal-pathspecs", "-C", root, "ls-files", "--stage", "-z", "--", test_file],
            capture_output=True, text=True,
        )
        if not os.access(test_path, os.X_OK) or any(
            entry.startswith("100644 ") for entry in indexed.stdout.split("\0")
        ):
            return f"run chmod +x {shlex.quote(test_file)} and commit the mode with the card"

    with open(test_path, encoding="utf-8") as handle:
        test_text = handle.read()
    if "AUTOMETTA-CONTRACT-NONE" in test_text:
        return f"remove AUTOMETTA-CONTRACT-NONE from '{test_file}' or set Test file to None"

    marker = re.search(r"AUTOMETTA-CONTRACT-BEGIN(?:[^\n]*?)\bcard=([^\s]+)", test_text)
    if marker is None:
        return f"add an AUTOMETTA-CONTRACT-BEGIN marker naming card={card_relative} to '{test_file}'"
    if marker.group(1) != card_relative:
        return f"change '{test_file}' BEGIN marker to card={card_relative}"

    digest_match = re.search(r"sha256:[0-9a-f]{64}", declared or "")
    if digest_match is None:
        return f"record the digest from scripts/check-contract-test-gate.sh print {test_file}"
    result = subprocess.run([gate, "print", test_path], capture_output=True, text=True)
    if result.returncode != 0:
        return result.stderr.strip()
    recomputed = result.stdout.strip()
    if recomputed != digest_match.group(0):
        return f"replace Assertions digest with the output of scripts/check-contract-test-gate.sh print {test_file}"
    return None


def inside(root, path):
    return os.path.commonpath([root, path]) == root


def claimed_owner_findings(claims_value, root, test_file):
    # Whole-value pairing for frozen smokes the card claims; the card's own
    # named oracle keeps contract_test_finding's rules.
    findings = []
    claims = [claim.strip(" \t") for claim in (claims_value or "").split(",")]
    for claim in dict.fromkeys(claim for claim in claims if claim):
        if not os.path.basename(claim).endswith("-smoke.sh"):
            continue
        if test_file is not None and os.path.normpath(claim) == os.path.normpath(test_file):
            continue
        smoke_path = os.path.join(root, claim)
        if not os.path.lexists(smoke_path):
            continue
        smoke_real = os.path.realpath(smoke_path)
        if not inside(root, smoke_real):
            findings.append(("owner-digest", f"claimed smoke '{claim}' resolves outside the repository; claim a file inside it"))
            continue
        if not os.path.isfile(smoke_real):
            continue
        try:
            with open(smoke_real, "rb") as handle:
                begin_lines = [line for line in handle if b"AUTOMETTA-CONTRACT-BEGIN" in line]
        except OSError:
            findings.append(("owner-digest", f"claimed smoke '{claim}' cannot be read"))
            continue
        if not begin_lines:
            continue

        owners = [owner for line in begin_lines
                  for owner in re.findall(r"\bcard=(\S+)", line.decode("utf-8", "replace"))]
        if len(owners) != 1:
            named = ", ".join(owners) or "none"
            findings.append((
                "owner-digest",
                f"claimed smoke '{claim}' needs one BEGIN marker naming one card=<path>; it names {named}",
            ))
            continue
        owner = owners[0]
        pair = f"claimed smoke '{claim}' and its owner '{owner}'"
        owner_real = os.path.realpath(os.path.join(root, owner))
        if not inside(root, owner_real):
            findings.append(("owner-digest", f"{pair}: the owner resolves outside the repository"))
            continue
        if not os.path.isfile(owner_real):
            findings.append(("owner-digest", f"{pair}: the owner card does not exist"))
            continue

        declaration = subprocess.run([gate, "--read-declaration", owner_real],
                                     stdin=subprocess.DEVNULL, capture_output=True, text=True)
        if declaration.returncode != 0:
            reason = declaration.stderr.strip() or "unreadable Contract test declaration"
            findings.append(("owner-digest", f"{pair}: {reason}"))
            continue
        declared_test, declared = json.loads(declaration.stdout)
        if declared_test is None or os.path.normpath(declared_test) != os.path.normpath(claim):
            findings.append((
                "owner-digest",
                f"{pair}: the owner's Test file is {declared_test or 'not declared'}; name '{claim}' there",
            ))
            continue
        printed = subprocess.run([gate, "print", smoke_real],
                                 stdin=subprocess.DEVNULL, capture_output=True, text=True)
        if printed.returncode != 0:
            reason = printed.stderr.strip() or "cannot digest the frozen block"
            findings.append(("owner-digest", f"{pair}: {reason}"))
            continue
        actual = printed.stdout.strip()
        if declared != actual:
            findings.append((
                "owner-digest",
                f"{pair}: Assertions digest must be exactly {actual} alone on its line "
                f"(found {declared or 'none'}); move any note to its own line",
            ))
    return findings


def digest_pin_findings(claims_value, scope_value, checks, root, test_file):
    claims = {os.path.normpath(claim.strip())
              for value in (claims_value, scope_value)
              for claim in (value or "").split(",") if claim.strip()}
    own_test = os.path.normpath(test_file) if test_file is not None else None

    def claimed(path):
        return "." in claims or any(path == claim or path.startswith(claim + "/") for claim in claims)

    def read_regular(path):
        file = Path(root, path)
        try:
            if not inside(root, str(file)) or file.resolve() != file or not file.is_file():
                return None
            return file.read_bytes()
        except (OSError, RuntimeError):
            return None

    def frozen(path, content):
        if content is None or not path.endswith("-smoke.sh"):
            return None
        lines = content.split(b"\n")
        begins = [index for index, line in enumerate(lines) if b"AUTOMETTA-CONTRACT-BEGIN" in line]
        if len(begins) != 1:
            return None
        begin = begins[0]
        owners = re.findall(rb"\bcard=(\S+)", lines[begin])
        end = next((index for index in range(begin + 1, len(lines))
                    if b"AUTOMETTA-CONTRACT-END" in lines[index]), None)
        if len(owners) != 1 or end is None:
            return None
        printed = subprocess.run([gate, "print", os.path.join(root, path)],
                                 stdin=subprocess.DEVNULL, capture_output=True)
        if printed.returncode != 0 or not re.fullmatch(rb"sha256:[0-9a-f]{64}", printed.stdout.strip()):
            return None
        return os.path.normpath(os.fsdecode(owners[0])), b"\n".join(lines[begin + 1:end]), printed.stdout.strip()[7:]

    amended = {}
    for path in sorted(claims):
        if path != own_test and path.endswith("-smoke.sh"):
            block = frozen(path, read_regular(path))
            if block is not None and claimed(block[0]):
                amended[path] = block[2]
    if not amended:
        return []

    files = {}
    scripts = Path(root, "scripts")
    if not scripts.is_symlink():
        for directory, _, names in os.walk(scripts):
            for name in names:
                path = os.path.relpath(os.path.join(directory, name), root)
                if path != own_test and (content := read_regular(path)) is not None:
                    files[path] = content

    pins = {}
    pin_owners = {}
    pending = list(amended)
    for source in pending:
        digest = amended[source]
        for path, content in files.items():
            if path == source or digest not in content:
                continue
            pins.setdefault(path, []).append(source)
            block = frozen(path, content)
            if block is not None and digest in block[1]:
                owner, _, pin_digest = block
                pin_owners[path] = owner
                if path not in amended:
                    amended[path] = pin_digest
                    pending.append(path)

    checked = {os.path.normpath(word) for _, command, *_ in checks
               for words in shell_commands(command) for word in words}
    findings = []
    for path, sources in sorted(pins.items()):
        missing = []
        if not claimed(path):
            missing.append("claim the pin in Path claims or Scope")
        if path.endswith("-smoke.sh") and path not in checked:
            missing.append("name the pin in Checks")
        if path in pin_owners and not claimed(pin_owners[path]):
            missing.append(f"claim its owner card '{pin_owners[path]}'")
        if missing:
            findings.append(("digest-pins", f"'{path}' pins {', '.join(sorted(sources))}: {'; '.join(missing)}"))
    return findings


def read_card(argument):
    try:
        with open(argument, encoding="utf-8", newline="") as handle:
            return handle.read()
    except (OSError, UnicodeDecodeError):
        print(f"card-lint: cannot read card: {argument}", file=sys.stderr)
        sys.exit(2)


def check_row_commands(sections):
    for body in sections.get("Checks", []):
        for line in body:
            row = check_row_pattern.fullmatch(line)
            if row and row[4].strip():
                yield row[4]


def check_test_files(command):
    return {os.path.normpath(word) for words in shell_commands(command) for word in words
            if re.search(r"(?:smoke|test).*\.(?:sh|py|[cm]?[jt]s|[jt]sx)$", os.path.basename(word))}


def neighbour_cards(root, card_path, claim):
    try:
        history = subprocess.run(
            ["git", "-C", root, "--literal-pathspecs", "log", "--format=%s", "--", claim],
            capture_output=True, text=True, errors="replace",
        )
    except OSError:
        return
    if history.returncode != 0:
        return

    seen = {Path(card_path).stem}
    count = 0
    for subject in history.stdout.splitlines():
        match = re.match(rf"({stage_id_pattern}): ", subject)
        if match is None or match[1] in seen:
            continue
        stage = match[1]
        neighbour = Path(card_path).with_name(f"{stage}.md")
        if not neighbour.is_file():
            continue
        seen.add(stage)
        count += 1
        try:
            yield stage.split("-", 1)[0], neighbour.read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError):
            pass
        if count == 5:
            break


def claimed_paths(claims_value, scope_value):
    return dict.fromkeys(os.path.normpath(claim.strip())
                         for value in (claims_value, scope_value)
                         for claim in (value or "").split(",") if claim.strip())


# The tick, queue admission, budget, gate, credentials, publishing and the form of stored state.
NEVER_SMALL = (
    "scripts/tick.sh", "scripts/add-stage.sh", "scripts/budget.sh", "scripts/check-contract-test-gate.sh",
    "scripts/auth-route.sh", "op-refs.sh", "scripts/install-guards.sh", "scripts/publish-guard-strict-scan.sh",
    "schemas/", "scripts/hooks/", "scripts/git-hooks/",
)


def preparation_findings(preparation, claims):
    # An unfilled template line already earns the placeholder finding.
    if preparation is None or re.search(r"<<.*>>", preparation):
        return
    if preparation not in ("small", "standard", "full"):
        yield ("preparation", "choose small, standard or full for Preparation")
    if preparation != "small":
        return
    for claim in claims:
        if any(claim == "." or f"{claim}/".startswith(f"{path.rstrip('/')}/") or path.startswith(f"{claim}/")
               for path in NEVER_SMALL):
            yield ("preparation", f"'{claim}' is never a small change; choose standard or full for Preparation")


def neighbour_checks_notes(claims, root, card_path, card, sections, test_file):
    own_test = os.path.normpath(test_file) if test_file is not None else None
    commands = list(check_row_commands(sections))
    named_commands = {" ".join(command.split()) for command in commands}
    prose = "\n".join("" if fenced else line for fenced, line in section_content(card.splitlines()))
    blocks = re.split(r"\n(?:[ \t]*\n|(?=[ \t]*(?:[-+*]|\d+[.)]|#{1,6})(?:[ \t]+|$)))", prose)
    named_commands.update(" ".join(command.split()) for block in blocks for command in code_commands(block))
    named_tests = {test for command in commands for test in check_test_files(command)}

    def test_named(test):
        if test in named_tests:
            return True
        name = re.escape(os.path.basename(test))
        # A full stop may end a sentence, or start another filename extension.
        return re.search(rf"(?<![\w.+-]){name}(?![\w+-]|\.+[\w+-])", card) is not None

    def tree_file(path):
        resolved = os.path.realpath(os.path.join(root, path))
        return inside(root, resolved) and os.path.isfile(resolved)

    for claim in claims:
        if claim == own_test or not tree_file(claim):
            continue
        carried = {}
        carries_plain_command = False
        for number, text in neighbour_cards(root, card_path, claim):
            neighbour_sections, _ = sections_from(text.splitlines())
            missing = set()
            for command in check_row_commands(neighbour_sections):
                tests = check_test_files(command)
                if tests:
                    missing.update(test for test in tests if tree_file(test) and not test_named(test))
                else:
                    whole = " ".join(command.split())
                    if whole not in named_commands:
                        missing.add(whole)
                        carries_plain_command = True
            for test in missing:
                carried.setdefault(test, []).append(number)

        if carried:
            ordered = sorted(carried, key=lambda test: (-len(carried[test]), test))
            listed = ", ".join(f"{test} ({', '.join(carried[test])})" for test in ordered[:6])
            if len(ordered) > 6:
                listed += f" and {len(ordered) - 6} more"
            advice = " Name a plain command whole, in backticks." if carries_plain_command else ""
            yield ("neighbour-checks", f"{claim}: {listed}. Rehearse these once before queueing. Add one to Checks only if it guards something this change could break.{advice}")


notes = {}


def read_seating():
    try:
        with (controller_home / "config.yaml").open("rb") as config:
            line = next((line for line in config if line.startswith(b"seating:")), None)
    except OSError:
        return "standard"
    if line is None:
        return "standard"
    match = re.fullmatch(rb"""seating:\s*(['"]?)(standard|strong)\1(?:\s+#.*)?\s*""", line)
    return match[2].decode() if match else None


seating = read_seating()


def lint_card(argument):
    card_path = os.path.realpath(argument)
    root = repository_root(card_path)
    card_relative = os.path.relpath(card_path, root)
    card = read_card(card_path)
    lines = card.removesuffix("\n").split("\n")

    sections, metadata_rows = sections_from(lines)
    metadata = outside_fences(section_with_prefix(sections, "Metadata") or [])
    dependencies = {entry.strip() for line in metadata
                    if (match := depends_pattern.fullmatch(line)) for entry in match[1].split(",")}
    findings = []
    checks, checks_error = declared_checks(sections, dependencies)
    if checks_error:
        findings.append(("checks", checks_error))
    elif not checks:
        notes.setdefault(argument, []).append(("checks", "no checks declared"))
    elif any(re.match(r"\s*git\s+diff\s+--name-only\s+dev(?=$|\s|[;&|])", command)
             for _, command, *_ in checks):
        findings.append(("scope-base", scope_guidance))
    criteria = list(criterion_items(lines))
    lint_chat_evidence(card, criteria, findings)
    findings.extend(criterion_scope_findings(criteria, set(reassessment.operator_criteria(Path(card_path)))))
    seat_gaps = declared_seat_gaps(metadata_rows, len(checks), findings)
    host_access = declared_host_access(lines, metadata_rows, findings)
    optional_field = re.compile(r"^- \*\*(Fixer|Referee|Referee effort|Fixer effort|Amendment authority):\*\*.*<<.*>>")
    role_lines = lines.copy()
    in_metadata = False
    for index, line in enumerate(lines):
        if line.startswith("## "):
            in_metadata = line[3:].strip().startswith("Metadata")
        match = optional_field.match(line) if in_metadata else None
        if match:
            findings.append(("placeholder", f"delete the {match[1]} line or fill it in"))
            role_lines[index] = ""
    prose = "\n".join(outside_fences(role_lines))
    prose_without_code = without_inline_code(prose)

    if re.search(r"<<[^<>]+>>", prose_without_code):
        findings.append(("placeholder", "replace the remaining <<placeholder>> with the card's real value"))

    decisions = metadata_value(lines, "Open decisions")
    if decisions is None:
        findings.append(("open-decisions", "add '- **Open decisions:** none' or list and resolve the open questions"))
    elif not re.fullmatch(r"none\.?", decisions, flags=re.IGNORECASE):
        findings.append(("open-decisions", "resolve the listed questions and change Open decisions to none"))

    worker_identity = metadata_value(lines, "Worker")
    worker_family = family(worker_identity)
    fixer = metadata_value(role_lines, "Fixer")
    if fixer and family(fixer) != worker_family:
        findings.append(("pairing", "choose a Fixer in the Worker family"))
    referee = metadata_value(role_lines, "Referee")
    if referee and family(referee) == (family(fixer) if fixer else worker_family):
        findings.append(("pairing", "choose a Referee in the other family from the fixer"))
    authority = metadata_value(role_lines, "Amendment authority")
    if authority is not None and authority not in ("park", "decide-and-flag"):
        findings.append(("authority", "choose park or decide-and-flag for Amendment authority"))
    verifier_family = family(metadata_value(lines, "Verifier"))
    card_metadata = [line.rstrip() for fenced, line in section_content(section_with_prefix(sections, "Metadata") or [])
                     if not fenced]
    if (metadata_value(card_metadata, "Worktree dependencies") is None
            and "Requires GUI" not in requires_fields(card_metadata)
            and (family(metadata_value(card_metadata, "Worker")) == "codex"
                 or (family(metadata_value(card_metadata, "Verifier")) == "codex"
                     and metadata_value(card_metadata, "Requires host access") != "verifier"))):
        command = node_tool_command(checks, criteria)
        if command is not None:
            notes.setdefault(argument, []).append((
                "local-copy",
                f"'{command}' can fail with EPERM through linked node_modules in a Codex sandbox. "
                "Add '- **Worktree dependencies:** local-copy' under Metadata.",
            ))
    rationale = metadata_value(lines, "Pairing rationale") or ""
    if (
        worker_family is not None
        and worker_family == verifier_family
        and re.search(r"same(?:-| )family", rationale, flags=re.IGNORECASE) is None
    ):
        findings.append(("pairing", "add 'same-family' to Pairing rationale or choose a verifier from another family"))

    if seating is None:
        findings.append(("seating", "set seating in the controller's config.yaml to standard or strong"))
    for role in ("Worker", "Verifier", "Fixer", "Referee"):
        effort = (metadata_value(role_lines, f"{role} effort") or "").strip().lower()
        needs_approval = effort == "max" or (effort == "xhigh" and seating != "strong")
        if needs_approval and not (metadata_value(lines, "Effort approved") or "").strip():
            findings.append(("effort", f"lower {role} effort to high, or add '- **Effort approved:** <the operator's request>'"))
            break

    # Grandfather dated cards from before the Astra and Sol policy change.
    authored = metadata_value(metadata, "Authored") or ""
    if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", authored) or authored >= "2026-12-11":
        verifier = metadata_value(metadata, "Verifier") or ""
        sol_versions = re.findall(r"\bgpt-(\d+)(?:[.-](\d+))?[ -]sol\b", verifier, re.IGNORECASE)
        if any(version != ("6", "1") for version in sol_versions):
            findings.append((
                "sol-verifier",
                "Pin Sol verification to gpt-6.1-sol. Review the pin when Sol 6.3 is available.",
            ))

        for role in ("Worker", "Verifier", "Fixer", "Referee"):
            identity = metadata_value(metadata, role) or ""
            if role == "Fixer" and identity == worker_identity:
                continue
            if re.search(r"\bgpt-6(?:[.-][012])?[ -]astra\b", identity, re.IGNORECASE):
                notes.setdefault(argument, []).append((
                    "astra-version",
                    f"{role} pins {identity}. Use gpt-6.3-astra for a new Astra role "
                    "unless an older release was requested. This pin is still honoured.",
                ))

    if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", authored) or authored >= "2026-12-18":
        for role in ("Worker", "Verifier", "Fixer", "Referee"):
            identity = metadata_value(metadata, role) or ""
            if role == "Fixer" and identity == worker_identity:
                continue
            if re.search(r"<claude-fable-5(?:-1)?@local>", identity):
                notes.setdefault(argument, []).append((
                    "fable-version",
                    f"{role} pins {identity}. claude-fable-5-2 is the default for a new Fable role "
                    "unless an older release was requested. Say why in the Pairing rationale. "
                    "This pin is still honoured.",
                ))

    # Advisory only: the frontier tier lands high-complexity and UI work in
    # fewer attempts, and costs most when it is in a role that does not need it.
    for role in ("Worker", "Verifier", "Fixer"):
        identity = metadata_value(role_lines, role) or ""
        if role == "Fixer" and identity == worker_identity:
            continue
        if seating != "strong" and re.search(r"fable|astra", identity, flags=re.IGNORECASE):
            if role == "Worker":
                advice = (f"{identity} is the Worker; confirm the card is high-complexity or UI work "
                          "where the frontier tier lands in fewer attempts, and keep it if so")
            else:
                advice = (f"{identity} is the {role}; checking criteria is a reading task where a cheaper "
                          "cross-family model usually gets there sooner, unless judging this card needs the frontier tier")
            notes.setdefault(argument, []).append(("frontier-tier", advice))

    if metadata_value(lines, "Worker wall-clock") is None:
        findings.append(("budget", "add a '- **Worker wall-clock:** <duration>' line under Budget"))
    elif metadata_value(lines, "Verifier wall-clock") is None:
        findings.append(("budget", "add a '- **Verifier wall-clock:** <duration>' line under Budget"))

    required_headings = (
        "Metadata",
        "Objective",
        "Deliverables",
        "Acceptance criteria",
        "Contract test",
        "Budget",
    )
    missing_heading = next(
        (required for required in required_headings if section_with_prefix(sections, required) is None),
        None,
    )
    if missing_heading is not None:
        findings.append(("headings", f"add the missing '## {missing_heading}' section"))

    inputs = section_with_prefix(sections, "Inputs")
    if inputs is not None:
        for token in dict.fromkeys(path_tokens(inputs)):
            if not os.path.exists(os.path.join(root, token)):
                findings.append(("inputs", f"add the input '{token}' under the repository root or correct its path"))

    admission = admission_finding(lines, argument)
    if admission is not None:
        findings.append(("admission", admission))
    try:
        reassessment.spend_basis_tokens(card)
    except ValueError as exc:
        findings.append(
            ("spend-basis", f"{exc}; begin Spend basis with a token figure such as 4M or 1.5M, then the reasoning")
        )

    basis = metadata_value(lines, "Spend basis")
    if (basis is not None and re.fullmatch(r"\d{4}-\d{2}-\d{2}", authored)
            and authored >= "2026-12-24" and not spend_basis_has_source(basis, card_path)):
        notes.setdefault(argument, []).append((
            "basis-source",
            "Name a landed comparable card and its measured tokens "
            "(autometta attempts show REPO STAGE), or say that there is no comparable card.",
        ))

    claims_value = metadata_value(lines, "Path claims")
    commit_section = worker_commit_section(sections)
    if commit_section:
        findings.append(("worker-commit", f"In {commit_section}, leave the changes uncommitted because the tick commits on PASS."))
    for clause in unrun_amendments(sections):
        findings.append(("unrun-amendment", f"'{clause}': run the test on the merged stand-ins or name the operator's coverage exception in the same sentence."))
    deliverables = section_with_prefix(sections, "Deliverables") or []
    command = index_step(deliverables)
    if command is not None:
        findings.append(("index-step", f"'{command}' changes the Git index. The orchestrator runs it before queueing."))
    deliverable_paths = []
    for line in outside_fences(deliverables):
        match = re.match(r"^\s*\d+\.\s+`([^`]+)`", line)
        if match is not None:
            path = path_token(match.group(1))
            if path is not None:
                deliverable_paths.append(path)

    claims = (claims_value or "").split(",")
    tier_paths = claims if claims_value is not None else deliverable_paths
    harness_core = any(
        re.fullmatch(r"scripts/(?:tick\.sh|phat-controller\.sh|lib/reassessment\.py|spawn-[^/]*\.sh)", path.strip())
        for path in tier_paths
    )
    if harness_core and worker_identity and not re.search(
        r"\b(?:claude[ -](?:opus[ -]5[.-][56]|fable[ -]5[.-]\d+)|gpt-6(?:[.-]2[ -]sol|(?:[.-][23])?[ -]astra))\b",
        worker_identity,
        flags=re.IGNORECASE,
    ):
        notes.setdefault(argument, []).append((
            "worker-tier",
            f"{worker_identity} is the Worker on this harness-core card. "
            "See the premium pairing guidance in skills/autometta-weekly-review/SKILL.md.",
        ))

    if claims_value is not None:
        claims = [claim.strip().rstrip("/") for claim in claims if claim.strip()]
        unclaimed = None
        for deliverable in deliverable_paths:
            deliverable = deliverable.rstrip("/")
            if deliverable == card_relative or deliverable == "state" or deliverable.startswith("state/"):
                continue
            if not any(deliverable == claim or deliverable.startswith(claim + "/") for claim in claims):
                unclaimed = deliverable
                break
        if unclaimed is not None:
            findings.append(("claims", f"add '{unclaimed}' to Path claims or remove it from the numbered Deliverables"))

    absolute_line = next(
        (line for line in lines if re.search(r"(?:/Users|/home)/", line)),
        None,
    )
    if absolute_line is not None:
        findings.append(("absolute-path", "replace the absolute home-directory path with a repository-relative path"))

    test_file = None
    declaration = subprocess.run([gate, "--read-declaration", card_path], capture_output=True, text=True)
    if declaration.returncode == 0:
        test_file, declared = json.loads(declaration.stdout)
        contract_finding = contract_test_finding(test_file, declared, root, card_relative, authored)
    else:
        contract_finding = declaration.stderr.strip()
    if contract_finding is not None:
        findings.append(("contract-test", contract_finding))
    findings.extend(claimed_owner_findings(claims_value, root, test_file))
    scope_value = metadata_value(lines, "Scope")
    findings.extend(digest_pin_findings(claims_value, scope_value, checks, root, test_file))
    named_paths = claimed_paths(claims_value, scope_value)
    preparation = metadata_value(metadata, "Preparation")
    findings.extend(preparation_findings(preparation, named_paths))
    if preparation != "small":
        neighbour_notes = list(neighbour_checks_notes(named_paths, root, card_path, card, sections, test_file))
        if neighbour_notes:
            notes.setdefault(argument, []).extend(neighbour_notes)

    plan = {
        "checks": checks,
        "seat_gaps": seat_gaps,
        "worker": metadata_value(metadata, "Worker"),
        "verifier": metadata_value(metadata, "Verifier"),
        "test_file": test_file,
        "inputs": outside_fences(inputs or []),
    }
    if json_output:
        plan["criterion_commands"] = list(criterion_commands(lines, checks, root, card_path))
        plan["requires_fields"] = requires_fields(lines)
        plan["host_access"] = host_access
        if preparation in ("small", "standard", "full"):
            plan["preparation"] = preparation
    return findings, plan


any_findings = False
level = "ERROR" if strict else "WARN"
for card_argument in card_arguments:
    card_findings, plan = lint_card(card_argument)
    if json_output:
        print(json.dumps(dict(plan, findings=card_findings, notes=notes.get(card_argument, []))))
        any_findings |= bool(card_findings)
        continue
    for check, message in notes.get(card_argument, []):
        # Keep the established stdout used by consumers of model advice.
        stream = sys.stderr if check == "checks" else sys.stdout
        print(f"card-lint: NOTE {card_argument}: {check}: {message}", file=stream)
    if not card_findings:
        print(f"card-lint: OK {card_argument}")
        continue
    any_findings = True
    for check, message in card_findings:
        print(f"card-lint: {level} {card_argument}: {check}: {message}")

sys.exit(1 if strict and any_findings else 0)
PY
