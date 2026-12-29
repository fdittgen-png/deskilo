// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The files of a business on their way to another server (scripts/lib/business_files.py and business_move_files.py), against a small
// storage service on this machine (storage_stand_in.py) and without a database: the questions to it are answered from the same folder.
// That the script does so with two databases is shown by scripts/business_move_in_check.sh.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _room = '00000000-0000-4000-8000-000000000001';
const _key = 'service-key-of-the-test';

/// What every program starts with: two servers, a copy made of the first, a database that counts the files of its server.
const _start = r'''
import base64, json, os, pathlib, re, sys
sys.path.insert(0, 'scripts')
from urllib.parse import quote, unquote
from lib import business_move_files as steps
from lib.business_copy import CannotLook, Refused, lists
from lib.business_files import Service, good_path
from lib.business_move_look import regular
old, new, place = map(pathlib.Path, sys.argv[1:4])
room = '00000000-0000-4000-8000-000000000001'
class Db:
    def __init__(self, root, owned=0): self.root, self.owned = root, owned
    def ask(self, sql):
        if 'public.workspaces' in sql: return [str(self.owned)]
        wanted = json.loads(base64.b64decode(re.search(r"decode\('([^']+)'", sql)[1]))
        return [str(sum((self.root / b / quote(p, safe='')).exists() for b, p in wanted))]
class Copy: pass
def service(n):
    os.environ.update(BUSINESS_MOVE_STORAGE_URL=sys.argv[4 + n], BUSINESS_MOVE_SERVICE_KEY='service-key-of-the-test')
    return Service.of_environment()
def counted(root):
    return {b.name: len(list(b.iterdir())) for b in sorted(root.iterdir()) if b.is_dir()}
def copied():
    copy, a = Copy(), service(0)
    copy.folder = place / 'copy'
    copy.folder.mkdir()
    buckets = a.buckets()
    copy.held, _, _ = steps.fetch_all(a, [room], copy.folder, counted(old), buckets)
    copy.manifest = {'businesses': [room], 'buckets': buckets, 'files': copy.held}
    steps.whole_files(copy.folder, copy.held, regular)
    return copy
def said(do):
    try: return do()
    except (CannotLook, Refused) as e: return f'{type(e).__name__}: ' + ' '.join(e.args)
def faults(root, **what): (root / 'faults.json').write_text(json.dumps(what))
''';

