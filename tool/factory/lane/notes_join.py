#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""notes_join.py BASE OURS THEIRS: the store's release text after a merge in which both sides added sentences at its end.

The text is one line, so git calls every two additions a conflict. When both sides begin with the text they started from, the
result is that text, the additions of the other side and then the own ones: the order in which the batch got them. Anything else
(a sentence changed or taken out, an addition that is there already, more than the store takes) is left to a person: exit 1.
"""
import sys

STORE_TAKES = 4000  # characters of "What's new" in the App Store


def main():
    base, ours, theirs = (open(p, encoding='utf-8', newline='').read() for p in sys.argv[1:4])
    end = '\n' if ours.endswith('\n') else ''
    base, ours, theirs = (t.rstrip('\n') for t in (base, ours, theirs))
    if not base or not ours.startswith(base) or not theirs.startswith(base):
        return 1
    mine = ours[len(base):]
    if not mine[:1].isspace() or not theirs[len(base):][:1].isspace() or mine.strip() in theirs:
        return 1
    joined = theirs + mine
    if len(joined) > STORE_TAKES:
        return 1
    sys.stdout.write(joined + end)
    return 0


if __name__ == '__main__':
    sys.exit(main())
