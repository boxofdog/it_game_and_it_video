#!/usr/bin/env python3
"""Synchronize editable milestone checkboxes and their canonical registry."""
import argparse
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
REGISTRY = "docs/milestones.json"
START = "<!-- milestones:start -->"
END = "<!-- milestones:end -->"
VIEWS = {"README.md": {"SLICE"}, "docs/DESIGN.md": None,
         "docs/MILESTONES.md": None}
ROW = re.compile(r"^- \[([ xX])\] .*<!-- milestone:([A-Z0-9-]+) -->$", re.M)


def block(text):
    if text.count(START) != 1 or text.count(END) != 1:
        raise ValueError("Expected exactly one milestone block")
    before, rest = text.split(START, 1)
    inside, after = rest.split(END, 1)
    return before, inside, after


def render(modules, selected):
    modules = [m for m in modules if selected is None or m["id"] in selected]
    tasks = [t for m in modules for t in m["tasks"]]
    lines = ["", f"**Progress: {sum(t['done'] for t in tasks)}/{len(tasks)} tasks implemented.**",
             "", "Toggle a checkbox here or in another milestone view; sync propagates the change."]
    for m in modules:
        tasks = m["tasks"]
        lines.extend(["", f"### {m['id']} — {m['title']} ({sum(t['done'] for t in tasks)}/{len(tasks)})",
                      "", m["goal"], ""])
        for t in tasks:
            mark = "x" if t["done"] else " "
            lines.append(f"- [{mark}] `{t['id']}` {t['label']} <!-- milestone:{t['id']} -->")
    return "\n".join(lines) + "\n"


def synchronize(root, check=False, override=None):
    registry = root / REGISTRY
    original = registry.read_text(encoding="utf-8")
    data = json.loads(original)
    modules = data["modules"]
    tasks = {}
    module_ids = set()
    for m in modules:
        if m["id"] in module_ids:
            raise ValueError(f"Duplicate module ID: {m['id']}")
        module_ids.add(m["id"])
        for t in m["tasks"]:
            ident = t["id"]
            if ident in tasks or not re.fullmatch(r"[A-Z0-9-]+", ident) or type(t["done"]) is not bool:
                raise ValueError(f"Invalid or duplicate task: {ident}")
            tasks[ident] = t
    views = {}
    edits = {}
    for name, selected in VIEWS.items():
        text = (root / name).read_text(encoding="utf-8")
        before, inside, after = block(text)
        views[name] = (text, before, after, selected)
        seen = set()
        for mark, ident in ROW.findall(inside):
            if ident not in tasks or ident in seen:
                raise ValueError(f"Unknown or duplicate task {ident} in {name}")
            seen.add(ident)
            value = mark.lower() == "x"
            if value != tasks[ident]["done"]:
                edits[ident] = value
    if override:
        ident, value = override
        if ident not in tasks:
            raise ValueError(f"Unknown task: {ident}")
        edits[ident] = value == "done"
    for ident, value in edits.items():
        tasks[ident]["done"] = value
    desired = {REGISTRY: (original, json.dumps(data, ensure_ascii=False, indent=2) + "\n")}
    for name, (old, before, after, selected) in views.items():
        desired[name] = (old, before + START + render(modules, selected) + END + after)
    changed = [name for name, (old, new) in desired.items() if old != new]
    if check:
        if changed:
            print("Out of sync: " + ", ".join(changed))
        return not changed
    for name in changed:
        (root / name).write_text(desired[name][1], encoding="utf-8")
    print("Updated: " + (", ".join(changed) or "nothing (already synchronized)"))
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--check", action="store_true")
    group.add_argument("--set", nargs=2, metavar=("ID", "done|open"))
    args = parser.parse_args()
    if args.set and args.set[1] not in {"done", "open"}:
        parser.error("--set requires done or open")
    try:
        return 0 if synchronize(ROOT, args.check, args.set) else 1
    except (OSError, ValueError, KeyError, TypeError) as error:
        parser.exit(2, f"Milestone sync failed: {error}\n")


if __name__ == "__main__":
    raise SystemExit(main())
