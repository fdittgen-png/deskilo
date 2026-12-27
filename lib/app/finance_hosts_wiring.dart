// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2557 C5 — Me › Finances reads every workspace host my personal account
// names (#2563), grouped by installation exactly as My reservations reads
// them (#2553 C2). Composed here, where both features are: money sits
// below me in the feature graph.
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/backend/connected_installation_providers.dart';
import '../core/backend/connected_pool_host_resolver.dart';
import '../core/backend/connection_outcome.dart' show ConnectionFailure;
import '../core/backend/context_client_providers.dart';
import '../core/backend/context_clients.dart';
import '../core/backend/operation_context.dart' show WorkspaceTarget;
import '../core/data/read_to_end.dart';
import '../core/session/session_source.dart';
import '../core/trace/trace_logger.dart';
import '../features/me/application/my_reservation_sources.dart';
import '../features/me/providers/me_providers.dart';
import '../features/money/application/finance_selection_commands.dart';
import '../features/money/data/host_finance_reader.dart';
import '../features/money/data/supabase_member_account_commands.dart';
import '../features/money/data/supabase_payment_gateway_repository.dart';
import '../features/money/domain/finance_hosts.dart';
import '../features/money/providers/business_receivables_providers.dart';
import '../features/money/providers/finance_host_providers.dart';
import '../features/money/providers/finance_selection_provider.dart';
import '../features/money/providers/invoice_group_providers.dart';
import '../features/workspace/data/supabase_workspace_repository.dart';
import '../features/workspace/providers/workspace_providers.dart';

/// Puts the hosts in a scope's overrides (main.dart, the demo container).
final Override financeHostsFromMe = financeHostsProvider.overrideWith((
  ref,
) async {
  final refs = await ref.watch(personalWorkspaceRefsProvider.future);
  return [
    for (final source in myReservationSourcesOf(refs))
      FinanceHost(
        installationId: source.installationId,
        workspaceIds: source.workspaceIds,
        hostedHere: source.hostedHere,
        labels: source.labels,
      ),
  ];
});

/// #3556 (part 2) — my personal home's installation, which a group's
/// reference names for an invoice the home answered.
final Override financeHomeFromMe = financeHomeInstallationProvider.overrideWith(
  (ref) async {
    final home =
        (await ref.watch(personalWorkspaceRefsProvider.future)).homeInstallationId;
    return home.isEmpty ? null : home;
  },
);

/// Commands capture the displayed installation, never the selected one.
final Override financeWorkspaceEntryFromApp = financeWorkspaceEntryProvider
    .overrideWith((ref) {
      final principal = ref.watch(sessionStateProvider).value;
      ref
        ..watch(personalClientProvider)
        ..watch(installationIdReaderProvider)
        ..watch(connectedInstallationsProvider);
      return (target) async {
        if (!ref.mounted || principal == null || ref.read(sessionStateProvider).value != principal) return null;
        final host = await _financeHost(ref, target);
        if (host == null) return null;
        var retained = false;
        try {
          bool current() => ref.mounted &&
              ref.read(sessionStateProvider).value == principal &&
              host.installationId == target.installationId &&
              host.client.auth.currentUser?.id == host.localUserId &&
              (host.lease?.isLive ?? true);
          if (!current()) return null;
          final repository = SupabaseWorkspaceRepository(host.client);
          final workspaces = await repository.fetchMyWorkspaces();
          final workspace = workspaces.where((w) => w.id == target.workspaceId).singleOrNull;
          final member = await repository.fetchMyMember(target.workspaceId);
          if (!current() || workspace == null || member == null) return null;
          retained = true;
          return FinanceCommandTarget(target: target, memberId: member.id,
            businessName: workspace.name, canAdminister: member.canAdminister,
            currency: workspace.currencyCode,
            commands: SupabaseMemberAccountCommands(host.client),
            gateway: SupabasePaymentGatewayRepository(host.client),
            isCurrent: current, release: () => host.lease?.release(),
            open: () async {
              if (!current()) return false;
              try {
                final active = ref.read(activeWorkspaceIdProvider.notifier);
                final origin = host.lease?.source;
                if (origin == null) {
                  await active.select(target.workspaceId);
                } else {
                  active.activateConnected(target.workspaceId, origin);
                }
                return current() && ref.read(activeWorkspaceIdProvider).value == target.workspaceId &&
                    ref.read(selectedWorkspaceHostProvider)?.source == origin;
              } on Object catch (e, st) {
                // entering the business failed: it is not entered, and the
                // caller says so
                if (!_isUnreached(e)) rethrow;
                TraceLogger.instance.warn('money',
                    'finance host failed while opening: ${target.financeKey}',
                    error: e, stackTrace: st);
                return false;
              }
            });
        } on Object catch (e, st) {
          // The host answered and then failed (the network, a pin): the same
          // answer as one that could not be reached.
          if (!_isUnreached(e)) rethrow;
          TraceLogger.instance.warn('money',
              'finance host failed while entering: ${target.financeKey}',
              error: e, stackTrace: st);
          return null;
        } finally {
          if (!retained) host.lease?.release();
        }
      };
    });

