// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The WhatsApp groups on the page of a class, a course or an activity: the group of it for those it is meant for, and the way to send word
// of the class for those who may change it. The text says what, when and where, and nobody's name.
import 'package:deskilo/app/whatsapp_groups_wiring.dart';
import 'package:deskilo/features/members/data/in_memory_whatsapp_groups.dart';
import 'package:deskilo/features/members/domain/whatsapp_group.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:deskilo/features/sessions/providers/class_whatsapp_place.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/whatsapp_groups.dart';

const _workspace = Workspace(id: 'w', name: 'House', inviteCode: 'x', countryCode: 'FR', currencyCode: 'EUR', timezone: 'Europe/Paris');
const _class = ServiceItem(id: 'class-1', workspaceId: 'w', name: 'Yoga Flow', priceCents: 0, active: true, categoryId: 'activity-1');
const _planned = 'Yoga Flow, Monday, 5 January 2026, 18:00–19:00, Studio 1';

/// The class as its page says it; [gone] when it no longer takes place.
ClassForWhatsapp _of({String serviceId = 'class-1', String? courseId, bool gone = false}) =>
    (serviceId: serviceId, courseId: courseId, when: 'Monday, 5 January 2026, 18:00–19:00', roomId: '', roomName: 'Studio 1', page: '/sessions/book?session=s1', gone: gone);

/// A group for the one [kind] of thing called [id].
ManagedWhatsappGroup _groupOf(WhatsappAudienceKind kind, String id) =>
    ManagedWhatsappGroup(id: '${kind.name}-group', name: '${kind.name} group', link: 'https://chat.whatsapp.com/${kind.name}Code1', audience: WhatsappAudience(kind, id: id));

/// Groups whose list cannot be read.
class _Broken implements WhatsappGroupRepository {
  @override
  Future<List<MyWhatsappGroup>> mine(String workspaceId) async => throw StateError('no answer');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late List<String> copied;

  /// The page of [of] for a person who is given [groups] and holds [held].
  Future<List<Uri>> show(
    WidgetTester tester,
    WhatsappGroupRepository groups, {
    ClassForWhatsapp? of,
    Set<WorkspacePermission> held = const {WorkspacePermission.manageServices},
    Set<WorkspaceFeature> features = const {WorkspaceFeature.whatsappIntegration, WorkspaceFeature.sessions},
    Locale locale = const Locale('en'),
  }) async {
    copied = [];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final opened = <Uri>[];
    await pump(
      tester,
      Consumer(builder: (context, ref, _) => ref.watch(classWhatsappPlaceProvider)(of ?? _of())),
      groups,
      opened: opened,
      locale: locale,
      more: [
        classWhatsappFromApp,
        currentWorkspaceProvider.overrideWith((ref) async => _workspace),
        enabledFeaturesSyncProvider.overrideWithValue(features),
        myPermissionsProvider.overrideWithValue(held),
        allServicesProvider.overrideWith((ref) async => [_class]),
      ],
    );
    return opened;
  }

  /// Taps the one with [key].
  Future<void> tap(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }

  /// The text as it stands in the sheet.
  String text(WidgetTester tester) =>
      tester.widget<EditableText>(find.descendant(of: find.byKey(const ValueKey('whatsapp-send-text')), matching: find.byType(EditableText))).controller.text;

  testWidgets('a class sent to its group: what, when and where with the page, then the link of the group is opened', (tester) async {
    final opened = await show(tester, groupsFor('teacher'));
    expect(find.text('Yoga'), findsOneWidget, reason: 'the group of the class stands on its page');
    expect(find.text('Everyone'), findsNothing, reason: 'the one for everybody stands in the directory');
    await tap(tester, 'class-whatsapp-send');
    expect(text(tester).split('\n').first, _planned);
    expect(text(tester).split('\n').last, endsWith('#/sessions/book?session=s1'));
    expect(find.byKey(const ValueKey('whatsapp-send-restricted')), findsOneWidget, reason: 'not everybody can open the page');
    expect(find.byKey(const ValueKey('whatsapp-send-messages')), findsNothing);
    await tap(tester, 'whatsapp-send-copy');
    expect(copied, [text(tester)]);
    expect(opened, isEmpty);
    await tap(tester, 'whatsapp-send-open');
    expect(opened, [Uri.parse(yoga.link)]);
  });

