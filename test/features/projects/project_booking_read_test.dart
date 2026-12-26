// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The booking on an entry as the projects' door answers it: a state of a newer server, no booking at all, one the reader may
// not see, and what is said of each and of a booking that became no event.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/projects/application/project_refusal.dart';
import 'package:deskilo/features/projects/data/member_time_repository.dart';
import 'package:deskilo/features/projects/data/project_repository.dart';
import 'package:deskilo/features/projects/domain/project_booking.dart';
import 'package:deskilo/features/projects/presentation/project_booking_words.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

/// An event as the server answers it, with [more] beside what every event has.
Map<String, Object?> _event(Map<String, Object?> more) => {
  'id': 'e1',
  'project': 'p1',
  'kind': 'Event',
  'label': 'Room',
  'day': '2026-12-28',
  'minutes': 60,
  ...more,
};

/// The booking the app reads of an entry with [more].
Future<ProjectBooking?> _read(Map<String, Object?> more) async =>
    (await ProjectRepository((_, _, _) async => {'entries': [_event(more)]}).work('w', 'p1')).entries.single.booking;

void main() {
  final l10n = AppLocalizationsEn();

  test('an entry without the field has no booking', () async => expect(await _read(const {}), isNull));

  test('a state this app does not know says that a place is reserved', () async {
    final booking = await _read(const {'booking': {'state': 'teleported', 'moved': false, 'id': 'r1'}});
    expect(booking!.state, ProjectBookingState.unknown);
    expect(projectBookingText(l10n, booking), 'A place is reserved');
  });

  test('who may not see the booking reads no detail of it', () async {
    final booking = await _read(const {'booking': {'state': 'checked_in', 'moved': true}});
    expect(booking!.id, isNull);
    expect(projectBookingText(l10n, booking), 'A place is reserved');
  });

  test('a booking with other times says so to who may see it', () async {
    final booking = await _read(const {'booking': {'state': 'reserved', 'moved': true, 'id': 'r1'}});
    expect(projectBookingText(l10n, booking!), 'A place is reserved. The booking has other times now.');
  });

  test('an event of a member says whether they may take it out', () async {
    Future<bool> removable(Map<String, Object?> more) async =>
        (await MemberTimeRepository((_, _, _) async => {'projects': <Object?>[], 'entries': <Object?>[], 'events': [_event(more)]})
                .mine('w'))
            .tasks
            .single
            .removable;
    expect(await removable(const {'removable': true}), isTrue);
    expect(await removable(const {}), isFalse);
  });

  for (final (code, details, refusal) in [
    (DkCode.dkg11, '{"field":"reservation","reason":"undecided"}', ProjectBookingRefusal.undecided),
    (DkCode.dkg11, '{"field":"reservation","reason":"cancelled"}', ProjectBookingRefusal.cancelled),
    (DkCode.dkg11, '{"field":"reservation","reason":"unknown"}', ProjectBookingRefusal.unknown),
    (DkCode.dkg11, '{"field":"day","reason":"outside_project"}', ProjectBookingRefusal.outsideProject),
    (DkCode.dkg11, '{"field":"project","reason":"closed"}', ProjectBookingRefusal.closed),
    (DkCode.dkn01, '{"reason":"booking"}', ProjectBookingRefusal.notTheirs),
    (DkCode.dkn01, '{"reason":"right"}', ProjectBookingRefusal.mayNotBook),
    (DkCode.dkn01, '{"reason":"feature"}', ProjectBookingRefusal.mayNotBook),
    (DkCode.dkn01, '{"reason":"team"}', ProjectBookingRefusal.notOnTeam),
  ]) {
    test('$details is said as ${refusal.name}', () {
      final error = Refusal(code: code, message: 'refused', details: details);
      expect(ProjectBookingRefusal.of(error), refusal);
      expect(projectBookingFailureText(l10n, error), isNot(contains('refused')));
    });
  }
}
