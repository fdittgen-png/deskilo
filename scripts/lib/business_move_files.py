# SPDX-License-Identifier: AGPL-3.0-or-later
"""The files of a business in each step of scripts/business_move.py: out fetches them, look compares them, in brings them before the rows,
clear takes them away after the rows. A file lies in the folder of the copy under a number of its own; the manifest says what it is.
A path may hold the name of a person, so only buckets, columns and counts are said; MISSING lists the paths."""
from collections import Counter
from datetime import timedelta
import hashlib
import shutil
import time

from lib.business_copy import CannotLook, Refused, as_data, field, value
from lib.business_files import ADDRESS, BUCKETS, CHUNK, KEY, Service, kind_of, moment_of
from lib.business_ids import ids

MISSING = 'files_missing.txt'
# What the disk keeps free beside the files: for the rows, and for whoever else writes there.
SPARE, MANY = 500_000_000, 5000
# How often the list is asked for again, and how long an address for an upload is good for that was given before a rest.
ROUNDS, UPLOAD_ENDS = 4, timedelta(hours=2)


def called(number):
    """The name of a file in the folder of a copy."""
    return f'{number:06d}'


def named(rule, folder, tables):
    """Every file that a row of the copy names: its column, bucket and path. A print names the file that lies under it."""
    for how, names, bucket, _ in rule.paths:
        for name in names.split(', ') if how in ('path', 'print') else ():
            table, column = name.split('.')
            if not tables.get(table, {}).get('rows'):
                continue
            columns, seen = tables[table]['columns'], set()
            if column not in columns:
                raise CannotLook(f'{name} is not in the copy: use the script of the same version as the server')
            with open(folder / 'tables' / f'{table}.copy', encoding='utf-8', newline='\n') as file:
                for line in file:
                    fields = line.rstrip('\n').split('\t')
                    path = value(fields[columns.index(column)])
                    if path and how == 'print':
                        path = f"{value(fields[columns.index('workspace_id')])}/{path}"
                    if path and path not in seen:
                        seen.add(path)
                        yield name, bucket, path


def without_file(rule, folder, tables, files):
    """The files that rows name and the copy does not have, as named gives them."""
    held = {(f['bucket'], f['path']) for f in files}
    return [(name, bucket, path) for name, bucket, path in named(rule, folder, tables) if (bucket, path) not in held]


def said_missing(missing):
    """One line for each column whose rows name files that are not there."""
    return [f'{name}: {n} file(s) that its rows name are not on the old server' for name, n in sorted(Counter(m[0] for m in missing).items())]


def enough_room(service, rooms, folder):
    """Refuses before anything is copied when the disk does not hold the files."""
    needed, free = sum(size for size, _ in service.listing(rooms).values()), shutil.disk_usage(folder).free
    if needed + SPARE > free:
        raise Refused(f'the disk has {free} bytes free; the files need {needed}, and {SPARE} have to stay free')


def fetch_all(service, rooms, folder, counted, buckets):
    """Fetches every file of the business into the folder. [counted] is how many the database has in each bucket: another number means
    that the address is that of another server. [buckets] says which kinds each takes. At the end the server is asked for its list once
    more: a file that came or changed meanwhile is fetched again, until two lists are the same. Returns the entries of the manifest, the
    last list, and when that list was begun."""
    listing, began = service.listing(rooms), time.monotonic()
    if Counter(bucket for bucket, _ in listing) != Counter(counted):
        raise CannotLook(f'the storage service does not show the files the database counts: {ADDRESS} is another server, or files are being '
                         'written, then start again, or one lies in a folder that spells the id of the business otherwise')
    (folder / 'files').mkdir(mode=0o700)
    files, read, short = {}, {}, 'files are being written'
    for _ in range(ROUNDS):
        for bucket, path in sorted(file for file in listing if read.get(file) != listing[file]):
            size, number = listing[bucket, path][0], files.setdefault((bucket, path), {'number': len(files)})['number']
            with open(folder / 'files' / called(number), 'w+b') as file:
                digest = service.fetch(bucket, path, size, file)
                file.seek(0)
                kind = kind_of(file.read(16), buckets[bucket][1])
            if digest is None:
                short = f'a file of {bucket} is not as long as the list says'
                continue
            read[bucket, path] = listing[bucket, path]
            files[bucket, path] = {'number': number, 'bucket': bucket, 'path': path, 'size': size, 'type': kind, 'sha256': digest}
        began, again = time.monotonic(), service.listing(rooms)
        if not set(files) <= set(again):
            raise CannotLook('a file went away while the files were read: start again')
        listing = again
        if read == listing:
            held = sorted(files.values(), key=lambda f: f['number'])
            return [{k: v for k, v in f.items() if k != 'number'} for f in held], listing, began
    raise CannotLook(f'{short}, or files are being written all the time: start again')


