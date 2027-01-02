// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every reason the server gives for not showing a business, and every part of a scenario's file it finds wrong, has a sentence of its
// own in the five languages; a reason this app does not know is left to the page.
import 'dart:io';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/trace/refusal_text.dart';
import 'package:deskilo/core/trace/shown_business_refusals.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

PostgrestException _refused(String details, {String code = DkCode.dkr37}) => PostgrestException(message: 'no', code: code, details: details);

/// What [pattern] finds in the function [name] as the migrations build it.
Set<String> _inFunction(String name, String pattern) => {
  for (final m in RegExp(pattern).allMatches(File('supabase/schema/functions/$name.sql').readAsStringSync())) m.group(1)!,
};

void main() {
  final reasons = _inFunction('operator_show_business_v1', r'''['"]reason['"](?:: "|, ')(\w+)''');
  final parts = {
    ..._inFunction('look_scenario_problem', r"return '(\w+)'"),
    ..._inFunction('operator_save_look_scenario_v1', r"v_problem := '(\w+)'"),
  };

  test('the reasons and the parts are read from the server\'s own functions', () {
    expect(reasons, containsAll(['unknown_business', 'real_person', 'runs_the_server']));
    expect(parts, containsAll(['format', 'words', 'shown_business_missing']));
  });

  for (final language in ['en', 'fr', 'de', 'es', 'it']) {
    test('each has its own sentence in $language', () {
      final l10n = lookupAppLocalizations(Locale(language));
      final said = {
        for (final reason in reasons) knownRefusalText(l10n, _refused('{"reason": "$reason", "left": []}')),
        for (final part in parts) knownRefusalText(l10n, _refused('{"reason": "scenario", "part": "$part"}')),
      };
      expect(said, isNot(contains(null)));
      expect(said, hasLength(reasons.length + parts.length));
    });
  }

  test('addresses of real people are counted and their tables named', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final text = shownBusinessRefusalText(
      l10n,
      _refused('{"reason": "real_person", "left": [{"table": "contacts", "count": 2}, {"table": "sign_in", "count": 1}, {"new": 1}]}'),
    );
    expect(text, startsWith('3 entries hold e-mail addresses'));
    expect(text, endsWith('Found in: contacts (2), sign_in (1)'));
  });

  test('another code, a reason not known here and details that are no object have no sentence', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(shownBusinessRefusalText(l10n, _refused('{"reason": "not_a_test"}', code: DkCode.dkr26)), isNull);
    for (final details in ['{"reason": "new"}', 'plain words', '[1]', '']) {
      expect(shownBusinessRefusalText(l10n, _refused(details)), isNull, reason: details);
    }
  });
}
