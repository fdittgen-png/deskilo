// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The live guide on the real app. What it shows comes from the package
// deskilo_task_guide_ui; here it is placed, given its words and done what the
// person asks of it.
//
// It sits with the recording indicator above the navigator, so it is on
// every route, and shows only while a guide is open:
//   * a pane at the bottom with the step, its status and what the person
//     may do — Done (instructions and manual steps only: acknowledged,
//     never "verified"), Skip (skipped, never done), Back, Show me, the
//     accessible list of all steps, Stop; Resume while paused;
//   * a ring around the control the step points at, found by the same
//     key the recorder names it with (ControlWatch) on the route on
//     top. The ring never takes a tap: the app stays fully usable, there
//     is no focus trap and nothing is entered for the person. When the
//     control is not on screen the pane says so instead of guessing.
// The one help arbiter decides who speaks: a blocker on screen shrinks
// the pane to "resolve this first"; tips stay silent while a guide is
// open. Nothing here starts a command, and Stop or Back undo nothing.

import 'dart:async';

import 'package:deskilo_task_guide_ui/deskilo_task_guide_ui.dart';
import 'package:deskilo_task_recording/task_guide.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_arbiter.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/motion/motion.dart';
import '../../../../core/observe/task_observer.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/unsaved_changes_guard.dart' show LeaveGuards;
import '../../domain/action_registry.dart';
import '../../domain/page_catalogue.dart';
import '../../guide/app_guides.dart';
import '../../guide/guide_session.dart';
import '../ui_capture/ui_key_names.dart' show uiControlNames;
import '../ui_label_words.dart' show uiLabelsReadyProvider;
import 'app_guide_words.dart';
import 'guide_page.dart';

/// The layer above the navigator that shows the running guide.
class GuideHostLayer extends ConsumerStatefulWidget {
  const GuideHostLayer({super.key, this.router});

  /// The app's router: what the "Go to page" button opens a step's page
  /// through. Null where there is none (the button is then not offered).
  final GoRouter? router;

  @override
  ConsumerState<GuideHostLayer> createState() => _GuideHostLayerState();
}

class _GuideHostLayerState extends ConsumerState<GuideHostLayer> {
  /// Follows the control of the step and says when it is not to be found.
  late final ControlWatch _watch = ControlWatch(
    names: uiControlNames,
    layerOf: () => context.findRenderObject(),
    isHere: _isOnPage,
    isAwaited: () => _revealTimer != null,
    onLooked: _onLooked,
  );

  /// What the pane says about the control and the record of the step.
  ({bool closed, bool missing, bool twice}) _says = _nothing;
  static const _nothing = (closed: false, missing: false, twice: false);

  bool _showSteps = false;
  // The wizard folded into a small circle the person can move.
  bool _minimized = false;
  Offset? _bubble;
  // The circle, tapped: its menu of the pane's actions.
  bool _bubbleMenu = false;
  int _attentionRevision = 0;
  String? _revealStep;
  Timer? _revealTimer;

  @override
  void initState() {
    super.initState();
    widget.router?.routerDelegate.addListener(_onPage);
    ref.listenManual(
      guideSessionProvider,
      (_, session) => _onSession(session),
      fireImmediately: true,
    );
  }

  @override
  void didUpdateWidget(GuideHostLayer old) {
    super.didUpdateWidget(old);
    if (identical(old.router, widget.router)) return;
    old.router?.routerDelegate.removeListener(_onPage);
    widget.router?.routerDelegate.addListener(_onPage);
    _onPage();
  }

  /// The guide changed: its step's control is watched, and nothing of a guide
  /// that is gone is kept for the next one. The build that shows it follows by
  /// itself, as build() watches the same session.
  void _onSession(GuideSessionState session) {
    final run = session.run;
    final step = run?.current;
    final live = run?.state == GuideRunState.running;
    _watch.follow(live && step != null ? pageCatalogue.controlOf(step) : null);
    _says = _whatToSay();
    if (run != null) return;
    _minimized = false;
    _bubble = null;
    _bubbleMenu = false;
    _showSteps = false;
    _endReveal();
  }