def after_the_rest(listing, at_rest, now):
    """What to say of a business at rest at the moment [now]: the files that came or changed after its rest began, and whether more may
    come. An upload that was allowed before the rest is not asked about again when it ends."""
    since, lines = {r['business']: moment_of(r['since']) for r in at_rest}, []
    late = Counter(bucket for (bucket, path), (_, put) in listing.items() if put > since.get(path.split('/')[0], put))
    for bucket, n in sorted(late.items()):
        lines.append(f'{bucket}: {n} file(s) came or changed after the rest began; they are in the copy as they are now')
    if since and moment_of(now) - max(since.values()) < UPLOAD_ENDS:
        lines.append('the rest began less than two hours ago: an upload allowed before it may still arrive, so make the last copy later')
    return lines


def note_missing(rule, folder, tables, files):
    """Writes the paths that rows name and that are not there into a file of the folder. Returns what to say."""
    missing = without_file(rule, folder, tables, files)
    if missing:
        with open(folder / MISSING, 'x', encoding='utf-8') as file:
            file.writelines(f'{name}\t{bucket}\t{field(path)}\n' for name, bucket, path in missing)
    return [*said_missing(missing), *([f'their paths stand in {MISSING} in the folder'] if missing else [])]


def summed(path):
    """The size and the SHA-256 of a file on the disk."""
    digest, size = hashlib.sha256(), 0
    with open(path, 'rb') as file:
        while chunk := file.read(CHUNK):
            digest.update(chunk)
            size += len(chunk)
    return size, digest.hexdigest()


def whole_files(folder, files, regular):
    """Refuses a copy whose files are not exactly those of its manifest. [regular] refuses what is no plain file."""
    place = folder / 'files'
    there = sorted(f.name for f in place.iterdir()) if place.is_dir() and not place.is_symlink() else []
    if there != [called(n) for n in range(len(files))]:
        raise CannotLook('the files of the business are not those the manifest counts: make a new copy')
    for number, f in enumerate(files):
        if regular(place / called(number)) != f['size'] or summed(place / called(number)) != (f['size'], f['sha256']):
            raise CannotLook(f"a file of {f['bucket']} is not as it was copied: make a new copy")


def service_for(files):
    """The storage service of the server at hand, or None when the copy has no files."""
    service = Service.of_environment() if files else None
    if files and not service:
        raise CannotLook(f'the copy holds {len(files)} files: {ADDRESS} and {KEY} of this server have to be given')
    return service


def compared(service, copy):
    """Compares the files of the copy with what lies at their paths. Returns the numbers of those that are there, and of those whose path
    has other content; and how many files lie there that the copy does not know."""
    there = service.listing(copy.manifest['businesses'])
    same, other = [], []
    for number, f in enumerate(copy.held):
        size, _ = there.pop((f['bucket'], f['path']), (None, None))
        if size is not None:
            equal = size == f['size'] and service.fetch(f['bucket'], f['path'], size) == f['sha256']
            (same if equal else other).append(number)
    return same, other, len(there)


