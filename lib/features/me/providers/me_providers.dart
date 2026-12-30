// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/backend/connected_installation_providers.dart';
import '../../../core/backend/connected_installations.dart';
import '../../../core/backend/connected_pool_host_resolver.dart';
import '../../../core/backend/context_client_providers.dart';
import '../../../core/backend/context_clients.dart'
    show ActiveInstallationHostResolver;
import '../../../core/session/session_source.dart';
import '../../../core/trace/trace_logger.dart';
import '../../auth/providers/auth_providers.dart';
import '../../directory/providers/admission_requests_provider.dart';
import '../../directory/providers/pending_admissions_provider.dart';
import '../../reservations/providers/reservation_providers.dart';
import '../../sessions/providers/my_sessions_providers.dart'
    show mySessionsHostProvider, mySessionsLimitsProvider, mySessionsSourcesProvider;
import '../../workspace/providers/workspace_providers.dart' show myWorkspacesProvider;
import '../application/account_favorite.dart';
import '../application/me_actions.dart';
import '../application/me_function_commands.dart';
import '../application/my_reservation_sources.dart';
import '../application/workspace_exports.dart';
import '../data/host_workspace_access_repository.dart';
import '../data/host_workspace_export_repository.dart';
import '../data/supabase_linked_me_repository.dart';
import '../data/supabase_me_calendar_feed_repository.dart';
import '../data/supabase_me_calendar_repository.dart';
import '../data/supabase_me_functions_repository.dart';
import '../data/supabase_me_meeting_repository.dart';
import '../data/supabase_me_repository.dart';
import '../domain/linked_me_repository.dart';
import '../domain/me_calendar.dart';
import '../domain/me_calendar_feed.dart';
import '../domain/me_functions.dart';
import '../domain/me_meeting.dart';
import '../domain/me_repository.dart';
import '../domain/my_spaces.dart';
import '../domain/personal_export.dart';
import '../domain/personal_workspace_refs.dart';
import '../domain/visibility.dart';
import '../domain/workspace_access_repository.dart';
import '../domain/workspace_export.dart';
import 'me_read_retry.dart';
import 'space_prefs_provider.dart';

export '../domain/my_waiting.dart' show BusinessWaiting, MyWaitingPort, OtherServersPart, OtherServersSide, OtherServersWaiting;
export 'my_waiting_provider.dart' show myWaitingPortProvider;

part 'me_providers.g.dart';

/// #1823 — the account layer's calls on this server.
/// #2561 C1 — the own-profile reads and writes go to the PERSONAL client (P),
/// never to the process-wide client or to a workspace host.
@riverpod
MeRepository meRepository(Ref ref) =>
    SupabaseMeRepository(ref.watch(personalClientProvider));

/// #2563 C1 — the account's calls inside a workspace (leaving it), on the
/// verified host of that workspace, never on the personal client.
@riverpod
WorkspaceAccessRepository workspaceAccessRepository(Ref ref) =>
    HostWorkspaceAccessRepository(ref.watch(workspaceHostResolverProvider));

/// The account layer's calls on the linked servers, each with that server's
/// own session. The readers below ask it nothing while no server is linked.
@riverpod
LinkedMeRepository linkedMeRepository(Ref ref) =>
    SupabaseLinkedMeRepository(ref.watch(connectedInstallationsProvider));

@riverpod
MeActions meActions(Ref ref) => MeActions(
      ref.watch(meRepositoryProvider),
      ref.watch(linkedMeRepositoryProvider),
      ref.watch(workspaceAccessRepositoryProvider),
    );

/// Who sees what of me, as the personal home holds it. #2558 — read on the
/// personal client with no workspace involved; a failure is an error the
/// editor names, never the defaults shown as if they were saved.
@Riverpod(retry: meReadRetry)
Future<MyVisibility> myVisibility(Ref ref) {
  if (ref.watch(authStateProvider).value == null) {
    return Future.value(MyVisibility.defaults);
  }
  return ref.watch(meRepositoryProvider).myVisibility();
}

/// "How others see me": what [audience] would read.
@riverpod
Future<AccountView> visibilityPreview(Ref ref, PreviewAudience audience) async {
  // A change of any field re-asks the preview.
  ref.watch(myVisibilityProvider);
  final repository = ref.watch(meRepositoryProvider);
  if (audience == PreviewAudience.public) {
    // #4809 -- what anyone reads is the published card (its profession and bio follow the About audience), or nothing.
    final me = ref.watch(authStateProvider).value;
    final card = me == null ? null : await repository.publicPerson(me);
    if (card == null) return const AccountView();
    return AccountView(
      name: card.name,
      profession: card.profession.isEmpty ? null : card.profession,
      bio: card.bio.isEmpty ? null : card.bio,
    );
  }
  return repository.previewMyAccount(audience);
}

