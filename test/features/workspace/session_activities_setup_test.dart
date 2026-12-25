// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the setup asks for the kind of business, a business that gives sessions says which kinds of activity it gives: each
// one ticked becomes a category with that kind's words, and so does each of its starter categories. On a phone and on a
// desk; with a name that is taken, an answer that was lost, and a business that has its activities already.
import 'package:deskilo/app/session_wiring.dart' show sessionActivityStartFromApp;
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/settings_repository.dart';
import 'package:deskilo/core/ui/form_choice_controls.dart' show AppCheckbox;
import 'package:deskilo/features/money/domain/service_category.dart';
import 'package:deskilo/features/money/providers/service_category_providers.dart' show InMemoryServiceCategories;
import 'package:deskilo/features/plan/providers/floor_plan_providers.dart';
import 'package:deskilo/features/workspace/domain/business_kind.dart';
import 'package:deskilo/features/workspace/domain/business_profile.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/widgets/business_kind_sheet.dart';
import 'package:deskilo/features/workspace/presentation/widgets/session_activity_boxes.dart';
import 'package:deskilo/features/workspace/providers/business_kind_providers.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// A coworking and a studio; what is saved of them is kept in [writes].
class _Kinds implements BusinessKindRepository {
  final writes = <String>[];

  @override
  Future<List<BusinessKind>> kinds() async => const [
    BusinessKind(code: 'coworking', sortOrder: 10),
    BusinessKind(code: 'studio', sortOrder: 20, profile: {'services': true, 'serviceCategories': true, 'sessions': true}),
  ];

  @override
  Future<void> setKind(String workspaceId, {required String kind, required List<String> moreKinds}) async => writes.add(kind);

  @override
  Future<BusinessKindApplied> applyKind(
    String workspaceId, {
    required String requestId,
    required ReviewedKind reviewed,
    required Map<String, bool> flags,
    required Map<String, bool> expected,
    String? shopType,
  }) => throw const BusinessKindApplyUnsupported();
}

/// The categories in memory, answering a request sent twice once, as the server does; [loseAnswerOf] is made and its answer
/// lost, once; [unread] fails the read.
class _Categories extends InMemoryServiceCategories {
  final sent = <({String label, String requestId, Map<String, Object?> activity})>[];
  final _answered = <String, ServiceCategory>{};
  String? loseAnswerOf;
  bool unread = false;

  @override
  Future<List<ServiceCategory>> categories(String workspaceId) async =>
      unread ? throw const PostgrestException(message: 'no', code: DkCode.dkx04) : super.categories(workspaceId);

  @override
  Future<ServiceCategory> save(
    String workspaceId, {
    String? id,
    required String label,
    int? sortOrder,
    Map<String, Object?> activity = const {},
    required String requestId,
  }) async {
    sent.add((label: label, requestId: requestId, activity: activity));
    final made = _answered[requestId] ??= await super.save(
      workspaceId,
      id: id,
      label: label,
      sortOrder: sortOrder,
      activity: activity,
      requestId: requestId,
    );
    if (loseAnswerOf == label) {
      loseAnswerOf = null;
      unread = true;
      throw StateError('the answer was lost');
    }
    return made;
  }
}

/// Opens the sheet of a business of the kind [kind] that gives sessions, or not, with the categories [held] by name and kind.
Future<(_Kinds, _Categories)> _open(
  WidgetTester tester, {
  Size size = const Size(1440, 900),
  String kind = 'studio',
  bool sessions = true,
  bool maySave = true,
  Map<String, String?> held = const {},
}) async {
  final kinds = _Kinds();
  final categories = _Categories();
  for (final MapEntry(key: label, value: variant) in held.entries) {
    await categories.save('ws-1', label: label, activity: {'variant': ?variant}, requestId: 'held-$label');
  }
  categories.sent.clear();
  await pumpApp(
    tester,
    const Scaffold(body: BusinessKindTile()),
    size: size,
    overrides: [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(
          featureFlags: {'services': true, 'serviceCategories': true, 'sessions': sessions},
        ),
        serviceCategories: categories,
      ),
      businessKindRepositoryProvider.overrideWithValue(kinds),
      sessionActivityStartFromApp,
      levelsProvider.overrideWith((ref) async => const []),
      settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository(const [])),
      businessProfileProvider.overrideWith((ref) async => BusinessProfile(kind: kind)),
      myPermissionsProvider.overrideWithValue({
        WorkspacePermission.manageConfiguration,
        if (maySave) WorkspacePermission.workspaceSettings,
      }),
    ],
  );
  await tester.pumpAndSettle();
  await _tap(tester, 'business-kind-tile');
  return (kinds, categories);
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// The box of a kind, or of one of its starter categories.
String _box(String variant, [String? starter]) => 'business-activity-$variant${starter == null ? '' : '-$starter'}';

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// Presses a family's heading, which opens or closes it.
Future<void> _family(WidgetTester tester, String family) async {
  final heading = find.descendant(of: _key('business-activity-family-$family'), matching: find.byType(ListTile)).first;
  await tester.ensureVisible(heading);
  await tester.pumpAndSettle();
  await tester.tap(heading);
  await tester.pumpAndSettle();
}

