#!/usr/bin/env python3
"""Exit 0 if the URL is an authorized target in scope.json (and intrusive if --intrusive), else 1."""
import json, sys
from pathlib import Path
from urllib.parse import urlsplit


def normalise(url: str) -> tuple:
    u = urlsplit(url.strip())
    port = u.port or {"http": 80, "https": 443}.get(u.scheme)
    return (u.scheme.lower(), (u.hostname or "").lower(), port)


def find(url: str, scope: dict):
    want = normalise(url)
    for t in scope.get("targets", []):
        if normalise(t["url"]) == want:
            return t
    return None


def main(argv):
    intrusive = "--intrusive" in argv
    args = [a for a in argv if not a.startswith("--")]
    if len(args) != 1:
        print("usage: scope.py [--intrusive] URL", file=sys.stderr)
        return 2
    scope = json.loads((Path(__file__).resolve().parent.parent / "scope.json").read_text())
    target = find(args[0], scope)
    if target is None:
        print(f"REFUSED: {args[0]} is not in security/scope.json", file=sys.stderr)
        return 1
    if intrusive and not target.get("intrusive"):
        print(f"REFUSED: {args[0]} is in scope for passive tests only", file=sys.stderr)
        return 1
    print(f"in scope: {target['id']} ({target['environment']})")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
