// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet of a category on a phone and on a desk: made an activity with a kind, words, a room, a teacher and rules, opened
// again and emptied one by one; without the sessions the sheet is a name; each refusal stands where it is about; a read of
// the rooms or of what the category holds that failed never empties anything.
import 'package:deskilo/app/session_wiring.dart' show serviceActivityBusinessFromApp;
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/money/domain/service_category.dart';
import 'package:deskilo/features/money/presentation/screens/service_categories_screen.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart' show currentWorkspaceProvider;
import 'package:deskilo/features/money/providers/service_activity_provider.dart';
import 'package:deskilo/features/money/providers/service_category_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart' show settingsSetProvider;
import 'package:deskilo/features/workspace/providers/workspace_providers.dart' show enabledFeaturesSyncProvider;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/pump_app.dart';

const _workspace = Workspace(
  id: 'ws-1',
  name: 'Atelier',
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'x',
);

/// The registry's row of a number, a choice or a yes or no.
SettingDefinition _setting(ActivityRule rule, Object value, {num? max, List<String> choices = const []}) => SettingDefinition(
  key: rule.setting,
  type: value is bool ? SettingType.boolean : (choices.isEmpty ? SettingType.integer : SettingType.choice),
  defaultValue: value,
  min: max == null ? null : 0,
  max: max,
  group: 'business',
  scopes: const {SettingScope.workspace},
  choices: choices,
);

final _settings = SettingsSet.defaults([
  _setting(ActivityRule.opensDays, 14, max: 365),
  _setting(ActivityRule.closesMinutes, 0, max: 10080),
  _setting(ActivityRule.cancelHours, 12, max: 720),
  _setting(ActivityRule.lateCost, 'credit', choices: const ['credit', 'nothing']),
  _setting(ActivityRule.noShowCost, 'credit', choices: const ['credit', 'nothing']),
  _setting(ActivityRule.minParticipants, 0, max: 1000),
  _setting(ActivityRule.maxPlaces, 0, max: 100),
  _setting(ActivityRule.waitingList, true),
  _setting(ActivityRule.promoteUntilMinutes, 60, max: 10080),
]);

/// The Demo's categories, which keep what was sent, refuse with [refuse], and hide the links while [linksUnread].
class _Categories extends InMemoryServiceCategories {
  final List<Map<String, Object?>> sent = [];
  String? refuse;
  bool linksUnread = false;

  @override
  Future<List<ServiceCategory>> categories(String workspaceId) async => [
    for (final c in await super.categories(workspaceId))
      if (linksUnread) c.copyWith(activity: c.activity.withPlaces(roomIds: null, practitionerIds: null)) else c,
  ];

  @override
  Future<ServiceCategory> save(
    String workspaceId, {
    String? id,
    required String label,
    int? sortOrder,
    Map<String, Object?> activity = const {},
    required String requestId,
  }) {
    if (refuse case final reason?) throw PostgrestException(message: 'refused', code: DkCode.dkx04, details: reason);
    sent.add(activity);
    return super.save(workspaceId, id: id, label: label, sortOrder: sortOrder, activity: activity, requestId: requestId);
  }
}

/// The page with one category, Lessons, that holds [held].
Future<_Categories> _pump(
  WidgetTester tester,
  Size size, {
  bool sessions = true,
  ServiceActivity held = const ServiceActivity(),
  bool linksUnread = false,
  Future<List<ActivityOption>> Function()? rooms,
}) async {
  final repo = _Categories();
  await repo.save('ws-1', label: 'Lessons', activity: const ServiceActivity().changesTo(held), requestId: 'r');
  repo
    ..sent.clear()
    ..linksUnread = linksUnread;
  await pumpApp(
    tester,
    const ServiceCategoriesScreen(),
    size: size,
    overrides: [
      currentWorkspaceProvider.overrideWith((ref) async => _workspace),
      serviceCategoryRepositoryProvider.overrideWithValue(repo),
      enabledFeaturesSyncProvider.overrideWithValue({if (sessions) WorkspaceFeature.sessions}),
      settingsSetProvider('ws-1').overrideWith((ref) async => _settings),
      serviceActivityBusinessFromApp,
      serviceActivityRoomsProvider.overrideWith(
        (ref, _) => rooms != null
            ? rooms()
            : Future.value(const [
                (id: 'r1', name: 'Blue room', retired: false),
                (id: 'r2', name: 'Green room', retired: false),
                (id: 'r3', name: 'Cellar', retired: true),
              ]),
      ),
      serviceActivityPeopleProvider.overrideWith(
        (ref, _) async => const [(id: 'p1', name: 'Ana', retired: false), (id: 'p2', name: 'Ben', retired: false)],
      ),
    ],
  );
  await tester.pumpAndSettle();
  return repo;
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester) => _tap(tester, find.text('Lessons').first);
Future<void> _save(WidgetTester tester) => _tap(tester, _key('service-category-save'));

