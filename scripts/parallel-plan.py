"""Inspect pairing opportunities and suggest an order for a proposed batch."""

import json
import re
import sys
from dataclasses import dataclass
from graphlib import CycleError, TopologicalSorter
from itertools import combinations
from pathlib import Path


HELP = """Usage: python3 scripts/parallel-plan.py [--pair-on MODE] CARD.md [CARD.md ...]
       python3 scripts/parallel-plan.py --suggest [--pair-on MODE] CARD.md [CARD.md ...]
       python3 scripts/parallel-plan.py --help

Read UTF-8 Markdown cards with unique stage IDs as filename stems. Every
prerequisite must be in this batch, including those already landed elsewhere.
Dependencies must be acyclic. Legacy Gate fields, unknown dispatch values,
duplicate fields and unknown worker families are refused.

  --pair-on family   Compare worker families (default).
  --pair-on off      Skip only the worker family comparison.

The planner ignores environment and manifest settings. Warning: the runtime
target comparison is unsupported here and may produce different results.

Inspection gives one JSON report with a reason for each boundary in the
supplied order. The boundaries are alternatives. A tail cannot simultaneously
head another pair. The report marks runtime eligibility as unchecked.

--suggest gives one greedy order with disjoint pipeline or stacked pairs. It
keeps prerequisites ahead of their dependants and preserves input order for
cards with equal or ancestor-related claims. Explicit serial cards and cards
with no claims are barriers. Each keeps its position relative to every other
card. A cycle among these constraints is an error.

At each step, emit the earliest ready card in input order as the head. Then
emit the earliest ready eligible tail in input order, if any, directly after
it. Assume positions before the head have landed and allow the head to satisfy
the tail's last unmet prerequisite for a stacked start.
An adjacent stacked start can include a barrier card if the stacked rules
are met. Serial cards cannot pipeline. Shared-path replay can stall even when
the edits affect different hunks. The greedy order may miss other pairings.
Runtime remains unchecked, and the suggestion grants no dispatch authority.

Reason key in planner priority:
  A stacked tail is handled first:
    stack-head      The tail does not list the head as a prerequisite.
    stack-dispatch  Admission would store no dispatch value for the head.
    stacked         The tail lists the head and the head has a stored dispatch.
  For other tails:
    serial          Either card explicitly declares serial.
    graph           A card declares or is named by a dependency, and the two
                    are not pipeline siblings with identical non-empty sets.
    overlap         Claims are equal or one is an ancestor of the other.
    protected       Either claims scripts/lib or a descendant, or the tail
                    claims scripts/tick.sh.
    family          Workers share a family in family mode.
    pipeline        The cards meet the planner's pipeline rules.

The tick checks graph membership before serial. The planner gives serial
priority so the report names the binding instruction.

A stacked start requires a stored dispatch on the head. Admission stores
serial and dependency-backed pipeline or stacked declarations. A root with
claims has no stored dispatch even if it explicitly declares pipeline.

Actual pairing depends on adjacency in the live queue, a pending and available
tail, and an available pairing slot. Pipeline siblings need all prerequisites
proven landed and a common base tip shared by the head's dispatch and the
tail's worktree. Stacked needs a current snapshot from the head's passing
worker at its dispatch base, with no reassessment and the dependant already
pending next in line. At start the head must be under verification and be the
sole outstanding prerequisite. Serial, shared claims and shared family are
allowed for stacked.

Unchecked gates include active overlaps and fix-loop holds, two or more
pairing failures on either pipeline member, a prior stacked attempt or stacked
disablement for the run, provider quota, budget (including headroom for two p95
dispatches from repo history), operator and dispatch gates, network, routes and
worktree availability. Runtime prerequisites and these gates determine whether
any opportunity can be used.
"""

STAGE_ID = re.compile(r"[0-9]{2,}[a-z]*-[a-z0-9-]+")
FIELD = re.compile(r"^- \*\*(Worker|Path claims|Depends on|Dispatch|Gate)(?=[:*]|$)")
CLAIM = re.compile(r"[A-Za-z0-9._/-]+")


class ArgumentError(ValueError):
    pass


