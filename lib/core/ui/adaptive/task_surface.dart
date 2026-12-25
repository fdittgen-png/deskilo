// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3608 (desk K3) — where a task opens, and the one route that keeps it.
//
// A task (a form, a short choice) opens through [showTask] and is ONE popup
// route for its whole life: a session. The route chooses its container from
// the window class each time the window changes — a sheet on a phone, a
// dialog on a tablet, a centred dialog or a side panel at the desk — and
// moves the same body into it, so what was typed, the focus, a chosen file
// and a command in flight stay where they are. Crossing a width never pops
// and pushes; the task ends when it is closed (or when the page under it
// goes away). Being a popup route, the desk's navigation rests while it is
// open, as for any dialog.
//
// Typed work is never lost without a question. While the session holds a
// change ([TaskSession.markChanged]: the text of a field inside the task
// differs from what it showed when first focused, however it arrived — a
// key, the soft keyboard, dictation, autofill, a paste — or one of the form
// kit's choices was changed), every way out asks first — Escape,
// the scrim, a drag, the back button and the body's own Cancel or Close —
// with the one discard question. Only a completed submit
// ([TaskSession.completed]) takes the mark away.
//
// A task ends with its context: when the signed-in person or the workspace
// changes (sign-out, an expired session, a switch of business —
// `taskContextTokenProvider`), it is closed at once and without a question.
// The work was the previous context's; showing it to the next person or
// business would be the loss.
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show SemanticsHitTestBehavior, SemanticsRole;

import 'package:flutter/material.dart';

import '../app_dialog.dart';
import '../kit/kit_metrics.dart';
import '../me_kit/me_side_panel.dart';
import '../me_kit/me_tokens.dart';
import '../open_modal.dart';
import 'task_session.dart';
import 'window_class.dart';

export 'task_session.dart';

/// The container a task is shown in.
enum _TaskContainer { sheet, page, dialog, sidePanel, halfPanel, widePanel }

/// Around the body of a task that fills its container: its actions stand at the bottom of it, however short the rest is.
class TaskFills extends InheritedWidget {
  const TaskFills({required super.child, super.key});

  /// Whether the task [context] is in fills its container.
  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<TaskFills>() != null;

  @override
  bool updateShouldNotify(TaskFills oldWidget) => false;
}

/// The measures of the task containers.
@visibleForTesting
abstract final class TaskSurfaceMetrics {
  /// The widest a task dialog grows, so a form keeps its line length.
  static const double dialogMaxWidth = KitMetrics.taskDialogMaxWidth;

  /// The width of the side panel at the desk.
  static const double sidePanelWidth = KitMetrics.taskPanelWidth;

  /// The narrowest half of a tablet a task beside its list takes: the width of a phone, for which each task is made.
  static const double halfPanelMinWidth = 360;

  /// The widest dialog of a form with a table of lines.
  static const double wideDialogMaxWidth = 960;

  /// The widest a panel with long lists grows, and the share of the window it leaves to the page beside it.
  static const double widePanelMaxWidth = 720;
  static const double widePanelPageShare = 0.2;

  /// The scrim over the page beside a side panel: light, the page stays
  /// readable.
  static const Color sidePanelScrim = MeTokens.veil;

  /// The scrim under a sheet or a dialog (the framework's own).
  static const Color modalScrim = Colors.black54;

  /// The side panel's lift over the page.
  static const double sidePanelElevation = 1;

  /// How long a container takes to come in and to go.
  static const Duration enter = Duration(milliseconds: 250);
  static const Duration exit = Duration(milliseconds: 200);
}

/// The container a task of [size] takes in the window of [context]. In Me a task comes from below wherever there is no room
/// for the panel at the side, as everything does that opens there.
_TaskContainer _containerFor(TaskSize size, BuildContext context) =>
    switch (WindowClass.of(context)) {
      WindowClass.compact when size == TaskSize.review || size == TaskSize.question => _TaskContainer.page,
      _ when size == TaskSize.review => _TaskContainer.widePanel,
      WindowClass.compact => _TaskContainer.sheet,
      WindowClass.medium when size == TaskSize.beside => _TaskContainer.halfPanel,
      WindowClass.medium when size == TaskSize.standard && Theme.of(context).extension<MeTokens>() != null =>
        _TaskContainer.sheet,
      WindowClass.medium => _TaskContainer.dialog,
      _ => switch (size) {
        TaskSize.short || TaskSize.wide || TaskSize.question => _TaskContainer.dialog,
        // A long task is a page (long_task_page.dart), never this route.
        TaskSize.standard || TaskSize.beside || TaskSize.review || TaskSize.long => _TaskContainer.sidePanel,
      },
    };

/// The tasks open under a session key, so asking again for the same task
/// returns the one that is open instead of a second.
final Map<Object, _TaskRoute<Object?>> _openTasks = {};

/// The tasks on screen now, whatever their key.
int _tasksOnScreen = 0;

