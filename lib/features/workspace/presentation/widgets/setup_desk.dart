// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3629 (desk M10) — the setup guide at the desk. The guide's pages are
// addresses under `/setup` (`levels`, `step/<id>`, `launch`). On the desk
// such an address is an entry in the history that draws nothing
// (`besidePage`): the guide's page stays the one page on screen, its list
// beside it, and draws the page the address names; the guide's own address
// draws the page of the step to do now. So only the navigation
// around a step stays; the step itself is a new page per address, its form,
// draft and timing keyed by account, source, workspace and step
// (SetupStepScreen). The browser's Back and Forward walk the steps opened,
// Ctrl/⌘+Enter opens the next one in the list and Alt+← the one before;
// each way out of a step passes the router's one exit decision (`onExit`).
// Below the desk every address is a page of its own, as before.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/shortcuts/app_shortcuts.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/kit/page_title.dart';
import '../../../../core/ui/kit/route_tab_reach.dart';
import '../../../../core/ui/loading_view.dart';
import '../../domain/launch_review.dart';
import '../../domain/setup_guide_plan.dart';
import '../../domain/setup_status.dart';
import '../../providers/business_kind_providers.dart';
import '../../providers/workspace_providers.dart';
import '../screens/setup_guide_screen.dart';
import 'setup_guide_list.dart';
import 'setup_guide_rows.dart';

/// The guide's first and last pages for the keys, by their address under
/// `/setup`.
const _levelsPage = 'levels';
const _launchPage = 'launch';

/// The guide's pages in the order the keys walk them: what the business does,
/// every step it uses, the check before going live. Each is its address under
/// `/setup`.
@visibleForTesting
List<String> setupDeskSequence(SetupStatus status) => [
  _levelsPage,
  for (final g in LaunchReview.from(status).groups)
    for (final s in g.steps) 'step/${s.step}',
  _launchPage,
];

/// The width of the list beside the page.
// content-fit: a step's name and its button stay on one line
const double _listWidth = 320;

/// The guide's address; its pages are under it.
const String _setupPath = '/setup';

/// Whether the window holds the guide's steps beside its pages: the desk,
/// where the business's navigation stands beside the content.
bool _stepsBeside(BuildContext context) =>
    WindowClass.of(context).atLeast(WindowClass.expanded);

/// The page of an address under the guide: nothing drawn on the desk over the
/// guide (which draws it beside its steps), else [page] as a page of its own.
Page<void> setupPage(BuildContext context, GoRouterState state, Widget page) =>
    besidePage(context, state, beside: _stepsBeside(context), page: () => page);

/// The page an address under the guide names: `levels`, `launch` or
/// `step/<id>`; null for any other.
typedef SetupPageFor = Widget? Function(String address);

/// The guide's own page (`/setup`): on the desk, its steps beside the page
/// the address names; elsewhere the guide as before.
class SetupGuidePage extends StatelessWidget {
  const SetupGuidePage({required this.pageFor, this.mayLeave, super.key});

  final SetupPageFor pageFor;

  /// Asks the step open on the guide's own address before another page takes its
  /// place: that address has no way out of its own in the router. Null: free.
  final Future<bool> Function()? mayLeave;

  @override
  Widget build(BuildContext context) => _stepsBeside(context)
      ? _SetupDesk(pageFor: pageFor, mayLeave: mayLeave)
      : const SetupGuideScreen();
}

/// The address under the guide [path] names (`/setup/step/a` →
/// `step/a`), or null for the guide itself.
String? _addressIn(String path) {
  const prefix = '$_setupPath/';
  if (!path.startsWith(prefix)) return null;
  final rest = path.substring(prefix.length);
  return rest.isEmpty ? null : rest;
}

/// Whether the guide's list stands beside the page at [path], the one on top of
/// [router]: a page of the guide opened over it, in a window that holds both. What only leads back to that list, or
/// repeats its next step, has nothing to add there.
bool setupListBeside(BuildContext context, GoRouter router, String path) =>
    (path == _setupPath || (_addressIn(path) != null && listUnderTop(router))) && _stepsBeside(context);

class _SetupDesk extends ConsumerStatefulWidget {
  const _SetupDesk({required this.pageFor, required this.mayLeave});

  final SetupPageFor pageFor;
  final Future<bool> Function()? mayLeave;

  @override
  ConsumerState<_SetupDesk> createState() => _SetupDeskState();
}

class _SetupDeskState extends ConsumerState<_SetupDesk> {
  /// The desk's own place for the keyboard: a page under the guide is an
  /// entry that draws nothing, so no page on top takes the keyboard; the
  /// desk takes it when it is nowhere inside, as a list beside its record
  /// does (ListDetailScaffold).
  final _own = FocusNode(debugLabel: 'setup desk', skipTraversal: true);

