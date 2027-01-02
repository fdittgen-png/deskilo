#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Copies one business to a folder, says whether that copy fits on another server, and writes it in there, at rest.

  BUSINESS_MOVE_DATABASE_URL=... python3 -B scripts/business_move.py out BUSINESS_ID FOLDER
  BUSINESS_MOVE_DATABASE_URL=... python3 -B scripts/business_move.py look FOLDER [--owner USER_ID] [--example-people FILE]
  BUSINESS_MOVE_DATABASE_URL=... python3 -B scripts/business_move.py in FOLDER --owner USER_ID [--example-people FILE]
  BUSINESS_MOVE_DATABASE_URL=... python3 -B scripts/business_move.py clear MOVE_ID [--folder FOLDER | --leave-files]
  BUSINESS_MOVE_DATABASE_URL=... python3 -B scripts/business_move.py clear-files FOLDER

The switch, in this order (docs/guides/OPERATIONS.md, "Moving a business to another server"):

  new server   place BUSINESS_ID --name NAME --country XX --key PUBLISHABLE_KEY
  old server   out BUSINESS_ID FOLDER --last PLACE_ID
  new server   in FOLDER --owner USER_ID
  old server   release RECEIPT
  new server   start PLACE_ID                              or   hand-back PLACE_ID [--folder FOLDER | --leave-files]
  old server                                                    wake BUSINESS_ID PLACE_ID
  old server   left        after a restore: does the server know of every business that left it?

These steps ask for the pass from the app, which holds for 15 minutes; BUSINESS_MOVE_PASS may hold it instead.

The files (plans, pictures, bank statements, invoices) go through the storage service of the same server. Its address and its service key
are read from BUSINESS_MOVE_STORAGE_URL and BUSINESS_MOVE_SERVICE_KEY; without them out copies the rows only and says so.

The address of the database is read from the environment only and never said. For a database in a container beside it:
  --psql 'docker exec -i NAME psql -U postgres -d DATABASE'

out reads in one snapshot and writes a new folder for its owner only. What travels stands in the pgTAP file that
scripts/lib/business_copy.py names; keys, codes and devices do not. The folder then holds personal data in plain text. If the
run is stopped or breaks off, it removes the folder; a copy without its manifest is not one.
look writes nothing anywhere, and trusts nothing in the folder: it may come from somebody else. --owner is the user id of the owner's sign-in on the server looked at.

in writes the copy in one transaction, or nothing. Afterwards the business lies there complete and at rest: no person and no job writes
to it and nothing is sent in its name. The old server is not touched and goes on: a copy that was made for no place is a rehearsal and can never start. Called
again it compares and writes nothing. The files go first and the rows last: a run that breaks off leaves at most files that no business
owns, and the next one goes on with them. clear takes such a business away again, after its name was typed, and no other; then its
files. A copy that was made for a place is handed back by that, and the place is closed for good. clear-files takes away the files of a copy whose rows never came.

--example-people is for a made-up business that is only looked at: a file with one line for each invented member, the old user id and the
new one. Every one of these accounts must end in .invalid, .test or .example, and the copy must be one for no place. The members of a real
business confirm with their own codes instead.

out and in each write a sheet for the owner into the folder, a page of counts, sums and last numbers without a name of a person:
owner-sheet-old-server.txt and owner-sheet-new-server.txt. in stops when a figure on it is not that of the old server.

