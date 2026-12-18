#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
python3 - <<'PY'
import os
import re
import sys

root = os.getcwd()
skip_dirs = {".git", ".build", ".swiftpm", "xtool", "DerivedData"}
binary_ext = {".png", ".wasm", ".erofs", ".gz", ".tgz", ".map", ".o", ".a"}
comment_re = re.compile(r"(^|[^:])//|/\*")
force_re = re.compile(r"try!|as!|\w!(?!=)")
uikit_re = re.compile(r"import UIKit|UIViewRepresentable|UIViewControllerRepresentable|WKWebView")
problems = []

def rel(path):
    return os.path.relpath(path, root)

for dirpath, dirnames, filenames in os.walk(root):
    dirnames[:] = [name for name in dirnames if name not in skip_dirs]
    for name in filenames:
        path = os.path.join(dirpath, name)
        ext = os.path.splitext(name)[1].lower()
        if ext in binary_ext:
            continue
        try:
            data = open(path, "rb").read()
        except OSError as error:
            problems.append(f"{rel(path)}: {error}")
            continue
        if b"\xe2\x80\x94" in data or b"\xe2\x80\x93" in data:
            problems.append(f"{rel(path)}: em dash or en dash")
        if ext != ".swift":
            continue
        text = data.decode("utf-8")
        lines = text.splitlines()
        for index, line in enumerate(lines, start=1):
            if rel(path) == "Package.swift" and index == 1:
                continue
            if comment_re.search(line):
                problems.append(f"{rel(path)}:{index}: comment: {line.strip()}")
            if force_re.search(line):
                problems.append(f"{rel(path)}:{index}: force unwrap: {line.strip()}")
            if uikit_re.search(line):
                problems.append(f"{rel(path)}:{index}: UIKit: {line.strip()}")

if problems:
    print("\n".join(problems))
    sys.exit(1)
print("swift hygiene ok")
PY
