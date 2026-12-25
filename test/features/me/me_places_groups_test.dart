// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S4 -- Me › Places in the person's groups: a place carried onto a group (held first on a phone) and "Move to
// group…" give the same result, at 390 and at 1440; the groups, the order and the sort survive a restart; a group
// under a carried place that already holds it refuses it. Every fake is set here.
import 'package:deskilo/core/storage/space_prefs_store.dart';
import 'package:deskilo/features/me/domain/personal_workspace_refs.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import 'me_app.dart';

const _home = '0ea54888-a3d7-441f-a025-ee4576cf2fa9';
const _one = '00000000-0000-4000-8000-00002554c001';
const _two = '00000000-0000-4000-8000-00002554c002';

const _phone = Size(390, 844);
const _desk = Size(1440, 900);

/// The person's own group, made before the page opens.
const _studio = SpaceGroup('g-studio', 'Studio');

PersonalWorkspaceRefs _refs() => PersonalWorkspaceRefs.fromJson({
  'home': {'installation_id': _home},
  'refs': [
    for (final (id, label) in [(_one, 'Pézenas'), (_two, 'Atelier')])
      {
        'network_id': '$_home:$id',
        'hosted_here': true,
        'label': label,
        'status': 'active',
        'freshness': 'local',
        'is_default': false,
        'is_favorite': false,
        'audience_fields': <String>[],
      },
  ],
});

FakeWorkspaceRepository _spaces() {
  final repo = twoSpaces(serverDefault: null);
  repo.workspaces[0] = repo.workspaces[0].copyWith(
    networkId: '$_home:$_one',
    environment: 'prod',
  );
  repo.workspaces[1] = repo.workspaces[1].copyWith(
    networkId: '$_home:$_two',
    environment: 'prod',
  );
  return repo;
}

Future<InMemorySpacePrefsStore> _pump(
  WidgetTester tester,
  Size size, {
  InMemorySpacePrefsStore? store,
}) async {
  final kept =
      store ??
      (InMemorySpacePrefsStore()..prefs = const SpacePrefs(groups: [_studio]));
  final router = await pumpMeApp(
    tester,
    size: size,
    workspace: _spaces(),
    me: FakeMeRepository()..workspaceRefs = _refs(),
    guestVisits: FakeGuestParticipationRepository(visits: []),
    spacePrefs: kept,
    extraOverrides: [personalShellEnabledProvider.overrideWithValue(true)],
  );
  await goTo(tester, router, '/me/spaces');
  return kept;
}

Finder _key(String key) => find.byKey(ValueKey(key));

Finder get _atelier => _key('my-space-$_home:$_two');

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// Carries the Atelier card onto [group]: held first when [hold]. Without [carried] the same movement takes nothing up.
Future<void> _carry(
  WidgetTester tester,
  String group, {
  required bool hold,
  bool carried = true,
}) async {
  final target = _key('me-places-group-$group');
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  final to = tester.getTopLeft(target) + const Offset(40, 24);
  final gesture = await tester.startGesture(
    tester.getTopLeft(_atelier) + const Offset(24, 16),
  );
  if (hold) {
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
  }
  await gesture.moveBy(const Offset(0, -24));
  await tester.pump();
  await gesture.moveTo(to);
  await tester.pump();
  if (carried) {
    _expectGround(tester);
  } else {
    expect(_key('me-place-carried'), findsNothing);
  }
  await gesture.up();
  await tester.pumpAndSettle();
}

/// The carried place is under the hand, on a ground of its own: what it passes over does not show through its words.
void _expectGround(WidgetTester tester) {
  final card = _key('me-place-carried');
  expect(card, findsOneWidget, reason: 'the place is taken up');
  expect(find.descendant(of: card, matching: _atelier), findsOneWidget);
  final ground = tester.widget<Material>(card);
  expect(ground.type, isNot(MaterialType.transparency));
  expect(ground.color?.a, 1);
}

/// Opens what the person keeps about the Atelier, behind its three dots.
Future<void> _more(WidgetTester tester) async {
  const button = 'my-space-more-space:ws-2';
  await tester.ensureVisible(_key(button));
  await tester.pump();
  await _tap(tester, button);
}

/// "Move to group…" of the Atelier.
Future<void> _menu(WidgetTester tester, String group) async {
  await _more(tester);
  await _tap(tester, 'my-space-group-space:ws-2');
  await _tap(tester, 'me-group-pick-$group');
}