  /// Another page is open: whether the step's record is open is said anew.
  void _onPage() {
    if (ref.read(guideSessionProvider).run == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _watch.look();
    });
  }

  @override
  void dispose() {
    widget.router?.routerDelegate.removeListener(_onPage);
    _watch.dispose();
    _revealTimer?.cancel();
    super.dispose();
  }

  /// Whether the page of the step is open: its control is looked for there only.
  bool _isOnPage() {
    final router = widget.router;
    final page = ref.read(guideSessionProvider).run?.current?.destination;
    return router == null || page == null || showsGuidePage(router.state, page);
  }

  /// What is known now of the step's control and record.
  ({bool closed, bool missing, bool twice}) _whatToSay() => (
    closed: _recordClosed(ref.read(guideSessionProvider).run?.current),
    missing: _watch.missing,
    twice: _watch.several,
  );

  /// The control was searched for: it is shown if the person asked for it, and
  /// the pane is built again only when it has something else to say.
  void _onLooked() {
    if (!mounted) return;
    // Navigation and lazy form construction can finish on different frames.
    // Retry revealing the requested control briefly, then leave the link usable.
    final asked =
        _revealTimer != null &&
        _revealStep == ref.read(guideSessionProvider).run?.current?.id;
    final control = _watch.element;
    if (!asked || control != null) _endReveal();
    if (asked && control != null) _showMe(control);
    final says = _whatToSay();
    if (says != _says) setState(() => _says = says);
  }

  /// The step is no longer waited for to be shown.
  void _endReveal() {
    _revealTimer?.cancel();
    _revealTimer = null;
  }

  /// Leads the eye to [control] and scrolls it into view; the ring follows.
  void _showMe(Element control) {
    setState(() => _attentionRevision++);
    unawaited(
      Scrollable.ensureVisible(
        control,
        alignment: 0.3,
        duration: motionDuration(context, MotionTokens.standard),
      ),
    );
  }

  /// Whether [step] speaks about a record that is not open.
  bool _recordClosed(GuideStep? step) {
    final router = widget.router;
    final page = step?.destination;
    return router != null &&
        page != null &&
        router.routerDelegate.currentConfiguration.isNotEmpty &&
        needsRecord(router.state, page);
  }

  /// Open only a page. Form actions remain the person's actions. An already
  /// mounted dialog is preserved, and highlighting can be requested repeatedly.
  void _openStep(GuideStep step) {
    final session = ref.read(guideSessionProvider.notifier);
    final run = ref.read(guideSessionProvider).run;
    if (run == null ||
        run.state != GuideRunState.running ||
        step.id != run.current?.id &&
            run.current != null &&
            run.statusOf(run.current!.id) == GuideStepStatus.waiting) {
      return;
    }
    if (step.id != run.current?.id) session.visit(step.id);
    setState(() {
      _showSteps = false;
      _attentionRevision++;
      _revealStep = step.id;
      _revealTimer?.cancel();
      _revealTimer = Timer(_revealFor, () {
        _revealStep = null;
        _revealTimer = null;
      });
    });
    final router = widget.router;
    final route = guideStepRoute(run.guide.steps, step);
    final here = router?.state;
    // Going to the same page preserves any dialog already open on it.
    final controlOnOpenForm =
        here != null &&
        route != null &&
        here.uri.path != '/me' &&
        showsGuidePage(here, route) &&
        _watch.find().length == 1;
    final address = here == null || route == null || controlOnOpenForm
        ? null
        : guideAddressOf(here, route);
    if (router == null || address == null) {
      _afterOpening(step, route);
      return;
    }
    final typed = taskObserver.holdsUnsavedText;
    unawaited(
      LeaveGuards.leave(
        () => router.go(address),
        typedIn: typed
            ? router.routerDelegate.navigatorKey.currentContext
            : null,
      ).then((left) {
        if (left && mounted) _afterOpening(step, route);
      }),
    );
  }

  /// The page of [step], [route], is open or has just been asked for: it is
  /// told to the guide, and its control is revealed.
  void _afterOpening(GuideStep step, String? route) {
    final router = widget.router;
    final session = ref.read(guideSessionProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // A destination already open is still an observed navigation step.
      // Merely following a link never completes a field or a command.
      if (router != null &&
          route != null &&
          (router.state.uri.toString() == route ||
              isPagePattern(route) && isOnGuidePage(router.state, route)) &&
          ref.read(guideSessionProvider).run?.current?.id == step.id) {
        if (step.action == RecorderActions.uiOpenScreen &&
            router.state.fullPath == step.target) {
          session.action(RecorderActions.uiOpenScreen, target: step.target);
        } else if (step.action == RecorderActions.openReserve &&
            router.state.uri.path == '/reserve') {
          session.action(RecorderActions.openReserve);
        }
      }
      _revealStep = ref.read(guideSessionProvider).run?.current?.id;
      _watch.look();
    });
  }

  /// The page that the button of [step] opens: its own, or the list to choose
  /// the record from while that is not open. Null where there is no router.
  String? _entry(GuideRun run, GuideStep? step) {
    if (step == null || widget.router == null) return null;
    final route = guideStepRoute(run.guide.steps, step);
    return route != null && _says.closed
        ? pageCatalogue.entryOf(route)
        : route;
  }

  /// The pane for [run], and what each of its buttons does here.
  GuidePane _pane(
    GuideSessionState session,
    GuideRun run,
    GuideWords words, {
    required bool blocked,
  }) {
    final notifier = ref.read(guideSessionProvider.notifier);
    final step = run.current;
    return GuidePane(
      run: run,
      words: words,
      pageOf: (s) => guideStepRoute(run.guide.steps, s),
      entry: _entry(run, step),
      pausedFor: session.pauseReason?.name,
      canResume: session.canResume,
      blocked: blocked,
      targetTwice: _says.twice,
      targetMissing: _says.missing,
      recordClosed: _says.closed,
      showSteps: _showSteps,
      onToggleSteps: () => setState(() => _showSteps = !_showSteps),
      onShowMe: step == null ? null : () => _openStep(step),
      onOpenStep: _openStep,
      onMinimize: () => setState(() => _minimized = true),
      onBack: notifier.back,
      onSkip: notifier.skip,
      onDone: notifier.acknowledge,
      onResume: notifier.resume,
      onStop: notifier.stop,
      onClose: notifier.close,
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(guideSessionProvider);
    final run = session.run;
    if (run == null) return const SizedBox.shrink();
    // A guide's steps read in the app's words: fetch them (once), and build
    // again when they are there.
    ref.watch(uiLabelsReadyProvider);
    final words = AppGuideWords(context.l10n, session);
    final live = run.state == GuideRunState.running;
    final blocked = ref.watch(helpSlotProvider) == HelpSlot.blocker;
    final ended =
        run.state == GuideRunState.completed ||
        run.state == GuideRunState.stopped;
    // An ended guide always shows its pane: the result and Close live there.
    final minimized = _minimized && !ended;
    return LayoutBuilder(
      builder: (context, box) {
        final pane = _pane(session, run, words, blocked: blocked);
        // Above the app's bottom navigation (its centre button included),
        // and at the top whenever the control it points at would be under
        // the pane: the guide never hides the app it guides.
        final bottomClearance = 96.0 + MediaQuery.viewInsetsOf(context).bottom;
        const paneEstimate = 280.0;
        // Made here and only placed below: while the control moves, the ring
        // is drawn anew with every frame and the pane is not.
        final card = ConstrainedBox(
          constraints: BoxConstraints(
            // content-fit: a pane floating over the app it guides, as wide as its step and buttons, never the page
            maxWidth: 520,
            maxHeight:
                (box.maxHeight -
                        bottomClearance -
                        MediaQuery.paddingOf(context).vertical)
                    .clamp(80, double.infinity),
          ),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              // The layer sits above the navigator: its own Overlay lets
              // the pane's tooltips show.
              child: Overlay.wrap(
                child: pane,
              ),
            ),
          ),
        );
        final bubbleAt = GuideBubble.clampTo(
          _bubble ??
              Offset(
                box.maxWidth - guideBubbleSize - AppSpacing.md,
                box.maxHeight - bottomClearance - guideBubbleSize,
              ),
          box.biggest,
        );
        return ValueListenableBuilder(
          valueListenable: _watch.place,
          builder: (context, target, _) {
            final dockTop =
                target != null &&
                target.bottom > box.maxHeight - bottomClearance - paneEstimate;
            final docked = SafeArea(
              top: dockTop,
              bottom: !dockTop,
              child: Align(
                alignment: dockTop
                    ? Alignment.topCenter
                    : Alignment.bottomCenter,
                child: card,
              ),
            );
            return Stack(
              children: [
                if (target != null && live && !blocked)
                  Positioned.fill(
                    child: IgnorePointer(
                      // A new control restarts the pulse and the flash.
                      child: GuideAttention(
                        key: ValueKey('${_watch.name}-$_attentionRevision'),
                        target: target,
                        bounds: box.biggest,
                        motion: MotionSettings.enabledOf(context),
                      ),
                    ),
                  ),
                if (minimized) ...[
                  GuideBubble(
                    key: const ValueKey('guide-host-bubble-layer'),
                    words: words,
                    position: bubbleAt,
                    bounds: box.biggest,
                    current: guideStepNumber(run),
                    total: run.guide.steps.length,
                    onMove: (p) => setState(() {
                      _bubble = p;
                      _bubbleMenu = false;
                    }),
                    onTap: () => setState(() => _bubbleMenu = !_bubbleMenu),
                  ),
                  if (_bubbleMenu)
                    Overlay.wrap(
                      child: GuideBubbleMenu(
                        bubble: bubbleAt,
                        bounds: box.biggest,
                        actions: guideMenuActions(
                          pane,
                          onUnfold: () => setState(() => _minimized = false),
                        ),
                        onDismiss: () => setState(() => _bubbleMenu = false),
                      ),
                    ),
                ] else
                  Positioned(
                    left: 0,
                    right: 0,
                    top: dockTop ? 0 : null,
                    bottom: dockTop ? null : bottomClearance,
                    child: docked,
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

/// How long a guide step stays highlighted after it is shown.
const Duration _revealFor = Duration(seconds: 5);
