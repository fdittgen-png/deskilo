// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The first opening of the Overview as a page, with the app's own repositories over a server that notes every request: how many
// go out, that none goes out twice, and that no floor plan and no figure is read again while the page fills.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/app/attention_wiring.dart';
import 'package:deskilo/app/overview_today_wiring.dart';
import 'package:deskilo/core/backend/own_writes.dart';
import 'package:deskilo/core/demo/data/auth_repository.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/screens/workspace_overview_screen.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthClientOptions, SupabaseClient;

import '../../helpers/content_range.dart';
import '../../helpers/test_workspace_context.dart';

/// Counts how often each floor plan and each figure is read, by its provider and what it is of.
base class _Builds extends ProviderObserver {
  final times = <String, int>{};

  /// Notes one read of the provider of [context].
  void _read(ProviderObserverContext context) {
    final family = context.provider.from?.name ?? context.provider.name ?? '';
    if (family == 'floorPlanProvider' || family == 'biModuleResultProvider') {
      times.update('$family ${context.provider.argument}', (n) => n + 1, ifAbsent: () => 1);
    }
  }

  @override
  void didAddProvider(ProviderObserverContext context, Object? value) => _read(context);

  @override
  void didUpdateProvider(ProviderObserverContext context, Object? previousValue, Object? newValue) {
    if (newValue is AsyncValue && newValue.isLoading) _read(context);
  }
}

/// How many requests the first opening of the Overview takes: What needs you is one of them for sixteen of its sources.
///
/// The plans of all floors are four of them, whatever the number of floors.
///
/// The orders with businesses on other servers are one more, read once for both sides. One asks for the owner whether the business has
/// moved, which the app reads anyway to know its first page. What stopped outside DesKilo is one read for its six sources, and one
/// more asks whether the person is an operator of the server, who alone is told of a refused message. The customers are one, read
/// in France to say of how many nobody has stated whether they buy as a consumer or as a professional.
const _requests = 58;

/// The same where the server gives no figures of What needs you: each of the sixteen reads its own list.
const _requestsByList = 73;

/// Asked twice for two different things: on which installation the person's own documents are at home, and on which one those of
/// the open business are.
const _askedByTwoParts = {'GET /rest/v1/installation_identity?select=installation_id ': 2};

/// What every function of a figure answers of its period.
const _figure = {
  'from': '2026-12',
  'to': '2026-12',
  'currency': 'EUR',
  'quality': <String>[],
  'reasons': <String>[],
  'computed_at': '2026-12-10T09:00:00Z',
};

/// Opens the Overview over a server that notes what it is asked, and lets it fill; [figures] says whether What needs you takes
/// its figures from it. The rights of the person arrive after the business, as they do in the app.
Future<({List<String> asked, Map<String, int> builds})> _open(WidgetTester tester, {required bool figures}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(1440, 6000);
  addTearDown(tester.view.reset);
  final asked = <String>[];
  final builds = _Builds();
  final me = Completer<Member>();
  final client = SupabaseClient(
    'https://overview.example',
    'sb_publishable_overview',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: OwnWritesClient(
      MockClient((request) async {
        asked.add('${request.method} ${request.url.path}?${request.url.query} ${request.body}');
        final body = switch (request.url.path.split('/').last) {
          'installation_identity' => {'installation_id': 'inst-1'},
          'workspace_waiting_v1' => {'figures': <String, Object?>{}, 'failed': <String>[]},
          'levels' => [
            for (final i in [1, 2, 3, 4, 5]) {'id': 'level-$i', 'workspace_id': 'ws-1', 'name': 'Level $i', 'sort_order': i},
          ],
          'kpi_finance_summary' => {
            ..._figure,
            'invoiced_minor': '1000',
            'credit_notes_minor': '0',
            'collected_minor': '500',
            'invoices': 1,
            'matches': 1,
          },
          final asked when asked.startsWith('kpi_') => {..._figure, 'value': 3, 'count': 3},
          _ => const <Object?>[],
        };
        return http.Response(
          jsonEncode(body),
          200,
          headers: {'content-type': 'application/json', ...contentRange(body is List ? body.length : 0)},
          request: request,
        );
      }),
    ),
  );
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      observers: [builds],
      overrides: [
        ...attentionFromFeatures,
        ...overviewTodayFromFeatures,
        if (figures) waitingFiguresFromServer,
        attentionAfterThePage,
        authRepositoryProvider.overrideWithValue(FakeAuthRepository.signedIn()),
        clockProvider.overrideWithValue(FixedClock(DateTime.utc(2026, 12, 10, 9))), realClockProvider.overrideWithValue(FixedClock(DateTime.utc(2026, 12, 10, 9))),
        testContextClients(client: client),
        currentWorkspaceProvider.overrideWith(
          (ref) async => Workspace(
            id: 'ws-1',
            name: 'Space',
            countryCode: 'FR',
            currencyCode: 'EUR',
            timezone: 'Europe/Paris',
            inviteCode: '',
            featureFlags: {for (final f in WorkspaceFeature.values) f.name: true},
          ),
        ),
        myMemberProvider.overrideWith((ref) => me.future),
        testReadyWorkspaceContext(),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: WorkspaceOverviewScreen(),
      ),
    ),
  );
  await tester.pump();
  me.complete(
    const Member(
      id: 'member-1',
      workspaceId: 'ws-1',
      userId: 'user-1',
      isAdmin: true,
      isOwner: true,
      status: MemberStatus.active,
    ),
  );
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(tester.takeException(), isNull);
  return (asked: asked, builds: builds.times);
}

void main() {
  for (final figures in [true, false]) {
    testWidgets('the first opening of the Overview asks for each thing once, with What needs you '
        '${figures ? 'from the figures' : 'from its lists'}', (tester) async {
      final (:asked, :builds) = await _open(tester, figures: figures);
      final times = <String, int>{};
      for (final request in asked) {
        times.update(request, (n) => n + 1, ifAbsent: () => 1);
      }
      expect({
        for (final MapEntry(:key, :value) in times.entries)
          if (value > (_askedByTwoParts[key] ?? 1)) key: value,
      }, isEmpty);
      expect(asked, hasLength(figures ? _requests : _requestsByList));
      expect(asked.where((r) => r.contains('workspace_waiting_v1')), hasLength(figures ? 1 : 0));
      // five levels, and the five figures of the page
      expect(builds.keys.where((k) => k.startsWith('floorPlanProvider')), hasLength(5));
      expect(asked.where((r) => r.contains('/plan_images?')), hasLength(1));
      expect(builds.keys.where((k) => k.startsWith('biModuleResultProvider')), hasLength(5));
      expect(builds.values.toSet(), {1}, reason: 'none is read again while the page fills: $builds');
    });
  }
}