  testWidgets('a changed class says so, and what the person wrote besides stays', (tester) async {
    await show(tester, groupsFor('teacher'));
    await tap(tester, 'class-whatsapp-send');
    await tester.enterText(find.byKey(const ValueKey('whatsapp-send-text')), '${text(tester)}\nBring a towel');
    await tap(tester, 'whatsapp-send-begin-1');
    expect(text(tester).split('\n').first, 'Changed: $_planned');
    expect(text(tester), endsWith('Bring a towel'));
    await tap(tester, 'whatsapp-send-begin-2');
    expect(text(tester).split('\n').first, 'Cancelled: $_planned');
  });

  testWidgets('a class that no longer takes place is offered as cancelled', (tester) async {
    await show(tester, groupsFor('teacher'), of: _of(gone: true));
    await tap(tester, 'class-whatsapp-send');
    expect(text(tester).split('\n').first, 'Cancelled: $_planned');
  });

  testWidgets('the groups to choose from: the one of the class first, then the one for everybody, and none the person is not given', (tester) async {
    await show(tester, groupsFor('teacher'));
    await tap(tester, 'class-whatsapp-send');
    double left(String id) => tester.getTopLeft(find.byKey(ValueKey('whatsapp-send-group-$id'))).dx;
    expect(left('yoga'), lessThan(left('all')));
    expect(find.text('Team'), findsNothing);
    await show(tester, groupsFor('admin'));
    await tap(tester, 'class-whatsapp-send');
    expect(left('all'), lessThan(left('team')), reason: 'no group of the class for this person');
    expect(find.text('Yoga'), findsNothing);
  });

  testWidgets('a course and an activity show the group of theirs', (tester) async {
    for (final (kind, id) in const [(WhatsappAudienceKind.course, 'course-1'), (WhatsappAudienceKind.activity, 'activity-1')]) {
      final groups = InMemoryWhatsappGroups([_groupOf(kind, id), _groupOf(kind, 'other')], me: () => 'm', isMeant: (_) => true, manages: () => false);
      await show(tester, groups, of: _of(courseId: 'course-1'), held: const {});
      expect(find.text('${kind.name} group'), findsOneWidget);
    }
  });

  testWidgets('who may not change the class sees its group and no way to send', (tester) async {
    await show(tester, groupsFor('student'), held: const {});
    expect(find.text('Yoga'), findsOneWidget);
    expect(find.byKey(const ValueKey('class-whatsapp-send')), findsNothing);
  });

  testWidgets('nothing stands there without a group for the person, or with the function off', (tester) async {
    await show(tester, groupsFor('guest'));
    expect(find.byType(TextButton), findsNothing);
    await show(tester, groupsFor('student'), of: _of(serviceId: 'class-2'), held: const {});
    expect(find.byType(ListTile), findsNothing);
    await show(tester, groupsFor('teacher'), features: const {WorkspaceFeature.sessions});
    expect(find.byType(ListTile), findsNothing);
    expect(find.byType(TextButton), findsNothing);
  });

  testWidgets('groups that could not be read say so on the page, and are read again', (tester) async {
    await show(tester, _Broken());
    expect(find.byKey(const ValueKey('class-whatsapp-again')), findsOneWidget);
  });

  testWidgets('the sheet stands in every language and width, at twice the size of the text', (tester) async {
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    for (final language in const ['en', 'de', 'fr', 'es', 'it']) {
      for (final width in const [390.0, 768.0, 1440.0]) {
        tester.view.physicalSize = Size(width, 900);
        await show(tester, groupsFor('teacher'), locale: Locale(language));
        await tap(tester, 'class-whatsapp-send');
        await tap(tester, 'whatsapp-send-begin-2');
        expect(tester.takeException(), isNull, reason: '$language $width');
      }
    }
  });

  test('the next day of a weekly class, and the last one when it is over', () {
    TimetableEntry entry({DateTime? from, DateTime? until}) => TimetableEntry(
      id: 'e', serviceId: 'class-1', practitionerId: 'p', weekday: DateTime.monday, startMinute: 1080, durationMinutes: 60, capacity: 8,
      validFrom: from ?? DateTime(2026), validUntil: until,
    );
    final wednesday = DateTime(2026, 1, 7);
    expect(nextDayOf(entry(), wednesday), DateTime.utc(2026, 1, 12));
    expect(nextDayOf(entry(), DateTime(2026, 1, 5)), DateTime.utc(2026, 1, 5), reason: 'today is one');
    expect(nextDayOf(entry(from: DateTime(2026, 2, 3)), wednesday), DateTime.utc(2026, 2, 9));
    expect(nextDayOf(entry(until: DateTime(2026, 1, 8)), wednesday), DateTime.utc(2026, 1, 5));
  });
}