/// #4218 — the verified host of [target]'s business, or null when it cannot
/// be reached or verified: never an error thrown past the page; the callers
/// say so in words and offer to try again.
///
/// It reads the personal client, the installation reader and the connected
/// pool the calling entry watches, so the entry rebuilds when they change.
Future<ResolvedWorkspaceHost?> _financeHost(Ref ref, WorkspaceTarget target) async {
  final root = ref.read(personalClientProvider);
  final identity = ref.read(installationIdReaderProvider);
  final pool = ref.read(connectedInstallationsProvider);
  try {
    final home = await identity(root);
    return await resolveFinanceHost(
      FinanceHost(installationId: target.installationId,
        workspaceIds: [target.workspaceId], hostedHere: home == target.installationId),
      connected: () => ref.read(connectedSourcesProvider.future),
      resolverFor: (origin) => ConnectedPoolHostResolver(
        active: ActiveInstallationHostResolver(root, identity), root: root,
        pool: () => pool, sourceOf: (_) => origin),
    );
  } on Object catch (e, st) {
    if (!_isUnreached(e)) rethrow;
    TraceLogger.instance.warn('money',
        'finance host not reached or not verified: ${target.financeKey}',
        error: e, stackTrace: st);
    return null;
  }
}

/// #4165 — enters a business for a billing subject this account reaches
/// through a billing access: the same verified host as Open, no membership
/// read (the account has none there); the commands act for the subject and
/// the business's server checks the access. Nothing is opened: the account
/// does not enter the business's own screens.
final Override financeBilledEntryFromApp = financeBilledEntryProvider
    .overrideWith((ref) {
      final principal = ref.watch(sessionStateProvider).value;
      ref
        ..watch(personalClientProvider)
        ..watch(installationIdReaderProvider)
        ..watch(connectedInstallationsProvider);
      return (target, {required subjectId, required businessName, required currency}) async {
        if (!ref.mounted || principal == null || ref.read(sessionStateProvider).value != principal) return null;
        final host = await _financeHost(ref, target);
        if (host == null) return null;
        bool current() => ref.mounted &&
            ref.read(sessionStateProvider).value == principal &&
            host.installationId == target.installationId &&
            host.client.auth.currentUser?.id == host.localUserId &&
            (host.lease?.isLive ?? true);
        if (!current()) {
          host.lease?.release();
          return null;
        }
        return FinanceCommandTarget(target: target, memberId: subjectId,
          businessName: businessName, currency: currency,
          commands: SupabaseMemberAccountCommands(host.client),
          gateway: SupabasePaymentGatewayRepository(host.client),
          isCurrent: current, release: () => host.lease?.release(),
          open: () async => false);
      };
    });

/// Whether [error] is a host that could not be reached or verified: an
/// exception (the network, a refusal of the server) or the pool's typed
/// refusal, which is a [StateError]. Any other error is a defect and goes on.
bool _isUnreached(Object error) => error is Exception || error is ConnectionFailure;

/// #4167 — the businesses My businesses reads: the person's own production
/// workspaces on this installation. A development space is test data and is
/// never read there, so production and development never share a figure. Which
/// ones they are is known only with the list, so it is held until then.
final Override businessWorkspacesFromApp = myBusinessWorkspacesProvider
    .overrideWith((ref) => readToEnd(ref, () async {
      final all = await ref.watch(myWorkspacesProvider.future);
      final development = ref.watch(myDevelopmentWorkspaceIdsProvider);
      return [
        for (final w in all)
          if (!development.contains(w.id))
            (networkId: w.networkId, id: w.id, name: w.name),
      ];
    }));
