// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4563 -- prints the share line each long restatement of this branch's migrations must carry, counted exactly as
// test/lint/migration_review_classes_test.dart counts it (tool/migration_share/share.dart):
//
//   dart run tool/migration_share.dart
//   1052_counter_line_variant_of_item.sql: counter_lines_of: -- restates 0973: 11 of 139 lines change (missing)
//
// The number is the newest earlier migration that defines the function whole (a later anchored patch is not one), so
// the line is pasted as printed.
//
// Exit 0 when every one is already stated, 1 when one is missing or wrong, 2 without a merge base with origin/master.
import 'dart:io';

import 'migration_share/share.dart';

String? _git(List<String> args) {
  try {
    final r = Process.runSync('git', args);
    return r.exitCode == 0 ? (r.stdout as String).trim() : null;
  } on ProcessException {
    return null;
  }
}

void main() {
  final base = _git(['merge-base', 'HEAD', 'origin/master']);
  if (base == null) {
    stderr.writeln('migration_share: no merge base with origin/master: nothing to compare');
    exit(2);
  }
  final files = Directory('supabase/migrations').listSync().whereType<File>().where((f) => f.path.endsWith('.sql')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  final checks = branchShares(
    [for (final f in files) (name: f.uri.pathSegments.last, sql: f.readAsStringSync())],
    onMaster: (name) => _git(['cat-file', '-e', '$base:supabase/migrations/$name']) != null,
    snapshotAtBase: (fn) => _git(['show', '$base:supabase/schema/functions/$fn.sql'])?.split('\n').skip(2).join('\n'),
  );
  var faults = 0;
  for (final c in checks) {
    if (c.fault != null) faults++;
    stdout.writeln('${c.migration}: ${c.fn}: -- restates ${c.restates ?? 'NNNN'}: ${c.want} (${c.fault == null ? 'stated' : 'missing or wrong'})');
  }
  exit(faults == 0 ? 0 : 1);
}
