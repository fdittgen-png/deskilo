// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3639 (studio S10) -- what a person who booked a session is told. Each notice is an entry of its own type in their
// account, worded in every language (a called-off class says when what paid for it comes back), read by nobody else, and
// leading to the session on Classes. From Classes the person chooses which optional notices they get: a switch saves at
// once, a failed save says so and leaves the switch as the server has it, a failed read says so and is tried again. The
// choice is offered only while the business sends session notices, and fits a phone. Whoever teaches is told of a place
// taken or cancelled at short notice and of a session called off for too few people: each an entry of its own that
// opens the session's people, and three more switches offered only to them. A person whose pass ends soon is told by an
// entry naming the pass and its last day that opens what they hold, and finds its switch while the business sells
// passes.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/event_visibility.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_destination.dart';
import 'package:deskilo/features/events/presentation/event_labels.dart';
import 'package:deskilo/features/events/presentation/event_lines.dart';
import 'package:deskilo/features/sessions/providers/session_notice_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show JsonShapeException;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

WorkspaceEvent _event(EventType type, Map<String, Object?> payload) =>
    WorkspaceEvent(
      id: 'e-${type.dbName}',
      workspaceId: 'ws-1',
      type: type,
      action: EventAction.created,
      actorMemberId: 'm-1',
      subjectMemberId: 'm-1',
      payload: payload,
      status: EventStatus.applied,
      createdAt: DateTime.utc(2026, 12),
    );

const _kinds = [
  EventType.sessionBooked,
  EventType.sessionReminder,
  EventType.sessionPlaceOffered,
  EventType.sessionCalledOff,
];

/// What whoever teaches a session is told.
const _teacherKinds = [
  EventType.sessionBookedLate,
  EventType.sessionCancelledLate,
  EventType.sessionBelowMinimum,
];

/// A port whose first read or first write fails.
class _Flaky implements SessionNoticeChoicesPort {
  _Flaky({this.failRead = false, this.failWrite = false});

  final bool failRead;
  final bool failWrite;
  final _inner = InMemorySessionNoticeChoices();
  int reads = 0;

  @override
  Future<List<SessionNoticeChoice>> choices(String workspaceId) async {
    if (failRead && reads++ == 0) throw StateError('offline');
    return _inner.choices(workspaceId);
  }

  @override
  Future<List<SessionNoticeChoice>> choose(
    String workspaceId,
    SessionNoticeKind kind, {
    required bool enabled,
  }) async {
    if (failWrite) throw StateError('offline');
    return _inner.choose(workspaceId, kind, enabled: enabled);
  }
}