/// #2211 — who sees what of me on the linked server [source]; the
/// defaults while no server is linked.
@riverpod
Future<MyVisibility> linkedVisibility(Ref ref, String source) async {
  final repository = ref.watch(linkedMeRepositoryProvider);
  final sources = await ref.watch(connectedSourcesProvider.future);
  if (sources.isEmpty) return MyVisibility.defaults;
  return repository.visibility(source);
}

/// My spaces on every linked server, all servers asked at once. A server
/// that does not answer is reported as such — the list is then incomplete,
/// never silently short — and does not hold up the others.
@riverpod
Future<List<LinkedServerSpaces>> linkedServerSpaces(Ref ref) async {
  final repository = ref.watch(linkedMeRepositoryProvider);
  final sources = await ref.watch(connectedSourcesProvider.future);
  if (sources.isEmpty) return const [];
  Future<LinkedServerSpaces> read(ConnectedInstallation source) async {
    final url = source.endpoint.url;
    try {
      return LinkedServerSpaces(
        source: url,
        key: source.endpoint.key,
        spaces: await repository.spaces(url),
      );
    } on Object catch (e, st) {
      TraceLogger.instance.warn('me', 'linked server spaces unavailable',
          error: e, stackTrace: st);
      return LinkedServerSpaces(
          source: url, key: source.endpoint.key, unavailable: true);
    }
  }

  return Future.wait(sources.map(read));
}

/// #2563 C1 — the workspaces my account names by qualified reference, read
/// on my personal home with no workspace selected; none while signed out.
/// A refusal or a malformed answer is final: no silent retries.
@Riverpod(retry: personalRefsRetry)
Future<PersonalWorkspaceRefs> personalWorkspaceRefs(Ref ref) {
  // A request to join sent from a space page makes this read again (#3683).
  ref.watch(admissionRequestsSentProvider);
  if (ref.watch(authStateProvider).value == null) {
    return Future.value(PersonalWorkspaceRefs.none);
  }
  // A business that was just made, joined or left makes this read again, also while live updates are away. The first
  // answer changes nothing, and the list on screen stays while the new one is read.
  ref.listen(myWorkspacesProvider, (before, after) {
    if (before == null || !before.hasValue || !after.hasValue) return;
    final had = {for (final w in before.requireValue) w.id}, has = {for (final w in after.requireValue) w.id};
    if (had.length != has.length || !had.containsAll(has)) ref.invalidateSelf();
  });
  return ref.watch(meRepositoryProvider).myWorkspaceRefs();
}

/// No retry for [personalWorkspaceRefsProvider] (#2339): the section says
/// it is unavailable at once rather than after ten attempts.
Duration? personalRefsRetry(int retryCount, Object error) => null;

/// What [answer] may show of the account signed in now. A reload is the
/// read started again because the account or its personal home changed:
/// what the previous read holds belongs to that other context and is not
/// shown. A refresh of the same account (Try again) keeps it on screen.
PersonalWorkspaceRefs? refsOfCurrentAccount(
  AsyncValue<PersonalWorkspaceRefs> answer,
) =>
    answer.isReloading ? null : answer.value;

/// #3696 -- the businesses I asked to join and that have not answered: the
/// pending references of my account, by the workspace id on their host. The
/// composition root puts it in its scope's overrides (directory sits beside
/// me in the feature graph and cannot import it).
final Override pendingAdmissionsFromMe = pendingAdmissionsProvider.overrideWith((
  ref,
) async {
  final refs = await ref.watch(personalWorkspaceRefsProvider.future);
  return {
    for (final r in refs.refs)
      if (r.status == RefStatus.pending && r.hostedHere)
        r.networkId.substring(r.networkId.indexOf(':') + 1),
  };
});

/// #2553 C2 -- My reservations reads every host my personal account names,
/// not only the selected workspace's. The composition root puts it in its
/// scope's overrides (reservations sits below me in the feature graph).
final Override myReservationsSourcesFromMe =
    myReservationsSourcesProvider.overrideWith((ref) async {
  final refs = await ref.watch(personalWorkspaceRefsProvider.future);
  return myReservationSourcesOf(refs);
});

/// #3634 -- my sessions are read from the same hosts, with the same limits and verified clients, as my place
/// bookings: Me gives them to the sessions feature, which reads nothing of reservations itself.
final List<Override> mySessionsFromMe = [
  mySessionsSourcesProvider.overrideWith((ref) => ref.watch(myReservationsSourcesProvider.future)),
  mySessionsLimitsProvider.overrideWith((ref) => ref.watch(myReservationsLimitsProvider.future)),
  mySessionsHostProvider.overrideWith((ref) => (source) => personalHostOf(ref, source)),
];

