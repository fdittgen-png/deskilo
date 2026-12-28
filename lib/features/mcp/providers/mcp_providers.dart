// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/backend/connected_installation_providers.dart';
import '../../../core/backend/connected_installations.dart';
import '../../../core/backend/context_client_providers.dart';
import '../../../core/data/read_to_end.dart';
import '../../../core/trace/trace_logger.dart';
import '../../auth/domain/identity_binding.dart' show DatabaseCapabilities;
import '../../auth/providers/auth_providers.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/active_target_client.dart';
import '../application/answer_confirmation.dart';
import '../application/assistant_access.dart';
import '../application/connect_assistant.dart';
import '../application/eligibility_review.dart';
import '../application/mcp_client_registry.dart';
import '../application/mcp_commands.dart';
import '../application/mcp_policy_editor.dart';
import '../data/connected_target_client.dart';
import '../data/supabase_action_confirmation_repository.dart';
import '../data/supabase_mcp_admin_repository.dart';
import '../data/supabase_mcp_connection_repository.dart';
import '../domain/action_confirmation.dart';
import '../domain/mcp_access_status.dart';
import '../domain/mcp_admin.dart';
import '../domain/mcp_client.dart';
import '../domain/mcp_connection.dart';
import '../domain/mcp_context.dart';
import '../domain/mcp_usage.dart';

part 'mcp_providers.g.dart';

@Riverpod(keepAlive: true)
ActionConfirmationRepository actionConfirmationRepository(Ref ref) =>
    SupabaseActionConfirmationRepository(ref.watch(selectedWorkspaceClientProvider));

/// #1625 — the active backend's own repositories, as one target bundle.
@Riverpod(keepAlive: true)
McpRepositories activeMcpRepositories(Ref ref) => McpRepositories(
  admin: ref.watch(mcpAdminRepositoryProvider),
  connections: ref.watch(mcpConnectionRepositoryProvider),
  confirmations: ref.watch(actionConfirmationRepositoryProvider),
  identity: ref.watch(identityBindingRepositoryProvider),
  secondFactor: ref.watch(secondFactorRepositoryProvider),
);

/// #1625 — one native client per verified installation + issuer + account
/// + purpose. The active backend borrows the app's session; a connected
/// installation runs through its own isolated record. A sign-in change
/// retires every client, with one outcome per target.
@Riverpod(keepAlive: true)
McpClientRegistry mcpClientRegistry(Ref ref) {
  final trace = ref.watch(traceLoggerProvider);
  final registry = McpClientRegistry(
    (key, target) => target.source.isEmpty
        ? ActiveMcpTargetClient(
            key,
            () => ref.read(activeMcpRepositoriesProvider),
            currentAccount: () => ref.read(authStateProvider).value,
          )
        : ConnectedMcpTargetClient(
            key,
            ref.read(connectedInstallationsProvider),
            target.source,
          ),
  );
  void report(Map<McpTargetKey, McpDisposeOutcome> outcomes) {
    final failed = outcomes.values
        .where((o) => o == McpDisposeOutcome.failed)
        .length;
    if (failed > 0) trace.warn('mcp', '$failed target clients not disposed');
  }

  // A sign-out or account change — not the first sign-in answer.
  ref
    ..listen(authStateProvider, (previous, next) {
    if (previous != null &&
        previous.hasValue &&
        !next.isLoading &&
        previous.value != next.value) {
      unawaited(registry.disposeAll().then(report));
    }
  })
    ..onDispose(() => registry.close().then(report));
  return registry;
}

@Riverpod(keepAlive: true)
McpCommands mcpCommands(Ref ref) =>
    McpCommands(ref.watch(mcpClientRegistryProvider));

/// #1625 — the active backend as a verified target: the installation id
/// its own server answers for the signed-in account. Registered in the
/// registry before anything is asked of it.
@Riverpod(keepAlive: true)
Future<VerifiedMcpTarget> activeMcpTarget(Ref ref) async {
  final signedIn = ref.watch(authStateProvider.future);
  final identity = ref.watch(identityBindingRepositoryProvider);
  final registry = ref.watch(mcpClientRegistryProvider);
  final account = await signedIn;
  if (account == null) throw const McpTargetUnverified('');
  final status = await identity.status();
  if (ref.read(authStateProvider).value != account) {
    throw const McpContextSuperseded();
  }
  final target = VerifiedMcpTarget(
    installationId: status.installationId ?? '',
    issuer: status.issuer ?? '',
    account: account,
  );
  await registry.register(target);
  return target;
}

/// Tests and Demo: [installationId] as the verified installation of
/// whoever is signed in, registered like the real one.
Future<VerifiedMcpTarget> fixedMcpTarget(Ref ref, String installationId) async {
  final signedIn = ref.watch(authStateProvider.future);
  final registry = ref.watch(mcpClientRegistryProvider);
  final account = await signedIn;
  if (account == null) throw const McpTargetUnverified('');
  final target = VerifiedMcpTarget(
    installationId: installationId,
    issuer: '',
    account: account,
  );
  await registry.register(target);
  return target;
}

