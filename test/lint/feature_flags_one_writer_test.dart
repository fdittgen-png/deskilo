// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The switches of a business are written by one function of the server, feature_flags_write: it leaves the row that says who
// chose them and from where. A function that writes workspaces.feature_flags beside it changes switches and leaves nothing, so
// this rule fails on it.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The functions that may write the switches, each with its reason.
const _writers = <String, String>{
  'feature_flags_write': 'the one writer: it leaves the row that names the source',
  'workspaces_feature_marks': 'the trigger that keeps the marks of a waiting function; it changes no switch',
};

/// Every way a function writes the switches itself: an update of the column, a business inserted with it, or a trigger that sets it.
final _writes = [
  RegExp(r'update\s+(?:only\s+)?(?:public\.)?workspaces\b(?:(?!\bwhere\b)[^;])*?\bset\b(?:(?!\bwhere\b)[^;])*?\bfeature_flags\s*=', caseSensitive: false),
  RegExp(r'insert\s+into\s+(?:public\.)?workspaces\b\s*(?:as\s+\w+\s*)?\([^)]*\bfeature_flags\b', caseSensitive: false),
  RegExp(r'\bnew\.feature_flags\s*:?=(?!=)', caseSensitive: false),
];

/// Whether the function [sql] writes the switches of a business; what stands in a comment does not count.
bool writesFeatureFlags(String sql) {
  final code = sql.replaceAll(RegExp(r'--[^\n]*'), '');
  return _writes.any((w) => w.hasMatch(code));
}

void main() {
  test('only the inner function writes the switches of a business', () {
    final functions = [
      for (final f in Directory('supabase/schema/functions').listSync())
        if (f is File && f.path.endsWith('.sql')) f,
    ];
    expect(functions, isNotEmpty);
    final found = {
      for (final f in functions)
        if (writesFeatureFlags(f.readAsStringSync())) f.uri.pathSegments.last.replaceAll('.sql', ''),
    };
    expect(found, _writers.keys.toSet(),
        reason: 'call feature_flags_write with the source of the choice instead of writing feature_flags');
  });

  test('a function made for it is found, a reading one is not', () {
    expect(writesFeatureFlags("update public.workspaces w\n set name = 'x', feature_flags = w.feature_flags || v where id = 1;"), isTrue);
    expect(writesFeatureFlags('update workspaces set feature_flags=v where id = 1;'), isTrue);
    expect(writesFeatureFlags('insert into public.workspaces\n (name, feature_flags) values (a, b);'), isTrue);
    expect(writesFeatureFlags('new.feature_flags := v;'), isTrue);
    expect(writesFeatureFlags('update public.workspaces set name = a where feature_flags = b;'), isFalse);
    expect(writesFeatureFlags('-- update public.workspaces set feature_flags = v;\nselect feature_flags from public.workspaces;'), isFalse);
  });
}
