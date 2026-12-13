#!/usr/bin/env python3
"""Remove only the Finder/resource attributes that codesign rejects."""
import os
import subprocess
import sys

FORBIDDEN = {"com.apple.FinderInfo", "com.apple.ResourceFork", "com.apple.fileprovider.fpfs#P"}


def listed_attributes(bundle):
    result = subprocess.run(["/usr/bin/xattr", "-lr", bundle], capture_output=True, text=True)
    found = []
    for line in result.stdout.splitlines():
        if not line.startswith("/") or ": " not in line:
            continue
        path, remainder = line.split(": ", 1)
        attribute = remainder.split(":", 1)[0]
        if attribute in FORBIDDEN:
            found.append((path, attribute))
    return found


for source in sys.argv[1:]:
    bundle = os.path.abspath(source)
    for _ in range(3):
        found = listed_attributes(bundle)
        if not found:
            break
        # Remove File Provider metadata first; otherwise FinderInfo may be recreated.
        found.sort(key=lambda item: item[1] != "com.apple.fileprovider.fpfs#P")
        for path, attribute in found:
            subprocess.run(["/usr/bin/xattr", "-d", attribute, path], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
