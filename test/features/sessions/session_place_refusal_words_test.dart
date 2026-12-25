// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why a class or an appointment is not taken (DKO02), as the person who plans reads it: the activity of the class and the
// engagement of who gives it have sentences of their own, beside the room or the teacher they are about, and a reason this
// app does not know no longer reads as "the practitioner is taken".
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/trace/feature_refusals.dart';
import 'package:deskilo/features/sessions/domain/timetable_field_refusal.dart';
import 'package:deskilo/features/sessions/presentation/session_refusal_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(registerSessionRefusals);

  for (final locale in AppLocalizations.supportedLocales) {
    final l10n = lookupAppLocalizations(locale);
    String? words(String? detail, {String code = DkCode.dko02}) => FeatureRefusals.wordsFor(l10n, code, detail);

    test('each reason about the place has a sentence of its own ($locale)', () {
      final said = {
        for (final detail in ['room_activity', 'practitioner_activity', 'room_engagement', 'practitioner_taken', 'room_taken', 'later'])
          detail: words(detail),
        'leader': words('{"reason": "leader_activity", "practitioner_id": "x"}', code: DkCode.dko01),
        'leader_service': words('{"reason": "leader_service", "practitioner_id": "x"}', code: DkCode.dko01),
        'engagement_rooms': words('engagement_rooms', code: DkCode.dko01),
        'engagement_hours': words('engagement_hours', code: DkCode.dko01),
        'rule': words('later', code: DkCode.dko01),
      };
      expect(said.values.toSet(), hasLength(said.length), reason: '$said');
    });
  }

  test('a reason nobody knows is neutral, with a detail and without', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    for (final detail in [null, '', 'something_later', '{"reason": "something_later"}']) {
      expect(FeatureRefusals.wordsFor(l10n, DkCode.dko02, detail), isNot(l10n.refusalSessionPractitionerTaken), reason: '$detail');
    }
  });

  test('a room is said at the room, a teacher at the teacher', () {
    String? field(String detail) => TimetableFieldRefusal.of(detail)?.fieldKey;
    expect(field('room_activity'), 'room');
    expect(field('room_engagement'), 'room');
    expect(field('practitioner_activity'), 'practitioner');
  });
}