def files_fit(service, copy):
    """What keeps the files from this server, and what is good to know."""
    here, there, missing = copy.manifest['buckets'], service.buckets(), []
    for bucket in BUCKETS:
        if here.get(bucket) != there[bucket]:
            missing.append(f'the bucket {bucket} has other limits of size or kind than on the old server')
        limit = there[bucket][0]
        large = sum(f['bucket'] == bucket and limit is not None and f['size'] > limit for f in copy.held)
        if large:
            missing.append(f'{bucket}: {large} file(s) are larger than the bucket takes')
    same, other, more = compared(service, copy)
    for bucket, n in sorted(Counter(copy.held[number]['bucket'] for number in other).items()):
        missing.append(f'{bucket}: {n} path(s) are taken there by a file with other content; nothing is written over')
    notes = [f'{len(same)} file(s) of the copy are there already'] if same else []
    return missing, notes + ([f'{more} file(s) lie in its folder there that the copy does not know'] if more else [])


def in_database(db, files):
    """How many of the [files] the database knows. The rows of the storage service lie in it, so this ties the two addresses together."""
    count = 0
    for n in range(0, len(files), MANY):
        chunk = [[f['bucket'], f['path']] for f in files[n:n + MANY]]
        count += int(db.ask(f"select count(*) from storage.objects o join jsonb_array_elements({as_data(chunk)}) w(v) "
                            "on o.bucket_id = w.v ->> 0 and o.name = w.v ->> 1;")[0])
    return count


def owned(db, rooms):
    """Whether a business of this server has the id of one of the [rooms], and with it their folder."""
    return int(db.ask(f'select count(*) from public.workspaces where id = any({ids(rooms)});')[0]) > 0


def bring_files(db, service, copy, finished):
    """Writes the files that are not there yet and reads each one back. After a break it goes on with those that are missing. When the move
    is [finished] it only compares. Nothing but files below a folder no business owns is left when it ends early."""
    if not finished and owned(db, copy.manifest['businesses']):
        raise Refused('a business of this server owns the folder of these files: nothing was written')
    same, other, _ = compared(service, copy)
    if other or finished and len(same) != len(copy.held):
        raise Refused(f'{len(copy.held) - len(same) if finished else len(other)} file(s) of the business are not as in the copy: nothing was written')
    kinds, there, first = {b: k for b, (_, k) in service.buckets().items()}, set(same), True
    for number, f in enumerate(copy.held):
        if number in there:
            continue
        with open(copy.folder / 'files' / called(number), 'rb') as file:
            kind = kind_of(file.read(16), kinds[f['bucket']])
            file.seek(0)
            service.put(f['bucket'], f['path'], file, f['size'], kind)
        if first and in_database(db, [f]) != 1:
            service.remove([(f['bucket'], f['path'])])
            raise Refused(f'{ADDRESS} is not the server of the database: nothing was kept')
        first = False
        if service.fetch(f['bucket'], f['path'], f['size']) != f['sha256']:
            raise CannotLook(f"a file of {f['bucket']} did not arrive as it was sent: remove the files with clear-files, then try again")
    if in_database(db, copy.held) != len(copy.held):
        raise Refused(f'the database does not know every file: is {ADDRESS} its server?')
    return len(copy.held) - len(same)


def files_of(db, rooms):
    """How many files the database counts below the folders of the [rooms]."""
    return int(db.ask(f"select count(*) from storage.objects where bucket_id in ({', '.join(repr(b) for b in BUCKETS)}) "
                      f"and split_part(name, '/', 1) = any(select r::text from unnest({ids(rooms)}) r);")[0])


def clear_files(db, service, copy):
    """Takes away the files of the copy, and no other, while no business of this server owns their folder. Called again it goes on."""
    if not copy.held:
        print('the copy holds no files: nothing was taken away')
        return 0
    rooms = copy.manifest['businesses']
    same, other, more = compared(service, copy)
    if owned(db, rooms):
        raise Refused('a business of this server owns the folder of these files: nothing was taken away')
    files = [(copy.held[n]['bucket'], copy.held[n]['path']) for n in same]
    service.remove(files)
    left = service.listing(rooms)
    if any(f in left for f in files):
        raise CannotLook('some files are still there: call it again')
    print(f'taken away: {len(files)} file(s) of the copy' + (f'; {more} that the copy does not know stay' if more else ''))
    if other:
        raise Refused(f'{len(other)} path(s) hold other content than the copy: they stay')
    return 0
