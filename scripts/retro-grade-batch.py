#!/usr/bin/env python3
"""Submit and collect Anthropic batch retro-grades for completed stages."""

from __future__ import annotations

import argparse
from dataclasses import dataclass
from datetime import datetime, timezone
import json
from math import fsum
import os
from pathlib import Path
import re
import sys
import time
from typing import Any, Iterable

from lib.cost_estimate import price_usage


# These paths must not depend on the directory this script was started
# from -- schema and templates live in the autometta root regardless of
# which repo's state is being graded; state.yaml lives in the repo passed
# via --repo (default: the autometta root itself).
AUTOMETTA_ROOT = Path(__file__).resolve().parent.parent
STATE = AUTOMETTA_ROOT / "state" / "state.yaml"
VERIFIER_SCHEMA = AUTOMETTA_ROOT / "schemas" / "verifier.json"
VERIFIER_TEMPLATE = AUTOMETTA_ROOT / "templates" / "verifier-prompt.md"
REPORT_TEMPLATE = AUTOMETTA_ROOT / "memory" / "retro-grade-template.md"
DRY_RUN_PAYLOAD = Path("/tmp/retro-grade-batch.jsonl")
MODEL = "claude-sonnet-5-5"
MAX_TOKENS = 4096
DEFAULT_LAST = 20
DEFAULT_TIMEOUT_SECONDS = 25 * 60 * 60
USD_COLUMNS = ("equivalent_usd", "service_usd", "cache_savings_usd", "batch_savings_usd")


@dataclass(frozen=True)
class Stage:
    stage_id: str
    status: str
    verifier_artefact: str | None
    completed_at: str | None


@dataclass(frozen=True)
class StageRun:
    stage: Stage
    card_path: Path
    original_overall: str
    repo: Path


@dataclass(frozen=True)
class BatchEstimate:
    stage_id: str
    result: str
    model: str
    pricing: dict[str, Any]


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Build, submit, poll, and report an Anthropic batch retro-grade."
    )
    parser.add_argument("--last", type=int, default=DEFAULT_LAST, help="Number of completed stages to grade.")
    parser.add_argument(
        "--repo",
        default=str(AUTOMETTA_ROOT),
        help=f"Repo whose state/state.yaml to grade (default: the autometta root, {AUTOMETTA_ROOT}).",
    )
    parser.add_argument("--dry-run", action="store_true", help="Write the JSONL payload and exit.")
    parser.add_argument("--model", default=MODEL, help=f"Anthropic model for batch messages (default: {MODEL}).")
    parser.add_argument(
        "--timeout-seconds",
        type=int,
        default=int(os.environ.get("AUTOMETTA_RETRO_GRADE_TIMEOUT_SECONDS", DEFAULT_TIMEOUT_SECONDS)),
        help="Hard wall-clock cap for polling a live batch.",
    )
    return parser.parse_args()


def load_anthropic() -> Any:
    try:
        from anthropic import Anthropic
    except ImportError as exc:
        raise RuntimeError(
            "missing anthropic; install with: python3 -m pip install -r scripts/requirements-sdk.txt"
        ) from exc
    return Anthropic


