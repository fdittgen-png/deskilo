// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A studio with yoga beside languages: the class, the appointment and the roster of each speak its own words, on a phone
// and on a desktop. A business without activities, and one whose categories could not be read, keeps its own word.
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
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart';
import 'package:deskilo/features/sessions/providers/session_roster_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/kind_words.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

/// What the business's categories answer.
enum _Read { activities, plain, failed }

/// Two services, each in a category of its own.
const _services = [
  ServiceItem(id: 'yoga', workspaceId: 'w', name: 'Morning yoga', priceCents: 0, active: true, categoryId: 'c-yoga'),
  ServiceItem(id: 'lang', workspaceId: 'w', name: 'French A1', priceCents: 0, active: true, categoryId: 'c-lang'),
];

/// A category that is the activity [activity].
ServiceCategory _category(String id, ServiceActivity activity) =>
    ServiceCategory(id: id, code: id, label: id, sortOrder: 0, retired: false, activity: activity);

/// The yoga speaks its kind's words, the languages have a word of their own for who teaches.
Future<List<ServiceCategory>> _categories(_Read read) async => switch (read) {
  _Read.failed => throw StateError('not read'),
  _Read.plain => [_category('c-yoga', const ServiceActivity()), _category('c-lang', const ServiceActivity())],
  _Read.activities => [
    _category('c-yoga', const ServiceActivity(variant: 'studio')),
    _category(
      'c-lang',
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
final _business = ServiceActivityBusiness(
  kinds: (_) => const [],
  kindName: (_, _) => null,
  kindWord: (l10n, kind, key) => kindWordsOf(kind)?.call(l10n, key),
  settings: const AsyncLoading<SettingsSet>(),
  readSettingsAgain: () {},
  settingName: (_, key) => key,
  settingValue: (_, _, _) => '',
  settingProblem: (_, _) => '',
);

final _start = kTestNow.add(const Duration(days: 1));

/// The roster of the service [id], given by Ana.
SessionRoster _roster(String id) => SessionRoster(
  sessionId: id,
  startsAt: _start,
  endsAt: _start.add(const Duration(hours: 1)),
  state: RosterSessionState.scheduled,
  service: _services.firstWhere((s) => s.id == id).name,
  practitioner: 'Ana',
  capacity: 8,
  places: const [],
);

/// The app at [route], [width] wide, with the categories as [read].
Future<void> _pump(WidgetTester tester, double width, _Read read, String route) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        ...standardTestOverrides(),
        enabledFeaturesSyncProvider.overrideWithValue(
          WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy),
        ),
        serviceActivityBusinessProvider.overrideWith((ref, _) => _business),
        serviceCategoriesProvider.overrideWith((ref, _) => _categories(read)),
        allServicesProvider.overrideWith((ref) async => _services),
        sessionRosterProvider.overrideWith((ref, key) async => _roster(key.sessionId)),
        appointmentServicesProvider.overrideWith(
          (ref, _) async => [
            for (final s in _services)
              AppointmentService(
                id: s.id,
                name: s.name,
                durationMinutes: 60,
                practitioners: const [AppointmentPractitioner(id: 'p-ana', name: 'Ana')],
              ),
          ],
        ),
        freeTimesProvider.overrideWith((ref, _) async => const <FreeTime>[]),
        upcomingSessionsProvider.overrideWith(
          (ref, _) async => [
            for (final (i, s) in _services.indexed)
              BookableSession(
                id: s.id,
                serviceId: s.id,
                serviceName: s.name,
                practitionerId: 'p-ana',
                startsAt: _start.add(Duration(hours: 2 * i)),
                endsAt: _start.add(Duration(hours: 2 * i + 1)),
                roomName: 'Hall',
                capacity: 8,
              ),
          ],
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(route));
  await tester.pumpAndSettle();
}

/// The text under the key [key].
String? _said(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data;

/// Finds [text] in the details of a class.
Finder _inDetails(String text) =>
    find.descendant(of: find.byKey(const ValueKey('class-offer')), matching: find.textContaining(text));

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('at $width each class says who gives it in its own word', (tester) async {
      await _pump(tester, width, _Read.activities, '/sessions/book?session=lang');
      expect(_inDetails('Tutor: '), findsOneWidget);
      await _pump(tester, width, _Read.activities, '/sessions/book?session=yoga');
      expect(_inDetails('Teacher: '), findsOneWidget);
      for (final read in [_Read.plain, _Read.failed]) {
        await _pump(tester, width, read, '/sessions/book?session=lang');
        expect(find.byKey(const ValueKey('class-offer')), findsOneWidget);
        expect(_inDetails('Tutor'), findsNothing);
        expect(_inDetails('Teacher: '), findsNothing);
      }
    });

    testWidgets('at $width an appointment asks for the person in the word of its service', (tester) async {
      await _pump(tester, width, _Read.activities, '/sessions/appointment');
      await tester.tap(find.byKey(const ValueKey('appointment-service-lang')));
      await tester.pumpAndSettle();
      expect(_said(tester, 'appointment-practitioner-title'), 'Tutor');
      await tester.tap(find.byKey(const ValueKey('appointment-service-yoga')));
      await tester.pumpAndSettle();
      expect(_said(tester, 'appointment-practitioner-title'), 'Teacher');
      for (final read in [_Read.plain, _Read.failed]) {
        await _pump(tester, width, read, '/sessions/appointment');
        expect(_said(tester, 'appointment-practitioner-title'), 'With whom');
      }
    });

    testWidgets('at $width a roster says who comes and who gives it in its own words', (tester) async {
      await _pump(tester, width, _Read.activities, '/sessions/roster/lang');
      expect(_said(tester, 'roster-participants'), 'Students');
      expect(find.textContaining('Tutor: Ana'), findsOneWidget);
      await _pump(tester, width, _Read.activities, '/sessions/roster/yoga');
      expect(_said(tester, 'roster-participants'), 'Participants');
      expect(find.textContaining('Teacher: Ana'), findsOneWidget);
      for (final read in [_Read.plain, _Read.failed]) {
        await _pump(tester, width, read, '/sessions/roster/lang');
        expect(_said(tester, 'roster-participants'), 'Participants');
        expect(find.textContaining('Tutor'), findsNothing);
        expect(find.textContaining('Ana'), findsOneWidget);
      }
    });
  }
}
