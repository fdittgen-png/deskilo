# SPDX-License-Identifier: AGPL-3.0-or-later
"""The storage service of one server, and which paths a business may have there. See scripts/business_move.py for how the steps are called.

The address and the service key are read from the environment only. The key goes to that address and nowhere else: over https, or http on
this machine, and an answer that leads elsewhere is a failure. Nothing the service answers is trusted: a path is looked at before it is
used, a file is counted and summed while it passes, and what is said about a failure names a bucket at most, never a path.
"""
from collections import defaultdict
from datetime import datetime, timezone
import hashlib
import http.client
import json
import os
import re
import time
from urllib.parse import quote, urlsplit

from lib.business_copy import CannotLook

ADDRESS, KEY = 'BUSINESS_MOVE_STORAGE_URL', 'BUSINESS_MOVE_SERVICE_KEY'
# The buckets in which the first folder is a business. In avatars it is a person: nothing there belongs to a business.
BUCKETS = ('bank-statements', 'floor-plans', 'invoice-originals')
CHUNK, PAGE, DEEP, MOST, ANSWER = 1 << 16, 100, 8, 1_000_000, 16_000_000
# How a file of each kind begins. The kind is never taken from a copy.
BEGINS = {b'\x89PNG': 'image/png', b'\xff\xd8\xff': 'image/jpeg', b'RIFF': 'image/webp', b'%PDF': 'application/pdf'}


def good_path(bucket, path, rooms):
    """Whether [path] names a file below the folder of one of the [rooms]. A percent sign is refused as well: a server that decodes twice
    would read something else in it."""
    if bucket not in BUCKETS or type(path) is not str or not path.isprintable() or re.search(r'[%\\]', path) or len(path.encode()) > 1024:
        return False
    first, *rest = path.split('/')
    return first in rooms and bool(rest) and not any(part in ('', '.', '..') for part in rest)


def moment_of(text):
    """The moment that [text] says, as a database or a storage service writes one in universal time."""
    said = re.fullmatch(r'(\d{4}-\d\d-\d\d)[T ](\d\d:\d\d:\d\d)(?:\.(\d{1,6})\d*)?(?:Z|\+00(?::?00)?)', text)
    if not said:
        raise ValueError('no moment')
    return datetime.strptime(f"{said[1]} {said[2]}.{said[3] or '0'}", '%Y-%m-%d %H:%M:%S.%f').replace(tzinfo=timezone.utc)


def kind_of(head, kinds):
    """The kind of a file that begins with [head], out of the [kinds] its bucket takes: the one its first bytes say, else the first."""
    said = [kind for begin, kind in BEGINS.items() if head.startswith(begin) and kind in kinds]
    return (said or kinds or ['application/octet-stream'])[0]


class Again(Exception):
    """An answer that did not come whole: worth another try where asking twice changes nothing."""


