"""Check documentation ownership, local links and feature references. Python 3.9+."""
import re
import subprocess
from graphlib import CycleError, TopologicalSorter
from pathlib import Path
from urllib.parse import unquote

from sync_docs import render

ROOT = Path(__file__).resolve().parents[1]
FEATURES = "docs/FEATURES.md"
MILESTONES = "docs/MILESTONES.md"
ENTRY = ("AGENTS.md", "CLAUDE.md")
AGENT_EXTRA = ("GEMINI.md",)


def check():
    files = subprocess.check_output(
        ["git", "ls-files", "-co", "--exclude-standard", "-z", "*.md"], cwd=ROOT
    ).decode().split("\0")
    docs = {p: (ROOT / p).read_text(encoding="utf8") for p in files if p and (ROOT / p).is_file()}
    errors = []
    try:
        for name in render(docs):
            errors.append(f"{name} stale shared text or backlinks. Run python3 tools/sync_docs.py")
    except ValueError as exc:
        errors.append(str(exc))
    shared_entry = docs.get(ENTRY[0], "").strip()
    for name in ENTRY:
        text = docs.get(name, "").strip()
        if not text.startswith("<!-- mirror:agent-workflow -->") or not text.endswith("<!-- /shared -->") or text != shared_entry:
            errors.append(f"{name} must share the same generated workflow link as {ENTRY[0]}")
    for name in AGENT_EXTRA:
        text = docs.get(name, "").strip()
        if not text.startswith(shared_entry):
            errors.append(f"{name} must start with the same generated workflow mirror as {ENTRY[0]}")

    graph = {}
    playtests = set()
    links = 0
    for name, text in docs.items():
        lines = text.splitlines()
        if len(lines) >= 100 and name != FEATURES:
            print(f"Review length: {name} has {len(lines)} lines")
        fenced = False
        for number, line in enumerate(lines, 1):
            where = f"{name}:{number}"
            if line.startswith("```"):
                fenced = not fenced
            if fenced:
                continue
            if len(line.split()) > 60:
                print(f"Review long paragraph: {where}")
            for url in re.findall(r"\]\(([^)]+)\)", line):
                if "://" in url or url.startswith("mailto:"):
                    continue
                links += 1
                path, _, anchor = unquote(url).partition("#")
                dest = (ROOT / name).parent / path if path else ROOT / name
                if not dest.exists():
                    errors.append(f"{where} missing {url}")
                elif anchor and dest.suffix == ".md":
                    rel = dest.resolve().relative_to(ROOT).as_posix()
                    target = docs.get(rel) if rel in docs else dest.read_text(encoding="utf8")
                    if f'<a id="{anchor}"></a>' in target:
                        continue
                    headings = re.findall(r"^#+ (.+)$", target, re.M)
                    if anchor not in {re.sub(r"[^\w -]", "", h.lower()).replace(" ", "-") for h in headings}:
                        errors.append(f"{where} missing heading {url}")

            if re.match(r"^[-*] \[[ xX]\]", line):
                if name != MILESTONES:
                    errors.append(f"{where} keep playtest checkboxes in {MILESTONES}")
                task = re.match(r"^- \[.\] `([A-Z]+-\d+)`", line)
                if task:
                    if task[1] in playtests:
                        errors.append(f"{where} duplicate playtest {task[1]}")
                    playtests.add(task[1])
            row = re.match(r"^\| [✓○] \| `([A-Z]+-\d+)` \| ([^|]+) \|", line)
            if row:
                if name != FEATURES or row[1] in graph:
                    errors.append(f"{where} define {row[1]} once in {FEATURES}")
                graph[row[1]] = set() if row[2] == "—" else set(row[2].split(", "))

    for key, dependencies in graph.items():
        if key in playtests:
            errors.append(f"{key} has two status owners")
        for missing in dependencies - graph.keys():
            errors.append(f"{key} requires unknown feature {missing}")
    try:
        TopologicalSorter(graph).prepare()
    except CycleError as exc:
        errors.append(str(exc))
    for prefix, numbers in re.findall(r"\b([A-Z]+)-(\d+(?:/\d+)*)", docs[MILESTONES]):
        for number in numbers.split("/"):
            ref = f"{prefix}-{number}"
            if ref not in graph and ref not in playtests:
                errors.append(f"Unknown milestone reference {ref}")
    if errors:
        raise SystemExit("\n".join(errors))
    print(f"Checked {len(docs)} documents, {links} links and {len(graph)} features.")


if __name__ == "__main__":
    check()
