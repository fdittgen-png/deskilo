// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The app as a visitor to the made-up businesses sees it: the same app, in a container of its own as the Demo has one
// (presentation/demo_workspace.dart says why it is no nested scope). Its server is the real one, reached without an account
// (look_client.dart); what the app would write on this device stays in memory, and what would leave by itself does not.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_seams.dart';
import '../../app/looking_around/look_seams.dart';
import '../../app/opening_route.dart';
import '../../app/route_ownership.dart' show currentPatternOf;
import '../../app/router.dart';
import '../../app/trace_reporting_wiring.dart';
import '../backend/connected_installation_providers.dart';
import '../backend/context_client_providers.dart';
import '../backend/context_clients.dart';
import '../badge/app_badge.dart';
import '../cache/read_retry.dart';
import '../i18n/workspace_currency.dart';
import '../l10n/lexicon.dart';
import '../looking_around/data/look_client.dart';
import '../looking_around/data/look_visit.dart';
import '../looking_around/look_environment.dart';
import '../looking_around/look_providers.dart';
import '../navigation/routes.dart';
import '../notifications/deferred_notification_service.dart';
import '../notifications/notification_providers.dart';
import '../notifications/notification_taps.dart';
import '../push/push_providers.dart';
import '../realtime/realtime_providers.dart';
import '../realtime/realtime_sync.dart' show SilentRealtimeSync;
import '../time/work_hours.dart';
import '../time/workspace_time.dart';
import '../trace/trace_place.dart';
import '../trace/trace_provider_observer.dart';
import 'data/device_prefs.dart' show DemoDevicePrefs;
import 'data/look_server.dart';
import 'data/offline_identity_connector.dart';
import 'data/personal_preferences_repository.dart';
import 'demo_device_overrides.dart';
import 'demo_outward_edges.dart';
import 'demo_reload_marker_provider.dart';

