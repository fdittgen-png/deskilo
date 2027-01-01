// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4866 — a page closed to the person (a function switched off, a right not
// held) lands on their own start page, and they are told why there. The
// router's redirects hold the reason ([ClosedPageNotices.hold]); the host
// below says it once the page they landed on is drawn, for as long as they are
// on that page. Nothing else reads it: the landing page's title and highlighted
// entry follow the route on screen (route_ownership.dart).
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/l10n/context_l10n.dart';
import '../core/navigation/routes.dart';
import '../core/trace/refusal_action.dart';
import '../core/ui/app_snack.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/presentation/feature_off_refusal_words.dart';
import '../features/workspace/presentation/screens/features_screen.dart';
import '../features/workspace/presentation/widgets/switched_off_notice.dart';
import '../features/workspace/providers/workspace_providers.dart';
import '../features/workspace/providers/workspace_roles_providers.dart';
import '../features/workspace/providers/workspace_schema_providers.dart';
import '../l10n/app_localizations.dart';
import 'route_access.dart' show RouteRefusal, mayOpen;

/// Why a page was closed, and the function that is switched off when that is
/// the reason.
typedef ClosedPage = ({RouteRefusal reason, WorkspaceFeature? feature});

/// What the person is told about [closed]: the function by its name and the
/// [business] by its own (null while it is not read), and, with [askOwner],
/// who can switch it on.
@visibleForTesting
String closedPageText(
  AppLocalizations l10n,
  ClosedPage closed, {
  required String? business,
  required bool askOwner,
}) {
  final feature = closed.feature;
  if (closed.reason == RouteRefusal.cashInMenu) return l10n.closedPageInMenu(l10n.hubCashTitle);
  if (closed.reason == RouteRefusal.notForVisitors) return l10n.lookRefusedOnly;
  if (closed.reason == RouteRefusal.notOpen || feature == null) {
    return l10n.closedPageNotOpen;
  }
  return functionOffText(l10n, feature, business: business, askOwner: askOwner);
}

/// The reason a redirect refused the last page asked for, until it is said.
class ClosedPageNotices extends ChangeNotifier {
  ClosedPage? _held;

  /// A redirect refused a page for [reason]; [feature] is the function that is
  /// switched off.
  void hold(RouteRefusal reason, {WorkspaceFeature? feature}) {
    _held = (reason: reason, feature: feature);
    notifyListeners();
  }

  /// The reason held, once.
  ClosedPage? take() {
    final held = _held;
    _held = null;
    return held;
  }
}

/// The app's one holder of the closed-page reason.
final closedPageNoticesProvider = Provider<ClosedPageNotices>((ref) {
  final notices = ClosedPageNotices();
  ref.onDispose(notices.dispose);
  return notices;
});

/// Says why a page was closed, on the page the person landed on.
class ClosedPageNoticeHost extends ConsumerStatefulWidget {
  const ClosedPageNoticeHost({
    required this.router,
    required this.child,
    super.key,
  });

  final GoRouter router;
  final Widget child;

  @override
  ConsumerState<ClosedPageNoticeHost> createState() =>
      _ClosedPageNoticeHostState();
}

class _ClosedPageNoticeHostState extends ConsumerState<ClosedPageNoticeHost> {
  late final ClosedPageNotices _notices = ref.read(closedPageNoticesProvider);

  @override
  void initState() {
    super.initState();
    _notices.addListener(_held);
    FeatureOffRefusal.readWith(_factsOf);
  }

  @override
  void dispose() {
    _notices.removeListener(_held);
    FeatureOffRefusal.stopReadingWith(_factsOf);
    super.dispose();
  }

  // Held while the router redirects: said after the frame that draws the
  // landing page, from the navigator, whose messenger every page shares.
  void _held() {
    SchedulerBinding.instance.addPostFrameCallback((_) => _say());
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  /// Says the reason held, with the way to switch the function on for whoever
  /// may.
  void _say() {
    final at = widget.router.routerDelegate.navigatorKey.currentContext;
    if (!mounted || at == null || !at.mounted) return;
    final held = _notices.take();
    if (held == null) return;
    final l10n = at.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    final facts = switch (held.feature) {
      final off? => _factsOf(off),
      null => null,
    };
    final feature = facts?.toSwitchOn;
    final business = workspace?.name.trim() ?? '';
    AppSnack.info(
      at,
      closedPageText(
        l10n,
        (reason: held.reason, feature: feature),
        business: business.isEmpty ? null : business,
        askOwner: facts?.askOwner ?? false,
      ),
      replace: true,
      ofPage: true,
      wayOut: feature == null || !facts!.may
          ? null
          : RefusalAction.open(
              l10n.closedPageSwitchOn,
              FeaturesScreen.locationOf(feature),
            ),
    );
  }

  /// Who may switch [off] on, and which function that is: one stored on
  /// beneath another that is off reads "On" in Features, and the one to switch
  /// on is the one it needs.
  FeatureOffFacts _factsOf(WorkspaceFeature off) {
    final workspace = ref.read(currentWorkspaceProvider).value;
    final may = mayOpen(Routes.features, ref.read(myPermissionsProvider));
    return (
      toSwitchOn: workspace == null ? off : switchKeepingOff(
              resolveEnabledFeatures(workspace.featureFlags),
              off,
              withoutNeeds: needsLeftOut(workspace.featureFlags, ref.read(currentWorkspaceSchemaProvider)),
            ),
      may: may,
      askOwner: !may && _rightsRead,
    );
  }

  /// Whether the person's rights are known: until then nobody holds any, and
  /// an owner would be told to ask the owner.
  bool get _rightsRead => rightsRead(
    memberRead: ref.read(myMemberProvider).value != null,
    rolesLoading: ref.read(workspaceRoleAssignmentsProvider).isLoading,
  );

  @override
  Widget build(BuildContext context) => widget.child;
}
