#!/usr/bin/env python3
"""Prepare card text for a rendered dashboard payload.

Split mode puts card text in per-repo files beside the payload. The JavaScript
files let a file:// page load the text without fetch.

Usage: attach-card-text.py [--split] <data.json> <data.js>
"""
import json
import os
from pathlib import Path
import re
import sys
import tempfile

# The same cap as the TUI's card pane: past this a card has gone wrong, and a
# dashboard is not the place to read it whole.
MAX_LINES = 400
EFFORTS = {"low", "medium", "high", "xhigh", "max"}


def read_card(root, card):
    path = card if os.path.isabs(card) else os.path.join(root, card)
    try:
        with open(path, encoding="utf-8", errors="replace") as handle:
            lines = handle.read().splitlines()
    except OSError as error:
        return "could not read %s: %s" % (card, error), None
    text = "\n".join(lines[:MAX_LINES])
    return text, max(0, len(lines) - MAX_LINES)


def card_effort(text, omitted, role):
    if omitted is None:
        return None
    match = re.search(r"^- \*\*" + role + r" effort:\*\* (.*)$", text, re.MULTILINE)
    if match and match[1] in EFFORTS:
        return match[1]
    return None if omitted else "default"


def replace_atomically(path, write):
    """Write through a temporary file beside path, then rename it over path."""
    directory = os.path.dirname(os.path.abspath(path))
    try:
        mode = os.stat(path).st_mode & 0o777
    except OSError:
        mode = 0o600
    descriptor, temporary = tempfile.mkstemp(dir=directory, prefix=".attach-")
    try:
        with os.fdopen(descriptor, "w") as handle:
            write(handle)
        os.chmod(temporary, mode)
        os.replace(temporary, path)
    except BaseException:
        try:
            os.unlink(temporary)
        except OSError:
            pass
        raise


def write_js(handle, data):
    handle.write("window.AUTOMETTA_DATA = ")
    json.dump(data, handle)
    handle.write(";\n")


def write_if_changed(path, content):
    try:
        if path.read_bytes() == content.encode("ascii"):
            return
    except FileNotFoundError:
        pass
    replace_atomically(path, lambda handle: handle.write(content))


def write_card_files(directory, repos):
    directory.mkdir(exist_ok=True)
    keep = set()
    for name, cards in repos:
        stem = re.sub(r"[^A-Za-z0-9._-]", "_", name)
        body = json.dumps(cards, sort_keys=True)
        json_name, js_name = stem + ".json", stem + ".js"
        keep.update((json_name, js_name))
        write_if_changed(directory / json_name, body + "\n")
        write_if_changed(
            directory / js_name,
            "window.AUTOMETTA_CARDS = window.AUTOMETTA_CARDS || {};\n"
            "Object.defineProperty(window.AUTOMETTA_CARDS, %s, "
            "{value: JSON.parse(%s), enumerable: true, configurable: true, writable: true});\n"
            % (json.dumps(name), json.dumps(body)),
        )
    for path in directory.iterdir():
        if path.name.endswith((".json", ".js")) and path.name not in keep and not path.is_dir():
            path.unlink()


def main():
    args = sys.argv[1:]
    split = args[:1] == ["--split"]
    if split:
        args = args[1:]
    if len(args) != 2:
        sys.stderr.write("usage: attach-card-text.py [--split] <data.json> <data.js>\n")
        return 2
    data_path, js_path = args
    try:
        with open(data_path) as handle:
            data = json.load(handle)
    except (OSError, ValueError) as error:
        sys.stderr.write("attach-card-text.py: cannot read %s: %s\n" % (data_path, error))
        return 1

    repo_cards = []
    for repo in data.get("repos") or []:
        root = repo.get("repo_path") or ""
        cards = {}
        for stage in (repo.get("stages") or []) + (repo.get("unqueued_cards") or []):
            if split:
                stage.pop("card_text", None)
            card = stage.get("card")
            if not card:
                continue
            text, omitted = read_card(root, card)
            if split:
                stage["worker_effort"] = card_effort(text, omitted, "Worker")
                stage["verifier_effort"] = card_effort(text, omitted, "Verifier")
            if omitted:
                text += "\n\n... %d more line(s); open %s" % (omitted, card)
            if split:
                cards[stage["id"]] = text
            else:
                stage["card_text"] = text
        if split:
            repo_cards.append((repo["name"], cards))

    if split:
        write_card_files(Path(data_path).parent / "cards", repo_cards)
    replace_atomically(data_path, lambda handle: json.dump(data, handle))
    replace_atomically(js_path, lambda handle: write_js(handle, data))
    return 0


if __name__ == "__main__":
    sys.exit(main())
