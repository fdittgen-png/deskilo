// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rooms and the hours an engagement has of its own, in the practitioner's sheet, on a phone (390) and at a desk (1440):
// through showEngagementPlaceSheet and its _EngagementRooms an engagement that is there is given both and emptied again,
// only what was changed is sent, its line says what it has, a new one takes them too, and hours that meet are refused
// before anything is kept.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart' show PractitionerDraft;
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

const _sizes = {'phone': Size(390, 844), 'desk': Size(1440, 960)};

/// The studio's rooms and people, with what each save sent of the engagements.
class _Resources extends InMemorySessionResources {
  _Resources(InMemoryPractitionerEngagements engagements)
    : super(
        offered: (_, _) async => false,
        rooms: {
          'ws-1': const [
            SessionRoom(id: 'r-blue', name: 'Blue room'),
            SessionRoom(id: 'r-green', name: 'Green room'),
            SessionRoom(id: 'r-old', name: 'Cellar', retired: true),
          ],
        },
        practitioners: {
          'ws-1': const [SessionPractitioner(id: 'p-dalia', displayName: 'Dalia Okafor')],
        },
        engagements: engagements,
      );

  final List<List<Map<String, Object?>>> sent = [];

  /// The detail the next save is refused with.
  String? refuse;

  @override
  Future<SessionPractitioner> savePractitioner(String workspaceId, PractitionerDraft draft, {String? id, int? expectedRevision}) {
    sent.add(draft.engagements.toJson());
    if (refuse case final detail?) throw PostgrestException(message: 'no', code: DkCode.dko01, details: detail);
    return super.savePractitioner(workspaceId, draft, id: id, expectedRevision: expectedRevision);
  }
}

