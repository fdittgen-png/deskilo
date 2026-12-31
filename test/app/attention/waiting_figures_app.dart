// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What needs you as a page of the app holds it, over a server a test gives: the sixteen sources that have a figure, with the
// app's own repositories.
import 'package:deskilo/app/attention_wiring.dart';
import 'package:deskilo/app/attention_writes.dart';
import 'package:deskilo/app/realtime_invalidations.dart';
import 'package:deskilo/core/privacy/recording_providers.dart' show recordingPrivacyProvider;
import 'package:deskilo/core/realtime/realtime_wiring.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/workspace/data/supabase_waiting_figures.dart';
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/stopped_outside.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/attention_changes.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/attention_sources.dart';
import 'package:deskilo/features/workspace/providers/waiting_figures.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../helpers/test_workspace_context.dart';

/// A value a test may change while the app is open.
class Changing extends Notifier<String> {
  Changing(this._first);

  final String _first;

  @override
  String build() => _first;

  /// Makes [next] the value.
  void to(String next) => state = next;
}

/// The sources that have a figure: every one the app's own writes touch, without what stopped outside, whose lines name each thing.
final sourcesWithFigure = attentionWrites.keys.toSet().difference({for (final s in StoppedSource.values) s.name, 'refusedStatuses'});

/// The open business.
final openBusiness = NotifierProvider<Changing, String>(() => Changing('ws-1'));

/// The account that is signed in.
final openAccount = NotifierProvider<Changing, String>(() => Changing('user-1'));

/// The sixteen sources of the app that have a figure, held as a page holds them, over the server of [client]. [sources] names
/// fewer of them; [clock] is the time, a day of December where a test says none.
ProviderContainer openWaiting(SupabaseClient client, {bool filmed = false, Set<String>? sources, Clock? clock}) {
  final app = ProviderContainer(
    overrides: [...attentionFromFeatures, recordingPrivacyProvider.overrideWithValue(filmed)],
  );
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      attentionSourcesProvider.overrideWithValue([
        for (final s in app.read(attentionSourcesProvider))
          if (sourcesWithFigure.contains(s.id) && (sources?.contains(s.id) ?? true)) s,
      ]),
      attentionTablesProvider.overrideWithValue(app.read(attentionTablesProvider)),
      attentionWritesProvider.overrideWithValue(app.read(attentionWritesProvider)),
      sourcesReadByListProvider.overrideWithValue(app.read(sourcesReadByListProvider)),
      invalidationLookupProvider.overrideWithValue(invalidationFor),
      waitingFiguresProvider.overrideWithValue(SupabaseWaitingFigures(client)),
      clockProvider.overrideWithValue(clock ?? FixedClock(DateTime.utc(2026, 12, 10, 9))), realClockProvider.overrideWithValue(clock ?? FixedClock(DateTime.utc(2026, 12, 10, 9))),
      testContextClients(client: client),
      currentAccountIdProvider.overrideWith((ref) => ref.watch(openAccount)),
      currentWorkspaceProvider.overrideWith(
        (ref) async => Workspace(
          id: ref.watch(openBusiness),
          name: 'Space',
          countryCode: 'FR',
          currencyCode: 'EUR',
          timezone: 'Europe/Paris',
          inviteCode: '',
        ),
      ),
      myMemberProvider.overrideWith(
        (ref) async => const Member(
          id: 'me-1',
          workspaceId: 'ws-1',
          userId: 'user-1',
          isAdmin: true,
          isOwner: true,
          status: MemberStatus.active,
        ),
      ),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
      testReadyWorkspaceContext(),
    ],
  );
  app.dispose();
  addTearDown(container.dispose);
  container
    // the session holds the account for as long as the app runs
    ..listen(currentAccountIdProvider, (_, _) {})
    ..listen(attentionProvider, (_, _) {});
  return container;
}

/// Lets the reads gathered after a change go out and answer.
Future<void> waitingSettled() async {
  await Future<void>.delayed(waitingFiguresTogether + const Duration(milliseconds: 50));
  await pumpEventQueue();
}

/// The lines the list has now, by their source.
Future<Map<String, Attention>> linesBySource(ProviderContainer container) async => {
  for (final line in await container.read(attentionProvider.future)) line.source: line,
};
