#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Checks, without a database, that a branch's function snapshots, contract digests and migrations agree.

Usage: python3 -I snapshot_check.py MIGRATION...   (run in the worktree; no migration: only the digests are checked)

Why (21 Dec): renumbering a migration changed a refusal text inside a function body, while the snapshot and
contract.txt kept the old one. Two 8-minute database runs found what this finds in a second.
  1. The digest in assets/instance/contract.txt is md5(pg_get_functiondef), and supabase/schema/functions holds
     exactly that text, so the two can be compared here.
  2. A function a migration defines whole, and nothing patches afterwards, has that very body in its snapshot.
  3. A migration's own number has no place inside a function body: the next renumbering would change the digest.
  4. A trigger function without rights of its own runs with those of whoever writes the row, and only the server's role
     may call public.refuse: a client would read "permission denied for function refuse" instead of the reason (22 Dec).
Exit 1 when something disagrees, one line per finding.
"""
import glob
import hashlib
import os
import re
import sys

FUNCTIONS = "supabase/schema/functions"
CONTRACT = "assets/instance/contract.txt"
# One whole definition: its name, its dollar tag and its body.
DEFINITION = re.compile(r"create\s+(?:or\s+replace\s+)?(?:function|procedure)\s+public\.(\w+)\s*\((?:(?!\$\w*\$).)*?\bas\s+(\$\w*\$)(.*?)\2", re.I | re.S)
PATCH = re.compile(r"pg_get_functiondef\(\s*'(?:public\.)?(\w+)|proname\s*=\s*'(\w+)'|(?:drop|alter)\s+(?:function|procedure)\s+(?:if\s+exists\s+)?public\.(\w+)", re.I)


def snapshot_parts(name):
    """The definitions in a function's snapshot file, one per overload."""
    path = f"{FUNCTIONS}/{name}.sql"
    if not os.path.exists(path):
        return []
    text = open(path, encoding="utf-8").read().split("(#4397).\n", 1)[-1]
    return [p for p in re.split(r"(?=^CREATE OR REPLACE (?:FUNCTION|PROCEDURE) )", text, flags=re.M) if p.strip()]


def digest_findings():
    """Every snapshot whose digest the contract does not carry."""
    held = {}
    for line in open(CONTRACT, encoding="utf-8"):
        m = re.match(r"routine public\.(\w+)\(.*body:([0-9a-f]{12})", line)
        if m:
            held.setdefault(m.group(1), set()).add(m.group(2))
    for path in sorted(glob.glob(f"{FUNCTIONS}/*.sql")):
        name = os.path.basename(path)[:-4]
        for part in snapshot_parts(name):
            digest = hashlib.md5((part.rstrip("\n") + "\n").encode()).hexdigest()[:12]
            if digest not in held.get(name, set()):
                yield f"{CONTRACT}: {name} has no line with body:{digest}, the digest of its snapshot"


def migration_findings(paths):
    """Every function a migration defines whole whose snapshot carries another body, and every number inside a body."""
    everything = sorted(glob.glob("supabase/migrations/*.sql"))
    later = {}
    for path in paths:
        text = open(path, encoding="utf-8").read()
        number = os.path.basename(path)[:4]
        last = {}
        for m in DEFINITION.finditer(text):
            last.setdefault(m.group(1), []).append(m)
        after = "".join(later.setdefault(p, open(p, encoding="utf-8").read()) for p in everything if p > path)
        for name, found in last.items():
            m = found[-1]
            if re.search(r"'" + number + r"\b", m.group(3)):
                yield f"{path}: {name} has the migration's number inside its body; a renumbering would change its digest"
            # what surrounds the body: the head up to it, and the options that may follow it up to the semicolon
            around = m.group(0)[:-len(m.group(3)) - len(m.group(2))] + text[m.end():].split(";", 1)[0]
            code = re.sub(r"--[^\n]*", "", m.group(3))
            if re.search(r"\breturns\s+trigger\b", around, re.I) and not re.search(r"\bsecurity\s+definer\b", around, re.I) \
                    and re.search(r"\brefuse\s*\(", code):
                yield (f"{path}: {name} is a trigger function with the writer's rights and calls refuse(), which only the server's "
                       "role may: write raise exception '<words>' using errcode = 'DK...', detail = '{...}'; there")
            rest = text[m.end():] + after
            # Something later patches, drops or defines it again: its snapshot is not this body.
            if any(name in groups for groups in PATCH.findall(rest)) or any(d.group(1) == name for d in DEFINITION.finditer(rest)):
                continue
            # Patches in other forms name the function as a text next to an anchor; those stay the database's to judge. A
            # grant, a call or a comment names it without quotes and changes nothing (22 Dec: every function a migration
            # granted after its definition went unchecked as soon as the file also held an anchored patch).
            if "anchor_replace" in rest and re.search(r"'(?:public\.)?" + name + r"\b", rest):
                continue
            parts = snapshot_parts(name)
            if not parts:
                yield f"{FUNCTIONS}/{name}.sql is missing; {path} defines it"
            elif not any(m.group(3) in p for p in parts):
                yield f"{FUNCTIONS}/{name}.sql does not carry the body {path} defines"


def main():
    if not os.path.exists(CONTRACT):
        sys.exit(f"snapshot_check: no {CONTRACT} in {os.getcwd()}; run it in the worktree")
    findings = [*digest_findings(), *migration_findings([p for p in sys.argv[1:] if p.startswith("supabase/migrations/")])]
    for line in findings:
        print(line)
    sys.exit(1 if findings else 0)


main()
