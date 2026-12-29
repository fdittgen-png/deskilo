#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""number_only.py OLD_SHA NEW_SHA: does NEW_SHA differ from OLD_SHA by the number of its own migrations alone?

Exit 0: yes. A green check of OLD_SHA then stays the evidence of NEW_SHA (its train proves the merged tree anyway); run here
only db.py for the item's own numbers and rules.py. Exit 1: something else changed as well, the whole check is needed."""
import re
import subprocess
import sys


def git(*a):
    return subprocess.run(["git", *a], capture_output=True, check=True).stdout


old, new = sys.argv[1:3]
# made by the generators out of the migrations: they follow the number
GENERATED = ("assets/instance/bundle.json",)
rows = git("diff", "--name-status", "--no-renames", old, new).decode().splitlines()
changed = [tuple(r.split("\t")) for r in rows]
own = re.compile(r"^supabase/(?:migrations|tests/database)/([0-9]{4})_(.+)$")
gone = {m[2]: m[1] for s, p in changed if s == "D" and (m := own.match(p))}
come = {m[2]: m[1] for s, p in changed if s == "A" and (m := own.match(p))}
if not gone or gone.keys() != come.keys():
    sys.exit("NO: the files of the migration are not the same ones under another number")
numbers = {gone[k]: come[k] for k in gone}


def renumbered(text):
    return re.sub(rb"(?<![0-9#])([0-9]{4})(?![0-9])", lambda m: numbers.get(m[1].decode(), m[1].decode()).encode(), text)


for status, path in changed:
    if path in GENERATED or (status == "D" and own.match(path)):
        continue
    before = path
    m = own.match(path)
    if status == "A" and m:
        before = path.replace(m[1] + "_", gone[m[2]] + "_", 1)
    elif status != "M":
        sys.exit(f"NO: {path} was added or removed")
    was, now = (git("show", f"{sha}:{p}").split(b"\n") for sha, p in ((old, before), (new, path)))
    # line by line: another item's row may carry the same number and rightly keep it; what names this item's stays to rules.py
    if len(was) != len(now) or any(n != w and n != renumbered(w) for w, n in zip(was, now)):
        sys.exit(f"NO: {path} changed in more than the number")
print("YES: only the number changed:", ", ".join(f"{a} to {b}" for a, b in numbers.items()))
