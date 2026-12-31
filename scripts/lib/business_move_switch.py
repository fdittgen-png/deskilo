# SPDX-License-Identifier: AGPL-3.0-or-later
"""The switch: a place on the new server, the last copy, letting go, the start, and the way back. See scripts/business_move.py.

Every step is one function of the database (migration business_lets_go), which decides; nothing is decided here. The operator proves who
they are with a pass from the app, taken with the second factor. A release and the code of a hand-back are typed, never an argument:
arguments stand in the list of processes and in the history of the shell. They are shown only after the commit of the step that lets go.
"""
import getpass
import json
import os
import pathlib
import sys

from lib.business_copy import CannotLook, Refused, literal, plain

PASS, LEFT = 'BUSINESS_MOVE_PASS', 'BUSINESS_MOVE_LEFT_FILE'
# A text of another server is never longer than this.
TEXT = 8000


def typed(question):
    """What a person types, unseen; from a pipe its next line."""
    try:
        return (getpass.getpass(question) if sys.stdin.isatty() else sys.stdin.readline()).strip()
    except EOFError:
        return ''


def the_pass():
    """The pass from the app, as SQL."""
    return literal(os.environ.get(PASS) or typed('The pass from the app (Diagnostics, Businesses, At rest): '))


def answer(talk, call):
    """What the function [call] of the database says. A refusal of it ends the step."""
    said = json.loads(talk.ask(f'select public.{call}::text;')[0])
    if 'refused' in said:
        raise Refused(f"{said['said']} ({said['refused']}, {said['reason']})")
    return said


def step(db, call):
    """Runs [call] in a transaction of its own. A refusal is committed as well: it may have counted a wrong code."""
    with db.talk() as talk:
        talk.ask('begin;')
        refusal = said = None
        try:
            said = answer(talk, call)
        except Refused as e:
            refusal = e
        try:
            talk.ask('commit;')
        except CannotLook as e:
            raise CannotLook(f'{e}, at the very end: call the same step again, it says what happened') from None
    if refusal:
        raise refusal
    return said


def make_place(db, business, name, country, key):
    """place: prints the text the owner agrees to on the old server."""
    said = step(db, f'business_move_place({the_pass()}, {literal(business)}, {literal(name)}, {literal(country)}, {literal(key)})')
    print('Give this line to the owner of the business. They agree to it in the app on the old server:')
    print(json.dumps(said, ensure_ascii=False, sort_keys=True))


def begin_last(db, business, place):
    """The last copy begins on the old server: what its manifest says of the move, with the SHA-256 of each member's code. No code
    ever comes here: each person reads the own one on the old server."""
    said = step(db, f'business_move_last_copy({the_pass()}, {literal(business)}, {literal(place)})')
    return {'business': said['business'], 'place': said['place'], 'server': said['server'], 'release': said['release'], 'people': said['people']}


def end_last(db, move, print_of_copy, rows, files):
    """The last copy lies whole in its folder: only from now on this server can let go."""
    step(db, f"business_move_copied({literal(move['business'])}, {literal(move['place'])}, {literal(move['release'])}, {literal(print_of_copy)}, {rows}, {files})")
    print(f"This is the last copy, for the place {move['place']}. Every older copy is worthless now.")
    print('This server must stand at the newest version before "release": what has left rests here for good. If it does not, wake the business, update, begin again.')


def figures(manifest):
    """How many rows and files a copy holds."""
    return sum(t['rows'] for t in manifest['tables'].values()), len(manifest['files'] or [])


def place_free(talk, manifest):
    """Refuses a copy whose place is not open here."""
    move = manifest['move']
    rooms = 'array[' + ', '.join(map(literal, manifest['businesses'])) + ']::uuid[]'
    problem = talk.ask(f"select public.business_move_place_problem({literal(move['place'])}, {literal(move['server'])}, {rooms});")[0]
    if problem:
        raise Refused(f'{problem}: nothing was written')


def take_place(talk, manifest, move_id, print_of_copy):
    """The copy takes its place, in the transaction that writes it."""
    move = manifest['move']
    rooms = 'array[' + ', '.join(map(literal, manifest['businesses'])) + ']::uuid[]'
    problem = talk.ask(f"select public.business_move_arrive({literal(move['place'])}, {literal(move['server'])}, {rooms}, {literal(move_id)}, "
                       f"{literal(print_of_copy)}, {literal(move['release'])});")[0]
    if problem:
        raise Refused(f'{problem}: nothing was written')