class Service:
    """The storage service of the server at [address], asked with the service [key]."""

    def __init__(self, address, key):
        try:
            parts = urlsplit(address)
            here = parts.hostname in ('127.0.0.1', '::1', 'localhost')
            good = (parts.scheme == 'https' or parts.scheme == 'http' and here) and parts.hostname and parts.netloc.count('@') == 0
            self.port = parts.port
        except ValueError:
            good = False
        if not good or parts.path not in ('', '/') or parts.query or parts.fragment:
            raise CannotLook(f'{ADDRESS} is not the https address of a server, such as https://name.example')
        if not re.fullmatch(r'[\x21-\x7e]+', key):
            raise CannotLook(f'{KEY} is not a service key')
        self.host, self.kind, self.connection = parts.hostname, parts.scheme, None
        self.head = {'apikey': key, 'Authorization': f'Bearer {key}'}

    @staticmethod
    def of_environment():
        """The service the environment names, or None without the two values. One without the other is a mistake."""
        address, key = os.environ.get(ADDRESS, ''), os.environ.get(KEY, '')
        if bool(address) != bool(key):
            raise CannotLook(f'{ADDRESS} and {KEY} belong together: one of them is missing')
        return Service(address, key) if address else None

    def _drop(self):
        """Ends the connection; the next question opens a new one."""
        if self.connection:
            self.connection.close()
        self.connection = None

    def _call(self, method, path, take, body=None, headers=None, tries=3):
        """Asks once, or [tries] times when the connection breaks, and gives the answer to [take]. http.client follows no redirect."""
        said = ''
        for turn in range(tries):
            if turn:
                time.sleep(turn)
            try:
                make = http.client.HTTPSConnection if self.kind == 'https' else http.client.HTTPConnection
                self.connection = self.connection or make(self.host, self.port, timeout=120)
                self.connection.request(method, f'/storage/v1/{path}', body, {**self.head, **(headers or {})})
                answer = self.connection.getresponse()
                if answer.status == 429 or answer.status >= 500:
                    raise Again(f'it answered {answer.status}')
                if answer.status != 200:
                    raise CannotLook(f'the storage service refused ({answer.status}): is {ADDRESS} its address, and {KEY} its service key?')
                taken = take(answer)
                if not answer.isclosed():
                    self._drop()
                return taken
            except (OSError, http.client.HTTPException, Again) as e:
                self._drop()
                said = str(e) if isinstance(e, Again) else type(e).__name__
            except BaseException:
                self._drop()
                raise
        raise CannotLook(f'the storage service was not reached, or the connection broke: {said}')

    def _json(self, method, path, body=None):
        """The answer to a question as JSON. Asked for twice it says the same."""
        def take(answer):
            """Reads a bounded answer."""
            text = answer.read(ANSWER + 1)
            try:
                return json.loads(text) if len(text) <= ANSWER else None
            except (ValueError, RecursionError):
                return None
        return self._call(method, path, take, body and json.dumps(body).encode(), {'Content-Type': 'application/json'})

    def buckets(self):
        """Per bucket of a business: how many bytes a file may have and which kinds it takes. A public bucket is none for a business."""
        found = {}
        for bucket in BUCKETS:
            said = self._json('GET', f'bucket/{bucket}')
            try:
                limit, kinds = said['file_size_limit'], sorted(said['allowed_mime_types'] or [])
                if said['id'] != bucket or said['public'] is not False or not (limit is None or type(limit) is int):
                    raise ValueError
            except (TypeError, KeyError, ValueError):
                raise CannotLook(f'the bucket {bucket} is open to everybody, or its description is not whole') from None
            found[bucket] = [limit, kinds]
        return found

    def listing(self, rooms):
        """Every file below the folders of the [rooms]: bucket and path, with its size and the
        moment it was put or replaced. Asked page by page until one is empty, because a
        server may give fewer than were asked for."""
        found = {}
        for bucket in BUCKETS:
            folders = [(room, 0) for room in rooms]
            while folders:
                folder, depth = folders.pop()
                offset = 0
                while page := self._json('POST', f'object/list/{bucket}', {
                        'prefix': f'{folder}/', 'limit': PAGE, 'offset': offset, 'sortBy': {'column': 'name', 'order': 'asc'}}):
                    if type(page) is not list:
                        raise CannotLook(f'the list of {bucket} is not one')
                    for entry in page:
                        self._entry(found, folders, rooms, bucket, folder, depth, entry)
                    offset += len(page)
                    if offset > MOST or len(found) > MOST or len(folders) > MOST:
                        raise CannotLook(f'the list of {bucket} does not end')
                if page != []:
                    raise CannotLook(f'the list of {bucket} is not whole')
        return found

    @staticmethod
    def _entry(found, folders, rooms, bucket, folder, depth, entry):
        """Takes one entry of a list: a file into [found], a folder into [folders]."""
        try:
            path, size = f"{folder}/{entry['name']}", None if entry['id'] is None else entry['metadata']['size']
            put = None if size is None else moment_of(entry.get('updated_at') or entry['created_at'])
            good = type(entry['name']) is str and '/' not in entry['name'] and good_path(bucket, path, rooms) and depth < DEEP
        except (TypeError, KeyError, ValueError):
            good = False
        if not good or not (size is None or type(size) is int and size >= 0):
            raise CannotLook(f'the list of {bucket} names something that is no file of this business')
        if size is None:
            folders.append((path, depth + 1))
        else:
            found[bucket, path] = size, put

    def fetch(self, bucket, path, size, file=None):
        """Reads a file of [size] bytes, into [file] if there is one. Returns its SHA-256, or None when it has another length."""
        def take(answer):
            """Counts and sums what comes, never more than one byte too many."""
            digest, count = hashlib.sha256(), 0
            if file:
                file.seek(0)
                file.truncate()
            while chunk := answer.read(min(CHUNK, size + 1 - count)):
                digest.update(chunk)
                count += len(chunk)
                if file:
                    file.write(chunk)
            told = answer.getheader('Content-Length')
            if count < size and told != str(count):
                raise Again('a file came in part')
            return digest.hexdigest() if count == size else None
        return self._call('GET', f'object/{bucket}/{quote(path)}', take)

    def put(self, bucket, path, file, size, kind):
        """Writes a new file. One that is there already is never written over: the service refuses it."""
        self._call('POST', f'object/{bucket}/{quote(path)}', lambda answer: answer.read(ANSWER), file,
                   {'Content-Type': kind, 'Content-Length': str(size), 'x-upsert': 'false'}, tries=1)

    def remove(self, files):
        """Takes away the [files], each a bucket and a path."""
        by_bucket = defaultdict(list)
        for bucket, path in files:
            by_bucket[bucket].append(path)
        for bucket, paths in by_bucket.items():
            for n in range(0, len(paths), PAGE):
                self._json('DELETE', f'object/{bucket}', {'prefixes': paths[n:n + PAGE]})
