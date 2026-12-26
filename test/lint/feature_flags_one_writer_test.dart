// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The switches of a business are written by one function of the server, feature_flags_write: it leaves the row that says who
// chose them and from where. A function that writes workspaces.feature_flags beside it changes switches and leaves nothing, so
// this rule fails on it.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The functions that may write the switches, each with its reason.
const _writers = <String, String>{
  'feature_flags_write': 'the one writer: it leaves the row that names the source',
  'workspaces_feature_marks': 'the trigger that keeps the marks of a waiting function; it changes no switch',
};

/// The callers of the one writer that ask for no right of the business themselves, each with its reason.
const _askElsewhere = <String, String>{
  'create_workspace': 'the creation: there is no business yet, whoever is signed in creates their own',
  'create_workspace_once': 'the creation, for the business it has just created for its caller',
  'create_organisation_house_once': 'the creation of a house: it asks for the owner of the organisation (organisation_owner_check)',
};

/// Whether the function [sql] asks for a right of the person who calls it.
bool asksForARight(String sql) => RegExp(r'\b(has_permission|command_actor|is_owner_of)\s*\(')
    .hasMatch(sql.replaceAll(RegExp(r'--[^\n]*'), ''));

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
    final functions = sqlFiles('supabase/schema/functions');
    expect(functions, isNotEmpty);
    final found = {
      for (final f in functions)
        if (writesFeatureFlags(f.readAsStringSync())) f.uri.pathSegments.last.replaceAll('.sql', ''),
    };
    expect(found, _writers.keys.toSet(),
        reason: 'call feature_flags_write with the source of the choice instead of writing feature_flags');
  });

  test('who calls the one writer asks for a right, because the writer asks for none', () {
    final silent = {
      for (final f in sqlFiles('supabase/schema/functions'))
        if (f.readAsStringSync() case final sql
            when sql.contains('perform public.feature_flags_write(') || sql.contains('return public.feature_flags_write('))
          if (!asksForARight(sql)) f.uri.pathSegments.last.replaceAll('.sql', ''),
    };
    expect(silent, _askElsewhere.keys.toSet(), reason: 'ask for the right before the switches are written');
    expect(asksForARight('begin perform public.feature_flags_write(a, b, null, c); end'), isFalse);
    expect(asksForARight("begin perform public.command_actor(a, 'manageConfiguration'); end"), isTrue);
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