class CardError(ValueError):
    pass


class OrderError(ValueError):
    pass


@dataclass(frozen=True)
class Card:
    stage_id: str
    family: str
    claims: frozenset[str]
    dependencies: frozenset[str]
    dispatch: str | None


def parse_arguments(args):
    suggest = args[:1] == ["--suggest"]
    if suggest:
        args = args[1:]
    mode = "family"
    if args[:1] == ["--pair-on"]:
        if len(args) < 2 or args[1] not in ("family", "off"):
            raise ArgumentError("--pair-on requires family or off")
        mode = args[1]
        args = args[2:]
    if not args:
        raise ArgumentError("supply at least one CARD.md")
    for arg in args:
        if arg.startswith("-"):
            raise ArgumentError(f"unexpected option {arg!r}")
    return suggest, mode, args


def read_fields(path):
    try:
        if not path.is_file():
            raise CardError(f"{path}: expected a readable file")
        content = path.read_bytes().decode("utf-8")
    except (OSError, UnicodeError) as exc:
        raise CardError(f"{path}: could not read UTF-8 card ({exc})") from exc

    fields = {}
    for number, line in enumerate(content.replace("\r\n", "\n").split("\n"), 1):
        match = FIELD.match(line)
        if not match:
            continue
        name = match[1]
        prefix = f"- **{name}:** "
        value = line[len(prefix):]
        if not line.startswith(prefix) or not value.strip():
            raise CardError(f"{path}:{number}: malformed {name} field")
        if name == "Gate":
            raise CardError(f"{path}:{number}: legacy Gate field is unsupported")
        if name in fields:
            raise CardError(f"{path}:{number}: duplicate {name} field")
        fields[name] = value
    return fields


def worker_family(path, identity):
    if identity is None:
        raise CardError(f"{path}: missing Worker field")
    if "Codex" in identity or "GPT" in identity:
        return "codex"
    if "Claude" in identity:
        return "claude"
    raise CardError(f"{path}: unknown Worker family")


def path_claims(path, value):
    if value is None:
        return frozenset()

    claims = [claim.strip().rstrip("/") for claim in value.split(",")]
    for claim in claims:
        if not CLAIM.fullmatch(claim) or any(
            part in ("", ".", "..") for part in claim.split("/")
        ):
            raise CardError(f"{path}: invalid Path claims entry {claim!r}")
    return frozenset(claims)


def dependencies(path, value):
    if value is None:
        return frozenset()

    ids = [stage_id.strip() for stage_id in value.split(",")]
    for stage_id in ids:
        if not STAGE_ID.fullmatch(stage_id):
            raise CardError(f"{path}: invalid Depends on entry {stage_id!r}")
    if len(ids) != len(set(ids)):
        raise CardError(f"{path}: duplicate Depends on entry")
    return frozenset(ids)


def stored_dispatch(path, declared, claims, prerequisites):
    if declared not in (None, "serial", "pipeline", "stacked"):
        raise CardError(f"{path}: unknown Dispatch value {declared!r}")
    if prerequisites:
        if declared == "stacked" or (declared == "pipeline" and claims):
            return declared
        if declared == "serial" and not claims:
            return declared
        raise CardError(
            f"{path}: Depends on requires stacked, pipeline with claims, "
            "or serial without claims"
        )
    if declared == "serial":
        return declared
    if claims and declared in (None, "pipeline"):
        return None
    raise CardError(f"{path}: root requires serial or claims without stacked dispatch")


def read_card(filename):
    path = Path(filename)
    if not filename.endswith(".md") or not STAGE_ID.fullmatch(path.stem):
        raise CardError(f"{filename!r}: expected a .md filename with a valid stage ID")

    fields = read_fields(path)
    family = worker_family(path, fields.get("Worker"))
    claims = path_claims(path, fields.get("Path claims"))
    prerequisites = dependencies(path, fields.get("Depends on"))
    dispatch = stored_dispatch(path, fields.get("Dispatch"), claims, prerequisites)
    return Card(path.stem, family, claims, prerequisites, dispatch)


