// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The live guide over any app. The host widget places the pane, the circle and
// the ring, and does what the person asks of them; everything it has to know of
// the app is handed in.
//
// It lies above the navigator, so it is on every route, and shows only while a
// guide is open:
//   * a pane at the bottom with the step, its status and what the person
//     may do — Done (instructions and manual steps only: acknowledged,
//     never "verified"), Skip (skipped, never done), Back, Show me, the
//     accessible list of all steps, Stop; Resume while paused;
//   * a ring around the control the step points at, found by the same
//     key the recorder names it with (ControlWatch) on the route on
//     top. The ring never takes a tap: the app stays fully usable, there
//     is no focus trap and nothing is entered for the person. When the
//     control is not on screen the pane says so instead of guessing.
// Nothing here starts a command, and Stop or Back undo nothing.

import 'dart:async';

import 'package:deskilo_task_recording/guide_destination.dart';
import 'package:deskilo_task_recording/guide_run.dart';
import 'package:deskilo_task_recording/page_catalogue.dart';
import 'package:deskilo_task_recording/task_guide.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'control_names.dart';
import 'control_watch.dart';
import 'guide_attention.dart';
import 'guide_bubble.dart';
import 'guide_bubble_menu.dart';
import 'guide_commands.dart';
import 'guide_menu_actions.dart';
import 'guide_navigator.dart';
import 'guide_pane.dart';
import 'guide_session_state.dart';
import 'guide_words.dart';
import 'src/guide_progress.dart';
import 'src/guide_sizes.dart';

/// The layer above the navigator that shows the running guide.
class GuideHost extends StatefulWidget {
  /// A layer for the guide of [session]; everything else says what the app is
  /// like that it lies over.
  const GuideHost({
    required this.session,
    required this.commands,
    required this.navigator,
    required this.pages,
    required this.names,
    required this.words,
    required this.blocked,
    required this.motion,
    super.key,
  });

  /// What there is to say of the guide that is open; it speaks each time a
  /// person would see something else.
  final ValueListenable<GuideSessionState> session;

  /// Does what the person asks of the guide.
  final GuideCommands commands;

  /// Opens the page of a step. Null where the app has no router: then no
  /// button for it is offered.
  final GuideNavigator? navigator;

  /// The pages of the app a guide can stand on.
  final PageCatalogue pages;

  /// How the app names its controls; the same for as long as the layer lives.
  final ControlNames names;

  /// The words for what the session says, in the language of the reader.
  final GuideWords Function(GuideSessionState session) words;

  /// Another help speaks that the person has to answer first: the pane shrinks
  /// to say so, and nothing is pointed at.
  final bool blocked;

  /// Whether anything may move here; the reader's own setting counts.
  final bool motion;

  @override
  State<GuideHost> createState() => _GuideHostState();
}

/// Knows how the pane lies on the app: folded or not, with its list or not,
/// and which control is being shown.
class _GuideHostState extends State<GuideHost> {
  /// Follows the control of the step and says when it is not to be found.
  late final ControlWatch _watch = ControlWatch(
    names: widget.names,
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
    widget.navigator?.changes.addListener(_onPage);
    widget.session.addListener(_onSession);
    _follow();
  }

  @override
  void didUpdateWidget(GuideHost old) {
    super.didUpdateWidget(old);
    if (!identical(old.session, widget.session)) {
      old.session.removeListener(_onSession);
      widget.session.addListener(_onSession);
      _follow();
    }
    if (identical(old.navigator, widget.navigator)) return;
    old.navigator?.changes.removeListener(_onPage);
    widget.navigator?.changes.addListener(_onPage);
    _onPage();
  }

  /// The guide that is open; null while none is.
  GuideRun? get _run => widget.session.value.run;

  /// The guide changed: it is followed and shown anew.
  void _onSession() => setState(_follow);