Future<void> _pump(
  WidgetTester tester, {
  required SessionNoticeChoicesPort port,
  Size size = const Size(800, 1400),
  Set<WorkspaceFeature>? features,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(),
        enabledFeaturesSyncProvider.overrideWithValue(
          features ?? WorkspaceFeature.values.toSet(),
        ),
        sessionNoticeChoicesPortProvider.overrideWithValue(port),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(
    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .push('/sessions/book'),
  );
  await tester.pumpAndSettle();
}

Finder _key(String k) => find.byKey(ValueKey(k));

bool _switchOn(WidgetTester tester, String raw) =>
    tester.widget<SwitchListTile>(_key('session-notice-$raw')).value;

void main() {
  group('the choices the server answers', () {
    test('in its order, a kind this app does not know left out', () {
      final choices = sessionNoticeChoicesFromJson([
        {'kind': 'session_booked', 'enabled': true},
        {'kind': 'session_moved', 'enabled': true},
        {'kind': 'session_reminder', 'enabled': false},
      ]);
      expect(choices.map((c) => '${c.kind.name}:${c.enabled}'), [
        'booked:true',
        'reminder:false',
      ]);
    });

    test(
      'a choice that says neither yes nor no is a shape error, never a default',
      () {
        expect(
          () => sessionNoticeChoicesFromJson([
            {'kind': 'session_reminder', 'enabled': null},
          ]),
          throwsA(isA<JsonShapeException>()),
        );
      },
    );
  });

  for (final language in const ['en', 'fr', 'de', 'es', 'it']) {
    test('$language: each notice is an entry of its own, in words', () {
      final l10n = lookupAppLocalizations(Locale(language));
      String line(WorkspaceEvent e) => eventLine(
        l10n,
        e,
        const {'m-1': 'Ada'},
        const {},
        MoneyFormat('EUR', locale: null),
      );
      final lines = {
        for (final k in _kinds) line(_event(k, const {'session_id': 's-1'})),
      };
      expect(lines, hasLength(_kinds.length));
      expect(
        lines.every((l) => l.isNotEmpty && !l.contains('Ada')),
        isTrue,
        reason: 'the person reads their own',
      );
      expect(
        line(
          _event(EventType.sessionCalledOff, const {
            'session_id': 's-1',
            'paid_back': true,
          }),
        ),
        '${l10n.eventSessionCalledOff} · ${l10n.eventSessionPaidBack}',
      );
      expect({
        for (final k in _kinds) eventTypeLabel(l10n, k),
      }, hasLength(_kinds.length));
    });
  }

  test('an entry leads to its session on Classes, and nobody but the person reads it', () {
    for (final k in _kinds) {
      expect(
        eventDestination(_event(k, const {'session_id': 's 1'})),
        '/sessions/book?session=s+1',
      );
      expect(eventTypeViewPermissions(k.dbName), isEmpty);
    }
    expect(eventDestination(_event(EventType.sessionBooked, const {})), isNull);
  });

  testWidgets('a switch saves at once; the choice reads back as saved', (
    tester,
  ) async {
    final port = InMemorySessionNoticeChoices();
    await _pump(tester, port: port);
    await tester.tap(_key('session-notices-open'));
    await tester.pumpAndSettle();
    expect(_switchOn(tester, 'session_booked'), isTrue);
    expect(_switchOn(tester, 'session_reminder'), isTrue);
    // someone who does not teach is not offered what is told about the sessions one teaches
    expect(_key('session-notice-session_booked_late'), findsNothing);
    await tester.tap(_key('session-notice-session_reminder'));
    await tester.pumpAndSettle();
    expect(port.writes, [(SessionNoticeKind.reminder, false)]);
    expect(_switchOn(tester, 'session_reminder'), isFalse);
    expect(_switchOn(tester, 'session_booked'), isTrue);
  });

  testWidgets(
    'a failed save says so and the switch stays as the server has it',
    (tester) async {
      await _pump(tester, port: _Flaky(failWrite: true));
      await tester.tap(_key('session-notices-open'));
      await tester.pumpAndSettle();
      await tester.tap(_key('session-notice-session_booked'));
      await tester.pumpAndSettle();
      final l10n = lookupAppLocalizations(const Locale('en'));
      expect(find.text(l10n.sessionNoticesSaveFailed), findsOneWidget);
      expect(_switchOn(tester, 'session_booked'), isTrue);
    },
  );

  testWidgets('a failed read says so and is tried again', (tester) async {
    final port = _Flaky(failRead: true);
    await _pump(tester, port: port);
    await tester.tap(_key('session-notices-open'));
    await tester.pumpAndSettle();
    expect(_key('session-notice-session_booked'), findsNothing);
    await tester.tap(_key('inline-banner-action'));
    await tester.pumpAndSettle();
    expect(_key('session-notice-session_booked'), findsOneWidget);
    expect(port.reads, greaterThanOrEqualTo(2));
  });

  testWidgets('offered only while the business sends session notices', (
    tester,
  ) async {
    await _pump(
      tester,
      port: InMemorySessionNoticeChoices(),
      features: {...WorkspaceFeature.values}
        ..remove(WorkspaceFeature.sessionNotices),
    );
    expect(_key('session-notices-open'), findsNothing);
  });

  testWidgets('fits a phone', (tester) async {
    await _pump(
      tester,
      port: InMemorySessionNoticeChoices(),
      size: const Size(390, 844),
    );
    await tester.tap(_key('session-notices-open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(_key('session-notice-session_reminder'), findsOneWidget);
  });
  test('the kinds about the sessions one teaches are read and marked as such', () {
    final choices = sessionNoticeChoicesFromJson([
      {'kind': 'session_booked', 'enabled': true},
      {'kind': 'session_booked_late', 'enabled': true},
      {'kind': 'session_cancelled_late', 'enabled': false},
      {'kind': 'session_below_minimum', 'enabled': true},
    ]);
    expect(choices.map((c) => '${c.kind.name}:${c.enabled}:${c.kind.teaching}'), [
      'booked:true:false',
      'bookedLate:true:true',
      'cancelledLate:false:true',
      'belowMinimum:true:true',
    ]);
  });

  for (final language in const ['en', 'fr', 'de', 'es', 'it']) {
    test('$language: what whoever teaches is told is an entry of its own, in words', () {
      final l10n = lookupAppLocalizations(Locale(language));
      final lines = {
        for (final k in [..._kinds, ..._teacherKinds])
          eventLine(l10n, _event(k, const {'session_id': 's-1'}), const {'m-1': 'Ada'}, const {},
              MoneyFormat('EUR', locale: null)),
      };
      expect(lines, hasLength(_kinds.length + _teacherKinds.length));
      expect(lines.any((l) => l.isEmpty || l.contains('Ada')), isFalse);
      expect({for (final k in _teacherKinds) eventTypeLabel(l10n, k)}, hasLength(_teacherKinds.length));
    });
  }

  test("what whoever teaches is told opens the session's people, and nobody else reads it", () {
    for (final k in _teacherKinds) {
      expect(eventDestination(_event(k, const {'session_id': 's 1'})), '/sessions/roster/s%201');
      expect(eventTypeViewPermissions(k.dbName), isEmpty);
    }
    expect(eventDestination(_event(EventType.sessionBelowMinimum, const {})), isNull);
  });

  testWidgets('whoever teaches finds a switch for each thing told about their sessions', (tester) async {
    final port = InMemorySessionNoticeChoices(teaches: true);
    await _pump(tester, port: port);
    await tester.tap(_key('session-notices-open'));
    // the dialog's opening, then the choices read from memory
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    for (final raw in const ['session_booked_late', 'session_cancelled_late', 'session_below_minimum']) {
      expect(_switchOn(tester, raw), isTrue, reason: raw);
    }
    await tester.tap(_key('session-notice-session_cancelled_late'));
    // the in-memory save answers at once: two frames rebuild the switch from the read that follows it
    await tester.pump();
    await tester.pump();
    expect(port.writes, [(SessionNoticeKind.cancelledLate, false)]);
    expect(_switchOn(tester, 'session_cancelled_late'), isFalse);
  });

  for (final language in const ['en', 'fr', 'de', 'es', 'it']) {
    test('$language: a pass ending soon names the pass and its last day', () {
      final l10n = lookupAppLocalizations(Locale(language));
      final event = _event(EventType.sessionPassEnding, const {
        'entitlement_id': 'h-1',
        'pass': 'Carte 5 cours',
        'valid_until': '2026-12-28',
      });
      String line(AppFormat? format) =>
          eventLine(l10n, event, const {}, const {}, MoneyFormat('EUR', locale: null), format: format);
      final dated = line(AppFormat(locale: language, currencyCode: 'EUR'));
      expect(dated, contains('Carte 5 cours'));
      expect(dated, contains('28'), reason: 'its last day');
      expect(dated, isNot(contains('2026-12-28')), reason: 'written as the page writes dates');
      expect(line(null), contains('Carte 5 cours'));
      expect(line(null), isNot(dated));
      expect(eventTypeLabel(l10n, EventType.sessionPassEnding), isNotEmpty);
    });
  }

  test('a pass ending soon opens what the person holds, and nobody else reads it', () {
    expect(eventDestination(_event(EventType.sessionPassEnding, const {'entitlement_id': 'h-1'})), '/sessions/held');
    expect(eventTypeViewPermissions('session_pass_ending'), isEmpty);
    final choices = sessionNoticeChoicesFromJson([
      {'kind': 'session_pass_ending', 'enabled': false},
    ]);
    expect(choices.map((c) => '${c.kind.name}:${c.enabled}:${c.kind.passes}:${c.kind.teaching}'), [
      'passEnding:false:true:false',
    ]);
  });

  testWidgets('the end of a pass has its switch while the business sells passes', (tester) async {
    final port = InMemorySessionNoticeChoices(passes: true);
    await _pump(tester, port: port);
    await tester.tap(_key('session-notices-open'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(_switchOn(tester, 'session_pass_ending'), isTrue);
    expect(_key('session-notice-session_booked_late'), findsNothing);
    await tester.tap(_key('session-notice-session_pass_ending'));
    await tester.pump();
    await tester.pump();
    expect(port.writes, [(SessionNoticeKind.passEnding, false)]);
    expect(_switchOn(tester, 'session_pass_ending'), isFalse);
    expect(
      (await InMemorySessionNoticeChoices().choices('ws-1')).map((c) => c.kind),
      isNot(contains(SessionNoticeKind.passEnding)),
      reason: 'not offered where the business sells no passes',
    );
  });
}
