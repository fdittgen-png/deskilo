// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2869 (ADR 0047 §6) — a screen opened from the setup guide carries a
// "Back to the setup guide" bar, whatever screen it is and however deep the
// owner went from there. The guide raises the flag while one of its steps
// is open and lowers it on the way back; the bar sits above the navigator,
// so no settings screen has to know it was opened from the guide. On a wide
// window the guide's own list stands beside its pages: there the bar is away.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart' show hasPushedPage;
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_surface.dart' show taskShown;
import '../../providers/local_setup_providers.dart';
import 'setup_desk.dart' show setupListBeside;
import 'setup_next_step_button.dart';

part 'setup_return_bar.g.dart';

/// Whether a step of the setup guide is open over the guide.
@Riverpod(keepAlive: true)
class SetupReturnPending extends _$SetupReturnPending {
  @override
  bool build() => false;

  void set({required bool open}) => state = open;
}

/// #3076 — the step of the guide that is open over it; null when none.
@Riverpod(keepAlive: true)
class SetupOpenStep extends _$SetupOpenStep {
  @override
  String? build() => null;

  void set(String? step) => state = step;
}

/// Opens [route], the screen [step] is done on, over the page on top, or in
/// its place when [replace]: the way back to the guide stands under that screen
/// until it is left, and what was saved there is read again. The guide's own
/// list, the button to the next step and the page of a step without a form all
/// open a screen here, so none forgets either.
Future<void> openStepScreen(
  ProviderContainer container,
  GoRouter router, {
  required String step,
  required String route,
  bool replace = false,
}) async {
  final pending = container.read(setupReturnPendingProvider.notifier)..set(open: true);
  container.read(setupOpenStepProvider.notifier).set(step);
  try {
    await (replace ? router.pushReplacement<void>(route) : router.push<void>(route));
  } finally {
    pending.set(open: false);
    container.invalidate(workspaceSetupStatusProvider);
  }
}

/// [child], with the way back to the guide under it while a step is open.
class SetupReturnBar extends ConsumerStatefulWidget {
  const SetupReturnBar({required this.router, required this.child, super.key});

  final GoRouter router;
  final Widget child;

  @override
  ConsumerState<SetupReturnBar> createState() => _SetupReturnBarState();
}

class _SetupReturnBarState extends ConsumerState<SetupReturnBar> {
  late String _path = _pathOnTop();

  /// Whether a task is open over the page.
  bool _taskOpen = taskShown.value;

  /// Put away by its cross: until the step it leads back from is left.
  bool _closed = false;

  /// Follows [taskShown].
  void _taskChanged() => setState(() => _taskOpen = taskShown.value);

  /// #2912 — the TOP route's own location, never the reported one: that
  /// is the route under a push, /reserve when the guide was pushed over
  /// Reserve.
  String _pathOnTop() =>
      widget.router.routerDelegate.currentConfiguration.isEmpty ? '' : widget.router.state.uri.path;

  /// #3076 — the step whose own page (`/setup/step/<id>`) is on top, from
  /// the route itself: a step opened from the check page's "Fix it", from the
  /// guide or by a link all carry the bar and the next step.
  String? get _routeStep => _stepPath.firstMatch(_path)?.group(1);

  static final _stepPath = RegExp(r'^/setup/step/([a-z_]+)$');

  /// The delegate announces a route while the Router itself is building,
  /// so the top route is re-read after that frame rather than inside it.
  void _routed() {
    _leftByMenu();
    if (_pathOnTop() == _path) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final path = _pathOnTop();
      if (path != _path) setState(() => _path = path);
    });
  }

  /// A screen a step opened lies over the page it was opened from. Once nothing lies over the page (a menu entry was
  /// chosen, which drops what was open) the step is left, and so is the way back to it.
  void _leftByMenu() {
    final shown = widget.router.routerDelegate.currentConfiguration;
    if (shown.isEmpty || !ref.read(setupReturnPendingProvider) || hasPushedPage(shown.matches)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final now = widget.router.routerDelegate.currentConfiguration;
      if (!hasPushedPage(now.matches)) ref.read(setupReturnPendingProvider.notifier).set(open: false);
    });
  }

  @override
  void initState() {
    super.initState();
    taskShown.addListener(_taskChanged);
    widget.router.routerDelegate.addListener(_routed);
  }

  @override
  void didUpdateWidget(SetupReturnBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.router != widget.router) {
      oldWidget.router.routerDelegate.removeListener(_routed);
      widget.router.routerDelegate.addListener(_routed);
      _path = _pathOnTop();
    }
  }

  @override
  void dispose() {
    taskShown.removeListener(_taskChanged);
    widget.router.routerDelegate.removeListener(_routed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final routeStep = _routeStep;
    final pending = ref.watch(setupReturnPendingProvider);
    final ofStep = pending || routeStep != null;
    if (!ofStep) _closed = false;
    // One shape whether the bar shows or not: a parent of the Router that
    // changes type rebuilds the Router, which restores the stack from the
    // location last reported, so a step just closed by Back opened again.
    return Column(
      children: [
        Expanded(child: widget.child),
        // the bar stands outside the navigator, so no task's barrier covers it: while one is open the bar is away
        if (ofStep && !_closed && _path != '/setup' && !_taskOpen && !setupListBeside(context, widget.router, _path))
          Material(
            key: const ValueKey('setup-return-bar'),
            color: Theme.of(context).colorScheme.secondaryContainer,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          TextButton.icon(
                            key: const ValueKey('setup-return'),
                            icon: const Icon(Icons.checklist_outlined),
                            label: Text(context.l10n.setupGuideReturn),
                            // Going there drops the step page, whose push then never
                            // answers: the way back is taken, so the bar goes too.
                            onPressed: () {
                              ref
                                  .read(setupReturnPendingProvider.notifier)
                                  .set(open: false);
                              widget.router.go('/setup');
                              // what the step saved is read again, whichever list shows it
                              ref.invalidate(workspaceSetupStatusProvider);
                            },
                          ),
                          SetupNextStepButton(router: widget.router, routeStep: routeStep),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('setup-return-close'),
                      // no tooltip: the bar stands outside the navigator, where none can be drawn
                      icon: Icon(Icons.close, semanticLabel: context.l10n.setupReturnClose),
                      onPressed: () => setState(() => _closed = true),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
