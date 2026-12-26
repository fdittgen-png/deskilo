// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One step of the setup guide on its own page (`/setup/step/<id>`): the
// step's form beside "what your members will see". A step without a page
// of its own says so and opens the screen the catalogue names for it.
// Nothing here decides readiness: the server computes it from what the
// step applied, and the guide reads it again on the way back.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/backend/context_client_providers.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/session/session_source.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/wizard_navigation.dart';
import '../../../../l10n/dictionary_labels.dart';
import '../../application/setup_draft_autosave.dart';
import '../../application/setup_step_timing_recorder.dart';
import '../../domain/setup_step_id.dart';
import '../../domain/setup_steps.dart';
import '../../domain/site.dart';
import '../../domain/workspace.dart';
import '../../domain/workspace_feature.dart';
import '../../providers/business_kind_providers.dart';
import '../../providers/workspace_providers.dart';
import '../setup_step_words.dart';
import '../widgets/setup_basics_step.dart';
import '../widgets/setup_client_records_step.dart';
import '../widgets/setup_employees_step.dart';
import '../widgets/setup_grow_pages.dart';
import '../widgets/setup_hours_step.dart';
import '../widgets/setup_invite_step.dart';
import '../widgets/setup_limits_step.dart';
import '../widgets/setup_look_step.dart';
import '../widgets/setup_member_rights_step.dart';
import '../widgets/setup_new_members_step.dart';
import '../widgets/setup_notifications_step.dart';
import '../widgets/setup_return_bar.dart' show openStepScreen;
import '../widgets/setup_run_pages.dart';
import '../widgets/switched_off_notice.dart';

/// The page of one step, with one title: the step's own.
class SetupStepScreen extends ConsumerWidget {
  const SetupStepScreen({
    super.key,
    required this.stepId,
    this.placesStep,
    this.runPages,
    this.growPages,
    this.moneyRecorded,
    this.navigation,
  });

  /// The catalogue id of the step (`setup_steps.dart`).
  final String stepId;

  /// Builds the places page. The plan feature owns it and sits above this
  /// one in the feature graph (`test/lint/feature_layers.yaml`), so the
  /// router hands the builder in; without it the step opens the editor.
  final SetupPlacesBuilder? placesStep;

  /// The Run steps' pages, handed in by the router for the same reason;
  /// without them those steps open their own screens.
  final SetupRunPages? runPages;

  /// The Grow steps' pages, handed in by the router for the same reason.
  final SetupGrowPages? growPages;

  /// Whether the space has issued a document or recorded money, which
  /// fixes its country and currency: the money feature reads it, so the
  /// router hands the read in; without it the basics page treats them as
  /// open and the server still refuses.
  final SetupMoneyRecorded? moneyRecorded;

