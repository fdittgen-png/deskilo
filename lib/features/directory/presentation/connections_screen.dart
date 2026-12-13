// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/connected_installation_providers.dart';
import '../../../core/backend/connected_installations.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../core/ui/loading_view.dart';
import '../../../core/ui/open_modal.dart';
import 'connection_dialog.dart';
import 'connection_outcome_text.dart';

class ConnectionsScreen extends ConsumerWidget {
  const ConnectionsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final sources = ref.watch(connectedSourcesProvider);
    return Scaffold(
      // #4795 slice 9 -- the page's one action, worded in its bar
      appBar: pageBar(
        context,
        title: l.portalConnections,
        actions: [
          pageBarAction(
            key: const ValueKey('connections-portal-connect'),
            label: l.portalConnect,
            onPressed: () => showAppDialog<bool>(
              context: context,
              builder: (_) => const ConnectionDialog(),
            ),
          ),
        ],
      ),
      body: switch (sources) {
        AsyncData(value: final rows) => ListView(
          children: [
            ListTile(
              title: Text(
                l.portalConnectionsHint,
              ),
            ),
            for (final row in rows) _ConnectionTile(row),
          ],
        ),
        AsyncError(:final error) => Center(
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
      final ok = await showAppDialog<bool>(
        context: context,
        builder: (_) => ConnectionDialog(
          origin: source,
          publicKey: row.endpoint.key,
        ),
      );
      if (ok == true && context.mounted) {
        ref.invalidate(connectionHealthProvider(source));
      }
    }

    return ListTile(
      key: ValueKey('connection-$source'),
      title: Text(row.endpoint.host),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(row.endpoint.url),
          Text(
            status,
            key: ValueKey('connection-status-$key'),
            style: failure == null
                ? null
                : TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          if (recovery != ConnectionRecovery.none)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: switch (recovery) {
                ConnectionRecovery.signIn => TextButton(
                  key: const ValueKey('connection-action-signin'),
                  onPressed: reconnect,
                  child: Text(l.connectionSignInAgain),
                ),
                ConnectionRecovery.verify => TextButton(
                  key: const ValueKey('connection-action-verify'),
                  onPressed: reconnect,
                  child: Text(l.connectionVerifyAgain),
                ),
                _ => TextButton(
                  key: const ValueKey('connection-action-retry'),
                  onPressed: () =>
                      ref.invalidate(connectionHealthProvider(source)),
                  child: Text(l.connectionRetry),
                ),
              },
            ),
        ],
      ),
      isThreeLine: true,
      trailing: IconButton(
        key: const ValueKey('connections-portal-disconnect'),
        tooltip: l.portalDisconnect,
        icon: const Icon(Icons.link_off),
        onPressed: () async {
          final ok = await runGuarded(
            context,
            domain: 'account',
            message: 'disconnect installation failed',
            errorText: l.portalConnectionFailed,
            action: () => ref
                .read(connectedInstallationsProvider)
                .disconnect(source),
          );
          if (ok && context.mounted) {
            ref.invalidate(connectedSourcesProvider);
          }
        },
      ),
    );
  }
}