  /// The page the keyboard was last offered for: offered once per page
  /// opened, never while a dialog or another page is on top.
  Object? _keysFor = const Object();

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  void _takeKeys() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final now = FocusManager.instance.primaryFocus;
    final inside = now != null && (now == _own || now.ancestors.contains(_own));
    if (mounted && !inside) _own.requestFocus();
  });

  @override
  Widget build(BuildContext context) {
    // The router's own configuration, not the reported address: a way out
    // a step refused (`onExit`) leaves the configuration where it was.
    final router = GoRouter.of(context);
    final delegate = router.routerDelegate;
    final plan = _plan(ref);
    return ListenableBuilder(
      listenable: delegate,
      builder: (context, _) {
        // The top route's address: a step the guide opened with a push is
        // the configuration's last match, not its base address.
        final path = delegate.currentConfiguration.isEmpty
            ? ''
            : delegate.state.uri.path;
        // a step opened from another page over the guide draws itself
        final open = listUnderTop(router) ? _addressIn(path) : null;
        final shown = path == _setupPath || open != null;
        if (shown && open != _keysFor) {
          _keysFor = open;
          _takeKeys();
        }
        final now = open ?? _pageNow(plan);
        final ready = open == null && (plan?.ready ?? false);
        final page = now == null ? null : widget.pageFor(now);
        // The keys work wherever the focus is on the desk: in the list or in
        // the page beside it. The page's route is under an entry that draws
        // nothing: it stays in the Tab cycle while a page of the guide is shown.
        return RouteTabReach(
          active: shown && open != null,
          child: Focus(
            focusNode: _own,
            child: CallbackShortcuts(
              bindings: shortcutBindings({
                AppShortcutId.submit: () => _step(context, now, 1),
                AppShortcutId.previousStep: () => _step(context, now, -1),
              }),
              // The list, then the page: stated, so a list scrolled by Tab
              // keeps its place in the cycle.
              child: FocusTraversalGroup(
                policy: OrderedTraversalPolicy(),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FocusTraversalOrder(
                      order: const NumericFocusOrder(1),
                      child: FocusTraversalGroup(
                        child: SizedBox(
                          width: _listWidth,
                          child: Material(
                            key: const ValueKey('setup-desk-steps'),
                            color: Theme.of(context).colorScheme.surfaceContainerLow,
                            child: SetupGuideList(
                              beside: SetupListBeside(
                                open: ready ? null : now,
                                readyShown: ready,
                                onOpen: (to) => _go(context, to),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(
                      child: FocusTraversalOrder(
                        order: const NumericFocusOrder(2),
                        child: FocusTraversalGroup(
                          child: KeyedSubtree(
                            // the same step on the guide's address and on its own keeps its page
                            key: ValueKey('setup-desk-page|${ready ? 'ready' : now ?? ''}'),
                            child: BesidePageTitle(
                              shown: shown && open != null && page != null,
                              child: ready && _workspaceId != null ? _readyPage(_workspaceId!, plan!.goal!) : page ?? const Scaffold(body: LoadingView()),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// The business whose guide this is; null until it is read.
  String? get _workspaceId => ref.read(currentWorkspaceProvider).value?.id;

  /// What the guide shows; null until its status is read.
  SetupGuidePlan? _plan(WidgetRef ref) {
    final id = ref.watch(currentWorkspaceProvider).value?.id;
    final status = id == null ? null : ref.watch(visibleSetupStatusProvider(id)).value;
    return status == null ? null : SetupGuidePlan.of(status);
  }

  /// The same as [_plan], read once in answer to a tap or a key.
  SetupGuidePlan? _planNow() {
    final id = _workspaceId;
    final status = id == null ? null : ref.read(visibleSetupStatusProvider(id)).value;
    return status == null ? null : SetupGuidePlan.of(status);
  }

  /// The page the guide's own address shows: the step to do now, or without
  /// one the check before going live.
  static String? _pageNow(SetupGuidePlan? plan) => switch (plan?.beside) {
    final step? => 'step/${step.step}',
    null => plan == null ? null : _launchPage,
  };

  /// The page beside the list once every step before [goal] is settled.
  Widget _readyPage(String workspaceId, SetupFirstGoal goal) => Scaffold(
    body: SafeArea(
      child: Padding(
        padding: AppSpacing.lgAll,
        child: Align(
          alignment: AlignmentDirectional.topStart,
          child: SetupReadyCard(workspaceId: workspaceId, goal: goal),
        ),
      ),
    ),
  );

  /// Goes to [to] under the guide: an entry in the history, so the browser's
  /// Back returns. The step on the guide's own address is asked first.
  Future<void> _go(BuildContext context, String to) async {
    final router = GoRouter.of(context);
    final onGuide = router.routerDelegate.state.uri.path == _setupPath;
    // the same step under its own address stays as it is
    final stays = onGuide && to == _pageNow(_planNow());
    if (onGuide && !stays && !(await widget.mayLeave?.call() ?? true)) return;
    router.go('$_setupPath/$to');
  }

  /// The page [by] places after (1) or before (-1) [shown] in the keys' order;
  /// nothing past either end.
  void _step(BuildContext context, String? shown, int by) {
    final id = _workspaceId;
    final status = id == null ? null : ref.read(visibleSetupStatusProvider(id)).value;
    if (status == null) return;
    final order = setupDeskSequence(status);
    final to = (shown == null ? -1 : order.indexOf(shown)) + by;
    if (to < 0 || to >= order.length) return;
    unawaited(_go(context, order[to]));
  }
}
