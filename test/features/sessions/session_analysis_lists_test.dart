// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two lists behind the figures on classes: what each row says on a phone and on a desk, that nothing is said to be
// empty while a read failed or was refused, that the retry reads again, that a recording names nobody, and that only
// whoever sees the figure reaches the list.
import 'dart:io';

import 'package:deskilo/app/open_rights.dart';
import 'package:deskilo/app/route_env.dart';
import 'package:deskilo/app/routes/analysis_list_routes.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/sessions/domain/session_analysis_lists.dart';
import 'package:deskilo/features/sessions/presentation/session_analysis_lists_screen.dart';
import 'package:deskilo/features/sessions/providers/session_analysis_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _classes = ClassesAhead.fromJson(const {
  'days': 7,
  'classes': [
    {'session_id': 's-1', 'service': 'Morning flow', 'starts_at': '2026-05-16T07:00:00Z', 'taken': 4, 'places': 12},
    {'session_id': 's-2', 'service': 'Evening yin', 'starts_at': '2026-05-17T17:00:00Z', 'taken': 0, 'places': 10},
  ],
});

final _passes = PassesEnding.fromJson(const {
  'max_sessions': 2,
  'max_days': 14,
  'passes': [
    {
      'entitlement_id': 'e-1', 'member_id': 'm-clara', 'name': 'Clara Weber', 'pass': 'Ten classes', //
      'sessions_left': 2, 'valid_until': '2026-06-01',
    },
    {
      'entitlement_id': 'e-2', 'member_id': 'm-dora', 'name': 'Dora Lang', 'pass': 'Month of hours', //
      'sessions_left': null, 'valid_until': null,
    },
  ],
});

/// Answers both lists, or fails with [error] while it is set.
class _Port implements SessionAnalysisPort {
  _Port({this.classes, this.passes, this.error});

  final ClassesAhead? classes;
  final PassesEnding? passes;
  Exception? error;
  int reads = 0;

  T _answer<T>(T? value) {
    reads++;
    if (error case final e?) throw e;
    return value!;
  }

  @override
  Future<ClassesAhead> classesAhead(String workspaceId) async => _answer(classes);

  @override
  Future<PassesEnding> passesEnding(String workspaceId) async => _answer(passes);
}

/// Opens [page] over [port]; [filmed] while the app is recorded.
Future<void> _open(WidgetTester tester, Widget page, _Port port, {double width = 1440, bool filmed = false}) async {
  await pumpApp(
    tester,
    page,
    size: Size(width, 1400),
    overrides: [
      ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
      sessionAnalysisPortProvider.overrideWithValue(port),
      if (filmed) recordingPrivacyProvider.overrideWithValue(true),
    ],
  );
  await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Lets a failed read run out of the retries the scope makes by itself; only then is it said to have failed.
Future<void> _untilFailed(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(seconds: 7));
  }
}

const _features = {WorkspaceFeature.standaloneInvoicing, WorkspaceFeature.invoiceCreditNotes, WorkspaceFeature.workspaceOverview, WorkspaceFeature.sessions, WorkspaceFeature.sessionPasses};

/// Where the address [path] ends for whoever has [features] and [permissions].
Future<String> _land(
  WidgetTester tester,
  String path,
  Set<WorkspaceFeature> features,
  Set<WorkspacePermission> permissions,
) async {
  final routerProvider = Provider<GoRouter>(
    (ref) => GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const SizedBox()),
        GoRoute(path: Routes.bi, builder: (_, _) => const SizedBox(), routes: analysisListRoutes(RouteEnv(ref))),
      ],
    ),
  );
  final container = ProviderContainer(
    overrides: [
      enabledFeaturesSyncProvider.overrideWithValue(features),
      myPermissionsProvider.overrideWithValue(permissions),
      openRightsProvider.overrideWithValue((business: true, whole: true, error: null)),
    ],
  );
  addTearDown(container.dispose);
  final router = container.read(routerProvider);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  final context = tester.element(find.byType(Navigator).first);
  final match = await router.routeInformationParser.parseRouteInformationWithDependencies(
    RouteInformation(uri: Uri.parse(path)),
    context,
  );
  return match.uri.path;
}

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('$width px: the classes of the coming days and their places', (tester) async {
      await _open(tester, const ClassesAheadScreen(), _Port(classes: _classes), width: width);
      expect(tester.takeException(), isNull);
      expect(find.text('Morning flow'), findsOneWidget);
      expect(find.textContaining('4 of 12'), findsOneWidget);
      expect(find.textContaining('0 of 10'), findsOneWidget);
      expect(find.textContaining('next 7 days'), findsOneWidget);
    });

    testWidgets('$width px: whose pass ends, what is left and its last day', (tester) async {
      await _open(tester, const PassesEndingScreen(), _Port(passes: _passes), width: width);
      expect(tester.takeException(), isNull);
      expect(find.text('Clara Weber'), findsOneWidget);
      expect(find.textContaining('Ten classes'), findsOneWidget);
      expect(find.textContaining('2 classes left'), findsOneWidget);
      expect(find.textContaining('Jun 1, 2026'), findsOneWidget);
      expect(find.textContaining('No last day'), findsOneWidget);
      expect(find.text('At most 2 classes or 14 days left'), findsOneWidget);
    });
  }

  testWidgets('an empty answer says so', (tester) async {
    await _open(
      tester,
      const PassesEndingScreen(),
      _Port(passes: const PassesEnding(maxSessions: 2, maxDays: 14, passes: [])),
    );
    expect(find.byKey(const ValueKey('passes-ending-empty')), findsOneWidget);
  });

  for (final (name, error) in [
    ('failed', const SocketException('offline') as Exception),
    ('refused', const PostgrestException(message: 'x', code: PgCode.insufficientPrivilege)),
  ]) {
    testWidgets('a $name read is not an empty list, and the retry reads again', (tester) async {
      final port = _Port(classes: _classes, passes: _passes, error: error);
      await _open(tester, const PassesEndingScreen(), port);
      await _untilFailed(tester);
      expect(find.byKey(const ValueKey('passes-ending-empty')), findsNothing);
      expect(find.text('Clara Weber'), findsNothing);
      port.error = null;
      final before = port.reads;
      await tester.tap(find.text('Try again'));
      await _settle(tester);
      expect(port.reads, greaterThan(before));
      expect(find.text('Clara Weber'), findsOneWidget);
    });
  }

  testWidgets('a recording names nobody', (tester) async {
    await _open(tester, const PassesEndingScreen(), _Port(passes: _passes), filmed: true);
    expect(find.text('Clara Weber'), findsNothing);
    expect(find.textContaining('Ten classes'), findsOneWidget);
  });

  testWidgets('a list opens only for whoever sees its figure', (tester) async {
    const roster = {WorkspacePermission.viewAnalytics, WorkspacePermission.viewRoster};
    const services = {WorkspacePermission.viewAnalytics, WorkspacePermission.manageServices};
    expect(await _land(tester, '/bi/classes', _features, roster), '/bi/classes');
    expect(await _land(tester, '/bi/passes', _features, roster), Routes.bi);
    expect(await _land(tester, '/bi/passes', _features, services), '/bi/passes');
    expect(await _land(tester, '/bi/classes', _features, services), Routes.bi);
    expect(await _land(tester, '/bi/classes', _features, {WorkspacePermission.viewRoster}), Routes.bi);
    expect(await _land(tester, '/bi/passes', {..._features}..remove(WorkspaceFeature.sessionPasses), services), Routes.bi);
  });
}