def read_text(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def numbered(path: Path, text: str) -> str:
    lines = text.splitlines()
    if not lines:
        return f"### {path}\n(empty)\n"
    body = "\n".join(f"{idx}: {line}" for idx, line in enumerate(lines, start=1))
    return f"### {path}\n{body}\n"


def deliverable_paths(card_path: Path, repo: Path) -> list[Path]:
    """Repo-relative deliverable paths named in backticks under ## Deliverables.

    Cards also backtick commands and tool paths (`/opt/homebrew/bin/python3`),
    so an absolute path is never a deliverable, and a relative one is a
    deliverable only if it exists under the graded repo, not under whatever
    directory this script was started from.
    """
    paths: list[Path] = []
    in_deliverables = False
    for line in read_text(card_path).splitlines():
        if line.startswith("## "):
            in_deliverables = line.strip() == "## Deliverables"
            continue
        if not in_deliverables:
            continue
        for match in re.findall(r"`([^`]+)`", line):
            if any(token in match for token in ("<", ">", "*", "$", " ")):
                continue
            candidate = Path(match)
            if candidate.is_absolute():
                continue
            if (repo / candidate).is_file():
                paths.append(candidate)
    return sorted(set(paths))


def deliverable_text(path: Path, repo: Path) -> str:
    """Numbered file text, or a one-line marker when the file is not text."""
    try:
        return numbered(path, read_text(repo / path))
    except UnicodeDecodeError:
        return f"### {path}\n(binary file, not included)\n"


def parse_state(path: Path = STATE) -> list[Stage]:
    stages: list[dict[str, str | None]] = []
    current: dict[str, str | None] | None = None
    for raw in read_text(path).splitlines():
        if raw.startswith("  - id: "):
            if current is not None:
                stages.append(current)
            current = {"id": raw.split(":", 1)[1].strip().strip('"')}
            continue
        if current is None or not raw.startswith("    "):
            continue
        key, sep, value = raw.strip().partition(":")
        if not sep:
            continue
        value = value.strip()
        if value == "null":
            parsed: str | None = None
        else:
            parsed = value.strip('"')
        current[key] = parsed
    if current is not None:
        stages.append(current)

    parsed_stages: list[Stage] = []
    for item in stages:
        stage_id = item.get("id")
        status = item.get("status")
        if not stage_id or not status:
            continue
        parsed_stages.append(
            Stage(
                stage_id=stage_id,
                status=status,
                verifier_artefact=item.get("verifier_artefact"),
                completed_at=item.get("completed_at"),
            )
        )
    return parsed_stages


def card_for_stage(stage_id: str, repo: Path = AUTOMETTA_ROOT) -> Path:
    # Legacy fallbacks for subscribers that have not migrated their cards yet.
    for directory in (repo / "stage-cards", repo / "docs/stages", repo / "examples/self-host"):
        path = directory / f"{stage_id}.md"
        if path.is_file():
            return path
        matches = sorted(directory.glob(f"*{stage_id}*.md"))
        if matches:
            return matches[0]
    raise FileNotFoundError(f"stage card not found for {stage_id}")


def original_overall(stage: Stage, repo: Path = AUTOMETTA_ROOT) -> str:
    if stage.verifier_artefact:
        artefact = Path(stage.verifier_artefact)
        if not artefact.is_absolute():
            artefact = repo / artefact
        if artefact.is_file():
            data = json.loads(read_text(artefact))
            overall = data.get("overall")
            if overall in {"PASS", "FAIL"}:
                return overall
            raise ValueError(f"{artefact}: overall must be PASS or FAIL")
    if stage.status == "completed":
        return "PASS"
    raise ValueError(f"{stage.stage_id}: no verifier artefact and status is {stage.status}")


def select_stage_runs(limit: int, state_path: Path = STATE, repo: Path = AUTOMETTA_ROOT) -> list[StageRun]:
    if limit <= 0:
        raise ValueError("--last must be greater than zero")
    completed = [stage for stage in parse_state(state_path) if stage.status == "completed"]
    selected = completed[-limit:]
    runs: list[StageRun] = []
    for stage in selected:
        runs.append(
            StageRun(
                stage=stage,
                card_path=card_for_stage(stage.stage_id, repo),
                original_overall=original_overall(stage, repo),
                repo=repo,
            )
        )
    if len(runs) != limit:
        raise ValueError(f"requested {limit} completed stages, found {len(runs)}")
    return runs


def static_rubric() -> str:
    template = read_text(VERIFIER_TEMPLATE)
    schema = read_text(VERIFIER_SCHEMA)
    filled = (
        template.replace("<<verifier-tier>>", "retro-grade")
        .replace("<<orchestrator-identity>>", "scripts/retro-grade-batch.py")
        .replace("<<stage-id>>", "{stage_id}")
        .replace("<<stage-card-path>>", "{stage_card_path}")
        .replace("<<artefact-path>>", "{artefact_path}")
        .replace("<<family-specific-notes-or-none>>", "Return only JSON. Do not write files.")
    )
    return (
        filled
        + "\n## Current verifier JSON Schema\n\n```json\n"
        + schema
        + "\n```\n"
        + "\nFor retro-grade, emit the verifier envelope in the response body only. "
        + "Do not claim to have written state/verifiers, do not evaluate unlisted files, "
        + "and do not include prose outside JSON.\n"
    )


def request_for_stage(run: StageRun, model: str) -> dict[str, Any]:
    stage_id = run.stage.stage_id
    deliverables = deliverable_paths(run.card_path, run.repo)
    if deliverables:
        deliverables_block = "\n".join(deliverable_text(path, run.repo) for path in deliverables)
    else:
        deliverables_block = "(no current deliverable files were found from backticked paths in the Deliverables section)\n"
    variable = (
        "## Retro-grade target\n\n"
        f"- Stage id: `{stage_id}`\n"
        f"- Stage card: `{run.card_path}`\n"
        f"- Original overall: `{run.original_overall}`\n\n"
        "## Stage card with line numbers\n\n"
        f"{numbered(run.card_path, read_text(run.card_path))}\n"
        "## Current deliverable files with line numbers\n\n"
        f"{deliverables_block}\n"
    )
    return {
        "custom_id": stage_id,
        "params": {
            "model": model,
            "max_tokens": MAX_TOKENS,
            "messages": [
                {
                    "role": "user",
                    "content": [
                        {"type": "text", "text": static_rubric()},
                        {"type": "text", "text": variable},
                    ],
                }
            ],
        },
    }


def write_jsonl(path: Path, requests: Iterable[dict[str, Any]]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(json.dumps(request, separators=(",", ":")) for request in requests) + "\n", encoding="utf-8")


def _get(obj: Any, name: str, default: Any = None) -> Any:
    if isinstance(obj, dict):
        return obj.get(name, default)
    return getattr(obj, name, default)


def submit_batch(client: Any, requests: list[dict[str, Any]]) -> Any:
    return client.messages.batches.create(requests=requests)


def poll_batch(client: Any, batch_id: str, timeout_seconds: int) -> Any:
    deadline = time.time() + timeout_seconds
    delay = 15
    while True:
        batch = client.messages.batches.retrieve(batch_id)
        status = _get(batch, "processing_status")
        if status == "ended":
            return batch
        if time.time() >= deadline:
            raise TimeoutError(f"batch {batch_id} did not finish before timeout")
        time.sleep(delay)
        delay = min(delay * 2, 300)


def extract_json(text: str) -> dict[str, Any]:
    stripped = text.strip()
    if stripped.startswith("```"):
        first_newline = stripped.find("\n")
        if first_newline == -1:
            raise ValueError("malformed JSON code block")
        stripped = stripped[first_newline + 1 :]
        last_fence = stripped.rfind("```")
        if last_fence != -1:
            stripped = stripped[:last_fence].strip()
    data = json.loads(stripped)
    if not isinstance(data, dict):
        raise ValueError("batch result JSON is not an object")
    return data


def result_status(result: Any) -> str:
    result_type = _get(result, "type")
    if result_type in ("errored", "canceled", "expired"):
        return result_type
    if result_type != "succeeded":
        return "invalid"
    content = _get(_get(result, "message"), "content")
    if not isinstance(content, (list, tuple)) or not content:
        return "invalid"
    # Thinking blocks can come before the text.
    text_block = next((block for block in content if _get(block, "type", "text") == "text"), None)
    text = _get(text_block, "text")
    if not isinstance(text, str):
        return "invalid"
    try:
        overall = extract_json(text).get("overall")
    except ValueError:
        return "invalid"
    return overall if overall in ("PASS", "FAIL") else "invalid"


def token_count(usage: Any, name: str, default: int | None = None) -> int | None:
    count = _get(usage, name)
    if count is None:
        return default
    if isinstance(count, int) and not isinstance(count, bool) and count >= 0:
        return count
    return None


def price_batch_usage(
    model: str | None, usage: Any, fresh_input: int | None, output_tokens: int | None
) -> dict[str, Any]:
    cache_creation = _get(usage, "cache_creation")
    cache_creation_tokens = token_count(usage, "cache_creation_input_tokens", 0)
    input_tokens = None
    if fresh_input is not None and cache_creation_tokens is not None:
        input_tokens = fresh_input + cache_creation_tokens
    return price_usage(
        model,
        input_tokens=input_tokens,
        cached_input_tokens=token_count(usage, "cache_read_input_tokens", 0),
        output_tokens=output_tokens,
        cache_creation_input_tokens=cache_creation_tokens,
        cache_write_short_tokens=token_count(cache_creation, "ephemeral_5m_input_tokens", 0),
        cache_write_long_tokens=token_count(cache_creation, "ephemeral_1h_input_tokens", 0),
        service_tier="batch",
    )


def collect_results(client: Any, batch_id: str) -> dict[str, Any]:
    collected: dict[str, Any] = {}
    for item in client.messages.batches.results(batch_id):
        custom_id = _get(item, "custom_id")
        if not isinstance(custom_id, str):
            raise RuntimeError(f"batch returned unexpected stage: {custom_id!r}")
        if custom_id in collected:
            raise RuntimeError(f"batch returned duplicate stage: {custom_id}")
        collected[custom_id] = _get(item, "result")
    return collected


def markdown_table(rows: list[dict[str, str]]) -> str:
    if not rows:
        return "No disagreements found.\n"
    lines = [
        "| Stage | Original | Retro | Card |",
        "|---|---:|---:|---|",
    ]
    for row in rows:
        lines.append(
            f"| `{row['stage_id']}` | {row['original_overall']} | {row['retro_overall']} | `{row['card_path']}` |"
        )
    return "\n".join(lines) + "\n"


def pricing_table(estimates: list[BatchEstimate]) -> str:
    def row(cells: Iterable[str]) -> str:
        return "| " + " | ".join(cells) + " |"

    def usd(amount: float | None) -> str:
        return "null" if amount is None else f"{amount:.9f}"

    lines = [
        row(("stage", "result", "model", "pricing_status", *USD_COLUMNS)),
        row(["---"] * (4 + len(USD_COLUMNS))),
    ]
    for estimate in estimates:
        lines.append(row((
            estimate.stage_id,
            estimate.result,
            estimate.model,
            estimate.pricing["pricing_status"],
            *(usd(estimate.pricing[column]) for column in USD_COLUMNS),
        )))

    subtotals = []
    for column in USD_COLUMNS:
        amounts = [
            estimate.pricing[column]
            for estimate in estimates
            if estimate.pricing[column] is not None
        ]
        subtotals.append(fsum(amounts) if amounts else None)

    if all(amount is None for amount in subtotals):
        status = "unknown"
    elif all(estimate.pricing["pricing_status"] == "exact" for estimate in estimates):
        status = "exact"
    else:
        status = "partial"
    lines.append(row(("subtotal", "-", "-", status, *(usd(amount) for amount in subtotals))))
    return "\n".join(lines)


def render_report(
    *,
    date: str,
    batch_id: str,
    model: str,
    stage_count: int,
    graded_count: int,
    drift_rows: list[dict[str, str]],
    input_tokens: int,
    output_tokens: int,
    estimates: list[BatchEstimate],
) -> str:
    template = read_text(REPORT_TEMPLATE)
    total_tokens = input_tokens + output_tokens
    replacements = {
        "<<date>>": date,
        "<<batch-id>>": batch_id,
        "<<model>>": model,
        "<<stage-count>>": str(stage_count),
        "<<graded-count>>": str(graded_count),
        "<<drift-count>>": str(len(drift_rows)),
        "<<input-tokens>>": str(input_tokens),
        "<<output-tokens>>": str(output_tokens),
        "<<total-tokens>>": str(total_tokens),
        "<<drift-table>>": markdown_table(drift_rows),
        "<<pricing-table>>": pricing_table(estimates),
    }
    for old, new in replacements.items():
        template = template.replace(old, new)
    return template


def report_path(date: str) -> Path:
    return Path("memory") / f"retro-grade-{date}.md"


def write_report(
    runs: list[StageRun],
    results: dict[str, Any],
    batch_id: str,
    model: str,
) -> tuple[Path, bool]:
    drift_rows: list[dict[str, str]] = []
    estimates: list[BatchEstimate] = []
    graded_count = 0
    input_tokens = 0
    output_tokens = 0
    expected_ids = {run.stage.stage_id for run in runs}
    missing = expected_ids - results.keys()
    if missing:
        raise RuntimeError(f"batch result missing stage(s): {', '.join(sorted(missing))}")
    for stage_id in results:
        if stage_id not in expected_ids:
            raise RuntimeError(f"batch returned unexpected stage: {stage_id}")

    for run in runs:
        stage_id = run.stage.stage_id
        result = results[stage_id]
        message = _get(result, "message")
        returned_model = _get(message, "model")
        if message is not None and returned_model is None:
            returned_model = model
        usage = _get(message, "usage")
        fresh_input = token_count(usage, "input_tokens")
        output = token_count(usage, "output_tokens")
        input_tokens += fresh_input or 0
        output_tokens += output or 0
        pricing = price_batch_usage(returned_model, usage, fresh_input, output)
        displayed_model = returned_model.strip() if isinstance(returned_model, str) else ""
        retro_overall = result_status(result)
        estimates.append(BatchEstimate(stage_id, retro_overall, displayed_model or "unknown", pricing))

        if retro_overall not in ("PASS", "FAIL"):
            continue
        graded_count += 1
        if retro_overall != run.original_overall:
            drift_rows.append(
                {
                    "stage_id": stage_id,
                    "original_overall": run.original_overall,
                    "retro_overall": retro_overall,
                    "card_path": str(run.card_path),
                }
            )

    today = datetime.now(timezone.utc).date().isoformat()
    path = report_path(today)
    path.write_text(
        render_report(
            date=today,
            batch_id=batch_id,
            model=model,
            stage_count=len(runs),
            graded_count=graded_count,
            drift_rows=drift_rows,
            input_tokens=input_tokens,
            output_tokens=output_tokens,
            estimates=estimates,
        ),
        encoding="utf-8",
    )
    return path, graded_count == len(runs)


def main() -> int:
    args = parse_args()
    try:
        repo = Path(args.repo)
        state_path = repo / "state" / "state.yaml"
        runs = select_stage_runs(args.last, state_path, repo)
        requests = [request_for_stage(run, args.model) for run in runs]
        write_jsonl(DRY_RUN_PAYLOAD, requests)
        if args.dry_run:
            print(f"retro-grade: wrote dry-run payload {DRY_RUN_PAYLOAD} ({len(requests)} requests)")
            return 0

        api_key = os.environ.get("ANTHROPIC_API_KEY", "")
        if not api_key:
            print("retro-grade: missing ANTHROPIC_API_KEY; run via scripts/retro-grade.sh", file=sys.stderr)
            return 2
        Anthropic = load_anthropic()
        client = Anthropic(api_key=api_key)
        batch = submit_batch(client, requests)
        batch_id = _get(batch, "id")
        if not batch_id:
            raise RuntimeError("Anthropic Batch API did not return a batch id")
        try:
            poll_batch(client, batch_id, args.timeout_seconds)
        except TimeoutError as exc:
            print(f"retro-grade: {exc}; recover manually from batch_id={batch_id}", file=sys.stderr)
            return 1
        results = collect_results(client, batch_id)
        path, all_graded = write_report(runs, results, batch_id, args.model)
        print(f"retro-grade: wrote {path}")
        return 0 if all_graded else 1
    except (OSError, ValueError, RuntimeError, json.JSONDecodeError) as exc:
        print(f"retro-grade: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
