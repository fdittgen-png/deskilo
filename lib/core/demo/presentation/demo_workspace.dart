// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1375 / #1376 — the widget that IS the Demo environment.
//
// It mounts the Demo scope as its OWN root `ProviderContainer`, not as a
// nested `ProviderScope`. That is not a style choice: an override in a
// nested scope reaches a provider read directly below it and does NOT
// reach a provider that depends on the overridden one, because the
// dependent is hosted by the root container, where nothing was
// overridden. `myWorkspacesProvider` proved it — inside a nested scope it
// answered from the live container and returned nothing. A separate root
// container has no such seam: everything read below is hosted in it, so
// every provider in the tree resolves to the fixture.
//
// The container is rebuilt whenever [DemoSession.scopeKey] changes — a
// reset (#1375) or a persona switch (#1376) — which is what disposes
// every screen that read the old fixture or the old identity. The session
// controller stays in the OUTER container: one inside would be disposed
// by the very reset it was asked to perform.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/demo_visit.dart';
import '../../../app/router.dart';
import '../../../app/till_wiring.dart'
    show counterCustomerRequiredFromApp, counterMealVouchersFromApp, deviceScopeFromApp, tillCustomersFromApp;
import '../../../features/workspace/providers/active_workspace_providers.dart';
import '../../locale/locale_controller.dart';
import '../demo_entry.dart';
import '../demo_fixture.dart';
import '../demo_link.dart';
import '../demo_persona.dart';
import '../demo_recovery.dart';
import '../demo_reload_marker_provider.dart';
import '../demo_scope.dart';
import '../demo_session.dart';
import '../demo_space_ids.dart';
import '../demo_viewpoints.dart';
import 'demo_environment.dart';

// Tests and the Demo's own files have always found these here.
export 'demo_environment.dart';

/// Wraps [child] in the Demo environment.
class DemoWorkspace extends ConsumerStatefulWidget {
  const DemoWorkspace({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<DemoWorkspace> createState() => _DemoWorkspaceState();
}

class _DemoWorkspaceState extends ConsumerState<DemoWorkspace> {
  ProviderContainer? _container;
  String? _key;

  /// How the visit started: the link it came with and whom it looked through. A reset starts there again.
  late final DemoLink? _startLink;
  late final DemoPersona _startPersona;

  @override
  void initState() {
    super.initState();
    _startLink = ref.read(pendingDemoLinkProvider);
    _startPersona = ref.read(demoSessionControllerProvider).persona;
  }

  @override
  void dispose() {
    _container?.dispose();
    super.dispose();
  }

  ProviderContainer _containerFor(DemoSession session) {
    final existing = _container;
    if (_key == session.scopeKey && existing != null) return existing;
    existing?.dispose();
    _key = session.scopeKey;
    // #3601 — the Demo opens in the language the app is shown in: a visitor
    // who chose French is not handed a German Demo. A choice made inside the
    // Demo is kept (the store is only filled while it is empty).
    session.fixture.prefs.locale
        .adopt(ref.read(localeControllerProvider).value?.languageCode);
    if (ref.read(pendingDemoLinkProvider) case final link?) _arrange(link, session.fixture);
    final container = _container = ProviderContainer(overrides: [
      ...demoOverrides(session.fixture),
      // #4583 — the till names a sale's customer among the Demo's members, under the Demo's settings, as the app does.
      tillCustomersFromApp, counterCustomerRequiredFromApp, counterMealVouchersFromApp,
      // Settings › Devices acts for the Demo's open business, its owner offered the board commands, as the app does.
      deviceScopeFromApp,
      // Only the outer router handles a tab reload; the Demo router must not
      // reinterpret its own entry marker as a cold-start request.
      demoReloadMarkerProvider.overrideWithValue(null),
    ]);
    // #2872 — a link the visitor arrived with applies after this frame:
    // no provider changes while the tree builds.
    if (ref.read(pendingDemoLinkProvider) != null) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _applyLink(container, session.fixture));
    }
    return container;
  }

  /// What stands before the app starts: the records of an example, and the business the [link] names as the person's
  /// default. The app starts in that business, as it does for a person who chose it, and never in another one first.
  void _arrange(DemoLink link, DemoFixture fixture) {
    if (link is RecoveryLink) link.arrange(fixture);
    if (link.workspaceId case final id?) {
      // #3631 — the studio is dormant until its link opens it
      if (id == demoStudioSpaceId) fixture.revealStudio();
      if (id == demoPilatesSpaceId) fixture.revealPilates();
      fixture.workspaces.serverDefaultWorkspaceId = id;
    }
  }

  /// #2872 — the screen the visitor's link named, once the app is in its business.
  Future<void> _applyLink(ProviderContainer container, DemoFixture fixture) async {
    bool current() => mounted && identical(container, _container);
    if (!current()) return;
    final link = ref.read(pendingDemoLinkProvider.notifier).take();
    if (link == null) return;
    if (link.workspaceId != null) await container.read(activeWorkspaceIdProvider.future);
    if (!current()) return;
    if (link is RecoveryLink) {
      container.read(routerProvider).go(link.destination(fixture));
    } else if (link.to case final to?) {
      container.read(routerProvider).go(to);
    }
  }

  /// Puts the Demo back as the visit found it: the records, those of an example among them, and the business, the person and
  /// the screen it started with.
  void _reset() {
    if (_startLink case final link?) ref.read(pendingDemoLinkProvider.notifier).hold(link);
    ref.read(demoSessionControllerProvider.notifier).reset(_startPersona);
  }

  /// Leaves the demonstration space, and forgets the session with it: the
  /// next visitor starts from the canonical dataset, as after a restart.
  ///
  /// #3235 — a signed-in person is taken back to where they started, if
  /// the account, installation and workspace are still the ones that
  /// started the visit; everyone else lands where the router's guards send
  /// them. The live tree below is remounted by the entry flag.
  void _leave() {
    final visit = ref.read(demoVisitProvider.notifier);
    ref.read(demoReloadMarkerProvider)?.clear();
    ref.read(demoEntryProvider.notifier).leave();
    ref.invalidate(demoSessionControllerProvider);
    unawaited(visit.finish());
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(demoSessionControllerProvider);
    final controller = ref.read(demoSessionControllerProvider.notifier);
    return UncontrolledProviderScope(
      container: _containerFor(session),
      child: DemoEnvironment(
        persona: session.persona,
        viewpointOf: session.fixture.viewpointOf,
        onReset: _reset,
        onViewAs: controller.viewAs,
        onLeave: _leave,
        returnsToWorkspace: ref.watch(demoVisitProvider) != null,
        child: widget.child,
      ),
    );
  }
}
