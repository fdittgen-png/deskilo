// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A page that is reloaded stays open: the app starts on its address while the
// business, the membership and the roles arrive late, in any order. Only
// somebody who may not open the page is sent away, once their rights are known.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/closed_page_notice.dart';
import 'package:deskilo/app/open_rights.dart';
import 'package:deskilo/app/page_waits.dart';
import 'package:deskilo/app/route_access.dart' show asksForRight;
import 'package:deskilo/app/router.dart';
import 'package:deskilo/app/start_page.dart';
import 'package:deskilo/core/demo/data/workspace_roles_repository.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/domain/workspace_role.dart';
import 'package:deskilo/features/workspace/presentation/screens/features_screen.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/mock_providers.dart';
import '../helpers/router_paths.dart';
import '../helpers/which_me.dart';

/// What the server answers late.
enum _Read { business, membership, roles }

/// How the app starts: answered after its splash, while it stands, or with a session that is known only later.
enum _Start { slow, quick, signedInLate }

/// Who reloads the page.
enum _Person { owner, delegate, member }

/// Every order the three answers can arrive in.
const _orders = [
  [_Read.business, _Read.membership, _Read.roles],
  [_Read.business, _Read.roles, _Read.membership],
  [_Read.membership, _Read.business, _Read.roles],
  [_Read.membership, _Read.roles, _Read.business],
  [_Read.roles, _Read.business, _Read.membership],
  [_Read.roles, _Read.membership, _Read.business],
];

/// Every function on but [off].
Map<String, dynamic> _allBut([WorkspaceFeature? off]) => {for (final f in WorkspaceFeature.values) f.dbKey: f != off};

/// The answers that wait until the test lets each of them go.
class _Late {
  final Map<_Read, Completer<void>> _gates = {for (final r in _Read.values) r: Completer<void>()};

  /// Whether a read of the roles fails.
  bool rolesFail = false;

  /// What the roles open, answered after who holds them.
  Future<void> opened = Future.value();

  /// Waits for [read] to be let go.
  Future<void> wait(_Read read) => _gates[read]!.future;

  /// The server answers [read] now.
  void arrive(_Read read) => _gates[read]!.complete();

  /// The next answers to [read] wait again.
  void hold(_Read read) => _gates[read] = Completer<void>();
}

/// Two businesses and the person's membership of each, answered when [late] lets them go.
class _LateWorkspaces extends FakeWorkspaceRepository {
  _LateWorkspaces(this.late, _Person person, {super.featureFlags}) : super.withWorkspace() {
    // Named with this: the provider's own function has the same name.
    this.myMember = this.myMember.copyWith(isOwner: person == _Person.owner, isAdmin: false);
    workspaces.add(workspaces.first.copyWith(id: 'ws-2', name: 'Second Space'));
  }

  final _Late late;

  @override
  Future<List<Workspace>> fetchMyWorkspaces() async {
    await late.wait(_Read.business);
    return super.fetchMyWorkspaces();
  }

  /// In the second business the person is a plain member.
  @override
  Future<Member?> fetchMyMember(String workspaceId) async {
    await late.wait(_Read.membership);
    return workspaceId == 'ws-2'
        ? this.myMember.copyWith(id: 'member-in-2', workspaceId: 'ws-2', isOwner: false)
        : super.fetchMyMember(workspaceId);
  }
}

/// The roles and who holds them, answered when [late] lets them go: one the business made, which holds the configuration.
class _LateRoles extends FakeWorkspaceRoles {
  _LateRoles(this.late, {String? holder}) {
    roles.add(const WorkspaceRole(
      id: 'r-keeper',
      key: 'keeper',
      names: {'en': 'Keeper'},
      permissions: {WorkspacePermission.manageConfiguration},
      sortOrder: 1,
    ));
    if (holder != null) assignments['r-keeper'] = [holder];
  }

  final _Late late;

  @override
  Future<List<WorkspaceRole>> fetchRoles(String workspaceId) async {
    await late.wait(_Read.roles);
    await late.opened;
    return super.fetchRoles(workspaceId);
  }

