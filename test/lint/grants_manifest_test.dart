// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rights of anon and authenticated: one question, asked in three places,
// and one list that a person can read.
//
// The replay (scripts/grants_check.sh in the database job) proves that
// assets/instance/grants.txt is what the migrations build. This proves, in a
// moment, that the doctor asks a live installation the same question, that the
// pgTAP file tests that question, and that the list is well formed.
import 'dart:io';

import 'package:deskilo/core/instance/instance_grants.dart';
import 'package:flutter_test/flutter_test.dart';

/// The statement of the script, without the comments above it.
String _question() {
  final text = File('scripts/public_grants.sql').readAsStringSync();
  return text.substring(text.indexOf('with relations as')).trim();
}

/// The lines of the committed list, in their order.
List<String> _lines() => [
  for (final line in File(instanceGrantsAssetPath).readAsLinesSync())
    if (line.isNotEmpty && !line.startsWith('#')) line,
];

void main() {
  test('the doctor asks the question that wrote the list, word for word', () {
    expect(publicGrantsSql.trim(), _question());
  });

  test('the database test asks it too', () {
    final test = File(
      'supabase/tests/database/1431_public_read_rights.sql',
    ).readAsStringSync();
    final asked = test
        .split('-- BEGIN QUESTION\n')
        .last
        .split('\n-- END QUESTION')
        .first;
    expect('$asked;', _question());
  });

  test('each line is a table or a column, a role and a right; sorted, once', () {
    final lines = _lines();
    final form = RegExp(
      r'^[a-z0-9_]+(\.[a-z0-9_]+)? (anon|authenticated) '
      r'(select|insert|update|delete)$',
    );
    expect(lines.where((l) => !form.hasMatch(l)), isEmpty);
    expect(lines, [...lines.toSet()]..sort());
  });

  test('the list has the read right the public directory starts with', () {
    expect(
      parseInstanceGrants(File(instanceGrantsAssetPath).readAsStringSync()),
      containsAll([
        for (final role in ['anon', 'authenticated'])
          for (final column in ['kind', 'url', 'key'])
            'installation_identity.personal_home_$column $role select',
      ]),
    );
  });
}