/// Whether a task is open, for what stands outside the navigator and is not under a task's barrier (the bar back to the
/// setup guide). It follows one frame later: a route comes and goes while widgets are being built.
final ValueNotifier<bool> taskShown = ValueNotifier(false);

/// Tells [taskShown] after the frame that opened or closed a task.
void _tellTaskShown() => WidgetsBinding.instance
  ..addPostFrameCallback((_) => taskShown.value = taskOnScreen)
  // a closed task is disposed of after its last frame: without a new one nobody would hear of it
  ..ensureVisualUpdate();

/// Moves on each time a task has been drawn or has ended: two requests made on
/// the same turn are one request repeated.
int _taskTurn = 0;

/// Whether a task is open (#4795): a record's page keeps its kind under it, so a resize never removes the page the
/// task stands on, and the task with it.
bool get taskOnScreen => _tasksOnScreen > 0;

/// Opens [builder] as a task of [size] and resolves with what it pops.
///
/// [sessionKey] names the task (for example its account, workspace and
/// record): while a task under that key is open, whoever asks, the call opens
/// nothing.
///
/// Without a key the task goes through the modal gate ([openModal]): asked
/// again from the same [context] before the first task is drawn (a double tap,
/// a held Enter), nothing opens.
///
/// A call that opened nothing resolves with null when the open task closes. It
/// does not hear the answer, because callers save what a task answers and one
/// submit must be saved once.
Future<T?> showTask<T>(
  BuildContext context, {
  required TaskSize size,
  required WidgetBuilder builder,
  Object? sessionKey,
}) {
  final open = sessionKey == null ? null : _openTasks[sessionKey];
  if (open != null && open.isActive) {
    return open.popped.then((_) => null);
  }
  assert(size != TaskSize.long, 'a long task is a page: showLongTask');
  if (sessionKey != null) return _pushTask<T>(context, size: size, builder: builder, sessionKey: sessionKey);
  return openModal<T>(
    context,
    () => _pushTask<T>(context, size: size, builder: builder),
    // The context alone is not enough: a sheet often opens a second one with
    // the page's context. Once a task is drawn its barrier covers the opener,
    // so a later request comes from inside the task and is another task.
    id: (context, ModalKind.task, _taskTurn),
  );
}

