// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A refusal about who leads a class, or about the places of one date, says what to do, for every reason the server writes.
import 'dart:io';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/trace/feature_refusals.dart';
import 'package:deskilo/features/sessions/domain/session_leader_refusal.dart';
import 'package:deskilo/features/sessions/presentation/session_refusal_words.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(registerSessionRefusals);
  final l10n = AppLocalizationsEn();

  /// What a person reads for the server's [detail] under [code].
  String words(String? detail, {String code = DkCode.dko01}) => FeatureRefusals.wordsFor(l10n, code, detail) ?? '';

  test('every reason the leaders are refused with is known, and none is left over', () {
    final raised = <String>{};
    for (final f in Directory('supabase/schema/functions').listSync().whereType<File>()) {
      final name = f.path.split('/').last;
      if (!RegExp('^session_(leader|entry_lead|exception_save|engagement_set)').hasMatch(name)) continue;
      final refusals = RegExp("refuse\\('(?:${DkCode.dko01}|${DkCode.dko02})',[^;]*?reason[\\W]+(\\w+)");
      raised.addAll(refusals.allMatches(f.readAsStringSync()).map((m) => m.group(1)!));
    }
    expect(raised, {for (final r in SessionLeaderRefusalReason.values) r.wire});
  });

  test('the words say what to do, with the number the server names', () {
    expect(words('{"booked": 5, "reason": "places_booked"}'), startsWith('5 places are already booked'));
    expect(words('{"max": 2, "reason": "too_many_leaders"}'), 'At most 2 people lead a class here.');
    expect(
      words('{"reason": "leader_taken", "practitioner_id": "x"}', code: DkCode.dko02),
      l10n.refusalSessionLeaderTaken,
    );
    for (final reason in SessionLeaderRefusalReason.values) {
      expect(words('{"reason": "${reason.wire}"}'), isNot(contains(reason.wire)));
    }
  });

  test('an engagement refused says why, and terms that are missing are named as such', () {
    expect(words('employee_without_terms'), l10n.refusalSessionEmployeeWithoutTerms);
    expect(words('member_not_employee'), l10n.refusalSessionNotAnEmployee);
    expect(words('engagement_overlap'), l10n.refusalSessionEngagementOverlap);
    // a rule this app does not know is worded as one
    expect(words('a_rule_of_a_newer_server'), l10n.refusalSessionRule);
  });

  test('what was refused before keeps its words', () {
    expect(words('practitioner_taken', code: DkCode.dko02), l10n.refusalSessionPractitionerTaken);
    expect(words('room_taken', code: DkCode.dko02), l10n.refusalSessionRoomTaken);
    expect(SessionLeaderRefusal.of('entry_unknown'), isNull);
    expect(SessionLeaderRefusal.of(null), isNull);
  });
}
