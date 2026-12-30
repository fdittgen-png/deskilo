// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:deskilo_push/deskilo_push.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show FutureProvider;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../../l10n/app_localizations.dart';
import '../backend/connected_installation_providers.dart';
import '../backend/connected_installations.dart' show ConnectedInstallation;
import '../backend/context_client_providers.dart';
import '../l10n/context_l10n.dart';
import '../notifications/notification_providers.dart';
import '../notifications/notification_taps.dart';
import '../trace/trace_logger.dart';
import 'push_address_store.dart';
import 'push_endpoint_repository.dart';
import 'push_opt_out.dart';
import 'push_registration.dart';
import 'push_service.dart';

part 'push_providers.g.dart';

@Riverpod(keepAlive: true)
// Whatever transport this BUILD ships (#716): FCM from
// packages/deskilo_push on the stores, none from deskilo_push_foss on
// F-Droid. The committed firebase_options stub keeps FCM off until the
// owner runs `flutterfire configure`; either way an unavailable
// transport answers false from initialize and the app stays local-only.
PushConnector pushConnector(Ref ref) => createPushConnector(
      onWarn: (message, error, stackTrace) => TraceLogger.instance
          .warn('push', message, error: error, stackTrace: stackTrace),
    );

/// The registry of this device's address on the server the app is signed in to.
@Riverpod(keepAlive: true)
PushEndpointRepository pushEndpointRepository(Ref ref) =>
    SupabasePushEndpointRepository(ref.watch(personalClientProvider));

/// Whether the server the app is signed in to gets this device: the open business there has push on. While a business on
/// another server is open the last answer stands, so opening one changes nothing; before there is any, one business of the
/// person there with push on is enough.
@Riverpod(keepAlive: true)
class HomePushAllowed extends _$HomePushAllowed {
  /// The last answer of a business on the own server, and whose it was.
  (String?, bool)? _last;

  @override
  Future<bool> build() async {
    final account = ref.watch(currentAccountIdProvider);
    if (ref.watch(openBusinessSourceProvider).isNotEmpty) {
      if (_last case (final whose, final allowed) when whose == account) return allowed;
      return (await ref.watch(myWorkspacesProvider.future)).any(pushOnIn);
    }
    // Per-workspace feature gate (#146). selectAsync keeps the run-once
    // semantics: the pipeline only starts again when the flag itself flips
    // (applying it on the next connect), not on every workspace refetch.
    // An already-started pipeline keeps running until the app restarts.
    final allowed = await ref.watch(
      enabledFeaturesProvider.selectAsync((features) => features.contains(WorkspaceFeature.pushNotifications)),
    );
    if (ref.mounted) _last = (account, allowed);
    return allowed;
  }
}

/// The connected servers, followed for as long as the app runs: the device is registered while nobody looks at their list.
final _connectedServersProvider = FutureProvider<List<ConnectedInstallation>>(
  (ref) => ref.watch(connectedSourcesProvider.future),
  retry: (_, _) => null,
  name: '_connectedServersProvider',
);

/// Whether this device needs the push transport at all: for the own server, or because another one is connected, whose
/// businesses are asked one by one when the device registers there.
@Riverpod(keepAlive: true)
Future<bool> pushWanted(Ref ref) async {
  final home = ref.watch(homePushAllowedProvider.future);
  final elsewhere = ref.watch(_connectedServersProvider.selectAsync((servers) => servers.isNotEmpty))..ignore();
  if (await home) return true;
  try {
    return await elsewhere;
  } on Object catch (e, st) {
    TraceLogger.instance.warn('push', 'the connected servers were not read', error: e.runtimeType, stackTrace: st);
    return false;
  }
}

