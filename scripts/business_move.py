#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Copies one business to a folder, says whether that copy fits on another server, and writes it in there, at rest.

  BUSINESS_MOVE_DATABASE_URL=... python3 -B scripts/business_move.py out BUSINESS_ID FOLDER
  BUSINESS_MOVE_DATABASE_URL=... python3 -B scripts/business_move.py look FOLDER [--owner USER_ID]
  BUSINESS_MOVE_DATABASE_URL=... python3 -B scripts/business_move.py in FOLDER --owner USER_ID
  BUSINESS_MOVE_DATABASE_URL=... python3 -B scripts/business_move.py clear MOVE_ID

The address of the database is read from the environment only and never said. For a database in a container beside it:
  --psql 'docker exec -i NAME psql -U postgres -d DATABASE'

out reads in one snapshot and writes a new folder for its owner only. What travels stands in the pgTAP file that
scripts/lib/business_copy.py names; keys, codes and devices do not. The folder then holds personal data in plain text. If the
run is stopped or breaks off, it removes the folder; a copy without its manifest is not one.
look writes nothing anywhere, and trusts nothing in the folder: it may come from somebody else. --owner is the user id of the owner's sign-in on the server looked at.

in writes the copy in one transaction, or nothing. Afterwards the business lies there complete and at rest: no person and no job writes
to it and nothing is sent in its name. The old server is not touched and goes on: until the switch exists this is a rehearsal. Called
again it compares and writes nothing. clear takes such a business away again, after its name was typed, and no other.

Exit 0: the copy is made, it fits, or it is in. 1: no, and the lines say why. 2: it could not look, so nothing is proven.
The steps stand in scripts/lib/business_move_out.py, business_move_look.py, business_move_in.py and
business_move_clear.py.
"""
import argparse
import sys
import uuid

from lib.business_copy import CannotLook, Database, Interrupted, Refused, plain, stop_cleanly
from lib.business_move_clear import clear
from lib.business_move_in import bring
from lib.business_move_look import look
from lib.business_move_out import out


def main():
    """Reads the arguments, does the step and turns its end into the exit."""
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    steps = parser.add_subparsers(dest='step', required=True)
    first = steps.add_parser('out', help='copy a business to a new folder')
    first.add_argument('business', type=uuid.UUID)
    first.add_argument('folder')
    second = steps.add_parser('look', help='say whether a copy fits on the server')
    second.add_argument('folder')
    second.add_argument('--owner', type=uuid.UUID, help="the user id of the owner's sign-in there")
    third = steps.add_parser('in', help='write a copy into the server, at rest')
    third.add_argument('folder')
    third.add_argument('--owner', type=uuid.UUID, required=True, help="the user id of the owner's sign-in there")
    fourth = steps.add_parser('clear', help='take away a business that came in and never started')
    fourth.add_argument('move', type=uuid.UUID)
    for step in (first, second, third, fourth):
        step.add_argument('--psql', help='the whole command that reaches a database beside this script, instead of the address')
    args = parser.parse_args()
    stop_cleanly()
    try:
        db = Database(args.psql)
        if args.step == 'out':
            out(db, str(args.business), args.folder)
            return 0
        if args.step == 'in':
            return bring(db, args.folder, str(args.owner))
        if args.step == 'clear':
            return clear(db, str(args.move))
        return look(db, args.folder, args.owner and str(args.owner))
    except Refused as e:
        for line in e.args:
            print(f'::error::business move: {plain(line)}')
        return 1
    except CannotLook as e:
        print(f'::error::business move: could not do it: {plain(e)}')
    except Interrupted:
        print('::error::business move: stopped')
    except Exception as e:  # the text of an unknown error may hold a value of the business
        print(f'::error::business move: could not do it: {type(e).__name__}')
    return 2


if __name__ == '__main__':
    sys.exit(main())