def graph_members(cards):
    ids = {card.stage_id for card in cards}
    if len(ids) != len(cards):
        raise CardError("duplicate stage ID in batch")

    graph = {}
    members = set()
    for card in cards:
        if card.stage_id in card.dependencies:
            raise CardError(f"{card.stage_id}: depends on itself")
        missing = card.dependencies - ids
        if missing:
            raise CardError(f"{card.stage_id}: prerequisite outside batch: {min(missing)}")
        graph[card.stage_id] = card.dependencies
        if card.dependencies:
            members.add(card.stage_id)
            members.update(card.dependencies)
    try:
        TopologicalSorter(graph).prepare()
    except CycleError as exc:
        raise CardError("dependency cycle: " + " -> ".join(exc.args[1])) from exc
    return members


def claims_overlap(left, right):
    return any(
        a == b or a.startswith(b + "/") or b.startswith(a + "/")
        for a in left
        for b in right
    )


def adjacent_reason(head, tail, members, mode):
    if tail.dispatch == "stacked":
        if head.stage_id not in tail.dependencies:
            return "stack-head"
        if head.dispatch is None:
            return "stack-dispatch"
        return "stacked"

    if "serial" in (head.dispatch, tail.dispatch):
        return "serial"
    if head.stage_id in members or tail.stage_id in members:
        if not (
            head.dispatch == tail.dispatch == "pipeline"
            and head.dependencies
            and head.dependencies == tail.dependencies
        ):
            return "graph"
    if claims_overlap(head.claims, tail.claims):
        return "overlap"
    if "scripts/tick.sh" in tail.claims or any(
        claim == "scripts/lib" or claim.startswith("scripts/lib/")
        for claim in head.claims | tail.claims
    ):
        return "protected"
    if mode == "family" and head.family == tail.family:
        return "family"
    return "pipeline"


def order_predecessors(cards):
    predecessors = {card.stage_id: set(card.dependencies) for card in cards}
    for left, right in combinations(cards, 2):
        if (
            "serial" in (left.dispatch, right.dispatch)
            or not left.claims
            or not right.claims
            or claims_overlap(left.claims, right.claims)
        ):
            predecessors[right.stage_id].add(left.stage_id)
    return predecessors


def suggest_order(cards, members, mode):
    predecessors = order_predecessors(cards)
    remaining = {card.stage_id: card for card in cards}
    emitted = set()
    order = []
    pairs = []

    while remaining:
        head_id = next(
            (
                stage_id for stage_id in remaining
                if predecessors[stage_id].issubset(emitted)
            ),
            None,
        )
        if head_id is None:
            raise OrderError("dependencies and input-order constraints form a cycle")

        head = remaining.pop(head_id)
        order.append(head_id)
        emitted.add(head_id)

        for tail_id, tail in remaining.items():
            if not predecessors[tail_id].issubset(emitted):
                continue
            reason = adjacent_reason(head, tail, members, mode)
            if reason in ("pipeline", "stacked"):
                break
        else:
            continue

        del remaining[tail_id]
        order.append(tail_id)
        emitted.add(tail_id)
        pairs.append([head_id, tail_id, reason])
    return order, pairs


def main(args):
    if args == ["--help"]:
        print(HELP, end="")
        return 0
    try:
        suggest, mode, filenames = parse_arguments(args)
        cards = [read_card(filename) for filename in filenames]
        members = graph_members(cards)
        report = {"runtime": "unchecked", "pair_on": mode}
        if suggest:
            report["order"], report["pairs"] = suggest_order(cards, members, mode)
        else:
            report["order"] = [card.stage_id for card in cards]
            report["adjacent"] = [
                [head.stage_id, tail.stage_id, adjacent_reason(head, tail, members, mode)]
                for head, tail in zip(cards, cards[1:])
            ]
    except ArgumentError as exc:
        print(f"parallel-plan: arguments: {exc}", file=sys.stderr)
        return 2
    except CardError as exc:
        print(f"parallel-plan: card: {exc}", file=sys.stderr)
        return 2
    except OrderError as exc:
        print(f"parallel-plan: order: {exc}", file=sys.stderr)
        return 2

    print(json.dumps(report))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
