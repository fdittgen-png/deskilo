// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An appointment is for one person: free or taken, theirs, given by a practitioner. A class keeps its own words.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/sessions/domain/class_offer.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/presentation/session_booking_act.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart' show kTestNow;

BookableSession _session({required bool appointment, int taken = 0}) => BookableSession(
  id: 's-1',
  serviceName: 'Osteopathy',
  startsAt: kTestNow,
  endsAt: kTestNow.add(const Duration(hours: 1)),
  capacity: 1,
  taken: taken,
  appointment: appointment,
);

/// None of these words holds a time.
class _NoFormat extends Fake implements AppFormat {}

/// What is said of a session that is taken, that the reader holds, and whose leader is not named.
List<String?> _words(AppLocalizations l10n, AppFormat format, {required bool appointment}) {
  final held = ClassOffer(
    _session(appointment: appointment, taken: 1),
    mine: const MySessionBooking(id: 'b-1', sessionId: 's-1', state: SessionBookingState.booked),
  );
  return [
    sessionPlacesText(l10n, held.session),
    sessionMineText(l10n, format, held),
    classLeadersText(l10n, held),
  ];
}

void main() {
  for (final locale in AppLocalizations.supportedLocales) {
    test('an appointment never speaks of a class, ${locale.languageCode}', () {
      final l10n = lookupAppLocalizations(locale), format = _NoFormat();
      final one = _words(l10n, format, appointment: true), many = _words(l10n, format, appointment: false);
      expect(one, [l10n.appointmentTaken, l10n.appointmentYours, l10n.appointmentPractitionerNotNamed]);
      expect(many, [l10n.sessionBookingFull(0), l10n.sessionBookingYouAreIn, l10n.sessionBookingTeacherNotNamed]);
      expect(one.first, isNot(many.first));
      expect(one[1], isNot(many[1]));
    });
  }

  test('an appointment nobody holds is still free', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(sessionPlacesText(l10n, _session(appointment: true)), 'Still free');
    expect(sessionPlacesText(l10n, _session(appointment: true, taken: 1)), 'Taken');
  });
}
