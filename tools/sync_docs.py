"""Render shared Markdown callouts and relative backlinks from their owning docs."""
import os
import re
import subprocess
from pathlib import Path
from urllib.parse import quote

ROOT = Path(__file__).resolve().parents[1]
MARK = re.compile(r"<!-- (source|mirror):([a-z0-9-]+) -->")
END = "<!-- /shared -->"


def render(docs):
    """Plan all changes before writing. Never guess which of two sources wins."""
    sources, sites, blocks = {}, {}, {}
    for name, text in sorted(docs.items()):
        start = None
        fence = False
        lines = text.splitlines(keepends=True)
        for i, line in enumerate(lines):
            if line.startswith(("```", "~~~")):
                fence = not fence
            if fence:
                continue
            tag = line.strip()
            match = MARK.fullmatch(tag)
            if match:
                if start is not None:
                    raise ValueError(f"{name}:{i+1} nested shared block")
                start = i
                role, key = match.groups()
            elif tag.startswith(("<!-- source:", "<!-- mirror:")):
                raise ValueError(f"{name}:{i+1} malformed shared block")
            elif tag == END:
                if start is None:
                    raise ValueError(f"{name}:{i+1} unmatched {END}")
                pages = sites.setdefault(key, [])
                if name in pages:
                    raise ValueError(f"{name} repeats {key}")
                pages.append(name)
                blocks.setdefault(name, []).append((start, i, key))
                if role == "source":
                    if key in sources:
                        raise ValueError(f"Multiple sources for {key}")
                    body = lines[start+1:i]
                    if body and body[0].startswith('<a id="shared-'):
                        body.pop(0)
                    if len(body) >= 2 and body[-2].strip() == "<!-- links -->":
                        del body[-2:]
                    content = "".join(body).strip("\n")
                    if not content.strip():
                        raise ValueError(f"Empty source {key}")
                    sources[key] = (name, content)
                start = None
        if start is not None:
            raise ValueError(f"{name} missing {END} for {key}")

    changes = {}
    for name, spans in blocks.items():
        lines = docs[name].splitlines(keepends=True)
        for start, end, key in reversed(spans):
            if key not in sources:
                raise ValueError(f"{name} no source for {key}")
            owner, content = sources[key]
            links = []
            for page in [owner] + [p for p in sites[key] if p != owner]:
                path = Path(os.path.relpath(page, Path(name).parent)).as_posix()
                label = "Source · " if page == owner else ""
                links.append(f"[{label}{page}]({quote(path)}#shared-{key})")
            footer = " · ".join(links)
            lines[start+1:end] = [f'<a id="shared-{key}"></a>\n\n{content}\n\n<!-- links -->\n{footer}\n']
        result = "".join(lines)
        if result != docs[name]:
            changes[name] = result
    return changes


def main():
    names = subprocess.check_output(["git", "ls-files", "-z", "*.md"], cwd=ROOT).decode().split("\0")
    docs = {k: (ROOT / k).read_text(encoding="utf8") for k in names if k and not (ROOT / k).is_symlink()}
    try:
        changes = render(docs)
    except ValueError as exc:
        raise SystemExit(str(exc)) from exc
    for name, text in changes.items():
        (ROOT / name).write_text(text, encoding="utf8")
        print(f"Synchronized {name}")


if __name__ == "__main__":
    main()