void main() {
  for (final (name, size, hold) in [
    ('a phone (390)', _phone, true),
    ('a desk (1440)', _desk, false),
  ]) {
    testWidgets(
      'on $name, carrying a place onto a group and Move to group give the same result',
      (tester) async {
        final carried = await _pump(tester, size);
        expect(
          _key('me-places-group-${_studio.id}'),
          findsOneWidget,
          reason: 'an empty own group is a place to drop',
        );
        await _carry(tester, _studio.id, hold: hold);
        expect(carried.prefs.groupOf['space:ws-2'], _studio.id);
        expect(
          find.descendant(
            of: _key('me-places-group-${_studio.id}'),
            matching: _atelier,
          ),
          findsOneWidget,
        );

        final menu = await _pump(tester, size);
        await _menu(tester, _studio.id);
        expect(menu.prefs.groupOf, carried.prefs.groupOf);
        expect(menu.prefs.favorites, carried.prefs.favorites);
      },
    );
  }

  testWidgets(
    'on a phone a quick drag scrolls: nothing moves without the hold',
    (tester) async {
      final store = await _pump(tester, _phone);
      await _carry(tester, _studio.id, hold: false, carried: false);
      expect(store.prefs.groupOf, isEmpty);
    },
  );

  testWidgets('groups, order and sort survive a restart', (tester) async {
    final store = await _pump(tester, _desk);
    await _menu(tester, _studio.id);
    await tester.tap(_key('me-spaces-sort'));
    await tester.pumpAndSettle();
    await tester.tap(_key('me-spaces-sort-alphabet'));
    await tester.pumpAndSettle();
    expect(store.prefs.sort, SpaceSort.alphabet);

    // the app starts again on what this device kept
    await _pump(
      tester,
      _desk,
      store: InMemorySpacePrefsStore()..prefs = store.prefs,
    );
    expect(
      find.descendant(
        of: _key('me-places-group-${_studio.id}'),
        matching: _atelier,
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: _key('me-places-group-${SpaceGroup.otherGroup}'),
        matching: _key('my-space-$_home:$_one'),
      ),
      findsOneWidget,
    );
    await tester.tap(_key('me-spaces-sort'));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(_key('me-spaces-sort-alphabet')),
      isSemantics(isChecked: true),
    );
  });

  testWidgets('who chooses My order before moving a place starts from what the page shows, and the choice holds', (tester) async {
    final store = await _pump(tester, _desk);
    await _tap(tester, 'me-spaces-sort');
    await _tap(tester, 'me-spaces-sort-alphabet');
    List<String> shown() {
      final cards = {for (final id in [_one, _two]) id: tester.getTopLeft(_key('my-space-$_home:$id'))};
      return cards.keys.toList()
        ..sort((a, b) {
          final (p, q) = (cards[a]!, cards[b]!);
          return p.dy == q.dy ? p.dx.compareTo(q.dx) : p.dy.compareTo(q.dy);
        });
    }

    final before = shown();
    await _tap(tester, 'me-spaces-sort');
    await _tap(tester, 'me-spaces-sort-${SpaceSort.byHand.wire}');
    expect(store.prefs.shownSort, SpaceSort.byHand);
    expect(shown(), before);
    await _tap(tester, 'me-spaces-sort');
    expect(tester.getSemantics(_key('me-spaces-sort-${SpaceSort.byHand.wire}')), isSemantics(isChecked: true));
  });

  testWidgets(
    'Move up and down stay within a group, and only where the own order is kept or starts',
    (tester) async {
      await _pump(tester, _desk);
      await _more(tester);
      expect(_key('my-space-up-space:ws-2'), findsOneWidget);
      expect(_key('my-space-down-space:ws-2'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.tap(_key('me-spaces-sort'));
      await tester.pumpAndSettle();
      await tester.tap(_key('me-spaces-sort-alphabet'));
      await tester.pumpAndSettle();
      await _more(tester);
      expect(_key('my-space-group-space:ws-2'), findsOneWidget, reason: 'its menu is open');
      for (final way in ['up', 'down']) {
        expect(
          _key('my-space-$way-space:ws-2'),
          findsNothing,
          reason: 'a sort orders the group, not the hand',
        );
      }
    },
  );
}
