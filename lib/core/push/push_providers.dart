// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_push/deskilo_push.dart';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../../l10n/app_localizations.dart';
import '../l10n/context_l10n.dart';
import '../notifications/notification_providers.dart';
import '../notifications/notification_taps.dart';
import '../trace/trace_logger.dart';
import 'push_endpoint_repository.dart';
import 'push_opt_out.dart';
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

/// #2564 O5 -- a push endpoint is registered for a member, and a member lives
/// on the selected workspace's installation: that host's client, not the
/// root session's.
@Riverpod(keepAlive: true)
PushEndpointRepository pushEndpointRepository(Ref ref) =>
    SupabasePushEndpointRepository(ref.watch(selectedWorkspaceClientProvider));

/// Starts the push pipeline once per app run (#72/#428). Watched from
/// the shell; a missing distributor or platform just means local-only.
@Riverpod(keepAlive: true)
Future<PushService?> pushBootstrap(Ref ref) async {
  // #1218 — every dependency registered BEFORE the first await: a
  // bare `ref.watch` on the far side of an async gap throws if the
  // provider was disposed while the future was in flight.
  final connector = ref.watch(pushConnectorProvider);
  final endpoints = ref.watch(pushEndpointRepositoryProvider);
  final notifications = ref.watch(notificationServiceProvider);
  final taps = ref.watch(notificationTapsProvider);
  // #1914 — turned off on this device: nothing registers, whatever the
  // workspace allows.
  final optedOut = ref.watch(pushOptedOutProvider.future);
  // Per-workspace feature gate (#146). selectAsync keeps the run-once
  // semantics: the provider only re-executes when the flag itself flips
  // (applying it on the next connect), not on every workspace refetch.
  // An already-started pipeline keeps running until the app restarts.
  final pushEnabled = await ref.watch(
    enabledFeaturesProvider.selectAsync(
      (features) => features.contains(WorkspaceFeature.pushNotifications),
    ),
  );
  if (!pushEnabled || await optedOut) return null;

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
    repository: endpoints,
    notifications: notifications,
    myMemberIds: () async {
      final memberships = await ref.read(myMembershipsProvider.future);
      return [for (final m in memberships) m.id];
    },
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