/// This device at every server of the person. Each server is asked through its own session and only ever hears of its own
/// members.
@Riverpod(keepAlive: true)
PushRegistration pushRegistration(Ref ref) => PushRegistration(() async {
  final home = PushServer(
    source: '',
    account: ref.read(currentAccountIdProvider) ?? '',
    register: (endpoint) async {
      if (!await ref.read(homePushAllowedProvider.future) || !ref.mounted) return false;
      final members = await ref.read(myMembershipsProvider.future);
      if (members.isEmpty || !ref.mounted) return false;
      await ref.read(pushEndpointRepositoryProvider).saveEndpoint(memberIds: [for (final m in members) m.id], endpoint: endpoint);
      return true;
    },
    remove: (endpoint) => ref.read(pushEndpointRepositoryProvider).removeEndpoint(endpoint),
  );
  final pool = ref.read(connectedInstallationsProvider);
  final membersThere = ref.read(pushMembersReaderProvider);
  try {
    return [
      home,
      for (final server in await pool.list())
        PushServer(
          source: server.endpoint.url,
          account: server.account,
          register: (endpoint) => pool.use(server.endpoint.url, (client) async {
            final members = await membersThere(client);
            await SupabasePushEndpointRepository(client).saveEndpoint(memberIds: members, endpoint: endpoint);
            return members.isNotEmpty;
          }),
          remove: (endpoint) =>
              pool.use(server.endpoint.url, (client) => SupabasePushEndpointRepository(client).removeEndpoint(endpoint)),
        ),
    ];
  } on Object catch (e, st) {
    // the own server never waits for a list of the others that cannot be read
    TraceLogger.instance.warn('push', 'the connected servers were not read', error: e.runtimeType, stackTrace: st);
    return [home, PushServer.unread(e, st)];
  }
}, renewAddress: () => ref.read(pushConnectorProvider).renewAddress(), store: ref.watch(pushAddressStoreProvider));

/// Starts the push pipeline once per app run (#72/#428). Watched from
/// the shell; a missing distributor or platform just means local-only.
@Riverpod(keepAlive: true)
Future<PushService?> pushBootstrap(Ref ref) async {
  // #1218 — every dependency registered BEFORE the first await: a
  // bare `ref.watch` on the far side of an async gap throws if the
  // provider was disposed while the future was in flight.
  final connector = ref.watch(pushConnectorProvider);
  final registration = ref.watch(pushRegistrationProvider);
  final notifications = ref.watch(notificationServiceProvider);
  final taps = ref.watch(notificationTapsProvider);
  // #1914 — turned off on this device: nothing registers, whatever the
  // workspace allows.
  final optedOut = ref.watch(pushOptedOutProvider.future);
  // A server that is connected later, a business that switches push on and
  // the next person who signs in are registered without a new start.
  ref
    ..listen(_connectedServersProvider, (_, servers) {
      if (servers.hasValue && !servers.isLoading) unawaited(registration.serversChanged());
    })
    ..listen(homePushAllowedProvider, (_, allowed) {
      if (allowed.value == true && !allowed.isLoading) unawaited(registration.serversChanged());
    })
    ..listen(currentAccountIdProvider, (before, account) {
      if (account != null && account != before) unawaited(registration.signedIn());
    });
  final wanted = await ref.watch(pushWantedProvider.selectAsync((wanted) => wanted));
  if (!wanted || await optedOut) {
    // nothing registers here, but an address somebody left behind is still given up
    unawaited(registration.serversChanged());
    return null;
  }

  AppLocalizations l10n = englishL10n;
  try {
    l10n = await loadAppLocalizations(PlatformDispatcher.instance.locale);
  } on Object catch (e, st) {
    debugPrint('push l10n lookup failed, using fallback: $e\n$st');
    // Benign: the hard-coded English fallback strings below take over.
    TraceLogger.instance.warn('push', 'l10n lookup failed, using fallback',
        error: e, stackTrace: st);
  }
  final service = PushService(
    connector: connector,
    registration: registration,
    notifications: notifications,
    texts: _pushTexts(l10n),
    taps: taps,
  );
  await service.start();
  // Exposed so Settings can show the pipeline state (#424) — a silent
  // no-distributor setup was undiagnosable in the field.
  return service;
}

/// #2559 C2 — the visible text of every push: the app's name and a generic
/// line per kind (the same lines send-push uses), never a name, an amount
/// or a message's words. An unknown kind reads as a generic update.
PushTexts _pushTexts(AppLocalizations l10n) => PushTexts(
      title: l10n.pushPendingTitle,
      bodyOf: (kind) => switch (kind) {
        'pending_request' => l10n.pushPendingBody,
        'reservation_cancelled' => l10n.pushCancelledBody,
        'reservation_changed' => l10n.pushChangedBody,
        'member_note' => l10n.pushMessageBody,
        'member_mention' => l10n.pushMentionBody,
        'invoice_reminder' => l10n.pushReminderBody,
        'invoice_issued' => l10n.pushInvoiceIssuedBody,
        _ => l10n.pushUpdateBody,
      },
    );