def print_receipt(manifest, print_of_copy):
    """The receipt with which the old server lets go."""
    rows, files = figures(manifest)
    print('Make a backup of this server now. Then give this receipt to the operator of the old server:')
    print(json.dumps({'format': 1, 'business': manifest['move']['business'], 'place': manifest['move']['place'], 'server': manifest['move']['server'], 'copy': print_of_copy,
                      'release': manifest['move']['release'], 'rows': rows, 'files': files}, sort_keys=True))


def left_file():
    """The operator's own file of the businesses this server let go. No restore of the database touches it."""
    return pathlib.Path(os.environ.get(LEFT) or '~/.deskilo/businesses-that-left.json').expanduser()


def read_left():
    """The entries of that file."""
    path = left_file()
    if not path.exists():
        return []
    try:
        held = json.loads(path.read_text())
        if type(held) is list and all(type(e) is dict and {'business', 'place', 'day', 'server'} <= set(e) for e in held):
            return held
    except ValueError:
        pass
    raise CannotLook(f'{path} is not the list of the businesses that left')


def note_left(entry):
    """Adds [entry] to the file, once for each place, whole or not at all."""
    path, held = left_file(), read_left()
    if any(e['place'] == entry['place'] for e in held):
        return
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    new = path.with_suffix('.new')
    with open(os.open(new, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), 'w') as file:
        json.dump([*held, entry], file, indent=1, sort_keys=True)
        file.flush()
        os.fsync(file.fileno())
    os.replace(new, path)


def release(db, receipt):
    """release: the old server lets the business go, for good; then shows what starts it. Asked again it shows the same."""
    try:
        said = json.loads(receipt) if len(receipt) <= TEXT else None
    except ValueError:
        said = None
    if type(said) is not dict or type(said.get('place')) is not str or type(said.get('business')) is not str:
        raise Refused('this is not a receipt, or not all of it')
    good = the_pass()
    done = step(db, f'business_move_let_go({good}, {literal(json.dumps(said))}::jsonb)')
    shown = step(db, f"business_move_release({good}, {literal(said['business'])}, {literal(said['place'])})")
    server = db.ask('select public.installation_id();')[0]
    note_left({'business': shown['business'], 'place': said['place'], 'day': shown['released_at'][:10], 'address': shown['address'], 'server': server})
    print(f"{plain(shown['name'])}: this server let it go on {done['released_at']}. Nobody writes to it here any more.")
    print(f'{left_file()} says so outside the database. Keep that file: a restored backup does not know it.')
    print(f"The release, for the operator of {plain(shown['address'])}:")
    print(shown['release'])


def start(db, place):
    """start: the business begins to work on the new server."""
    good = the_pass()
    said = step(db, f"business_move_start({good}, {literal(place)}, {literal(typed('The release from the old server: '))})")
    print(f"started on {said['started_at']}" + (': nothing was written now' if said['again'] else ': the business works here, and only here'))


def close_place(talk, place, good):
    """Closes the place in the transaction that takes the copy away."""
    return answer(talk, f'business_move_hand_back({good}, {literal(place)})')


def show_hand_back(db, place, good):
    """The code with which the old server may go on."""
    said = step(db, f'business_move_hand_back_code({good}, {literal(place)})')
    print('Handed back: the place is closed for good. The code with which the old server goes on:')
    print(said['code'])


def wake(db, business, place):
    """wake: the business goes on where it was, with the code of the hand-back."""
    good = the_pass()
    said = step(db, f"business_move_wake({good}, {literal(business)}, {literal(place)}, {literal(typed('The code of the hand-back: '))})")
    print(f"it goes on here since {said['ended_at']}" + (': nothing was written now' if said['again'] else ''))


def left(db):
    """left: compares the operator's file with the server. Returns 1 when a restore brought a business back that had left."""
    server = db.ask('select public.installation_id();')[0]
    held = [e for e in read_left() if e['server'] == server]
    known = literal(json.dumps([{'business': e['business'], 'place': e['place']} for e in held]))
    unknown = json.loads(db.ask(f'select public.business_move_left({known}::jsonb)::text;')[0])
    for e in held:
        if e['place'] in unknown:
            print(f"::error::business move: {plain(str(e['business']))} left on {plain(str(e['day']))} for {plain(str(e.get('address', '')))}, and this "
                  'server does not know it any more: put it to rest at once, or two servers write')
    if not unknown:
        print(f'{len(held)} business(es) left this server, and it knows of each')
    return 1 if unknown else 0