/// The practitioners' page with Dalia, who is an employee under the engagement e-dalia, with [held] of its own.
Future<_Resources> _pump(WidgetTester tester, Size size, {Map<String, Object?> held = const {}}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final resources = _Resources(
    InMemoryPractitionerEngagements(
      engagements: {
        'ws-1': [
          PractitionerEngagement.fromJson({
            'id': 'e-dalia',
            'practitioner_id': 'p-dalia',
            'kind': 'owner',
            'valid_from': '2026-01-01',
            ...held,
          }),
        ],
      },
    ),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(money: DemoMoney(), sessionResources: resources),
        enabledFeaturesSyncProvider.overrideWithValue({
          for (final f in WorkspaceFeature.values)
            if (f != WorkspaceFeature.recordingPrivacy) f,
        }),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/sessions/practitioners'));
  await tester.pumpAndSettle();
  await _tap(tester, _key('session-practitioner-open-p-dalia'));
  return resources;
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// What the line of the engagement [id] says.
String _line(WidgetTester tester, String id) => [
  for (final text in tester.widgetList<Text>(find.descendant(of: _key(id), matching: find.byType(Text)))) text.data ?? '',
].join(' | ');

void main() {
  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    testWidgets('an engagement is given a room and hours, then emptied ($name)', (tester) async {
      final resources = await _pump(tester, size);
      expect(_line(tester, 'practitioner-engagement-e-dalia'), isNot(contains('own hours')));

      await _tap(tester, _key('practitioner-engagement-place-e-dalia'));
      expect(_key('engagement-room-r-old'), findsNothing, reason: 'a room out of use is not offered');
      expect(_key('engagement-rooms-all'), findsOneWidget);
      await _tap(tester, _key('engagement-room-r-blue'));
      await _tap(tester, _key('engagement-hours-add'));
      await _tap(tester, _key('engagement-place-save'));
      expect(_line(tester, 'practitioner-engagement-e-dalia'), allOf(contains('Blue room'), contains('own hours')));
      await _tap(tester, _key('session-practitioner-save'));

      final given = resources.sent.single.single;
      expect(given.keys, unorderedEquals(['id', 'room_ids', 'hours']), reason: 'its end stays as it is');
      expect(given['room_ids'], ['r-blue']);
      expect(given['hours'], [
        {'weekday': 1, 'starts': isA<String>(), 'ends': isA<String>()},
      ]);

      await _tap(tester, _key('session-practitioner-open-p-dalia'));
      expect(_line(tester, 'practitioner-engagement-e-dalia'), allOf(contains('Blue room'), contains('own hours')));
      await _tap(tester, _key('practitioner-engagement-place-e-dalia'));
      await _tap(tester, _key('engagement-room-r-blue'));
      await _tap(tester, _key('engagement-hours-0-remove'));
      await _tap(tester, _key('engagement-place-save'));
      await _tap(tester, _key('session-practitioner-save'));
      expect(resources.sent.last, [
        {'id': 'e-dalia', 'room_ids': <String>[], 'hours': <Object>[]},
      ]);
      await _tap(tester, _key('session-practitioner-open-p-dalia'));
      expect(_line(tester, 'practitioner-engagement-e-dalia'), isNot(contains('own hours')));
    });
  }

  testWidgets('only what was changed is sent, and nothing when nothing was', (tester) async {
    final resources = await _pump(
      tester,
      _sizes['desk']!,
      held: const {
        'room_ids': ['r-blue', 'r-old'],
        'hours': [
          {'weekday': 2, 'starts': '09:00:00', 'ends': '24:00:00'},
        ],
      },
    );
    await _tap(tester, _key('practitioner-engagement-place-e-dalia'));
    expect(_key('engagement-room-r-old'), findsOneWidget, reason: 'a room out of use it holds stays to be taken away');
    await _tap(tester, _key('engagement-place-save'));
    await _tap(tester, _key('session-practitioner-save'));
    expect(resources.sent.single, isEmpty);

    await _tap(tester, _key('session-practitioner-open-p-dalia'));
    await _tap(tester, _key('practitioner-engagement-place-e-dalia'));
    await _tap(tester, _key('engagement-room-r-green'));
    await _tap(tester, _key('engagement-place-save'));
    await _tap(tester, _key('practitioner-engagement-end-e-dalia'));
    await _tap(tester, _key('session-practitioner-save'));
    expect(resources.sent.last.single.keys, unorderedEquals(['id', 'valid_until', 'room_ids']));
    expect(resources.sent.last.single['room_ids'], unorderedEquals(['r-blue', 'r-old', 'r-green']));
  });

  testWidgets('hours that meet are not taken, and a cancelled change is none', (tester) async {
    final resources = await _pump(tester, _sizes['phone']!);
    await _tap(tester, _key('practitioner-engagement-place-e-dalia'));
    await _tap(tester, _key('engagement-hours-add'));
    await _tap(tester, _key('engagement-hours-add'));
    await _tap(tester, _key('engagement-hours-1-day-1'));
    await _tap(tester, _key('engagement-place-save'));
    expect(_key('engagement-place-save'), findsOneWidget, reason: 'the form stays');
    expect(_key('engagement-hours-1-problem'), findsOneWidget);
    await _tap(tester, _key('engagement-hours-1-remove'));
    await _tap(tester, _key('engagement-place-save'));
    expect(_key('engagement-place-save'), findsNothing);
    expect(resources.sent, isEmpty, reason: 'it is saved with the practitioner');
  });

  testWidgets('a new engagement takes a room and hours with it', (tester) async {
    final resources = await _pump(tester, _sizes['desk']!);
    await _tap(tester, _key('practitioner-engagement-add'));
    await _tap(tester, _key('practitioner-engagement-kind-employee'));
    await _tap(tester, _key('practitioner-engagement-member'));
    await tester.tap(find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('practitioner-engagement-member-')).first);
    await tester.pumpAndSettle();
    await _tap(tester, _key('practitioner-engagement-confirm'));
    await _tap(tester, _key('practitioner-engagement-added-0-place'));
    await _tap(tester, _key('engagement-room-r-green'));
    await _tap(tester, _key('engagement-hours-add'));
    await _tap(tester, _key('engagement-place-save'));
    expect(_line(tester, 'practitioner-engagement-added-0'), allOf(contains('Green room'), contains('own hours')));
    await _tap(tester, _key('session-practitioner-save'));
    expect(resources.sent.single.single, containsPair('room_ids', ['r-green']));
    expect(resources.sent.single.single['hours'], hasLength(1));
  });

  testWidgets('what the server refuses of them is said, and the sheet stays', (tester) async {
    final resources = await _pump(tester, _sizes['phone']!)
      ..refuse = 'engagement_rooms';
    await _tap(tester, _key('practitioner-engagement-place-e-dalia'));
    await _tap(tester, _key('engagement-room-r-blue'));
    await _tap(tester, _key('engagement-place-save'));
    await _tap(tester, _key('session-practitioner-save'));
    expect(find.textContaining('room of this engagement'), findsOneWidget);
    resources.refuse = null;
    await _tap(tester, _key('session-practitioner-save'));
    expect(resources.sent.last.single, containsPair('room_ids', ['r-blue']));
  });
}