  /// Watches the control of the guide's step, and keeps nothing of a guide
  /// that is gone for the next one.
  void _follow() {
    final run = _run;
    final step = run?.current;
    _watch.follow(
      run != null && run.state == GuideRunState.running && step != null
          ? guideStepControl(step, registry: run.registry)
          : null,
    );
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
    if (_run == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _watch.look();
    });
  }

  @override
  void dispose() {
    widget.navigator?.changes.removeListener(_onPage);
    widget.session.removeListener(_onSession);
    _watch.dispose();
    _revealTimer?.cancel();
    super.dispose();
  }

  /// Whether the page of the step is open: its control is looked for there only.
  bool _isOnPage() {
    final page = _run?.current?.destination;
    return page == null || (widget.navigator?.shows(page) ?? true);
  }

  /// What is known now of the step's control and record.
  ({bool closed, bool missing, bool twice}) _whatToSay() => (
    closed: _recordClosed(_run?.current),
    missing: _watch.missing,
    twice: _watch.several,
  );

  /// The control was searched for: it is shown if the person asked for it, and
  /// the pane is built again only when it has something else to say.
  void _onLooked() {
    if (!mounted) return;
    // Navigation and lazy form construction can finish on different frames.
    // Retry revealing the requested control briefly, then leave the link usable.
    final asked = _revealTimer != null && _revealStep == _run?.current?.id;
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
        duration: widget.motion ? _scrollFor : Duration.zero,
      ),
    );
  }

  /// Whether [step] speaks about a record that is not open.
  bool _recordClosed(GuideStep? step) {
    final page = step?.destination;
    return page != null && (widget.navigator?.lacksRecord(page) ?? false);
  }

  /// Open only a page. Form actions remain the person's actions. An already
  /// mounted dialog is preserved, and highlighting can be requested repeatedly.
  void _openStep(GuideStep step) {
    final run = _run;
    if (run == null ||
        run.state != GuideRunState.running ||
        step.id != run.current?.id &&
            run.current != null &&
            run.statusOf(run.current!.id) == GuideStepStatus.waiting) {
      return;
    }
    if (step.id != run.current?.id) widget.commands.visit(step.id);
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
    final navigator = widget.navigator;
    final page = _pageOf(run, step);
    if (navigator == null || page == null) {
      _afterOpening(step, page);
      return;
    }
    unawaited(
      navigator
          .open(
            page,
            ask: navigator.holdsInput,
            atControl: navigator.shows(page) && _watch.find().length == 1,
          )
          .then((left) {
            if (left && mounted) _afterOpening(step, page);
          }),
    );
  }

  /// The page of [step], [page], is open or has just been asked for: it is
  /// told to the guide, and its control is revealed.
  void _afterOpening(GuideStep step, String? page) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // A destination already open is still an observed navigation step.
      // Merely following a link never completes a field or a command.
      if (page != null &&
          (widget.navigator?.isOpen(page) ?? false) &&
          _run?.current?.id == step.id) {
        widget.commands.opened(step, page: page);
      }
      _revealStep = _run?.current?.id;
      _watch.look();
    });
  }

  /// The page [step] of [run] is on; null when nothing says so.
  String? _pageOf(GuideRun run, GuideStep step) => guideStepRoute(
    run.guide.steps,
    step,
    registry: run.registry,
    pages: widget.pages,
  );

  /// The page that the button of [step] opens: its own, or the list to choose
  /// the record from while that is not open. Null where there is no router.
  String? _entry(GuideRun run, GuideStep? step) {
    if (step == null || widget.navigator == null) return null;
    final page = _pageOf(run, step);
    return page != null && _says.closed ? widget.pages.entryOf(page) : page;
  }

  /// The pane for [run], and what each of its buttons does here.
  GuidePane _pane(
    GuideSessionState session,
    GuideRun run,
    GuideWords words,
  ) {
    final commands = widget.commands;
    final step = run.current;
    return GuidePane(
      run: run,
      words: words,
      pageOf: (s) => _pageOf(run, s),
      entry: _entry(run, step),
      pausedFor: session.pauseReason?.name,
      canResume: session.canResume,
      blocked: widget.blocked,
      targetTwice: _says.twice,
      targetMissing: _says.missing,
      recordClosed: _says.closed,
      showSteps: _showSteps,
      onToggleSteps: () => setState(() => _showSteps = !_showSteps),
      onShowMe: step == null ? null : () => _openStep(step),
      onOpenStep: _openStep,
      onMinimize: () => setState(() => _minimized = true),
      onBack: commands.back,
      onSkip: commands.skip,
      onDone: commands.acknowledge,
      onResume: commands.resume,
      onStop: commands.stop,
      onClose: commands.close,
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session.value;
    final run = session.run;
    if (run == null) return const SizedBox.shrink();
    final words = widget.words(session);
    final live = run.state == GuideRunState.running;
    final ended =
        run.state == GuideRunState.completed ||
        run.state == GuideRunState.stopped;
    // An ended guide always shows its pane: the result and Close live there.
    final minimized = _minimized && !ended;
    return LayoutBuilder(
      builder: (context, box) {
        final pane = _pane(session, run, words);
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
              padding: const EdgeInsets.all(GuideSizes.gap),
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
                box.maxWidth - guideBubbleSize - GuideSizes.inset,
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
                if (target != null && live && !widget.blocked)
                  Positioned.fill(
                    child: IgnorePointer(
                      // A new control restarts the pulse and the flash.
                      child: GuideAttention(
                        key: ValueKey('${_watch.name}-$_attentionRevision'),
                        target: target,
                        bounds: box.biggest,
                        motion: widget.motion,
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

/// How long the page takes to scroll to a control that is shown.
const Duration _scrollFor = Duration(milliseconds: 250);