/// One confirmation, as the server answers it now.
@Riverpod(keepAlive: true)
ConfirmationAnswers confirmationAnswers(Ref ref) =>
    ConfirmationAnswers(ref.watch(mcpCommandsProvider));

/// #1625 — read through the active target's confirmation client; an
/// answer for another confirmation is refused, not shown, and one that
/// arrives after a switch or sign-out is discarded.
@riverpod
Future<ActionConfirmation> actionConfirmation(Ref ref, String id) async {
  final target = ref.watch(activeMcpTargetProvider.future);
  final commands = ref.watch(mcpCommandsProvider);
  final scope = (await target).instance;
  final c = await commands.read(
    scope,
    (r) => r.confirmations.get(id),
    purpose: McpClientPurpose.confirmation,
  );
  return requireProvenance(
    c,
    what: 'confirmation',
    expected: id,
    answered: c.id,
  ).withScope(scope);
}

/// #1615 — the consent RPCs and Auth's OAuth consent API.
@Riverpod(keepAlive: true)
McpConnectionRepository mcpConnectionRepository(Ref ref) =>
    SupabaseMcpConnectionRepository(ref.watch(personalClientProvider));

@riverpod
ConnectAssistant connectAssistant(Ref ref) {
  // Read up front: the closures outlive this auto-disposed provider's ref.
  final identity = ref.watch(identityBindingRepositoryProvider);
  final trace = ref.watch(traceLoggerProvider);
  return ConnectAssistant(
    ref.watch(mcpConnectionRepositoryProvider),
    identity.requestMcpEligibility,
    onFinalizeFailed: (error, stack) => trace.error(
        'mcp', 'connection approved but not finalised',
        error: error, stackTrace: stack),
  );
}

/// The pending request and what this person may offer, loaded together.
@riverpod
Future<({AuthorizationRequest request, ConsentOptions options})> mcpConsent(
  Ref ref,
  String authorizationId,
) async {
  final repository = ref.watch(mcpConnectionRepositoryProvider);
  final request = await repository.authorization(authorizationId);
  if (request.alreadyRedirectTo != null) {
    return (
      request: request,
      options: const ConsentOptions(eligible: true, workspaces: []),
    );
  }
  return (request: request, options: await repository.options());
}

/// The assistants this person connected to this database.
@riverpod
Future<List<McpConnectionInfo>> myMcpConnections(Ref ref) async {
  final target = ref.watch(activeMcpTargetProvider.future);
  final commands = ref.watch(mcpCommandsProvider);
  final scope = (await target).instance;
  final list = await commands.read(scope, (r) => r.connections.connections());
  return [for (final c in list) c.withScope(scope)];
}

/// #1626/#1627 — owner policy and database eligibility review.
@Riverpod(keepAlive: true)
McpAdminRepository mcpAdminRepository(Ref ref) =>
    SupabaseMcpAdminRepository(ref.watch(selectedWorkspaceClientProvider));

/// The owner's policy for one workspace, as the server holds it now.
/// #1625 — keyed by installation, account and workspace; an answer for
/// another workspace is refused, and one that arrives after the context
/// was switched, signed out of or revoked is discarded.
@riverpod
Future<McpPolicy> mcpPolicy(Ref ref, McpContextRef context) async {
  final commands = ref.watch(mcpCommandsProvider);
  final p = await commands.read(
    context,
    (r) => r.admin.policy(context.workspaceId),
  );
  return requireProvenance(
    p,
    what: 'workspace',
    expected: context.workspaceId,
    answered: p.workspaceId,
  ).withContext(context);
}

/// #1625 — the six separate facts for one person on one workspace. Whether it
/// shares a read depends on the active target, so it is held until that is known.
@riverpod
Future<McpAccessStatus> mcpAccessStatus(Ref ref, McpContextRef context) => readToEnd(ref, () async {
  final commands = ref.watch(mcpCommandsProvider);
  Future<T?> maybe<T>(Future<T> Function(McpRepositories r) q) =>
      commands.read(context, q).then<T?>((v) => v, onError: (Object e) {
        if (e is McpContextSuperseded) throw e;
        return null;
      });
  // #3377 -- "what this database lets the account do" is ONE fact: the
  // eligibility section of the same screen already watches it. For the backend
  // this app talks to, the status takes that read instead of making its own
  // (the answer still goes through the context's supersession guard); a
  // context on another installation reads its own.
  final activeTarget = ref.watch(activeMcpTargetProvider.future);
  Future<DatabaseCapabilities>? shared;
  try {
    final active = await activeTarget;
    if (context.instance == active.instance) {
      // read, not watched (nothing is watched after an await): every change
      // invalidates both providers together.
      shared = ref.read(myDatabaseCapabilitiesProvider.future);
    }
  } on Object catch (e, st) {
    // the active target could not be told: the context reads its own
    TraceLogger.instance.warn(
      'mcp',
      'shared capabilities read skipped: $e\n$st',
    );
    shared = null;
  }
  final results = await (
    maybe((r) => r.identity.status()),
    maybe((r) => shared ?? r.identity.databaseCapabilities()),
    maybe((r) => r.admin.policy(context.workspaceId)),
    maybe((r) => r.connections.options()),
    maybe((r) => r.connections.connections()),
    maybe((r) => r.identity.googleSignIn()),
  ).wait;
  return McpAccessStatus.derive(
    context,
    google: results.$6,
    identity: results.$1,
    capabilities: results.$2,
    policy: results.$3,
    options: results.$4,
    connections: results.$5,
  );
});

