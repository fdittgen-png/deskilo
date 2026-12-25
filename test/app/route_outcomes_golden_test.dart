// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2493 — the router's outcome for EVERY registered route, for five
// identities with every feature on and with every feature off, frozen in
// test/app/fixtures/route_outcomes.golden. A refactor of the router, the
// route lists or the access policy passes when this file does not change.
// It records what the router does today (unverified as to intent): a route
// whose outcome is wrong is fixed in its own change, which rewrites the
// line. Rewrite the file with `UPDATE_ROUTE_OUTCOMES=1 flutter test
// test/app/route_outcomes_golden_test.dart`.
//
// #4096 — the router is asked at the test's window and again at the desk
// (1440×900). Where the desk lands somewhere else (it forwards `/money/cash`
// to the first Cash door the person may open, #3926), a `@desk` line says
// where; a route the desk answers alike adds nothing.
//
// The installation decides which Me it serves, and that decides the route
// table. route_outcomes.golden is the table with the OLD Me (four tabs at
// `/me?tab=`); route_outcomes_new_me.golden holds what the NEW Me answers
// otherwise: a line of its own where a route lands somewhere else or is new,
// and `(not registered)` for one that it does not have.
import 'dart:io';

import 'package:deskilo/core/demo/data/auth_repository.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../helpers/router_paths.dart';
import '../helpers/which_me.dart';

/// Every outcome with the old Me.
const _golden = 'test/app/fixtures/route_outcomes.golden';

/// What the new Me answers otherwise than [_golden].
const _newMeGolden = 'test/app/fixtures/route_outcomes_new_me.golden';

/// The desk window the router is asked at as well (#4096).
const _desk = Size(1440, 900);

typedef _Identity = ({
  String name,
  FakeAuthRepository Function() auth,
  FakeWorkspaceRepository Function(Map<String, dynamic> flags) workspace,
});

FakeWorkspaceRepository _as(
  Map<String, dynamic> flags, {
  required bool admin,
  required bool owner,
}) {
  final repo = FakeWorkspaceRepository.withWorkspace(featureFlags: flags);
  repo.myMember = repo.myMember.copyWith(isAdmin: admin, isOwner: owner);
  return repo;
}

final List<_Identity> _identities = [
  (
    name: 'signed-out',
    auth: FakeAuthRepository.new,
    workspace: (f) => FakeWorkspaceRepository.withWorkspace(featureFlags: f),
  ),
  (
    name: 'no-space',
    auth: FakeAuthRepository.signedIn,
    workspace: (f) => FakeWorkspaceRepository(),
  ),
  (
    name: 'member',
    auth: FakeAuthRepository.signedIn,
    workspace: (f) => _as(f, admin: false, owner: false),
  ),
  (
    name: 'admin',
    auth: FakeAuthRepository.signedIn,
    workspace: (f) => _as(f, admin: true, owner: false),
  ),
  (
    name: 'owner',
    auth: FakeAuthRepository.signedIn,
    workspace: (f) => _as(f, admin: true, owner: true),
  ),
];

/// Where every route lands for every identity while the installation serves [me]: the question ("owner on  /money @desk")
/// and its answer, in the order they are asked.
Future<Map<String, String>> _outcomes(WidgetTester tester, Override me) async {
  final outcomes = <String, String>{};
  for (final identity in _identities) {
    for (final on in [true, false]) {
      final flags = {
        if (!on) for (final f in WorkspaceFeature.values) f.dbKey: false,
      };
      final app = await bootRouter(
        tester,
        me: me,
        auth: identity.auth(),
        workspace: identity.workspace(flags),
      );
      final paths = registeredRoutePaths(app.router.configuration.routes)
        ..sort();
      final landings = <String, String>{};
      for (final p in paths) {
        final location = concreteRoute(p);
        final landed = await resolveRoute(app, location);
        landings[p] = landed;
        outcomes['${identity.name} ${on ? 'on ' : 'off'} $p'] = landed == location ? '(open)' : landed;
      }
      // A fresh app per case: the next boot replaces this tree.
      await tester.pumpWidget(const SizedBox());
      // #4096 — the same identity at the desk: only where it lands
      // somewhere else.
      tester.view
        ..physicalSize = _desk
        ..devicePixelRatio = 1;
      final desk = await bootRouter(
        tester,
        me: me,
        auth: identity.auth(),
        workspace: identity.workspace(flags),
      );
      for (final p in paths) {
        final location = concreteRoute(p);
        final landed = await resolveRoute(desk, location);
        if (landed == landings[p]) continue;
        outcomes['${identity.name} ${on ? 'on ' : 'off'} $p @desk'] = landed == location ? '(open)' : landed;
      }
      await tester.pumpWidget(const SizedBox());
      tester.view.reset();
    }
  }
  return outcomes;
}

/// Compares [lines] with the file at [path], or writes them there when the run was asked to.
void _expectGolden(String path, Iterable<String> lines) {
  final text = '${lines.join('\n')}\n';
  final file = File(path);
  if (Platform.environment['UPDATE_ROUTE_OUTCOMES'] == '1') {
    file.writeAsStringSync(text);
    return;
  }
  expect(text, file.readAsStringSync());
}

void main() {
  testWidgets('every route, every identity, features on and off', (tester) async {
    final old = await _outcomes(tester, oldMe());
    _expectGolden(_golden, [for (final MapEntry(:key, :value) in old.entries) '$key -> $value']);

    final now = await _outcomes(tester, newMe());
    _expectGolden(_newMeGolden, [
      for (final MapEntry(:key, :value) in now.entries)
        if (old[key] != value) '$key -> $value',
      // a route that lands alike at the desk has no line there, in either table
      for (final key in old.keys)
        if (!now.containsKey(key)) '$key -> ${key.endsWith(' @desk') ? '(as elsewhere)' : '(not registered)'}',
    ]);
  });
}
