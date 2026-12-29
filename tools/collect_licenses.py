#!/usr/bin/env python3
"""Writes Authenticatie/Resources/Licenses.json: the licence and NOTICE of every Swift package in the app.

Usage: python3 tools/collect_licenses.py resolved.txt
resolved.txt holds the "Resolved source packages" lines of the ios-build log:
  swift-log: https://github.com/apple/swift-log.git @ 1.18.0
Run it again after every package update. It stops when a package has no licence file.
"""
import json, re, sys, urllib.error, urllib.request

# Builds the app but isn't in it.
BUILD_ONLY = {"swift-syntax"}
LICENSES = ["LICENSE", "LICENSE.txt", "LICENSE.md", "License.txt", "LICENCE", "COPYING", "UNLICENSE"]
NOTICES = ["NOTICE", "NOTICE.txt", "NOTICE.md"]


def fetch(repo, version, names):
    for tag in (version, "v" + version):
        for name in names:
            try:
                with urllib.request.urlopen(f"https://raw.githubusercontent.com/{repo}/{tag}/{name}", timeout=30) as r:
                    return r.read().decode("utf-8").replace("\r\n", "\n").strip()
            except urllib.error.HTTPError as e:
                if e.code != 404:
                    raise
    return None


texts, packages = [], []


def text_id(text):
    if text not in texts:
        texts.append(text)
    return texts.index(text)


for line in open(sys.argv[1], encoding="utf-8"):
    m = re.match(r"\s*(\S+): https://github\.com/(\S+?)(?:\.git)? @ (\S+)", line)
    if not m or m[1] in BUILD_ONLY:
        continue
    name, repo, version = m.groups()
    license_text = fetch(repo, version, LICENSES)
    if license_text is None:
        sys.exit(f"{name}: no licence file found in {repo} at {version}")
    notice = fetch(repo, version, NOTICES)
    packages.append({"name": name, "version": version, "url": f"https://github.com/{repo}",
                     "license": text_id(license_text), "notice": text_id(notice) if notice else None})

packages.sort(key=lambda p: p["name"].lower())
with open("Authenticatie/Resources/Licenses.json", "w", encoding="utf-8") as f:
    json.dump({"packages": packages, "texts": texts}, f, ensure_ascii=False, indent=1)
    f.write("\n")
print(len(packages), "packages,", len(texts), "texts")