/// #2557 C2 — the personal part of my data, read on my personal home while
/// My data's personal view shows it; dropped when it closes, so each visit
/// reads what the home holds now. Signed out there is nothing to read.
@Riverpod(retry: personalRefsRetry)
Future<PersonalExport> personalExport(Ref ref) {
  if (ref.watch(authStateProvider).value == null) {
    return Future.error(
        const PersonalExportRefused(PersonalExportFailure.forbidden));
  }
  return ref.watch(meRepositoryProvider).exportMyPersonalData();
}

/// #2557 C3 — a workspace's own-data export, asked on that workspace's
/// verified host with its own client: the installation the app is signed
/// in to, or the connected installation the source names. Demo overrides
/// it with the fixture's spaces.
@riverpod
WorkspaceExportRepository workspaceExportRepository(Ref ref) =>
    HostWorkspaceExportRepository(
      hostOf: (source) => resolveWorkspaceExportHost(
        source,
        connected: () => ref.read(connectedSourcesProvider.future),
        resolverFor: (origin) => ConnectedPoolHostResolver(
          active: ActiveInstallationHostResolver(
            ref.read(personalClientProvider),
            ref.read(installationIdReaderProvider),
          ),
          root: ref.read(personalClientProvider),
          pool: () => ref.read(connectedInstallationsProvider),
          sourceOf: (_) => origin,
        ),
      ),
    );

/// #2557 C3 — the workspaces whose own records I may export, from the
/// workspaces my personal account names; none while signed out.
@Riverpod(retry: personalRefsRetry)
Future<List<WorkspaceExportSource>> myWorkspaceExportSources(Ref ref) async {
  final refs = await ref.watch(personalWorkspaceRefsProvider.future);
  return workspaceExportSourcesOf(refs);
}

/// #2557 C3 — the export command. The card that offers the exports
/// watches it, and hands in the signed-in account it reads.
@riverpod
WorkspaceExportCommand workspaceExportCommand(Ref ref) =>
    WorkspaceExportCommand(
      repository: ref.watch(workspaceExportRepositoryProvider),
    );

/// #2554 — the heart of My spaces: kept on the account by reference, this
/// device's copy shown at once and kept when the home refuses or is out of
/// reach. The card that shows the heart watches it.
@riverpod
AccountFavoriteCommand accountFavoriteCommand(Ref ref) =>
    AccountFavoriteCommand(
      repository: ref.watch(meRepositoryProvider),
      keepOnDevice: ref.read(spacePrefsProvider.notifier).setFavorite,
      reloadAccount: () => ref.refresh(personalWorkspaceRefsProvider.future),
    );

/// #4758 -- where the person's choice of what their Me space shows is kept (the Demo keeps it in memory).
final meFunctionsRepositoryProvider = Provider<MeFunctionsRepository>(
  (ref) => SupabaseMeFunctionsRepository(ref.watch(personalClientProvider)),
);

/// #4758 -- the Me functions the person hides, read again at each sign-in; none while signed out, being read, or
/// unreadable: every Me function is available until the person hides it.
final meHiddenFunctionsProvider = FutureProvider<Set<MeFunction>>(
  (ref) async {
    if (await ref.watch(sessionStateProvider.future) == null) return const {};
    return ref.watch(meFunctionsRepositoryProvider).hidden();
  },
  retry: (_, _) => null,
  name: 'meHiddenFunctionsProvider',
);

/// #4758 -- whether [MeFunction] shows for the person: always, unless they hid it (or the function it lives in).
final meFunctionShownProvider = Provider.family<bool, MeFunction>(
  (ref, function) => meFunctionShown(ref.watch(meHiddenFunctionsProvider).value ?? const {}, function), // empty-ok: every Me function shows until the person's own choice is read
);

/// #4758 -- what the person does with what their Me space shows.
final meFunctionCommandsProvider = Provider<MeFunctionCommands>(
  (ref) => MeFunctionCommands(ref.watch(meFunctionsRepositoryProvider)),
);

/// #4758 -- whether the person's own calendar shows: it is no feature switch any more (owner, 9 Dec); every person has
/// it until they hide it in their profile settings.
final meCalendarEnabledProvider = Provider<bool>(
  (ref) => ref.watch(meFunctionShownProvider(MeFunction.calendar)),
);

final meCalendarRepositoryProvider = Provider<MeCalendarRepository>(
  (ref) => SupabaseMeCalendarRepository(ref.watch(personalClientProvider)),
);

/// #4735 M2 -- where the person's calendar address is kept (the Demo keeps it in memory).
final meCalendarFeedRepositoryProvider = Provider<MeCalendarFeedRepository>(
  (ref) => SupabaseMeCalendarFeedRepository(ref.watch(personalClientProvider)),
);

/// #4735 M3 -- where the person's meetings are set and read (the Demo keeps them in memory).
final meMeetingRepositoryProvider = Provider<MeMeetingRepository>(
  (ref) => SupabaseMeMeetingRepository(ref.watch(personalClientProvider)),
);
