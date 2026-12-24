// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The classes a person may book in a business, each made whole from what is read about it. The classes and the person's own
// places have to be read; a teacher, a price, a course or a request only adds words, and never keeps the classes back.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/kept_unless_refused.dart';
import '../../../core/state/reads.dart';
import '../../../core/state/settled_value.dart';
import '../domain/class_offer.dart';
import '../domain/session_booking.dart';
import '../domain/session_join_requests.dart';
import '../domain/session_leaders.dart';
import 'class_price_providers.dart';
import 'session_booking_providers.dart';
import 'session_course_providers.dart' show sessionCoursesProvider;
import 'session_join_request_providers.dart';

/// Whose classes: the business, and the member of it who books.
typedef ClassOffersKey = ({String workspaceId, String memberId});

/// The classes as they were read last, null while they never were; how their read stands, and why the prices are missing.
typedef ClassOffers = ({AsyncValue<Object?> read, List<ClassOffer>? classes, Object? pricesError});

final classOffersProvider = Provider.autoDispose.family<ClassOffers, ClassOffersKey>((ref, key) {
  final (:workspaceId, :memberId) = key;
  final sessions = keptUnlessRefused(ref.watch(upcomingSessionsProvider(workspaceId)));
  final bookings = keptUnlessRefused(ref.watch(memberSessionBookingsProvider(key)));
  final prices = ref.watch(classPricesProvider(workspaceId));
  final names = {
    for (final MapEntry(key: id, :value)
        in (ref.watch(sessionTeachersProvider(workspaceId)).settled ?? const {}).entries) // empty-ok: names nobody
      if (value.name.isNotEmpty) id: value.name,
  };
  final onRequest = ref.watch(sessionRequestsOnProvider);
  final business = ref.watch(sessionJoinSettingsProvider(workspaceId)).business;
  final asked = ref.watch(myJoinRequestsProvider(workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider));
  // a request not read only hides that it waits, and the server refuses a second one in words
  final requests = asked.value ?? const <JoinRequest>[]; // empty-ok: only hides that it waits
  // a business that gives no course is not asked for them
  final courses = sessions.value?.any((session) => session.courseSeriesId != null) ?? false
      ? ref.watch(sessionCoursesProvider((workspaceId: workspaceId, memberId: memberId))).settled
      : null;
  final read = asOneRead([sessions, bookings]);
  if ((sessions.value, bookings.value) case (final known?, final places?)) {
    final mine = {
      for (final place in places)
        if (place.state != SessionBookingState.cancelled) place.sessionId: place,
    };
    return (
      read: read,
      classes: [
        for (final session in known)
          // an appointment stands among the classes of the person who has it, and of nobody else
          if (!session.appointment || mine.containsKey(session.id))
            ClassOffer(
              session,
              mine: mine[session.id],
              course: courses?.where((course) => course.id == session.courseSeriesId).firstOrNull,
              leaders: leaderNamesBy(names, session.leaders, practitionerId: session.practitionerId),
              teachers: [
                for (final id in session.teacherIds)
                  if (names[id] case final name?) (id: id, name: name),
              ],
              // a price read before a failure may have changed: none is said
              price: prices.hasError ? null : prices.value?[session.id],
              onRequest:
                  effectiveJoinMode(requestsOn: onRequest, session: session.join, business: business) ==
                  SessionJoinMode.request,
              request: latestJoinRequest(requests, session.id, session.courseSeriesId),
            ),
      ],
      pricesError: prices.error,
    );
  }
  return (read: read, classes: null, pricesError: null);
});

/// Reads the classes, the person's places and the prices again.
void readClassOffersAgain(WidgetRef ref, ClassOffersKey key) => ref
  ..invalidate(upcomingSessionsProvider(key.workspaceId))
  ..invalidate(memberSessionBookingsProvider(key))
  ..invalidate(classPricesProvider(key.workspaceId));