/// Opens or closes a part of the sheet by its title.
Future<void> _part(WidgetTester tester, String name) =>
    _tap(tester, find.descendant(of: _key('service-activity-$name'), matching: find.byType(ListTile)).first);

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.enterText(find.descendant(of: _key(key), matching: find.byType(EditableText)), text);
  await tester.pump();
}

Future<void> _choose(WidgetTester tester, String field, String item) async {
  await _tap(tester, _key(field));
  // a long menu opens at the value held: the choices above it are built once it is moved
  if (_key(item).evaluate().isEmpty) {
    await tester.drag(find.byType(Scrollable).last, const Offset(0, 2000));
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(_key(item).last);
  await tester.pumpAndSettle();
  await tester.tap(_key(item).last);
  await tester.pumpAndSettle();
}

/// Whether the part [name] shows its fields.
bool _isOpen(WidgetTester tester, String name) =>
    ExpansibleController.of(tester.element(find.descendant(of: _key('service-activity-$name'), matching: find.byType(Text)).first)).isExpanded;

const _held = ServiceActivity(
  variant: 'languages',
  words: {
    'en': {'sessionPractitionersTitle': 'Tutors'},
    'de': {'sessionPractitionersTitle': 'Dozenten'},
  },
  rules: {ActivityRule.cancelHours: 24, ActivityRule.waitingList: false},
  roomIds: {'r1'},
  practitionerIds: {'p1'},
);

void main() {
  for (final (name, size) in [('phone', const Size(390, 844)), ('desk', const Size(1440, 900))]) {
    testWidgets('$name: a category becomes an activity, and each part is emptied again', (tester) async {
      final repo = await _pump(tester, size);
      await _open(tester);
      for (final part in ['kind', 'words', 'places', 'rules']) {
        expect(_isOpen(tester, part), isFalse, reason: '$part holds nothing');
      }
      await _part(tester, 'kind');
      await _choose(tester, 'service-activity-variant', 'service-activity-variant-languages');
      await _part(tester, 'words');
      expect(find.text('Students'), findsOneWidget, reason: 'the word of the kind stands as a hint');
      await _type(tester, 'service-activity-word-sessionPractitionersTitle', 'Tutors');
      await _type(tester, 'service-activity-word-sessionRosterParticipants', 'Learners');
      await _part(tester, 'places');
      expect(find.text('All rooms'), findsOneWidget);
      expect(find.text('Everybody who gives its services'), findsOneWidget);
      expect(find.text('Cellar'), findsNothing, reason: 'a retired room is not offered');
      await _tap(tester, _key('service-activity-room-r1'));
      await _tap(tester, _key('service-activity-person-p2'));
      expect(find.text('All rooms'), findsNothing);
      await _part(tester, 'rules');
      expect(find.text('As the business: 12'), findsOneWidget, reason: 'the rule of the business is shown');
      await _type(tester, 'service-activity-rule-cancel_hours', '48');
      await _choose(tester, 'service-activity-rule-waiting_list', 'service-activity-rule-waiting_list-false');
      await _save(tester);
      expect(repo.sent.single, {
        'variant': 'languages',
        'words': {
          'en': {'sessionPractitionersTitle': 'Tutors', 'sessionRosterParticipants': 'Learners'},
        },
        'rules': {'cancel_hours': 48, 'waiting_list': false},
        'room_ids': ['r1'],
        'practitioner_ids': ['p2'],
      });

      repo.sent.clear();
      await _open(tester);
      for (final part in ['kind', 'words', 'places', 'rules']) {
        expect(_isOpen(tester, part), isTrue, reason: '$part holds something');
      }
      await _choose(tester, 'service-activity-variant', 'service-activity-variant-none');
      await _type(tester, 'service-activity-word-sessionRosterParticipants', '');
      await _tap(tester, _key('service-activity-room-r1'));
      await _tap(tester, _key('service-activity-person-p2'));
      await _type(tester, 'service-activity-rule-cancel_hours', '');
      await _save(tester);
      expect(repo.sent.single, {
        'variant': null,
        'words': {
          'en': {'sessionRosterParticipants': null},
        },
        'rules': {'cancel_hours': null},
        'room_ids': <String>[],
        'practitioner_ids': <String>[],
      });
      final left = (await repo.categories('ws-1')).single.activity;
      expect(left.words, {
        'en': {'sessionPractitionersTitle': 'Tutors'},
      });
      expect(left.rules, {ActivityRule.waitingList: false});
    });

    testWidgets('$name: without the sessions the sheet is a name, and what the activity holds stays', (tester) async {
      final repo = await _pump(tester, size, sessions: false, held: _held);
      await _open(tester);
      expect(_key('service-activity'), findsNothing);
      await _type(tester, 'service-category-name', 'Courses');
      await _save(tester);
      expect(repo.sent.single, isEmpty);
      expect(_held.changesTo((await repo.categories('ws-1')).single.activity), isEmpty);
    });

    testWidgets('$name: a rename keeps the kind, the words of every language, the places and the rules', (tester) async {
      final repo = await _pump(tester, size, held: _held);
      await _open(tester);
      await _type(tester, 'service-category-name', 'Courses');
      await _save(tester);
      expect(repo.sent.single, isEmpty);
      final kept = (await repo.categories('ws-1')).single;
      expect(kept.label, 'Courses');
      expect(_held.changesTo(kept.activity), isEmpty);
    });

    testWidgets('$name: each refusal of the server stands in its part, which opens', (tester) async {
      final repo = await _pump(tester, size);
      await _open(tester);
      for (final (reason, part, text) in [
        ('variant_unknown', 'kind', 'This kind of activity is no longer offered. Choose another one.'),
        ('words_malformed', 'words', 'One of these words was not accepted. Write a short word, without braces.'),
        ('rules_malformed', 'rules', 'One of these rules was not accepted. Check the numbers.'),
        ('room_unknown', 'places', 'One of these rooms is no longer in use. Choose the rooms again.'),
        ('practitioner_unknown', 'places', 'One of these people no longer gives sessions here. Choose them again.'),
      ]) {
        repo.refuse = reason;
        await _save(tester);
        expect(find.descendant(of: _key('service-activity-$part'), matching: find.text(text)), findsOneWidget, reason: reason);
        expect(_isOpen(tester, part), isTrue, reason: reason);
      }
      repo.refuse = 'sessions_off';
      await _save(tester);
      expect(find.textContaining('does not give classes or appointments'), findsOneWidget);
      repo.refuse = null;
      await _save(tester);
      expect(_key('service-category-save'), findsNothing, reason: 'the next save goes through');
    });
  }

  testWidgets('a rule out of the bounds of the business is said under its field, and nothing is sent', (tester) async {
    final repo = await _pump(tester, const Size(390, 844));
    await _open(tester);
    await _part(tester, 'rules');
    await _type(tester, 'service-activity-rule-cancel_hours', '721');
    await _part(tester, 'rules');
    await _save(tester);
    expect(_isOpen(tester, 'rules'), isTrue, reason: 'the part with the problem opens');
    expect(repo.sent, isEmpty);
    await _type(tester, 'service-activity-rule-cancel_hours', '720');
    await _save(tester);
    expect(repo.sent.single, {
      'rules': {'cancel_hours': 720},
    });
  });

  testWidgets('rooms that cannot be read are offered again, and what is chosen stays', (tester) async {
    var fails = true;
    final repo = await _pump(
      tester,
      const Size(390, 844),
      held: _held,
      rooms: () async => fails ? throw StateError('offline') : const [(id: 'r1', name: 'Blue room', retired: false)],
    );
    await _open(tester);
    expect(find.text('Blue room'), findsNothing);
    await _tap(tester, _key('service-activity-person-p2'));
    await _save(tester);
    expect(repo.sent.single, {
      'practitioner_ids': ['p1', 'p2'],
    }, reason: 'the rooms are not sent');
    await _open(tester);
    fails = false;
    await _tap(tester, find.text('Try again'));
    expect(find.text('Blue room'), findsOneWidget);
  });

  testWidgets('what the category holds could not be read: it is said, not sent, and read again on request', (tester) async {
    final repo = await _pump(tester, const Size(390, 844), held: _held, linksUnread: true);
    await _open(tester);
    expect(_key('service-activity-room-not-read'), findsOneWidget);
    expect(_key('service-activity-room-r1'), findsNothing);
    await _type(tester, 'service-category-name', 'Courses');
    repo.linksUnread = false;
    await _tap(tester, _key('service-activity-room-read-again'));
    expect(_key('service-activity-room-r1'), findsOneWidget);
    await _tap(tester, _key('service-activity-room-r2'));
    await _save(tester);
    expect(repo.sent.single, {
      'room_ids': ['r1', 'r2'],
    });
  });
}