/// Whether a box is ticked, and whether it can be pressed.
(bool?, bool) _state(WidgetTester tester, String key) {
  final box = tester.widget<AppCheckbox>(_key(key));
  return (box.value, box.onChanged != null);
}

/// The names and kinds of the categories the business has.
Map<String, String?> _made(_Categories all) => {for (final c in all.held('ws-1')) c.label: c.activity.variant};

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    group('at ${size.width.toInt()} px', () {
      testWidgets('kinds of two families and a starter category each become an activity', (tester) async {
        final (kinds, categories) = await _open(tester, size: size);
        expect(_key(_box('studio')), findsNothing, reason: 'the kind of the business itself');
        expect(_key(_box('languages', 'beginners')), findsNothing, reason: 'offered once its kind is ticked');
        expect(_key(_box('massage')).hitTestable(), findsNothing, reason: 'the salon is closed');
        expect(find.byType(SessionActivityBoxes), findsOneWidget);
        await _tap(tester, _box('languages'));
        expect(_state(tester, _box('languages', 'beginners')), (false, true));
        await _tap(tester, _box('languages', 'beginners'));
        await _family(tester, 'salon');
        await _tap(tester, _box('massage'));
        await _tap(tester, 'business-kind-save');

        expect(_key('business-kind-save'), findsNothing, reason: 'saved and closed');
        expect(kinds.writes, ['studio']);
        expect(_made(categories), {'Language school': 'languages', 'Beginners': 'languages', 'Massage studio': 'massage'});
        expect(categories.sent.first.activity, {'variant': 'languages'}, reason: 'nothing else of its own');
        expect(tester.takeException(), isNull);
      });

      testWidgets('a name that is taken is said at its kind, and what was saved stays saved', (tester) async {
        final (kinds, categories) = await _open(tester, size: size, held: const {'Dance school': null});
        await _tap(tester, _box('languages'));
        await _tap(tester, _box('dance'));
        await _tap(tester, _box('music'));
        await _tap(tester, 'business-kind-save');

        expect(_key('business-kind-save'), findsOneWidget);
        expect(
          find.descendant(
            of: _key('${_box('dance')}-refused'),
            matching: find.text('Another active category already has this name.'),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('Not saved: Dance school'), findsWidgets);
        expect(_state(tester, _box('languages')), (true, false));
        expect(_state(tester, _box('music')), (true, false));
        await _tap(tester, _box('dance'));
        await _tap(tester, 'business-kind-save');
        expect(_key('business-kind-save'), findsNothing);
        expect(kinds.writes, ['studio'], reason: 'the kind was saved the first time');
        expect(_made(categories), {'Dance school': null, 'Language school': 'languages', 'Music school': 'music'});
      });

      testWidgets('a kind that is there already stands ticked and fixed, and nothing is made of it', (tester) async {
        final (_, categories) = await _open(tester, size: size, held: const {'English and French': 'languages'});
        expect(_state(tester, _box('languages')), (true, false));
        expect(tester.widget<Text>(_key('${_box('languages')}-there')).data, 'Already there');
        expect(_state(tester, _box('languages', 'beginners')), (false, true));
        await _tap(tester, 'business-kind-save');
        expect(categories.sent, isEmpty);
      });
    });
  }

  testWidgets('a starter category whose name is in use says the kind behind it, on its box and as a category', (tester) async {
    final (_, categories) = await _open(tester, size: const Size(390, 844), held: const {'Advanced': null});
    String name(String key) => tester.widget<AppCheckbox>(_key(key)).title!;
    await _tap(tester, _box('martial_arts'));
    expect(name(_box('martial_arts', 'beginners')), 'Beginners');
    expect(name(_box('martial_arts', 'advanced')), 'Advanced (Martial arts school)', reason: 'a category has the name');
    await _tap(tester, _box('languages'));
    await _tap(tester, _box('languages', 'beginners'));
    expect(name(_box('languages', 'beginners')), 'Beginners');
    expect(name(_box('martial_arts', 'beginners')), 'Beginners (Martial arts school)', reason: 'a box above it has the name');
    await _tap(tester, _box('martial_arts', 'beginners'));
    await _tap(tester, _box('martial_arts', 'advanced'));
    // the last answer is lost: the second try sends the same name again, and the first ones not at all
    categories.loseAnswerOf = 'Advanced (Martial arts school)';
    await _tap(tester, 'business-kind-save');
    categories.unread = false;
    await _tap(tester, 'business-kind-save');

    expect(_key('business-kind-save'), findsNothing, reason: 'saved and closed');
    expect(_made(categories), {
      'Advanced': null,
      'Language school': 'languages',
      'Beginners': 'languages',
      'Martial arts school': 'martial_arts',
      'Beginners (Martial arts school)': 'martial_arts',
      'Advanced (Martial arts school)': 'martial_arts',
    });
    expect(tester.takeException(), isNull);
    // opened again, both stand there under the names they were given
    await _tap(tester, 'business-kind-tile');
    for (final starter in const ['beginners', 'advanced']) {
      expect(_state(tester, _box('martial_arts', starter)), (true, false));
    }
    expect(name(_box('martial_arts', 'beginners')), 'Beginners (Martial arts school)');
  });

  testWidgets('a second try after a lost answer makes nothing twice', (tester) async {
    final (kinds, categories) = await _open(tester);
    categories.loseAnswerOf = 'Language school';
    await _tap(tester, _box('languages'));
    await _tap(tester, _box('languages', 'conversation'));
    await _tap(tester, 'business-kind-save');
    expect(_key('business-kind-save'), findsOneWidget, reason: 'nothing says it was saved');
    categories.unread = false;
    await _tap(tester, 'business-kind-save');
    expect(_key('business-kind-save'), findsNothing);
    final asked = [for (final s in categories.sent) if (s.label == 'Language school') s.requestId];
    expect(asked, hasLength(2));
    expect(asked.toSet(), hasLength(1));
    expect(_made(categories), {'Language school': 'languages', 'Conversation': 'languages'});
    expect(kinds.writes, ['studio']);
  });

  testWidgets('a business that begins to give sessions with this answer is asked, one that gives none is not', (tester) async {
    final (kinds, categories) = await _open(tester, kind: 'coworking', sessions: false);
    expect(_key('business-activities'), findsNothing);
    await _tap(tester, 'business-kind-studio');
    await _tap(tester, _box('dance'));
    await _tap(tester, 'business-kind-save');
    expect(kinds.writes, ['studio']);
    expect(_made(categories), {'Dance school': 'dance'});
  });

  testWidgets('sessions left off with a kind ticked: the kind of business is saved and no category', (tester) async {
    final (kinds, categories) = await _open(tester, kind: 'coworking', sessions: false);
    await _tap(tester, 'business-kind-studio');
    await _tap(tester, _box('dance'));
    await _tap(tester, 'business-kind-on-sessions');
    expect(_key('business-activities'), findsNothing);
    await _tap(tester, 'business-kind-save');
    expect(kinds.writes, ['studio']);
    expect(categories.sent, isEmpty);
  });

  testWidgets('whoever may not save categories is not asked', (tester) async {
    await _open(tester, maySave: false);
    expect(_key('business-activities'), findsNothing);
    expect(_key('business-kind-save'), findsOneWidget);
  });

  testWidgets('a kind unticked again takes its starter categories with it', (tester) async {
    final (_, categories) = await _open(tester);
    await _tap(tester, _box('languages'));
    await _tap(tester, _box('languages', 'beginners'));
    await _tap(tester, _box('languages'));
    expect(_key(_box('languages', 'beginners')), findsNothing);
    await _tap(tester, 'business-kind-save');
    expect(categories.sent, isEmpty);
  });
}