class LookWorkspace extends ConsumerStatefulWidget {
  const LookWorkspace({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<LookWorkspace> createState() => _LookWorkspaceState();
}

class _LookWorkspaceState extends ConsumerState<LookWorkspace> {
  ProviderContainer? _container;
  LookVisit? _of;

  /// The language, the theme and the like stay as the visitor set them while they go from one business to the next.
  final _device = DemoDevicePrefs();
  final _preferences = FakePersonalPreferencesRepository();

  /// What the app is told about the business that is open, as it was before the visit: Me and a record's own page read it, and there no
  /// page of a business puts it right again.
  late final ({String? zone, WorkHours hours, String currency, LexiconWords words}) _own;

  @override
  void initState() {
    super.initState();
    _own = (
      zone: WorkspaceTime.installedName,
      hours: WorkHours.current,
      currency: WorkspaceCurrency.code,
      words: Lexicon.installed,
    );
  }

  @override
  void dispose() {
    _container?.dispose();
    super.dispose();
  }

  ProviderContainer _containerFor(LookVisit visit) {
    final before = _of, existing = _container;
    if (existing != null && before?.header == visit.header) return existing;
    final opens = _opensAt(before, visit, existing);
    existing?.dispose();
    _of = visit;
    if (before == null) {
      final shown = ownAppearance(ref);
      _device.locale.adopt(shown.language);
      _device.theme.adopt(shown.theme);
    }
    final edges = DemoOutwardEdges();
    return _container = ProviderContainer(
      observers: const [TraceProviderObserver()],
      retry: readRetry,
      overrides: [
        ...ref.read(appSeamsProvider),
        lookingAroundProvider.overrideWithValue(true),
        contextClientsProvider.overrideWith((inner) => _clientsFor(inner, visit)),
        handedOverRouteProvider.overrideWithValue(opens),
        notificationServiceProvider.overrideWithValue(DeferredNotificationService()),
        notificationTapsProvider.overrideWithValue(NotificationTaps()),
        appBadgeProvider.overrideWithValue(const _NoBadge()),
        pushConnectorProvider.overrideWithValue(edges.push),
        pushEndpointRepositoryProvider.overrideWithValue(edges.pushEndpoints),
        // The app around the visit has asked this server already.
        ...edges.compatibilityOverrides,
        ...realtimeSyncOverrides(const SilentRealtimeSync()),
        ...deviceInMemory(_device),
        ...lookSeams(visit.business.id, _preferences),
        connectedInstallationsProvider.overrideWith((inner) => LookServer(inner.watch(personalClientProvider))),
        connectedSourcesProvider.overrideWith((_) async => []),
        identityConnectorProvider.overrideWithValue(const OfflineIdentityConnector()),
        traceReportingProvider.overrideWith((_) {}),
        demoReloadMarkerProvider.overrideWithValue(null),
      ],
    );
  }

  ContextClients _clientsFor(Ref inner, LookVisit visit) {
    final server = ref.read(lookServerProvider);
    if (server == null) throw StateError('no server to look at');
    final client = lookSupabaseClient(
      origin: server.server,
      publicKey: server.publicKey,
      visit: visit,
      transport: ref.read(lookTransportProvider)(),
      onEnd: (why) => scheduleMicrotask(() {
        if (mounted) ref.read(lookVisitProvider.notifier).ended(visit.id, why);
      }),
    );
    inner.onDispose(() => unawaited(client.dispose()));
    return ContextClients(client);
  }

  /// Where the app opens: after a reload at the address the browser has; with other eyes on the same page, which the router leaves
  /// where it is not theirs; in another business at its start, as a record's address names nothing there.
  Uri? _opensAt(LookVisit? before, LookVisit visit, ProviderContainer? app) {
    if (before == null) {
      final asked = ref.read(openingRouteProvider);
      return visit.fromReload && asked.path != Routes.look ? null : Uri.parse(kHomeAddress);
    }
    if (before.business.id != visit.business.id || app == null) return Uri.parse(kHomeAddress);
    final router = app.read(routerProvider);
    // a visit that ended while the app was still opening has no page yet
    return router.routerDelegate.currentConfiguration.isEmpty ? Uri.parse(kHomeAddress) : router.state.uri;
  }

  /// Back to where the visit was begun, in the app the visitor came from.
  Future<void> _leave(LookFrom from) async {
    final to = switch (from) {
      LookFrom.page => Routes.look,
      LookFrom.places => Routes.meSpaces,
    };
    final router = ref.read(routerProvider);
    // After a reload the person's own app was never on the screen. Told before it is, it opens there, instead of opening a page of their
    // own first.
    final unseen = router.routerDelegate.currentConfiguration.isEmpty;
    if (unseen) router.go(to);
    ref.read(lookVisitProvider.notifier).leave();
    WorkspaceTime.install(_own.zone);
    WorkHours.install(_own.hours);
    WorkspaceCurrency.install(_own.currency);
    Lexicon.putBack(_own.words);
    TracePlace.pattern = () => currentPatternOf(router);
    if (unseen) return;
    // the router takes an address only once its tree is mounted again
    await WidgetsBinding.instance.endOfFrame;
    router.go(to);
  }

  @override
  Widget build(BuildContext context) {
    final visit = ref.watch(lookVisitProvider);
    if (visit == null) return const SizedBox.shrink(); // the frame in which the visit is left
    final visits = ref.read(lookVisitProvider.notifier);
    return UncontrolledProviderScope(
      container: _containerFor(visit),
      child: LookEnvironment(
        visit: visit,
        onLook: visits.look,
        onAgain: visits.again,
        onLeave: () => unawaited(_leave(visit.from)),
        child: widget.child,
      ),
    );
  }
}

/// The sign on the app's icon tells the person's own waiting work, never that of a made-up business.
class _NoBadge implements AppBadge {
  const _NoBadge();

  @override
  Future<void> update(int count) async {}
}
