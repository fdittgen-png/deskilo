// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1635 E2 — web/cost_planner.js has no build step, so its hand-calculated
// fixtures run under node here.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the cost planner passes its hand-calculated fixtures', () {
    final node = Process.runSync('node', ['--version']);
    if (node.exitCode != 0) {
      markTestSkipped('node is not on PATH');
      return;
    }
    final r = Process.runSync('node', ['tool/web/cost_planner_test.mjs']);
    final out = '${r.stdout}${r.stderr}'.trim();
    expect(r.exitCode, 0, reason: out);
    // A harness that stopped finding its cases would pass testing nothing.
    expect(out, contains('cost planner: 12 cases passed'));
  });

  test('the evaluation page keeps its contract', () {
    final node = Process.runSync('node', ['--version']);
    if (node.exitCode != 0) {
      markTestSkipped('node is not on PATH');
      return;
    }
    final r = Process.runSync('node', ['tool/web/product_page_test.mjs']);
    final out = '${r.stdout}${r.stderr}'.trim();
    expect(r.exitCode, 0, reason: out);
    expect(out, contains('product page: 15 cases passed'));
  });

  test('#1629 the self-hosted API reference keeps its contract', () {
    final node = Process.runSync('node', ['--version']);
    if (node.exitCode != 0) {
      markTestSkipped('node is not on PATH');
      return;
    }
    final r = Process.runSync('node', ['tool/web/api_docs_test.mjs']);
    final out = '${r.stdout}${r.stderr}'.trim();
    expect(r.exitCode, 0, reason: out);
    expect(out, contains('api docs: 4 cases passed'));
  });

  test('the app page says how far its start is until the first frame, and why it failed', () {
    final node = Process.runSync('node', ['--version']);
    if (node.exitCode != 0) {
      markTestSkipped('node is not on PATH');
      return;
    }
    final r = Process.runSync('node', ['tool/web/boot_status_test.mjs']);
    final out = '${r.stdout}${r.stderr}'.trim();
    expect(r.exitCode, 0, reason: out);
    expect(out, contains('boot status: 30 cases passed'));
  });

  // The scripts that lay out the published web builds, each with the number of
  // cases it has today: one that no longer runs is seen.
  for (final (script, cases) in const [
    ('versioned_build_test.mjs', 12),
    ('build_layout_test.mjs', 4),
    ('earlier_builds_test.mjs', 10),
    ('demo_smoke_test.mjs', 15),
    ('versioned_entry_test.mjs', 3),
    ('site_builder_test.mjs', 13),
    ('site_smoke_test.mjs', 7),
    ('check_files_test.mjs', 10),
    ('live_site_check_test.mjs', 4),
    // Not a build: the robot that lives a year of a town in the app.
    ('town/town_test.mjs', 9),
    ('town/town_days_test.mjs', 4),
    ('town/town_months_test.mjs', 2),
  ]) {
    test('the web builds side by side: $script', () {
      final node = Process.runSync('node', ['--version']);
      if (node.exitCode != 0) {
        markTestSkipped('node is not on PATH');
        return;
      }
      final r = Process.runSync('node', ['--test', '--test-reporter=tap', 'tool/web/$script']);
      final out = '${r.stdout}${r.stderr}'.trim();
      expect(r.exitCode, 0, reason: out);
      final passed = RegExp(r'^# pass (\d+)$', multiLine: true).firstMatch(out)?.group(1);
      expect(int.parse(passed ?? '0'), greaterThanOrEqualTo(cases), reason: out);
    });
  }

  test('#5447 the browser walk refuses any server but this machine', () {
    final node = Process.runSync('node', ['--version']);
    if (node.exitCode != 0) {
      markTestSkipped('node is not on PATH');
      return;
    }
    final r = Process.runSync('node', ['tool/web/walk/run_test.mjs']);
    final out = '${r.stdout}${r.stderr}'.trim();
    expect(r.exitCode, 0, reason: out);
    // At least as many as today: a new case needs no change here, one that no longer runs is seen.
    final passed = RegExp(r'browser walk: (\d+) cases passed').firstMatch(out)?.group(1);
    expect(int.parse(passed ?? '0'), greaterThanOrEqualTo(43), reason: out);
  });

  test('the Obscura tools take only the pinned release and serve only the build', () {
    final node = Process.runSync('node', ['--version']);
    if (node.exitCode != 0) {
      markTestSkipped('node is not on PATH');
      return;
    }
    final r = Process.runSync('node', ['tool/web/obscura/obscura_test.mjs']);
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}'.trim());
  });
}