Exit 0: the copy is made, it fits, or it is in. 1: no, and the lines say why. 2: it could not look, so nothing is proven.
The steps stand in scripts/lib/business_move_out.py, business_move_look.py, business_move_in.py,
business_move_clear.py and business_move_switch.py, the files in business_move_files.py and business_files.py.
"""
import argparse
import sys
import uuid

from lib.business_copy import Database, exit_of, stop_cleanly
from lib.business_move_clear import clear, files_away, hand_back
from lib.business_move_in import bring
from lib.business_move_look import look
from lib.business_move_out import out
from lib.business_move_switch import left, make_place, release, start, wake


def main():
    """Reads the arguments, does the step and turns its end into the exit."""
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    steps = parser.add_subparsers(dest='step', required=True)
    first = steps.add_parser('out', help='copy a business to a new folder')
    first.add_argument('business', type=uuid.UUID)
    first.add_argument('folder')
    first.add_argument('--last', type=uuid.UUID, metavar='PLACE_ID', help='the last copy, for this place on the new server')
    second = steps.add_parser('look', help='say whether a copy fits on the server')
    second.add_argument('folder')
    second.add_argument('--owner', type=uuid.UUID, help="the user id of the owner's sign-in there")
    third = steps.add_parser('in', help='write a copy into the server, at rest')
    third.add_argument('folder')
    third.add_argument('--owner', type=uuid.UUID, required=True, help="the user id of the owner's sign-in there")
    for step in (second, third):
        step.add_argument('--example-people', metavar='FILE', help='the sign-ins of made-up members, old and new, one pair in a line')
    fourth = steps.add_parser('clear', help='take away a business that came in and never started')
    fourth.add_argument('move', type=uuid.UUID)
    way = fourth.add_mutually_exclusive_group()
    way.add_argument('--folder', help='the copy it came from: its files are taken away as well')
    way.add_argument('--leave-files', action='store_true', help='take the rows away and leave the files')
    fifth = steps.add_parser('clear-files', help='take away the files of a copy whose rows never came')
    fifth.add_argument('folder')
    sixth = steps.add_parser('place', help='new server: make a place for one business')
    sixth.add_argument('business', type=uuid.UUID)
    for word, said in (('name', 'the name of this server'), ('country', 'the country it stands in, two capitals'), ('key', 'its publishable key')):
        sixth.add_argument(f'--{word}', required=True, help=said)
    seventh = steps.add_parser('release', help='old server: let the business go, for good')
    seventh.add_argument('receipt', help='the receipt the new server printed')
    eighth = steps.add_parser('start', help='new server: start the business with the release')
    ninth = steps.add_parser('wake', help='old server: go on with the code of the hand-back')
    tenth = steps.add_parser('hand-back', help='new server: give the copy back and close the place')
    ninth.add_argument('business', type=uuid.UUID)
    for step in (eighth, ninth, tenth):
        step.add_argument('place', type=uuid.UUID)
    back = tenth.add_mutually_exclusive_group()
    back.add_argument('--folder', help='the copy it came from: its files are taken away as well')
    back.add_argument('--leave-files', action='store_true', help='take the rows away and leave the files')
    last = steps.add_parser('left', help='old server: after a restore, compare it with the file of the businesses that left')
    for step in (first, second, third, fourth, fifth, sixth, seventh, eighth, ninth, tenth, last):
        step.add_argument('--psql', help='the whole command that reaches a database beside this script, instead of the address')
    args = parser.parse_args()
    stop_cleanly()
    return exit_of('business move', lambda: do(args))


def do(args):
    """Does the step the arguments name."""
    db = Database(args.psql)
    if args.step == 'out':
        out(db, str(args.business), args.folder, args.last and str(args.last))
        return 0
    if args.step == 'left':
        return left(db)
    if args.step == 'hand-back':
        return hand_back(db, str(args.place), args.folder, args.leave_files)
    if args.step in ('place', 'release', 'start', 'wake'):
        {'place': lambda: make_place(db, str(args.business), args.name, args.country, args.key), 'release': lambda: release(db, args.receipt),
         'start': lambda: start(db, str(args.place)), 'wake': lambda: wake(db, str(args.business), str(args.place))}[args.step]()
        return 0
    if args.step == 'in':
        return bring(db, args.folder, str(args.owner), args.example_people)
    if args.step == 'clear':
        return clear(db, str(args.move), args.folder, args.leave_files)
    if args.step == 'clear-files':
        return files_away(db, args.folder)
    return look(db, args.folder, args.owner and str(args.owner), args.example_people)


if __name__ == '__main__':
    sys.exit(main())