/// #1625 — the selected workspace on the active installation, captured as
/// a context; null while no workspace is selected.
@riverpod
Future<McpContextRef?> currentMcpContext(Ref ref) async {
  final target = ref.watch(activeMcpTargetProvider.future);
  final workspaceId = await currentWorkspaceId(ref);
  return workspaceId == null ? null : (await target).workspace(workspaceId);
}

/// #1625 — a read-only overview of the other installations this account
/// connected. Each is registered and asked through its own client; one
/// that fails reads `unavailable` and hides none of the others.
@riverpod
Future<List<McpInstanceStatus>> connectedMcpOverview(Ref ref) async {
  final sources = ref.watch(connectedSourcesProvider.future);
  final registry = ref.watch(mcpClientRegistryProvider);
  final commands = ref.watch(mcpCommandsProvider);
  return Future.wait([
    for (final s in await sources) _instanceStatus(registry, commands, s),
  ]);
}

Future<McpInstanceStatus> _instanceStatus(
  McpClientRegistry registry,
  McpCommands commands,
  ConnectedInstallation source,
) async {
  final origin = source.endpoint.url;
  final VerifiedMcpTarget target;
  try {
    target = VerifiedMcpTarget(
      installationId: source.installationId,
      issuer: '',
      account: source.account,
      source: origin,
    );
  } on McpTargetUnverified catch (e, st) {
    TraceLogger.instance.warn('mcp', 'connected record not verifiable',
        error: e, stackTrace: st);
    return McpInstanceStatus.unavailable(origin);
  }
  await registry.register(target);
  Future<T?> maybe<T>(Future<T> Function(McpRepositories r) q) =>
      commands.read(target.instance, q).then<T?>((v) => v, onError: (Object e) {
        if (e is McpContextSuperseded) throw e;
        return null;
      });
  final (identity, capabilities) = await (
    maybe((r) => r.identity.status()),
    maybe((r) => r.identity.databaseCapabilities()),
  ).wait;
  return McpInstanceStatus.derive(
    origin,
    identity: identity,
    capabilities: capabilities,
  );
}

/// #1630 — the workspace's assistant usage over 30 days, counts only.
/// An answer for another workspace is refused, not shown.
@riverpod
Future<McpWorkspaceUsage> mcpWorkspaceUsage(Ref ref, String workspaceId) async {
  final u = await ref
      .watch(mcpAdminRepositoryProvider)
      .workspaceUsage(workspaceId);
  return requireProvenance(
    u,
    what: 'workspace',
    expected: workspaceId,
    answered: u.workspaceId,
  );
}

/// #1630 — this person's own assistant usage today.
@riverpod
Future<List<McpClientUsage>> myMcpUsage(Ref ref) =>
    ref.watch(mcpConnectionRepositoryProvider).myUsage();

@riverpod
McpPolicyEditor mcpPolicyEditor(Ref ref) =>
    McpPolicyEditor(ref.watch(mcpCommandsProvider));

/// The pending eligibility requests on this database (administrators only).
/// #1625 — the installation's queue, whatever workspace is selected.
@riverpod
Future<List<EligibilityRequest>> eligibilityRequests(Ref ref) async {
  final target = ref.watch(activeMcpTargetProvider.future);
  final commands = ref.watch(mcpCommandsProvider);
  final scope = (await target).instance;
  final queue = await commands.read(scope, (r) => r.admin.eligibilityRequests());
  return [for (final q in queue) q.withScope(scope)];
}

/// #1809 — the installation maximum of optional fields (administrators,
/// aal2).
@riverpod
Future<McpDisclosureMaximum> mcpDisclosureMaximum(Ref ref) =>
    ref.watch(mcpAdminRepositoryProvider).disclosureMaximum();

@riverpod
EligibilityReview eligibilityReview(Ref ref) => EligibilityReview(
  ref.watch(mcpCommandsProvider),
  instance: ref.watch(activeMcpTargetProvider).value?.instance,
);

/// The review of [eligibilityReviewProvider] once the server it speaks for is verified, for a page that nothing else asked
/// about it. One that could not be verified is asked again at the next read.
@riverpod
Future<EligibilityReview> verifiedEligibilityReview(Ref ref) async {
  final commands = ref.watch(mcpCommandsProvider);
  final target = ref.watch(activeMcpTargetProvider.future);
  try {
    return EligibilityReview(commands, instance: (await target).instance);
  } on Object {
    ref.invalidate(activeMcpTargetProvider);
    rethrow;
  }
}

@riverpod
AssistantAccess assistantAccess(Ref ref) => AssistantAccess(
  ref.watch(mcpCommandsProvider),
  ref.watch(identityBindingRepositoryProvider),
  ref.watch(authRepositoryProvider),
  ref.watch(mcpAdminRepositoryProvider),
);
