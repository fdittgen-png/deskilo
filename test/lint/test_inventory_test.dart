// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1334 — the test inventory lists exactly the tests that exist.
//
// docs/testing/TEST_INVENTORY.md classifies every test file. Since #2121
// it is generated, never committed (`dart run tool/test_inventory.dart`,
// and CI publishes it with the quality report): a committed copy was
// rewritten by almost every pull request and put every other open one in
// conflict. So what is pinned is that the rendered inventory lists every
// test file and nothing else, and that no stale copy is tracked.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/test_inventory/inventory.dart';

Set<String> _rowsIn(String markdown) => {
      for (final m in RegExp(r'^\| `([^`]+)` \|', multiLine: true)
          .allMatches(markdown))
        m.group(1)!,
    };

String _relative(String path) =>
    path.startsWith('./') ? path.substring(2) : path;

/// The inventory of this tree. Reading and classifying every test file takes
/// seconds, so the tests below share one.
final _entries = classify();

void main() {
  test('the header paragraph is the stated invariant', () {
    expect(
      statedInvariant(
        '// SPDX-License-Identifier: AGPL-3.0-or-later\n//\n// #1 — the rule.\n// Two lines.\n//\n// Detail.\nimport "x";',
        sql: false,
      ),
      '#1 — the rule. Two lines.',
    );
    expect(statedInvariant('import "x";', sql: false), isEmpty);
    expect(
      statedInvariant('-- SPDX-License-Identifier: AGPL-3.0-or-later\n--\n-- 0216 — policies.\nbegin;',
          sql: true),
      '0216 — policies.',
    );
  });

  test('every test file is in the inventory, and nothing else is', () {
    final listed = _rowsIn(render(_entries));
    final actual = {for (final e in testFiles()) _relative(e.path)};

    expect(actual.difference(listed), isEmpty,
        reason: 'test files the rendered inventory leaves out');
    expect(listed.difference(actual), isEmpty,
        reason: 'the rendered inventory lists files that are not tests');
  });

  test('the inventory is generated, never tracked (#2121)', () {
    final tracked = Process.runSync('git', ['ls-files', '--', inventoryPath]);
    expect(tracked.exitCode, 0, reason: '${tracked.stderr}');
    expect((tracked.stdout as String).trim(), isEmpty,
        reason: '$inventoryPath is generated output: a committed copy '
            'conflicts with every open pull request that adds a test');
    final ignored =
        Process.runSync('git', ['check-ignore', '--no-index', inventoryPath]);
    expect(ignored.exitCode, 0,
        reason: '$inventoryPath must be in .gitignore so a local run of '
            'the tool is never committed by accident');
  });

  test('every action is one the triage allows', () {
    for (final e in _entries) {
      expect(actions, contains(e.action), reason: e.path);
    }
  });

  // #1334 — the ratchet reached zero, so it is an invariant now.
  //
  // A ratchet at zero that only compares is a gate nothing can trip. The
  // two files that still needed it were a test whose header paragraph
  // had drifted below the imports, and one that waited a fixed 50 ms
  // for a codec instead of polling the result. Both are cheap to
  // fix and impossible to notice later, which is exactly the class of
  // thing a gate should catch on the way in.
  test('no test file needs refactoring: every one states its invariant '
      'and is deterministic', () {
    final needing = [
      for (final e in _entries)
        if (e.action == 'KEEP+REFACTOR') '${e.path}: ${e.invariant}',
    ]..sort();
    expect(
      needing,
      isEmpty,
      reason: 'a file is KEEP+REFACTOR when it states no invariant in its '
          'header paragraph, uses an unseeded random source, or waits a '
          'real non-zero delay instead of polling with untilReal. State '
          'the invariant; poll the result:\n${needing.join('\n')}',
    );
  });

  // #1864 — the inventory knows every runner, says who runs what, and
  // claims no review it did not get.
  test('every registered runner family has files and a live owner', () {
    expect(deadRunnerEntries(), isEmpty);
  });

  test('no test-shaped file sits outside a registered runner family', () {
    expect(unregisteredTestFiles(), isEmpty,
        reason: 'register the runner in runnerFamilies '
            '(tool/test_inventory/inventory.dart) with who executes it');
  });

  test('reviewed dispositions name real files and survivors', () {
    final files = {for (final e in _entries) e.path};
    expect(dispositionProblems(reviewedDispositions, files), isEmpty);
  });

  test('the recovery proof is conditional integration, run by its script',
      () {
    final row = _entries.singleWhere(
        (e) => e.path == 'test/core/instance/local_recovery_test.dart');
    expect(row.layer, 'integration');
    expect(row.execution, contains('DESKILO_RECOVERY_FIXTURE'));
    expect(row.execution, contains('scripts/recovery/application.py'));
    expect(row.action, 'KEEP');
  });

  test('a fixture tree: runners, conditions, names and decisions', () {
    final root = Directory.systemTemp.createTempSync('inventory_');
    addTearDown(() => root.deleteSync(recursive: true));
    void write(String path, String text) =>
        (File('${root.path}/$path')..createSync(recursive: true))
            .writeAsStringSync(text);
    const header = '// SPDX-License-Identifier: AGPL-3.0-or-later\n//\n';
    write('.github/workflows/quality.yml',
        'run: bash scripts/test_shard_run.sh gate\nrun: bash scripts/pgtap_run.sh\n'
        'working-directory: packages/deskilo_push\n'
        'working-directory: packages/deskilo_document_model\n'
        'working-directory: packages/deskilo_document_pdf\n'
        'working-directory: packages/deskilo_document_editor\n'
        'working-directory: packages/deskilo_task_recording\n'
        'working-directory: packages/deskilo_task_guide_ui\n'
        'working-directory: packages/deskilo_asset_gzip\n'
        'working-directory: packages/deskilo_money_kernel\n'
        'working-directory: packages/deskilo_tax_reference\n'
        'working-directory: packages/deskilo_vat_declaration\n'
        'working-directory: packages/deskilo_invoice_model\n'
        'working-directory: packages/deskilo_accounting_interchange\n'
        'working-directory: packages/schedule_board_core\n'
        'working-directory: packages/schedule_board\n'
        'for p in packages/deskilo_jurisdiction_*/; do\n');
    write('.github/workflows/edge-functions.yml', 'deno test -A\n');
    write('.github/workflows/widgetbook.yml', 'bash tool/widgetbook/verify.sh');
    // perf-bench.yml is missing: its family is a dead entry.
    write('scripts/run_fixture.sh', 'export DESKILO_OWNED_FIXTURE=1\n');
    write('test/a_test.dart',
        "$header// A states a.\nvoid main() { test('shows the empty state', () {}); "
        "for (final x in [1, 2]) { test('case \$x', () {}); } }\n");
    write('test/b_test.dart',
        "$header// B states b.\nvoid main() { test('shows the empty state', () {}); }\n");
    write('test/owned_test.dart',
        "$header// Owned fixture.\nfinal f = Platform.environment['DESKILO_OWNED_FIXTURE'];\n"
        "void main() { test('x', () {}, skip: f == null); }\n");
    write('test/orphan_test.dart',
        "$header// Orphan fixture.\nfinal f = Platform.environment['DESKILO_NOBODY'];\n"
        "void main() { test('y', () {}, skip: f == null); }\n");
    write('supabase/tests/database/1_x.sql', '-- X.\nselect plan(3);\n');
    write('packages/deskilo_push/test/p_test.dart', "$header// P.\nvoid main() {}\n");
    write('packages/deskilo_document_model/test/m_test.dart',
        "$header// M.\nvoid main() {}\n");
    write('packages/deskilo_document_pdf/test/d_test.dart',
        "$header// D.\nvoid main() {}\n");
    write('packages/deskilo_document_editor/test/e_test.dart',
        "$header// E.\nvoid main() {}\n");
    write('packages/deskilo_task_recording/test/t_test.dart',
        "$header// T.\nvoid main() {}\n");
    write('packages/deskilo_task_guide_ui/test/u_test.dart',
        "$header// U.\nvoid main() {}\n");
    write('packages/deskilo_asset_gzip/test/g_test.dart',
        "$header// G.\nvoid main() {}\n");
    write('packages/deskilo_accounting_interchange/test/i_test.dart',
        "$header// I.\nvoid main() {}\n");
    write('packages/deskilo_invoice_model/test/m_test.dart',
        "$header// M.\nvoid main() {}\n");
    write('packages/deskilo_vat_declaration/test/v_test.dart',
        "$header// V.\nvoid main() {}\n");
    write('packages/deskilo_tax_reference/test/t_test.dart',
        "$header// T.\nvoid main() {}\n");
    write('packages/deskilo_money_kernel/test/k_test.dart',
        "$header// K.\nvoid main() {}\n");
    write('packages/deskilo_jurisdiction_de/test/de_test.dart',
        "$header// D2.\nvoid main() {}\n");
    write('packages/deskilo_jurisdiction_gb/test/gb_test.dart',
        "$header// G2.\nvoid main() {}\n");
    write('packages/deskilo_jurisdiction_ca/test/ca_test.dart',
        "$header// C2.\nvoid main() {}\n");
    write('packages/deskilo_jurisdiction_standards/test/s_test.dart',
        "$header// S.\nvoid main() {}\n");
    write('packages/deskilo_jurisdiction_es/test/e_test.dart',
        "$header// E2.\nvoid main() {}\n");
    write('packages/deskilo_jurisdiction_it/test/i_test.dart',
        "$header// I2.\nvoid main() {}\n");
    write('packages/deskilo_jurisdiction_ch/test/c_test.dart',
        "$header// C2.\nvoid main() {}\n");
    write('packages/deskilo_jurisdiction_fr/test/f_test.dart',
        "$header// F.\nvoid main() {}\n");
    write('packages/deskilo_jurisdiction_api/test/j_test.dart',
        "$header// J.\nvoid main() {}\n");
    write('packages/schedule_board_core/test/time_test.dart',
        "$header// S2.\nvoid main() {}\n");
    write('packages/schedule_board/test/board_test.dart',
        "$header// B2.\nvoid main() {}\n");
    write('supabase/functions/f/index_test.ts', "// F.\nDeno.test('a', () {});\n");
    write('tool/bench/b_test.dart', "$header// Bench.\nvoid main() {}\n");
    write('tool/widgetbook/test/c_test.dart',
        "$header// Catalogue.\nvoid main() {}\n");
    write('integration_test/i_test.dart', "$header// I.\nvoid main() {}\n");
    write('tool/store_assets/s_test.dart', "$header// S.\nvoid main() {}\n");
    write('elsewhere/stray_test.dart', '// nobody runs me\n');
    // what a run beside this one leaves for a moment is not a test of the project
    write('shard/left_test.dart', '// a result, gone in a second\n');

    final rows = {for (final e in classify(root: root.path)) e.path: e};
    expect(rows.values.map((e) => e.action).toSet(), {'UNREVIEWED'},
        reason: 'no rule may claim a review');
    expect(rows['test/owned_test.dart']!.layer, 'integration');
    expect(rows['test/owned_test.dart']!.execution,
        contains('set by scripts/run_fixture.sh'));
    expect(rows['test/orphan_test.dart']!.execution,
        contains('no automated owner sets it'));
    expect(rows['supabase/tests/database/1_x.sql']!.tests, 3);
    expect(rows['supabase/functions/f/index_test.ts']!.layer, 'edge');
    expect(rows['test/a_test.dart']!.tests, 2,
        reason: 'declarations, not the cases the loop expands to');
    expect(rows['test/a_test.dart']!.duplicate, contains('test/b_test.dart'),
        reason: 'a shared generic name is a candidate');
    expect(unregisteredTestFiles(root: root.path), ['elsewhere/stray_test.dart']);
    expect(deadRunnerEntries(root: root.path),
        ['benchmarks: perf-bench.yml does not exist']);

    final files = rows.keys.toSet();
    expect(
      dispositionProblems({
        'test/a_test.dart': (action: 'DELETE', reason: 'r', survivor: 'test/gone_test.dart'),
        'test/b_test.dart': (action: 'REPLACE', reason: 'r', survivor: 'test/owned_test.dart'),
        'test/owned_test.dart': (action: 'REPLACE', reason: 'r', survivor: 'test/b_test.dart'),
        'test/orphan_test.dart': (action: 'DELETE', reason: 'r', survivor: null),
        'test/missing_test.dart': (action: 'KEEP', reason: 'r', survivor: null),
      }, files),
      unorderedEquals([
        'test/a_test.dart: survivor test/gone_test.dart does not exist',
        'test/b_test.dart: replacement cycle through test/b_test.dart',
        'test/owned_test.dart: replacement cycle through test/owned_test.dart',
        'test/orphan_test.dart: DELETE names no survivor',
        'test/missing_test.dart: no such test file',
      ]),
    );
  });
}
