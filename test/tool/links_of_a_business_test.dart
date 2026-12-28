// SPDX-License-Identifier: AGPL-3.0-or-later
//
// scripts/links_of_a_business.py without a database: what it asks, what it says and how it ends. That its question finds the
// keys of the real catalogue is shown by the pgTAP file that holds it, and that it finds a row put in on purpose by
// scripts/restore_check.sh.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'database_stand_ins.dart';

const _script = 'scripts/links_of_a_business.py';
const _rule = 'supabase/tests/database/1490_links_of_a_business.sql';

/// A database with the keys of $LINKS, one a line; each it is asked to count holds $HELD rows, the one named $APART two of
/// two businesses.
const _psql = r'''
in=$(cat)
if [ -n "$DOWN" ]; then echo "connection refused" >&2; exit 2; fi
case "$in" in *"read only"*"row_security = off"*) ;; *) echo "it may write" >&2; exit 3 ;; esac
case "$in" in
  *pg_constraint*) printf '%s\n' "$LINKS" | sed -E 's/^(.*)\.(.*) -> (.*)$/&|\1|\3|a."\2" = b."id"/' ;;
  *) printf '%s\n' "$in" | sed -nE "s/^select '([^']*)'.*/\1/p" | while read -r link; do
       if [ "$link" = "$APART" ]; then echo "$link|2|$HELD"; else echo "$link|0|$HELD"; fi
     done ;;
esac''';

/// Two keys that stay within a business, and one that joins two on purpose.
const _links = ['seats.desk_id -> desks', 'desks.office_id -> offices', 'party_link_decisions.link_id -> party_links'];

/// Runs the script against the stand-in with the keys [links].
Future<StandInRun> _look({
  List<String> links = _links,
  String apart = '',
  int held = 5,
  bool down = false,
  List<String> more = const [],
  String? tree,
}) => runWithStandIns(
  ['-c', r'exec python3 -B "$@"', 'bash', '${tree ?? Directory.current.path}/$_script', localUrl, ...more],
  programs: {'psql': _psql},
  environment: {'LINKS': links.join('\n'), 'APART': apart, 'HELD': '$held', 'DOWN': down ? '1' : ''},
);

/// The lines of the first list in [text].
List<String> _listed(String text) => text.split(r'$links$')[1].trim().split('\n');

void main() {
  test('records that all belong to their own business end with 0 and the number of keys', () async {
    final run = await _look();
    expect(run.exitCode, 0, reason: run.output);
    expect(run.output, contains('2 keys, 2 of them with rows, 0 with rows of two businesses'));
  });

  test('a row between two businesses ends with 1 and names the key and the number', () async {
    final kept = File('${Directory.systemTemp.createTempSync('links_').path}/answer.json');
    addTearDown(() => kept.parent.deleteSync(recursive: true));
    final run = await _look(apart: _links.first, more: ['--out', kept.path]);
    expect(run.exitCode, 1, reason: run.output);
    expect(run.output, contains('::error::rows that belong to a record of another business: seats.desk_id -> desks: 2'));
    expect((jsonDecode(kept.readAsStringSync()) as Map)['faults'], ['seats.desk_id -> desks: 2']);
  });

  test('a key that joins two businesses on purpose is not counted', () async {
    expect((await _look(apart: _links.last)).exitCode, 0);
  });

  test('no answer, no key and no row prove nothing and end with 2', () async {
    for (final run in [await _look(down: true), await _look(links: const []), await _look(held: 0)]) {
      expect(run.exitCode, 2, reason: run.output);
      expect(run.output, contains('could not look'));
    }
  });

  group('--write', () {
    late Directory tree;
    late String before;
    File rule() => File('${tree.path}/$_rule');
    setUp(() {
      tree = Directory.systemTemp.createTempSync('links_tree_');
      for (final path in [_script, _rule]) {
        final copy = File('${tree.path}/$path')..parent.createSync(recursive: true);
        File(path).copySync(copy.path);
      }
      before = rule().readAsStringSync();
    });
    tearDown(() => tree.deleteSync(recursive: true));

    test('takes out the line of a key that is gone, and the number goes down with it', () async {
      final keys = _listed(before);
      final run = await _look(links: keys.skip(1).toList(), more: ['--write'], tree: tree.path);
      expect(run.exitCode, 0, reason: run.output);
      final after = rule().readAsStringSync();
      expect(_listed(after), keys.skip(1));
      expect(after, contains('from listed), ${keys.length - 1},'));
    });

    test('takes no new key in and leaves the file alone', () async {
      final run = await _look(links: [..._listed(before), 'new_rows.item_id -> services'], more: ['--write'], tree: tree.path);
      expect(run.exitCode, 1, reason: run.output);
      expect(run.output, contains('new_rows.item_id -> services'));
      expect(rule().readAsStringSync(), before);
    });
  });

  test('the report of a walk names a journey whose records are wrong although no journey failed twice', () async {
    final run = await runWithStandIns(
      ['tool/factory/lead/walk_batch.sh', '--report', '7'],
      programs: {
        'gh': r'''
d="$5/browser-walk-result-first-supply"; mkdir -p "$d"
echo '{"journey": "supply", "red": true, "note": "red once"}' > "$d/supply.json"
echo '{"faults": ["seats.desk_id -> desks: 2"]}' > "$d/supply.links.json"''',
      },
      environment: {'FACTORY_ROOT': Directory.current.path},
    );
    expect(run.output, contains('supply: rows of another business: seats.desk_id -> desks: 2'));
    expect(run.output, isNot(contains('red once')));
  });
}
