# SPDX-License-Identifier: AGPL-3.0-or-later
"""A small storage service for the tests of scripts/business_move.py: the few questions that script asks, answered from a folder.

  python3 -B scripts/lib/storage_stand_in.py FOLDER KEY [DATABASE_URL]

Prints its address. A file lies at FOLDER/<bucket>/<its path, percent-encoded>. FOLDER/faults.json says what goes wrong, by name; FOLDER/calls
lists what was asked. With a database each file has its row in storage.objects, as in a real one."""
import datetime
import http.server
import json
import pathlib
import subprocess
import sys
from urllib.parse import quote, unquote

ROOT, KEY, DATABASE = pathlib.Path(sys.argv[1]), sys.argv[2], (sys.argv[3:] or [None])[0]
KINDS = {'bank-statements': ['application/octet-stream'], 'floor-plans': ['image/jpeg', 'image/png', 'image/webp'], 'invoice-originals': ['application/pdf']}


def row(sql):
    """Keeps the row of a file, if there is a database."""
    if DATABASE:
        subprocess.run(['psql', DATABASE, '-XqAt', '-v', 'ON_ERROR_STOP=1'], input=f"begin; select set_config('storage.allow_delete_query', 'true', true); {sql} commit;",
                       text=True, check=True, stdout=subprocess.DEVNULL)


def described(file):
    """What a list says of a file: its size, and when it was put."""
    info = file.stat()
    moment = datetime.datetime.fromtimestamp(info.st_mtime, datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%S.%f')
    return {'id': 'x', 'created_at': f'{moment}Z', 'updated_at': f'{moment}Z', 'metadata': {'size': info.st_size}}


class Answers(http.server.BaseHTTPRequestHandler):
    """One question at a time."""
    protocol_version = 'HTTP/1.1'

    def log_message(self, *_):
        """Says nothing: the test reads what the script says."""

    def _say(self, status, body, length=None, **headers):
        """Answers; a [length] other than that of the body breaks the connection."""
        body = body if isinstance(body, bytes) else json.dumps(body).encode()
        self.send_response(status)
        for name, value in {'Content-Length': str(length or len(body)), **headers}.items():
            self.send_header(name, value)
        self.end_headers()
        self.wfile.write(body)
        self.close_connection = length is not None

    def _ask(self):
        """Every question: the key first, then what goes wrong, then the answer."""
        body = self.rfile.read(int(self.headers.get('Content-Length') or 0))
        faults = json.loads((ROOT / 'faults.json').read_text()) if (ROOT / 'faults.json').exists() else {}
        with open(ROOT / 'calls', 'a') as calls:
            calls.write(f'{self.command} {self.path}\n')
        if self.headers.get('Authorization') != f'Bearer {KEY}' or self.headers.get('apikey') != KEY:
            return self._say(400, {'message': 'no'})
        if 'elsewhere' in faults:
            return self._say(302, b'', Location=faults['elsewhere'])
        _, _, _, what, *rest = self.path.split('/')
        if what == 'bucket':
            return self._say(200, {'id': rest[0], 'public': faults.get('public', False), 'file_size_limit': faults.get('limit', 5242880), 'allowed_mime_types': KINDS[rest[0]]})
        if rest[0] == 'list':
            return self._list(rest[1], json.loads(body), faults)
        bucket, name = rest[0], unquote('/'.join(rest[1:]))
        file = ROOT / bucket / quote(name, safe='')
        if self.command == 'POST':
            if file.exists():
                return self._say(400, {'statusCode': '409', 'error': 'Duplicate'})
            if faults.get('full') == sum(f.is_file() for f in ROOT.glob('*/*')):
                return self._say(500, {'message': 'full'})
            file.parent.mkdir(exist_ok=True)
            file.write_bytes(body + (b'x' if 'spoils' in faults else b''))
            with open(ROOT / 'kinds', 'a') as kinds:
                kinds.write(f"{self.headers['Content-Type']}\n")
            row(f"insert into storage.objects (bucket_id, name) values ('{bucket}', '{name.replace(chr(39), chr(39) * 2)}');")
            return self._say(200, {'Key': name})
        if self.command == 'DELETE':
            for name in json.loads(body)['prefixes']:
                (ROOT / bucket / quote(name, safe='')).unlink(missing_ok=True)
                row(f"delete from storage.objects where bucket_id = '{bucket}' and name = '{name.replace(chr(39), chr(39) * 2)}';")
            return self._say(200, [])
        if not file.exists():
            return self._say(400, {'statusCode': '404'})
        held = file.read_bytes()
        # Uploads that end while files are read: once, or again and again.
        for late, content in faults.get('arrives', {}).items() if bucket == 'floor-plans' else ():
            (ROOT / bucket / quote(late, safe='')).write_text(content + ('' if 'once' in faults else str(datetime.datetime.now())))
        if 'once' in faults and bucket == 'floor-plans':
            (ROOT / 'faults.json').unlink()
        if faults.get('short') in name.split('/'):
            return self._say(200, held[:-1], len(held))
        return self._say(200, held + (b'more' if faults.get('longer') in name.split('/') else b''))

    def _list(self, bucket, asked, faults):
        """One page of a folder: files with their size, folders without an id. It gives two at most, however many are asked for."""
        names = sorted(unquote(f.name) for f in (ROOT / bucket).iterdir()) if (ROOT / bucket).is_dir() else []
        inside = [n[len(asked['prefix']):] for n in names if n.startswith(asked['prefix'])]
        found = [{'name': n, **described(ROOT / bucket / quote(asked['prefix'] + n, safe=''))} for n in inside if '/' not in n]
        found += [{'name': n, 'id': None, 'metadata': None} for n in sorted({n.split('/')[0] for n in inside if '/' in n})]
        found += [{'name': n, 'id': 'x', 'created_at': '2026-01-01T00:00:00Z', 'updated_at': '2026-01-01T00:00:00Z', 'metadata': {'size': 1}} for n in faults.get('named', [])]
        self._say(200, found[asked['offset']:asked['offset'] + min(2, asked['limit'])])

    do_GET = do_POST = do_DELETE = _ask


server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Answers)
print(f'http://127.0.0.1:{server.server_port}', flush=True)
server.serve_forever()