  @override
  Future<Map<String, Set<String>>> fetchAssignments(String workspaceId) async {
    await late.wait(_Read.roles);
    if (late.rolesFail) throw StateError('no answer');
    return super.fetchAssignments(workspaceId);
  }
}

/// The app as it runs in a test, and what it told the person.
class _App {
  _App(this.tester, this.late, this.container);

  final WidgetTester tester;
  final _Late late;
  final ProviderContainer container;

  /// How often a page was closed to the person.
  int closed = 0;

  GoRouter get router => container.read(routerProvider);
  String get at => currentRoute.path;
  Uri get currentRoute => router.state.uri;

  /// Lets a few frames pass.
  Future<void> frames() async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  /// The server answers [reads], one after the other.
  Future<void> arrive(List<_Read> reads) async {
    for (final read in reads) {
      late.arrive(read);
      await frames();
    }
  }
}

/// Longer than the start of the app waits for its first answers.
const _pastTheSplash = Duration(seconds: 7);

/// Starts the app on [address] as a reload does, with no answer of the server yet.
Future<_App> _reload(
  WidgetTester tester, {
  String address = '/features',
  _Person person = _Person.owner,
  _Start start = _Start.slow,
  WorkspaceFeature? off,
}) async {
  tester.binding.platformDispatcher.defaultRouteNameTestValue = address;
  addTearDown(tester.binding.platformDispatcher.clearDefaultRouteNameTestValue);
  final late = _Late();
  final repo = _LateWorkspaces(late, person, featureFlags: _allBut(off));
  final roles = _LateRoles(late, holder: person == _Person.delegate ? repo.myMember.id : null);
  final auth = start == _Start.signedInLate ? FakeAuthRepository() : FakeAuthRepository.signedIn();
  await tester.pumpWidget(ProviderScope(
    overrides: [...standardTestOverrides(auth: auth, workspace: repo, roles: roles), newMe()],
    child: const DeskiloApp(),
  ));
  final app = _App(tester, late, ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))));
  void count() => app.closed++;
  app.container.read(closedPageNoticesProvider).addListener(count);
  if (start == _Start.slow) await tester.pump(_pastTheSplash);
  if (start == _Start.signedInLate) {
    await tester.pump(const Duration(seconds: 1));
    auth.signInAs('user-1');
  }
  await app.frames();
  return app;
}

final _waiting = find.byKey(const ValueKey('page-waits'));

