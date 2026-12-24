// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The recorder's live layer over the app. The sign that a task is being
// recorded, with pause/resume and stop in reach on every screen, comes from the
// package deskilo_task_guide_ui (RecordingBar).
//
// It sits in the MaterialApp builder, above the navigator, so it is on
// every route. RecorderFrame (recorder_gate.dart) puts it there once the
// recorder was opened or a guide started, so it stays out of the start of the
// app; it never awaits, and it renders nothing extra while no recording is live.
//
// It also tells the recorder where the person went: an instrumented
// screen says nothing here (its seams speak), a protected screen leaves
// one "excluded" marker, any other screen a visible "cannot describe"
// step (route_classification.dart).
//
// #1867 — it also carries the live guide (guide_host.dart): while a guide
// is open the same layer mounts, so the capture it owns tells the guide
// what happens on every screen, recording or not.

import 'dart:async';

import 'package:deskilo_task_guide_ui/recording_bar.dart';
import 'package:deskilo_task_guide_ui/recording_ports.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/observe/task_observer.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../application/app_recorder.dart';
import '../../application/recorder_listener.dart';
import '../../domain/action_registry.dart' show uiRoutes;
import '../../domain/page_catalogue.dart';
import '../../providers/recorder_providers.dart';
import '../guide_host/guide_host.dart';
import '../recorder_addresses.dart' show taskRecorderRoute;
import '../route_classification.dart';
import '../ui_capture.dart';
import 'app_recording_words.dart';

/// The recorder's live layer over the app. It is there from the moment the
/// recorder is opened or a guide starts, on every page, so it is also where the
/// recorder listens to what the features report: only the app on the screen has
/// one, so a recording of the app behind the Demo hears nothing of the Demo.
class LiveIndicator extends ConsumerStatefulWidget {
  /// The layer over [child], which [router] steers.
  const LiveIndicator({super.key, required this.router, required this.child});

  final GoRouter router;
  final Widget child;

  @override
  ConsumerState<LiveIndicator> createState() => _LiveIndicatorState();
}

/// Mounts the capture and the layers over the app, tells the recorder which
/// page is open, and does what the bar of the recording is asked.
class _LiveIndicatorState extends ConsumerState<LiveIndicator>
    implements RecordingCommands {
  String? _lastPath;

  /// #2142 — the screen on top is protected or the recorder's own: the
  /// generic layer notes nothing there.
  bool _quiet = false;

  late final void Function() _stopListening;

  late final UiCapture _capture = UiCapture(
    controller: () => ref.read(recorderControllerProvider),
    protectedNow: () => _quiet,
  );

  @override
  void initState() {
    super.initState();
    // Asked at each report: a guide alone creates no recorder for them.
    _stopListening = taskObserver.listen(
      RecorderListener(
        () => ref.exists(recorderControllerProvider)
            ? ref.read(recorderControllerProvider)
            : null,
      ),
    );
    widget.router.routerDelegate.addListener(_onRoute);
    _capture.attach();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onRoute();
    });
  }

  @override
  void didUpdateWidget(LiveIndicator old) {
    super.didUpdateWidget(old);
    if (!identical(old.router, widget.router)) {
      old.router.routerDelegate.removeListener(_onRoute);
      widget.router.routerDelegate.addListener(_onRoute);
    }
  }

  @override
  void dispose() {
    _stopListening();
    widget.router.routerDelegate.removeListener(_onRoute);
    _capture.detach();
    super.dispose();
  }

  @override
  void open() => widget.router.push(taskRecorderRoute);

  @override
  void pause() => ref.read(recorderControllerProvider).pause();

  @override
  void resume() => ref.read(recorderControllerProvider).resume();

  @override
  Future<void> stop() async {
    await ref.read(recorderControllerProvider).stop();
    if (mounted) ref.invalidate(myRecordingsProvider);
  }

  void _onRoute() {
    try {
      // #1884 B — the TOP route, pushed ones included: the delegate's
      // configuration uri stays on the route a push was made from, so a
      // pushed protected screen went unmarked.
      if (widget.router.routerDelegate.currentConfiguration.isEmpty) return;
      final state = widget.router.state;
      final path = state.uri.path;
      final meTab = path == '/me' ? state.uri.queryParameters['tab'] : null;
      final location = path == '/me' ? '$path?tab=${meTab ?? 'home'}' : path;
      final controller = ref.read(recorderControllerProvider);
      final treatment = treatRoute(path);
      _quiet = treatment is Protected || treatment is RecorderScreen;
      // Opening the recorder to annotate a task must preserve the task's form.
      if (treatment is! RecorderScreen) {
        controller.setPage(
          path == '/me' && pageCatalogue.holds(location)
              ? location
              : state.fullPath,
        );
      } else if (controller.currentPage == null) {
        final base = widget.router.routerDelegate.currentConfiguration;
        if (treatRoute(base.uri.path) is! RecorderScreen) {
          final tab = base.uri.queryParameters['tab'] ?? 'home';
          controller.setPage(
            base.uri.path == '/me' &&
                    pageCatalogue.holds('/me?tab=$tab')
                ? '/me?tab=$tab'
                : base.fullPath,
          );
        }
      }
      if (location == _lastPath) return;
      _lastPath = location;
      if (controller.state != RecorderState.recording) {
        // #1867 — a guide still hears which screen opened.
        final pattern = state.fullPath;
        if (taskObserver.followers != null &&
            !_quiet &&
            pattern != null &&
            uiRoutes.contains(pattern)) {
          scheduleMicrotask(() => _capture.screenOpened(pattern, meTab: meTab));
        }
        return;
      }
      // #2142 — every other screen is noted by its route PATTERN (never
      // the path, which may carry an id), unless it notes itself. After
      // the event that navigated, so the tap that led here comes first.
      final pattern = state.fullPath;
      scheduleMicrotask(() {
        switch (treatment) {
          case Instrumented(:final selfOpening) when !selfOpening:
          case Unrecorded() when pattern != null && uiRoutes.contains(pattern):
            _capture.screenOpened(pattern!, meTab: meTab);
          case Instrumented() || RecorderScreen():
            break;
          case Protected(:final category):
            controller.excluded(category);
          case Unrecorded():
            controller.unrecorded();
        }
      });
    } on Object catch (e, st) {
      TraceLogger.instance.warn(
        'recorder',
        'route not classified',
        stackTrace: st,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    _capture.words.localizations = context.l10n;
    // One shape whether live or not, so starting or stopping a recording
    // never rebuilds the app beneath it from scratch.
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _capture.controls.onPointerDown,
      onPointerUp: _capture.controls.onPointerUp,
      onPointerCancel: _capture.controls.onPointerCancel,
      child: Stack(
        children: [
          // A key that presses a control passes here, for the running guide.
          Actions(
            dispatcher: _capture.controls.guideListener.dispatcher,
            actions: const <Type, Action<Intent>>{},
            child: widget.child,
          ),
          Positioned.fill(child: GuideHostLayer(router: widget.router)),
          Positioned.fill(
            child: RecordingBar(
              status: ref.watch(recorderStatusProvider).value,
              words: AppRecordingWords(context.l10n),
              commands: this,
            ),
          ),
        ],
      ),
    );
  }
}
