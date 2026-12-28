// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5447 -- the nightly walk through the test businesses stays what it is: at night and by hand, never on a pull
// request, with no secret and no right but to read, no job longer than 25 minutes, and what a failed journey left kept
// for 14 days.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The lines of [text] that are not comments, so that a word in a comment counts for nothing.
String _withoutComments(String text) =>
    text.split('\n').where((line) => !line.trimLeft().startsWith('#')).join('\n');

/// Every value of [key] in [workflow], without what stands behind it as a comment.
List<String> _all(String workflow, String key) => [
  for (final m in RegExp('^ +$key: *([^#\n]+)', multiLine: true).allMatches(workflow)) m.group(1)!.trim(),
];

void main() {
  final workflow = _withoutComments(File('.github/workflows/browser-walk.yml').readAsStringSync());

  test('it runs at night and by hand only', () {
    final triggers = RegExp(r'^on:\n((?: .*\n)+)', multiLine: true).firstMatch(workflow)!.group(1)!;
    final names = [for (final m in RegExp(r'^  (\w+):', multiLine: true).allMatches(triggers)) m.group(1)];
    expect(names, ['schedule', 'workflow_dispatch']);
    // between midnight in Paris and midnight UTC the test businesses are a day ahead of the database
    final hour = int.parse(RegExp(r"cron: '\d+ (\d+) \* \* \*'").firstMatch(triggers)!.group(1)!);
    expect(hour, inInclusiveRange(1, 20));
  });

  test('it holds no secret and may only read', () {
    expect(workflow, isNot(contains('secrets')));
    expect(workflow, isNot(contains('github.token')));
    expect(workflow, isNot(contains(': write')));
    expect(RegExp(r'^permissions:\n  contents: read\n\n', multiLine: true).hasMatch(workflow), isTrue);
    expect(workflow, isNot(contains('.supabase.co')));
  });

  test('every job ends after 25 minutes at the latest', () {
    final jobs = RegExp('^    runs-on:', multiLine: true).allMatches(workflow).length;
    final limits = _all(workflow, 'timeout-minutes').map(int.parse).toList();
    expect(limits, hasLength(jobs));
    expect(limits.where((minutes) => minutes > 25), isEmpty);
  });

  test('what a journey left is kept for 14 days, the web build for one', () {
    expect(_all(workflow, 'retention-days'), ['1', '14', '14']);
    expect(workflow, contains(r'browser-walk-traces-${{ env.ATTEMPT }}-${{ matrix.journey }}'));
  });

  test('after each walk the records are looked at, also when a step was red, and the summary gets the answer', () {
    final walk = workflow.indexOf('- name: Walk the journey');
    final look = workflow.indexOf(r'python3 -B scripts/links_of_a_business.py "$DB_URL" --out "build/walk/$JOURNEY.links.json"');
    expect(look, greaterThan(walk));
    expect(workflow.substring(walk, look), contains("!cancelled() && steps.stack.outcome == 'success'"));
    expect(workflow.indexOf(r'build/walk/${{ matrix.journey }}.links.json'), greaterThan(look));
  });

  test('the journeys are those of the folder, and the summary is the verdict', () {
    expect(workflow, contains('cd tool/web/walk/journeys'));
    expect(RegExp('continue-on-error: true').allMatches(workflow), hasLength(2), reason: 'only the two attempts');
    expect(workflow, contains('node tool/web/walk/summary.mjs --journeys "\$JOURNEYS" --first first --again again'));
  });
}