void main() {
  late Directory place;
  final servers = <Process>[];
  final addresses = <String>[];

  /// Puts a file into one of the servers.
  void holds(String bucket, String path, List<int> bytes, {String server = 'old'}) =>
      File('${place.path}/$server/$bucket/${Uri.encodeComponent('$_room/$path')}')
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes);

  setUp(() async {
    place = Directory.systemTemp.createTempSync('business_files_');
    for (final name in ['old', 'new']) {
      Directory('${place.path}/$name').createSync();
      final server = await Process.start('python3', ['-B', 'scripts/lib/storage_stand_in.py', '${place.path}/$name', _key]);
      servers.add(server);
      addresses.add(await server.stdout.transform(utf8.decoder).transform(const LineSplitter()).first);
    }
    holds('floor-plans', 'img/a', [0x89, 0x50, 0x4e, 0x47, 1]);
    holds('floor-plans', 'img/b', [0xff, 0xd8, 0xff, 2]);
    holds('floor-plans', 'plan', utf8.encode('no picture'));
    holds('floor-plans', 'report/Logo für Rüdiger 1.png', [0x89, 0x50, 0x4e, 0x47, 3]);
    holds('floor-plans', 'report/nothing', []);
    holds('bank-statements', 'a' * 64, utf8.encode('statement'));
  });
  tearDown(() {
    for (final server in servers) {
      server.kill();
    }
    servers.clear();
    addresses.clear();
    place.deleteSync(recursive: true);
  });

  /// Runs [program] after _start and returns the lines it prints. Neither the key nor the name in a path is ever among them.
  Future<List<String>> run(String program) async {
    final run = await Process.run('python3', ['-B', '-c', '$_start\n$program', '${place.path}/old', '${place.path}/new', place.path, ...addresses],
        environment: {'PYTHONIOENCODING': 'utf-8'}, stdoutEncoding: utf8, stderrEncoding: utf8);
    expect(run.exitCode, 0, reason: '${run.stderr}');
    expect('${run.stdout}', allOf(isNot(contains(_key)), isNot(contains('Rüdiger'))));
    return const LineSplitter().convert(run.stdout as String);
  }

  test('every file goes out and in, page by page, with names of its own on the disk', () async {
    final out = await run(r'''
copy = copied()
print(len(copy.held), sorted(f.name for f in (copy.folder / 'files').iterdir())[-1], {f['size'] for f in copy.held if f['path'].endswith('nothing')})
b, db = service(1), Db(new)
print(steps.files_fit(b, copy))
print(steps.bring_files(db, b, copy, None), steps.bring_files(db, b, copy, None), steps.bring_files(db, b, copy, 'the move'))
print(counted(old) == counted(new), all((new / f.parent.name / f.name).read_bytes() == f.read_bytes() for f in old.glob('*/*')))
print(sorted((new / 'kinds').read_text().split()))
''');
    expect(out, [
      '6 000005 {0}', '([], [])', '6 0 0', 'True True',
      "['application/octet-stream', 'image/jpeg', 'image/jpeg', 'image/jpeg', 'image/png', 'image/png']",
    ]);
  });

  test('after a break in the middle the next run brings only what is missing', () async {
    final out = await run(r'''
copy, b, db = copied(), service(1), Db(new)
faults(new, full=3)
print(said(lambda: steps.bring_files(db, b, copy, None)))
faults(new)
print(sum(counted(new).values()), said(lambda: steps.bring_files(db, b, copy, None)))
''');
    expect(out, [allOf(startsWith('CannotLook'), contains('500')), '3 3']);
  });

  test('a file that comes short, or longer than the list says, ends the copy', () async {
    final out = await run(r'''
import shutil
faults(old, short='plan')
print(said(copied))
shutil.rmtree(place / 'copy')
faults(old, longer='plan')
print(said(copied))
''');
    expect(out, [contains('came in part'), contains('not as long')]);
  });

  test('a path that is taken with other content stops the run and is not written over', () async {
    holds('floor-plans', 'plan', utf8.encode('NO picture'), server: 'new');
    final out = await run(r'''
copy, b = copied(), service(1)
print(steps.files_fit(b, copy)[0])
print(said(lambda: steps.bring_files(Db(new), b, copy, None)), counted(new), (new / 'floor-plans' / quote(room + '/plan', safe='')).read_text())
''');
    expect(out, [contains('floor-plans: 1 path(s) are taken'), allOf(contains('Refused: 1 file(s)'), endsWith("{'floor-plans': 1} NO picture"))]);
  });

  test('a changed file of the folder, one too many and a link are refused', () async {
    final out = await run(r'''
copy = copied()
look, files = lambda: steps.whole_files(copy.folder, copy.held, regular), copy.folder / 'files'
good = (files / '000001').read_bytes()
(files / '000001').write_bytes(good[:-1] + b'x'); print(said(look))
(files / '000001').write_bytes(good); print(said(look))
(files / 'more').write_bytes(b''); print(said(look)); (files / 'more').unlink()
(files / '000001').unlink(); (files / '000001').symlink_to(files / '000002'); print(said(look))
''');
    expect(out, [contains('not as it was copied'), 'None', contains('not those the manifest counts'), contains('no file 000001')]);
  });

  test('a path that leaves the folder is none, in a list and in a manifest', () async {
    final out = await run(r'''
bad = ['', '/', 'plan', room, room + '/', '/' + room + '/a', room + '//a', room + '/../a', room + '/./a', room + '/a/..', room + '/%2e%2e/a', room + chr(92) + 'a',
       room + '/a' + chr(10), room + '/' + 'a' * 1100, room[:-1] + '2/a', room + '/' + chr(0xd800), 7, None]
print([p for p in bad if good_path('floor-plans', p, [room])], good_path('avatars', room + '/a', [room]), good_path('floor-plans', room + '/ä b/c.png', [room]))
for name in ['..', '../a', 'a/b', '', 'a%2fb']:
    faults(old, named=[name])
    print(said(lambda: service(0).listing([room])))
''');
    expect(out.first, '[] False True');
    expect(out.skip(1), everyElement(contains('no file of this business')));
    expect(out, hasLength(6));
  });

  test('a server that is not the one of the database gets no file, and none is taken from it', () async {
    final out = await run(r'''
copy, b = copied(), service(1)
print(said(lambda: steps.bring_files(Db(old / 'nowhere'), b, copy, None)), sum(counted(new).values()))
(place / 'other').mkdir()
print(said(lambda: steps.fetch_all(service(0), [room], place / 'other', {'floor-plans': 1}, {})))
''');
    expect(out, [allOf(contains('not the server of the database'), endsWith(' 0')), contains('another server')]);
  });

  test('the key goes to one address only, and never along with a redirect', () async {
    final out = await run(r'''
faults(old, elsewhere=sys.argv[5] + '/storage/v1/bucket/floor-plans')
print(said(lambda: service(0).buckets()), (new / 'calls').exists())
def made(address, key='k'): return said(lambda: Service(address, key) and 'taken')
print([made(a) for a in ['https://a.example', 'http://127.0.0.1:1', 'https://a.example/']])
print({made(a).split(':')[0] for a in ['http://a.example', 'http://127.0.0.1@a.example', 'https://u:p@a.example', 'https://a.example/x', 'https://a.example?x', 'ftp://a.example', 'x', 'https://a.example:x']}, made('https://a.example', 'k' + chr(13) + chr(10) + 'x: y'))
os.environ.pop('BUSINESS_MOVE_SERVICE_KEY')
print(said(Service.of_environment))
''');
    expect(out, [allOf(contains('302'), endsWith('False')), "['taken', 'taken', 'taken']", startsWith("{'CannotLook'} CannotLook"), contains('one of them is missing')]);
  });

  test('buckets with other limits are named, and a file that arrives changed ends the run', () async {
    final out = await run(r'''
copy, b = copied(), service(1)
faults(new, limit=4)
print(steps.files_fit(b, copy)[0])
faults(new, public=True)
print(said(b.buckets))
faults(new, spoils=True)
print(said(lambda: steps.bring_files(Db(new), b, copy, None)))
''');
    expect(out[0], allOf(contains('other limits'), contains('larger than the bucket takes')));
    expect(out[1], contains('open to everybody'));
    expect(out[2], contains('did not arrive as it was sent'));
  });

  test('only the files of the copy are taken away, and only while no business owns the folder', () async {
    holds('floor-plans', 'stranger', [1], server: 'new');
    final out = await run(r'''
copy, b = copied(), service(1)
steps.bring_files(Db(new), b, copy, None)
print(said(lambda: steps.clear_files(Db(new, 1), b, copy)), sum(counted(new).values()))
print(said(lambda: steps.clear_files(Db(new), b, copy)), [unquote(f.name)[37:] for f in new.glob('*/*')])
print(said(lambda: steps.clear_files(Db(new), b, copy)))
''');
    expect(out[0], allOf(contains('owns the folder'), endsWith(' 7')));
    expect(out.sublist(1), ['taken away: 6 file(s) of the copy; 1 that the copy does not know stay', "0 ['stranger']",
      'taken away: 0 file(s) of the copy; 1 that the copy does not know stay', '0']);
  });

  test('no file goes to a server the business does not fit on, and clear goes on where the rows are gone', () async {
    final out = await run(r'''
from lib import business_move_clear as leaving, business_move_in as arriving
copy = copied()
copy.tables = {}
service(1)
arriving.finished = lambda *_: None
arriving.asked = lambda *_: (['the server is full'], [], {})
print(said(lambda: arriving.files_first(Db(new), copy, None, None)), counted(new))
arriving.asked = lambda *_: ([], [], {})
print(arriving.files_first(Db(new), copy, None, None))
class Gone(Db):
    def ask(self, sql): return [] if 'business_moves' in sql else super().ask(sql)
leaving.Copy = lambda *_: copy
print(said(lambda: leaving.clear(Gone(new), room, 'the folder')), counted(new))
print(said(lambda: leaving.files_away(Gone(new, 1), 'the folder')))
''');
    expect(out, [
      allOf(contains('the server is full'), endsWith('{}')), '6', 'the rows of this move are gone already', startsWith('taken away: 6'),
      startsWith('0 {'), contains('owns the folder'),
    ]);
  });

  test('a file that came or changed while the files were read is read again, and one that never rests ends the copy', () async {
    final out = await run(r'''
import shutil
faults(old, once=True, arrives={room + '/img/a': 'changed', room + '/late': 'came'})
copy = copied()
print(len(copy.held), {f['path'][37:]: (copy.folder / 'files' / steps.called(n)).read_text() for n, f in enumerate(copy.held) if f['path'].endswith(('img/a', 'late'))})
shutil.rmtree(copy.folder)
faults(old, arrives={room + '/late': 'x'})
print(said(copied))
''');
    expect(out, ["7 {'img/a': 'changed', 'late': 'came'}", contains('files are being written')]);
  });

  test('files that came after the rest began are counted by bucket, and a rest of less than two hours is said', () async {
    final out = await run(r'''
for f in old.glob('*/*'): os.utime(f, (1_000_000_000, 1_000_000_000))
os.utime(old / 'floor-plans' / quote(room + '/plan', safe=''), (1_800_000_000, 1_800_000_000))
listing = service(0).listing([room])
rest = [{'business': room, 'since': '2026-12-28T10:00:00.5+00:00', 'reason': 'moving_away', 'rights_used': 0}]
print(steps.after_the_rest(listing, rest, '2026-12-28T11:59:59+00:00'))
print(steps.after_the_rest(listing, rest, '2026-12-28T12:00:01+00:00'))
print(steps.after_the_rest(listing, [], '2026-12-28T12:00:01+00:00'))
''');
    expect(out[0], allOf(contains('floor-plans: 1 file(s) came or changed after the rest began'), contains('less than two hours ago')));
    expect(out[1], allOf(contains('floor-plans: 1 file(s)'), isNot(contains('two hours'))));
    expect(out[2], '[]');
  });

  test('not one file goes into the folder of a business that is on the server', () async {
    final out = await run(r'''
copy = copied()
print(said(lambda: steps.bring_files(Db(new, 1), service(1), copy, None)), counted(new))
''');
    expect(out, [allOf(contains('a business of this server'), endsWith('{}'))]);
  });

  test('a row without its file is named by its column, its path only in the folder', () async {
    final out = await run(r'''
import collections, shutil
copy, rule = copied(), lists()
(copy.folder / 'tables').mkdir()
def table(name, columns, *rows):
    (copy.folder / 'tables' / f'{name}.copy').write_text(''.join('\t'.join(r) + '\n' for r in rows))
    return {'rows': len(rows), 'columns': columns}
tables = {'levels': table('levels', ['background_path', 'id'], [room + '/plan', '1'], [room + '/Rüdiger', '2'], ['\\N', '3'], ['../plan', '4']),
          'bank_statements': table('bank_statements', ['source_sha256', 'workspace_id'], ['a' * 64, room], ['b' * 64, room])}
print(*steps.note_missing(rule, copy.folder, tables, copy.held), sep='\n')
print((copy.folder / steps.MISSING).read_text().count('\n'))
shutil.disk_usage = lambda _: collections.namedtuple('Usage', 'free')(500_000_001)
print(said(lambda: steps.enough_room(service(0), [room], copy.folder)))
''');
    expect(out, [
      startsWith('bank_statements.source_sha256: 1 file(s)'), startsWith('levels.background_path: 2 file(s)'),
      contains('files_missing.txt'), '3', allOf(contains('the disk has 500000001 bytes free'), contains('the files need')),
    ]);
  });
}
