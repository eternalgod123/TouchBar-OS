#!/usr/bin/env python3
import os
import subprocess
import sys

SUFFIXES = (".app", ".framework", ".xpc", ".storyboardc")
ATTRIBUTES = ("com.apple.fileprovider.fpfs#P", "com.apple.FinderInfo", "com.apple.ResourceFork")

for source in sys.argv[1:]:
    paths = [source]
    for root, dirs, _ in os.walk(source, followlinks=False):
        for name in dirs:
            path = os.path.join(root, name)
            if name.endswith(SUFFIXES) and not os.path.islink(path):
                paths.append(path)
    for _ in range(2):
        for path in paths:
            for attribute in ATTRIBUTES:
                subprocess.run(["/usr/bin/xattr", "-d", attribute, path], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
