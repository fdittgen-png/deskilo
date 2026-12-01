// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3031 — the instance installer hands each migration to psql as one
// argument of at most `maxSqlBytes`. 0589 was 150 KB as first written and
// failed "Install, resume and upgrade" only in CI. Every migration stays
// under that limit. (#4396: the margin of 10 kB a migration from 0589 on kept
// for the next restatement of a registry is gone -- the feature, template
// field and export registries are rows since 0949, 1046 and 1047, and adding
// to one is a few lines, never a restated function.)
import 'package:flutter_test/flutter_test.dart';

import '../../tool/instance_lifecycle/psql_management.dart';
import 'lint_sources.dart';

final _fileName = RegExp(r'^(\d{4})_[a-z0-9_]+\.sql$');

void main() {
  final files = sqlFiles('supabase/migrations')
      .where((f) => _fileName.hasMatch(f.uri.pathSegments.last))
      .toList();

  test('the migrations are found', () {
    expect(files.length, greaterThan(1000));
  });

  test('every migration fits the installer argument limit', () {
    final over = [
      for (final f in files)
        if (f.lengthSync() > maxSqlBytes)
          '${f.uri.pathSegments.last}: ${f.lengthSync()}',
    ];
    expect(over, isEmpty, reason: 'split it into two migrations');
  });
}