void main() {
  for (final start in _Start.values) {
    for (final order in _orders) {
      testWidgets('an owner who reloads Features stays, ${start.name}: ${order.map((r) => r.name).join(', ')}', (tester) async {
        final app = await _reload(tester, start: start);
        for (final read in order) {
          expect(app.closed, 0);
          if (start == _Start.slow && !app.container.read(openRightsProvider).business) {
            expect(app.at, '/features');
            expect(_waiting, findsOneWidget, reason: 'nothing of the page is shown before the right is known');
            expect(find.byType(FeaturesScreen), findsNothing);
          }
          await app.arrive([read]);
        }
        expect(app.at, '/features');
        expect(app.closed, 0);
        expect(_waiting, findsNothing);
        expect(find.byType(FeaturesScreen), findsOneWidget);
      });
    }
  }

  for (final order in _orders) {
    final said = order.map((r) => r.name).join(', ');
    testWidgets('a role the business made keeps its holder on Features: $said', (tester) async {
      final app = await _reload(tester, person: _Person.delegate);
      await app.arrive(order);
      expect((app.at, app.closed), ('/features', 0));
      expect(find.byType(FeaturesScreen), findsOneWidget);
    });

    testWidgets('a member without the right is sent to their start page once all is read: $said', (tester) async {
      final app = await _reload(tester, person: _Person.member);
      await app.arrive(order.sublist(0, 2));
      expect((app.at, app.closed), ('/features', 0));
      expect(find.byType(FeaturesScreen), findsNothing);
      await app.arrive(order.sublist(2));
      expect(app.at, app.container.read(startPageProvider));
      expect(app.closed, greaterThan(0));
      final reason = find.text("This page isn't open to you.");
      expect(reason, findsOneWidget);
      await tester.pump(const Duration(seconds: 12));
      await app.frames();
      expect(reason, findsNothing, reason: 'said once');
    });
  }

  testWidgets('a function that is off closes its page once the business is read', (tester) async {
    final app = await _reload(tester, address: '/roles', off: WorkspaceFeature.roleManagement);
    expect((app.at, app.closed), ('/roles', 0));
    await app.arrive(_orders.first);
    expect(app.at, isNot('/roles'));
    expect(app.closed, greaterThan(0));
    expect(find.textContaining('is switched off in'), findsOneWidget);
  });

  for (final person in [_Person.delegate, _Person.member]) {
    testWidgets('roles that cannot be read: the page waits, and a new try answers, ${person.name}', (tester) async {
      final app = await _reload(tester, person: person);
      app.late.rolesFail = true;
      await app.arrive(_orders.first);
      expect((app.at, app.closed), ('/features', 0));
      expect(find.byType(FeaturesScreen), findsNothing);
      final again = find.descendant(of: _waiting, matching: find.text('Try again'));
      expect(again, findsOneWidget);
      app.late.rolesFail = false;
      await tester.tap(again);
      await app.frames();
      expect(app.at == '/features', person == _Person.delegate);
      expect(app.closed > 0, person == _Person.member);
      expect(_waiting, findsNothing);
    });
  }

  testWidgets('the start page waits for what the roles open, not only for who holds them', (tester) async {
    final app = await _reload(tester, address: '/settings', person: _Person.delegate);
    final opened = Completer<void>();
    app.late.opened = opened.future;
    await app.arrive(_orders.first);
    expect(app.container.read(startPageProvider), isNull);
    opened.complete();
    await app.frames();
    expect(app.container.read(startPageProvider), isNotNull);
  });

  testWidgets('a page opened over another while the roles are read is answered too', (tester) async {
    final app = await _reload(tester, address: '/settings', person: _Person.member);
    await app.arrive([_Read.business, _Read.membership]);
    unawaited(app.router.push('/features'));
    await app.frames();
    expect((app.at, app.closed), ('/features', 0));
    expect(_waiting, findsOneWidget);
    await app.arrive([_Read.roles]);
    expect(app.at, isNot('/features'));
    expect(app.closed, greaterThan(0));
  });

  testWidgets('after a change of business the rights of the one before do not count', (tester) async {
    final app = await _reload(tester);
    await app.arrive(_orders.first);
    for (final read in _Read.values) {
      app.late.hold(read);
    }
    app.container.read(activeWorkspaceIdProvider.notifier).activate('ws-2');
    app.router.go('/features');
    await app.frames();
    expect((app.at, app.closed), ('/features', 0));
    expect(find.byType(FeaturesScreen), findsNothing, reason: 'the owner of the first business is a member of this one');
    await app.arrive([_Read.membership, _Read.roles]);
    expect(app.at, isNot('/features'));
    expect(app.closed, greaterThan(0));
  });

  testWidgets('no page of the app refuses anybody before the rights are known', (tester) async {
    for (final person in _Person.values) {
      final app = await _reload(tester, person: person, address: '/settings');
      final context = tester.element(find.byType(Navigator, skipOffstage: false).first);
      final live = (router: app.router, context: context);
      final pages = {for (final p in registeredRoutePaths(app.router.configuration.routes)) concreteRoute(p)};
      final waits = app.container.read(pageWaitsProvider);
      final waited = <String>{};
      final gates = <_Read?>[null, _Read.business, _Read.membership];
      for (final read in gates) {
        if (read != null) await app.arrive([read]);
        for (final page in pages) {
          final to = await resolveRoute(live, page);
          if (waits.holds(to)) waited.add(page);
          expect(app.closed, 0, reason: '$page, ${person.name}, after ${read?.name}');
          if (read == null && asksForRight(page) && to == page) {
            expect(waits.holds(page), isTrue, reason: '$page is shown before the right is known');
          }
        }
      }
      expect(waited, containsAll(['/features', '/members', '/billing']));
      expect(waited.length, greaterThan(80));
      await app.arrive([_Read.roles]);
      expect(await resolveRoute(live, '/features') == '/features', person != _Person.member);
      expect(waits.holds('/features'), isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
      await app.tester.pump(const Duration(seconds: 1));
    }
  });
}
