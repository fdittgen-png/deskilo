// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every refusal of an absence, and of a class that meets one, is said in its own words; a reason nobody knows is said to be
// unknown and never takes the words of another.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/problem_report.dart';
import 'package:deskilo/core/trace/feature_refusals.dart';
import 'package:deskilo/features/sessions/presentation/session_refusal_words.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

/// The server's refusals of an absence and of a class that meets one, in the words a person reads.
void main() {
  final l10n = AppLocalizationsEn();
  setUpAll(registerSessionRefusals);

  test('a date put onto a time away says that the person is away, not that they are taken', () {
    expect(FeatureRefusals.wordsFor(l10n, DkCode.dko02, 'practitioner_away'), l10n.refusalAbsenceAway);
    expect(FeatureRefusals.wordsFor(l10n, DkCode.dko02, 'practitioner_taken'), l10n.refusalSessionPractitionerTaken);
  });

  test('an approval that met a new class asks to look at it and decide again', () {
    expect(FeatureRefusals.wordsFor(l10n, DkCode.dko02, '{"reason": "class_assigned", "session_id": "s"}'),
        l10n.refusalAbsenceClassAssigned);
  });

  test('each reason of a refused absence has its words, and one nobody knows still says something', () {
    String? words(String reason) => FeatureRefusals.wordsFor(l10n, DkCode.dko19, '{"reason": "$reason"}');
    expect(words('unknown'), l10n.refusalAbsenceUnknown);
    expect(words('past'), l10n.refusalAbsencePast);
    expect(words('no_hours'), l10n.refusalAbsenceNoHours);
    expect(words('asked'), l10n.refusalAbsenceAsked);
    expect(words('begun'), l10n.refusalAbsenceBegun);
    expect(words('not_begun'), l10n.refusalAbsenceNotBegun);
    expect(words('over'), l10n.refusalAbsenceOver);
    expect(words('earlier'), l10n.refusalAbsenceEarlier);
    expect(words('state'), l10n.refusalAbsenceSettled);
    expect(words('dates'), l10n.refusalAbsenceShape);
    expect(words('something_new'), causeUnknown(l10n, l10n.refusalAbsenceNotSaved));
  });
}
