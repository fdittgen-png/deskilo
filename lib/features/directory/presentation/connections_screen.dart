// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/connected_installation_providers.dart';
import '../../../core/backend/connected_installations.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/push/push_providers.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/board/board_tools.dart';
import '../../../core/ui/loading_view.dart';
import '../../../core/ui/me_kit/me_columns.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_face.dart';
import '../../../core/ui/me_kit/me_page.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import 'connection_dialog.dart';
import 'connection_outcome_text.dart';

class ConnectionsScreen extends ConsumerWidget {
  const ConnectionsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final sources = ref.watch(connectedSourcesProvider);
    return MePage(
      title: l.portalConnections,
      tools: [
        // without a server the way to the first one stands on the page
        if (!(sources.hasValue && sources.requireValue.isEmpty))
          BoardTool.keyed(
            key: const ValueKey('connections-portal-connect'),
            icon: Icons.add_link_rounded,
            label: l.portalConnect,
            place: BoardToolPlace.primary,
            onPressed: () => showConnectionTask(context),
          ),
      ],
      child: switch (sources) {
        AsyncData(value: []) => MeNothing(
          text: l.portalConnectionsNone,
          hint: l.portalConnectionsNoneHint,
          icon: Icons.dns_outlined,
          button: FilledButton.icon(
            key: const ValueKey('connections-none-connect'),
            icon: const Icon(Icons.add_link_rounded),
            label: Text(l.portalConnect),
            onPressed: () => showConnectionTask(context),
          ),
        ),
        AsyncData(value: final rows) => ListView(
          padding: MePage.listPadding(context),
          children: [
            MeReadingColumn(
              child: Padding(
                padding: const EdgeInsets.only(left: MeSpace.s4, right: MeSpace.s4, bottom: MeSpace.s2),
                child: Text(
                  l.portalConnectionsHint,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: MeTokens.of(context).secondaryText),
                ),
              ),
            ),
            for (final row in rows) MeReadingColumn(child: _ConnectionTile(row)),
          ],
        ),
        AsyncError(:final error) => Align(
          alignment: Alignment.topCenter,
          child: ReadFailureBanner(
            error: error,
            retryKey: const ValueKey('connections-retry'),
            onRetry: () => ref.invalidate(connectedSourcesProvider),
          ),
        ),
        _ => const LoadingView(),
      },
    );
  }
}

/// #1832 A — one connected server with its own state and its own
/// recovery. A server that is down, expired or quarantined says so on its
/// row; the other rows are asked separately and stay usable.
class _ConnectionTile extends ConsumerWidget {
  const _ConnectionTile(this.row);
  final ConnectedInstallation row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final source = row.endpoint.url;
    final health = ref.watch(connectionHealthProvider(source));
    final registry = ref.watch(connectedInstallationsProvider);
    final failure = health.value;
    final status = switch (health) {
      AsyncData(value: null) =>
        registry.sessionNotSaved(source)
            ? (l.connectionSessionNotSaved)
            : (l.connectionUsable),
      AsyncData(value: final f?) => connectionFailureText(l, f),
      // #4414 kept: a failed health check is the connection's verdict
      AsyncError() =>
        l.connectionMalformed,
      _ => l.connectionChecking,
    };
    final key = switch (health) {
      AsyncData(value: null) => 'usable',
      AsyncData(value: final f?) => f.reason.name,
      AsyncError() => 'malformed', // #4414 kept: the verdict's key
      _ => 'checking',
    };
    final recovery = failure == null
        // #4414 kept: the verdict's recovery
        ? (health.hasError
              ? ConnectionRecovery.retry
              : ConnectionRecovery.none)
        : connectionRecovery(failure.reason);

    Future<void> reconnect() async {
      final ok = await showConnectionTask(
        context,
        origin: source,
        publicKey: row.endpoint.key,
      );
      if (ok == true && context.mounted) {
        ref.invalidate(connectionHealthProvider(source));
      }
    }

    Future<void> disconnect() async {
      final pool = ref.read(connectedInstallationsProvider);
      final ok = await runGuarded(
        context,
        domain: 'account',
        message: 'disconnect installation failed',
        errorText: l.portalConnectionFailed,
        action: () => ref.read(pushRegistrationProvider).leave(source, () => pool.disconnect(source)),
      );
      if (ok && context.mounted) {
        ref.invalidate(connectedSourcesProvider);
      }
    }

    // what ends the connection before what brings it back: the button a person looks for is always the last of the line
    final recover = switch (recovery) {
      ConnectionRecovery.none => null,
      ConnectionRecovery.signIn => OutlinedButton(
        key: const ValueKey('connection-action-signin'),
        onPressed: reconnect,
        child: Text(l.connectionSignInAgain),
      ),
      ConnectionRecovery.verify => OutlinedButton(
        key: const ValueKey('connection-action-verify'),
        onPressed: reconnect,
        child: Text(l.connectionVerifyAgain),
      ),
      _ => OutlinedButton(
        key: const ValueKey('connection-action-retry'),
        onPressed: () => ref.invalidate(connectionHealthProvider(source)),
        child: Text(l.connectionRetry),
      ),
    };
    return MeEntry(
      key: ValueKey('connection-$source'),
      title: row.endpoint.host,
      face: const MeFace.sign(Icons.dns_outlined),
      lines: [
        Text(row.endpoint.url),
        Text(
          status,
          key: ValueKey('connection-status-$key'),
          style: failure == null ? null : TextStyle(color: MeTokens.of(context).states.danger),
        ),
      ],
      button: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: MeSpace.s1,
        children: [
          IconButton(
            key: const ValueKey('connections-portal-disconnect'),
            tooltip: l.portalDisconnect,
            icon: const Icon(Icons.link_off_rounded),
            onPressed: disconnect,
          ),
          ?recover,
        ],
      ),
    );
  }
}
