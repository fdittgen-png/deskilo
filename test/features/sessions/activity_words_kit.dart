// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A studio with yoga beside languages, for the tests of the words an activity has: the yoga speaks its kind's words, the
// languages say tutor for who teaches and students for who comes. The whole app runs on it, with the categories read, with
// categories that are no activities, or with a read that failed.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/money/domain/service_category.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/service_activity_provider.dart';
import 'package:deskilo/features/money/providers/service_category_providers.dart';
import 'package:deskilo/features/sessions/domain/appointments.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/domain/session_leaders.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart';
import 'package:deskilo/features/sessions/providers/session_product_providers.dart' show InMemorySessionProducts;
import 'package:deskilo/features/sessions/providers/session_roster_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/kind_words.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

/// What the business's categories answer.
enum CategoryRead { activities, plain, failed }

/// Two services, each in a category of its own.
const activityServices = [
  ServiceItem(
    id: 'yoga',
    workspaceId: 'w',
    name: 'Morning yoga',
    priceCents: 0,
    active: true,
    categoryId: 'c-yoga',
    session: ServiceSessionFacts(offeredAs: ServiceOffer.klass),
  ),
  ServiceItem(
    id: 'lang',
    workspaceId: 'w',
    name: 'French A1',
    priceCents: 0,
    active: true,
    categoryId: 'c-lang',
    session: ServiceSessionFacts(offeredAs: ServiceOffer.klass),
  ),
];

/// The category [id] called [label], which is the activity [activity].
ServiceCategory activityCategory(String id, String label, ServiceActivity activity) =>
    ServiceCategory(id: id, code: id, label: label, sortOrder: 0, retired: false, activity: activity);

/// The yoga speaks its kind's words, the languages have a word of their own for who teaches.
Future<List<ServiceCategory>> activityCategories(CategoryRead read) async => switch (read) {
  CategoryRead.failed => throw StateError('not read'),
  CategoryRead.plain => [
    activityCategory('c-yoga', 'Yoga', const ServiceActivity()),
    activityCategory('c-lang', 'Languages', const ServiceActivity()),
  ],
  CategoryRead.activities => [
    activityCategory('c-yoga', 'Yoga', const ServiceActivity(variant: 'studio')),
    activityCategory(
      'c-lang',
      'Languages',
      const ServiceActivity(
        variant: 'languages',
        words: {
          'en': {'sessionTimetablePractitioner': 'Tutor'},
        },
      ),
    ),
  ],
};

/// What the business says of its activities, with the words of the app's own kinds.
final activityBusiness = ServiceActivityBusiness(
  kinds: (_) => const [],
  kindName: (_, _) => null,
  kindWord: (l10n, kind, key) => kindWordsOf(kind)?.call(l10n, key),
  settings: const AsyncLoading<SettingsSet>(),
  readSettingsAgain: () {},
  settingName: (_, key) => key,
  settingValue: (_, _, _) => '',
  settingProblem: (_, _) => '',
);

final activityStart = kTestNow.add(const Duration(days: 1));

/// The roster of the service [id], given by Ana.
SessionRoster _roster(String id) => SessionRoster(
  sessionId: id,
  startsAt: activityStart,
  endsAt: activityStart.add(const Duration(hours: 1)),
  state: RosterSessionState.scheduled,
  service: activityServices.firstWhere((s) => s.id == id).name,
  practitioner: 'Ana',
  capacity: 8,
  places: const [],
);

/// The class of the service [s] as whoever books it reads it: the yoga first, two hours before the languages.
BookableSession activityClass(ServiceItem s, {List<SessionLeader> leaders = const []}) {
  final start = activityStart.add(Duration(hours: 2 * activityServices.indexOf(s)));
  return BookableSession(
    id: s.id,
    serviceId: s.id,
    serviceName: s.name,
    practitionerId: 'p-ana',
    startsAt: start,
    endsAt: start.add(const Duration(hours: 1)),
    roomName: 'Hall',
    capacity: 8,
    leaders: leaders,
  );
}

/// The app at [route], [width] wide, with the categories as [read]; Ana gives everything, beside [leaders] in the classes
/// to book, [products] are the passes it sells, [without] the features it has off, and [overrides] are the test's own.
Future<void> pumpActivities(
  WidgetTester tester,
  double width,
  CategoryRead read,
  String route, {
  List<SessionLeader> leaders = const [],
  InMemorySessionProducts? products,
  Set<WorkspaceFeature> without = const {},
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        ...standardTestOverrides(sessionProducts: products),
        enabledFeaturesSyncProvider.overrideWithValue(
          {...WorkspaceFeature.values}.difference({WorkspaceFeature.recordingPrivacy, ...without}),
        ),
        serviceActivityBusinessProvider.overrideWith((ref, _) => activityBusiness),
        serviceCategoriesProvider.overrideWith((ref, _) => activityCategories(read)),
        allServicesProvider.overrideWith((ref) async => activityServices),
        sessionRosterProvider.overrideWith((ref, key) async => _roster(key.sessionId)),
        appointmentServicesProvider.overrideWith(
          (ref, _) async => [
            for (final s in activityServices)
              AppointmentService(
                id: s.id,
                name: s.name,
                durationMinutes: 60,
                practitioners: const [
                  AppointmentPractitioner(id: 'p-ana', name: 'Ana'),
                  AppointmentPractitioner(id: 'p-tom', name: 'Tom'),
                ],
              ),
          ],
        ),
        freeTimesProvider.overrideWith((ref, _) async => const <FreeTime>[]),
        sessionTeachersProvider.overrideWith(
          (ref, _) async => const {'p-ana': SessionTeacher(name: 'Ana'), 'p-tom': SessionTeacher(name: 'Tom')},
        ),
        upcomingSessionsProvider.overrideWith(
          (ref, _) async => [for (final s in activityServices) activityClass(s, leaders: leaders)],
        ),
        ...overrides,
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(route));
  await tester.pumpAndSettle();
}

/// A widget of the page on screen that opens a sheet, and what it reads through.
(BuildContext, WidgetRef) activityPage(WidgetTester tester) {
  final widget = find.descendant(
    of: find.byType(Scaffold).last,
    matching: find.byWidgetPredicate((w) => w is ConsumerWidget || w is ConsumerStatefulWidget),
  );
  final element = tester.element(widget.first);
  return (element, element as WidgetRef);
}

/// The text under the key [key].
String? saidUnder(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data;