/// Pushes the one route of a task, and keeps it under [sessionKey] while it is
/// open when it has one.
Future<T?> _pushTask<T>(
  BuildContext context, {
  required TaskSize size,
  required WidgetBuilder builder,
  Object? sessionKey,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = _TaskRoute<T>(
    size: size,
    builder: builder,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    themes: InheritedTheme.capture(from: context, to: navigator.context),
    container: _containerFor(size, context),
  );
  if (sessionKey != null) {
    _openTasks[sessionKey] = route;
    unawaited(
      route.popped.whenComplete(() {
        if (identical(_openTasks[sessionKey], route)) {
          _openTasks.remove(sessionKey);
        }
      }),
    );
  }
  return navigator.push(route);
}

class _TaskRoute<T> extends PopupRoute<T> {
  _TaskRoute({
    required this.size,
    required this.builder,
    required this.barrierLabel,
    required this.themes,
    required this.container,
  }) : session = TaskSession(size);

  final TaskSize size;
  final WidgetBuilder builder;
  final CapturedThemes themes;
  final TaskSession session;

  /// The container shown now; the scrim follows it.
  _TaskContainer container;

  @override
  void install() {
    super.install();
    _tasksOnScreen++;
    _tellTaskShown();
  }

  /// Ends the turn as the task closes, before its caller hears the answer: a
  /// body that closes its task and opens the next in one step gets the next.
  @override
  void didComplete(T? result) {
    _taskTurn++;
    super.didComplete(result);
  }

  @override
  void dispose() {
    _tasksOnScreen--;
    _tellTaskShown();
    super.dispose();
  }

  @override
  final String barrierLabel;

  @override
  bool get barrierDismissible => true;

  @override
  Color get barrierColor => switch (container) {
    _TaskContainer.sidePanel || _TaskContainer.halfPanel || _TaskContainer.widePanel => TaskSurfaceMetrics.sidePanelScrim,
    _TaskContainer.sheet || _TaskContainer.page || _TaskContainer.dialog => TaskSurfaceMetrics.modalScrim,
  };

  @override
  Duration get transitionDuration => TaskSurfaceMetrics.enter;

  @override
  Duration get reverseTransitionDuration => TaskSurfaceMetrics.exit;

  /// The animation a sheet's drag moves.
  AnimationController get sheetController => controller!;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => themes.wrap(_TaskPresenter(route: this));

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}

/// Shows the route's one body in the container of the current window, and
/// asks before a changed task is left.
class _TaskPresenter extends StatefulWidget {
  const _TaskPresenter({required this.route});

  final _TaskRoute<Object?> route;

  @override
  State<_TaskPresenter> createState() => _TaskPresenterState();
}

class _TaskPresenterState extends State<_TaskPresenter> {
  /// Moves the body, with its state and focus, from container to container.
  final GlobalKey _bodyKey = GlobalKey(debugLabel: 'task-body');

  _TaskRoute<Object?> get _route => widget.route;

  /// Ends the turn once the first frame is out: from then on the barrier keeps
  /// the pointer, and the task the focus, away from the opener.
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _taskTurn++);
  }

  void _follow(_TaskContainer container) {
    if (_route.container == container) return;
    _route.container = container;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _route.isActive) _route.changedInternalState();
    });
  }

  /// The context the task was opened in is gone: the task goes with it,
  /// unasked (see the head of this file).
  void _contextChanged() {
    final navigator = _route.navigator;
    if (_route.isActive && navigator != null) navigator.removeRoute(_route);
  }

  /// A sheet dragged down: closes, or (kept after the question) comes back.
  Future<void> _sheetClosing() async {
    await Navigator.of(context).maybePop();
    if (mounted && _route.isActive) {
      await _route.sheetController.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    final container = _containerFor(_route.size, context);
    _follow(container);
    final body = KeyedSubtree(
      key: _bodyKey,
      child: Builder(builder: _route.builder),
    );
    return TaskSessionHost(
      session: _route.session,
      onContextChanged: _contextChanged,
      child: switch (container) {
        _TaskContainer.sheet => _sheet(body),
        _TaskContainer.dialog => _dialog(body),
        _TaskContainer.sidePanel => _sidePanel(body, width: TaskSurfaceMetrics.sidePanelWidth),
        _TaskContainer.halfPanel => _sidePanel(
          body,
          width: math.max(TaskSurfaceMetrics.halfPanelMinWidth, MediaQuery.sizeOf(context).width / 2),
        ),
        _TaskContainer.page => _page(body),
        _TaskContainer.widePanel => _sidePanel(
          TaskFills(child: body),
          width: math.min(
            TaskSurfaceMetrics.widePanelMaxWidth,
            MediaQuery.sizeOf(context).width * (1 - TaskSurfaceMetrics.widePanelPageShare),
          ),
        ),
      },
    );
  }

  Animation<double> get _curve =>
      CurvedAnimation(parent: _route.animation!, curve: Curves.easeOutCubic);

  /// Makes [surface] a window for a screen reader too, as [AppDialog] is one by itself: it says "dialog", each text in
  /// it keeps a node of its own, and a press between them does not reach the barrier, which would close the task.
  Widget _heard(Widget surface) => Semantics(
    role: SemanticsRole.dialog,
    container: true,
    explicitChildNodes: true,
    hitTestBehavior: SemanticsHitTestBehavior.opaque,
    child: surface,
  );

  Widget _sheet(Widget body) => Align(
    alignment: Alignment.bottomCenter,
    child: SlideTransition(
      position: Tween(
        begin: const Offset(0, 1),
        end: Offset.zero,
      ).animate(_route.animation!),
      child: _heard(
        BottomSheet(
          key: const ValueKey('task-sheet'),
          animationController: _route.sheetController,
          showDragHandle: true,
          onClosing: _sheetClosing,
          builder: (_) => body,
        ),
      ),
    ),
  );

  Widget _dialog(Widget body) => FadeTransition(
    opacity: _curve,
    child: AppDialog(
      key: const ValueKey('task-dialog'),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: _route.size == TaskSize.wide ? TaskSurfaceMetrics.wideDialogMaxWidth : TaskSurfaceMetrics.dialogMaxWidth,
        ),
        child: body,
      ),
    ),
  );

  /// The whole window: the task is the page.
  Widget _page(Widget body) => FadeTransition(
    opacity: _curve,
    child: SizedBox.expand(
      child: _heard(
        Material(
          key: const ValueKey('task-page'),
          child: SafeArea(bottom: false, child: TaskFills(child: body)),
        ),
      ),
    ),
  );

  Widget _atTop(Widget body) => SafeArea(
    left: false,
    right: false,
    child: Align(alignment: Alignment.topCenter, child: body),
  );

  Widget _sidePanel(Widget body, {required double width}) {
    final from = Directionality.of(context) == TextDirection.rtl ? -1.0 : 1.0;
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: SlideTransition(
        position: Tween(
          begin: Offset(from, 0),
          end: Offset.zero,
        ).animate(_curve),
        // a task of Me stands in the panel every other thing of Me opens in
        child: Theme.of(context).extension<MeTokens>() != null
            ? _heard(MeSidePanel(key: const ValueKey('task-side-panel'), width: width, child: _atTop(body)))
            : SizedBox(
                width: width,
                height: double.infinity,
                child: _heard(
                  Material(
                    key: const ValueKey('task-side-panel'),
                    elevation: TaskSurfaceMetrics.sidePanelElevation,
                    child: _atTop(body),
                  ),
                ),
              ),
      ),
    );
  }
}
