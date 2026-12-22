# SPDX-License-Identifier: AGPL-3.0-or-later
# contract_merge.py <ours> <base> <theirs>: merges two versions of assets/instance/contract.txt that git leaves in conflict.
# The file holds one line per routine, constraint and trigger, in a fixed order. Two items that change different functions
# conflict in git as soon as their lines stand side by side, although neither touches the other's line. Here each conflict
# is decided line by line, by what the line describes: only one side changed it, that side wins. Both changed the same one:
# exit 1 and nothing is written, a person decides. The merged text goes to stdout; the database job still compares it with
# what the migrations really build.
import re, subprocess, sys

ours, base, theirs = sys.argv[1:4]
merged = subprocess.run(['git', 'merge-file', '-p', '--diff3', ours, base, theirs], capture_output=True, text=True).stdout


def key(line):
    """What a line describes, without what can change about it; None for a line that is not one of the three kinds."""
    m = re.match(r'(routine public\.[^(]+\(.*?\)) -> ', line) or re.match(r'(constraint \S+) ', line) or re.match(r'(trigger \S+)( |$)', line)
    return m and m.group(1)


def table(lines):
    """The lines by key; stops the program when one of them has no key or two share it."""
    out = {}
    for line in lines:
        k = key(line)
        if k is None or k in out:
            sys.exit(f'contract_merge: cannot tell what this line describes: {line[:120]}')
        out[k] = line
    return out


out, hunk, side = [], None, None
for line in merged.split('\n'):
    if line.startswith('<<<<<<< '):
        hunk, side = {'o': [], 'b': [], 't': []}, 'o'
    elif hunk is not None and line.startswith('||||||| '):
        side = 'b'
    elif hunk is not None and line == '=======':
        side = 't'
    elif hunk is not None and line.startswith('>>>>>>> '):
        o, b, t = (table(hunk[s]) for s in 'obt')
        keep = []
        for k in {**b, **o, **t}:
            vo, vb, vt = o.get(k), b.get(k), t.get(k)
            if vo == vt or vt == vb:
                v = vo
            elif vo == vb:
                v = vt
            else:
                sys.exit(f'contract_merge: both sides changed {k[:120]}')
            if v is not None:
                keep.append(v)
        out += sorted(keep)
        hunk = None
    elif hunk is not None:
        hunk[side].append(line)
    else:
        out.append(line)
sys.stdout.write('\n'.join(out))