  /// #3629 — the router's way out of a step (`onExit`): every way of
  /// leaving — the steps beside it, Next, the keys, the browser's history —
  /// asks this one decision before a step whose answers are a draft.
  final WizardNavigationController? navigation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    // #3629 — the step's form, its draft and its timing belong to one
    // account, source, workspace and step: another of these is another
    // page, never this one's state carried over.
    final scope = [
      ref.watch(sessionStateProvider).value,
      ref.watch(selectedWorkspaceHostProvider)?.source,
      workspace?.id,
      stepId,
    ].join('|');
    return WizardNavigation(
      key: ValueKey('setup-step-navigation|$scope'),
      controller: navigation,
      busy: false,
      hasDraft: false,
      draftNow: () => workspace != null && _unapplied(ref, workspace.id),
      discardMessage: l10n.setupStepLeaveMessage,
      leaveTitle: l10n.setupStepLeaveTitle,
      leaveLabel: l10n.setupStepLeave,
      builder: (_) => Scaffold(
        appBar: pageBar(context, title: l10n.setupStepTitle(stepId)),
        body: workspace == null
            ? const LoadingView()
            : Column(
                children: [
                  _WaitsFor(workspaceId: workspace.id, stepId: stepId),
                  Expanded(
                    child: _Session(
                      key: ValueKey('setup-step-session|$scope'),
                      workspaceId: workspace.id,
                      stepId: stepId,
                      child: _page(ref, workspace),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  /// Whether the step's draft holds answers not applied yet; a step
  /// without a draft frame has none.
  bool _unapplied(WidgetRef ref, String workspaceId) {
    final draft = setupDraftAutosaveProvider(workspaceId, stepId);
    return ref.exists(draft) && ref.read(draft.notifier).holdsUnapplied();
  }

  bool _moneyRecorded(WidgetRef ref, String workspaceId) =>
      moneyRecorded?.call(ref, workspaceId) ?? false;

  /// The functions whose step has nothing to do while they are off: the server takes nothing of what it writes. The
  /// other steps still store what they ask for, ready for the day their function is switched on.
  static const _refusedWhileOff = {
    WorkspaceFeature.services, WorkspaceFeature.onlinePayments, WorkspaceFeature.vatManagement,
    WorkspaceFeature.numberSequences, WorkspaceFeature.invoicePdfTemplate, WorkspaceFeature.dunning,
  };

  /// The function this step sets up, while it is switched off and nothing the step writes would be taken.
  WorkspaceFeature? _switchedOff(WidgetRef ref) {
    final feature = setupSteps.where((s) => s.id == stepId).firstOrNull?.feature;
    return !_refusedWhileOff.contains(feature) || ref.watch(enabledFeaturesSyncProvider).contains(feature)
        ? null
        : feature;
  }

  /// The step's own page, or that its function is switched off.
  Widget _page(WidgetRef ref, Workspace workspace) => switch (_switchedOff(ref)) {
    final off? => ListView(
      key: const ValueKey('setup-step-switched-off'),
      padding: AppSpacing.lgAll,
      children: [SwitchedOffNotice(feature: off)],
    ),
    null => _open(ref, workspace),
  };

  /// The page of a step whose function is on.
  Widget _open(WidgetRef ref, Workspace workspace) =>
      switch (SetupStepId.fromWire(stepId)) {
        SetupStepId.basics => SetupBasicsStep(
          workspace: workspace,
          moneyLocaleLocked: _moneyRecorded(ref, workspace.id),
        ),
        SetupStepId.hours => const SetupHoursStep(),
        SetupStepId.places => switch (placesStep) {
          final page? => _PlacesHost(page: page),
          null => _Elsewhere(stepId: stepId),
        },
        SetupStepId.memberRights => SetupMemberRightsStep(workspace: workspace),
        SetupStepId.invite => SetupInviteStep(workspace: workspace),
        SetupStepId.newMembers => SetupNewMembersStep(workspace: workspace),
        SetupStepId.notifications => SetupNotificationsStep(
          workspace: workspace,
        ),
        SetupStepId.limits => SetupLimitsStep(workspace: workspace),
        SetupStepId.look => SetupLookStep(workspace: workspace),
        SetupStepId.clientRecords => SetupClientRecordsStep(workspace: workspace),
        SetupStepId.employees => const SetupEmployeesStep(),
        _ =>
          runPages?.pageFor(stepId, workspace) ??
              growPages?.pageFor(stepId, workspace) ??
              _Elsewhere(stepId: stepId),
      };
}

/// Watches whether the space [workspaceId] has recorded money.
typedef SetupMoneyRecorded = bool Function(WidgetRef ref, String workspaceId);

/// What the step waits for, over its form; nothing when it waits for nothing.
class _WaitsFor extends ConsumerWidget {
  const _WaitsFor({required this.workspaceId, required this.stepId});
  final String workspaceId;
  final String stepId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(visibleSetupStatusProvider(workspaceId)).value;
    final step = status?.steps.where((s) => s.step == stepId).firstOrNull;
    final waits = step == null ? null : setupStepWaitsLine(context.l10n, step);
    if (waits == null) return const SizedBox.shrink();
    return Padding(
      key: const ValueKey('setup-step-waits'),
      padding: AppSpacing.mdAll,
      child: Align(alignment: AlignmentDirectional.centerStart, child: Text(waits)),
    );
  }
}

/// The page's opening and leaving, told to the recorder (9999): the
/// guide's observed times are these sessions, settled by the status the
/// guide reads on the way back.
class _Session extends ConsumerStatefulWidget {
  const _Session({
    super.key,
    required this.workspaceId,
    required this.stepId,
    required this.child,
  });

  final String workspaceId;
  final String stepId;
  final Widget child;

  @override
  ConsumerState<_Session> createState() => _SessionState();
}

class _SessionState extends ConsumerState<_Session> {
  late final SetupStepTimingRecorder _recorder = ref.read(
    setupStepTimingRecorderProvider.notifier,
  );

  @override
  void initState() {
    super.initState();
    _recorder.opened(widget.workspaceId, widget.stepId);
  }

  @override
  void dispose() {
    _recorder.closed(widget.workspaceId, widget.stepId);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The places page from what this feature knows: the sites when there are
/// several (default first) and whether the library is on.
typedef SetupPlacesBuilder = Widget Function({
  required Map<String, String> sites,
  required bool libraryOn,
});

class _PlacesHost extends ConsumerWidget {
  const _PlacesHost({required this.page});
  final SetupPlacesBuilder page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final features = ref.watch(enabledFeaturesSyncProvider);
    final List<Site> sites = features.contains(WorkspaceFeature.multiSite)
        ? ref.watch(sitesProvider).value ?? const []
        : const [];
    return page(
      sites: {
        if (sites.length > 1)
          for (final s in sites) s.id: s.name,
      },
      libraryOn: features.contains(WorkspaceFeature.workspaceLibrary),
    );
  }
}

/// A step done on its own screen, or an id the catalogue does not know.
class _Elsewhere extends StatelessWidget {
  const _Elsewhere({required this.stepId});
  final String stepId;

  /// Opens [route] with the way back to the guide. The guide stays under it; a
  /// page of the step's own, which only led there, gives it its place.
  void _open(BuildContext context, String route) {
    final container = ProviderScope.containerOf(context, listen: false);
    final router = GoRouter.of(context);
    final onGuide = router.state.uri.path == Routes.setup;
    unawaited(openStepScreen(container, router, step: stepId, route: route, replace: !onGuide));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final route = setupSteps
        .where((s) => s.id == stepId)
        .map((s) => s.route)
        .firstOrNull;
    return ListView(
      padding: AppSpacing.lgAll,
      children: [
        InlineBanner(
          key: const ValueKey('setup-step-elsewhere'),
          icon: Icons.open_in_new,
          severity: InlineBannerSeverity.info,
          text: l10n.setupStepElsewhere,
          actionLabel: l10n.setupStepOpenScreen,
          onAction: () => route == null ? context.go(Routes.setup) : _open(context, route),
        ),
      ],
    );
  }
}
