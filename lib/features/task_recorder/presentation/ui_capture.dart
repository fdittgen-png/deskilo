// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2142 — the generic layer's capture: what the person does on ANY
// screen, read passively and only while a recording is live.
//
//   * a tap: the innermost control that handles taps under the pointer,
//     named by its nearest string key from the generated vocabulary (or
//     the key's pattern), labelled by the first of the app's OWN words it
//     shows; never coordinates, never text that is not an app message;
//   * a field left: the text field that lost focus, named the same way,
//     labelled by its decoration; its value is never read;
//   * a guarded command: an attempt before runGuarded's action and its
//     real result after (core/trace/guarded.dart's watcher);
//   * a window (dialog, sheet, menu) pushed or popped on the root
//     navigator.
//
// A screen's own seam wins: a tap whose handler recorded a step itself,
// and a command a seam already attempted, are not noted twice. On a
// protected screen nothing is noted (its one excluded marker stands),
// and the recorder's own controls are never noted. Every call is
// guarded: the capture can fail, the app never does.
//
// #1867 — a running guide hears the same resolved names
// ([GuideEvents.sink]) while no recording is live: the guide follows
// what this layer already understands, and writes nothing anywhere.
import 'dart:async';

import 'package:deskilo_task_recording/step_values.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../core/trace/guarded.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/kit/page_title.dart';
import '../../../l10n/app_localizations.dart';
import '../application/booking_observation.dart' show errorObservation;
import '../application/recorder_controller.dart';
import '../domain/action_registry.dart';
import '../guide/guide_session.dart';
import 'guided_command.dart';
import 'toggle_capture.dart';
import 'ui_capture/guide_listener.dart';
import 'ui_capture/typed_text.dart';
import 'ui_capture/ui_key_names.dart';
import 'ui_capture/ui_tree.dart';
import 'ui_label_words.dart';
export 'ui_capture_observer.dart' show RecorderWindowObserver;

/// The live capture, while the recorder's indicator is mounted.
class UiCapture implements GuardedCommandWatcher {
  UiCapture({required this.controller, required this.protectedNow});

  /// The text typed on the pages of the app and not saved yet.
  final TypedText typedText = TypedText();

  /// Tells a running guide of controls and fields, in its own way.
  late final GuideListener guideListener = GuideListener(
    protectedNow: protectedNow,
  );

  /// The recorder, read when something happens (never kept warm).
  final RecorderController Function() controller;

  /// Whether the screen on top is protected or the recorder's own.
  final bool Function() protectedNow;

  /// The capture the window observer reports to, when one is live.
  static UiCapture? current;

  AppLocalizations? _l10n;
  Map<String, String>? _labelIndex;
  final Map<int, (Offset, Duration, String?)> _downs = {};
  FocusNode? _focused;
  String? _focusedPage;

  bool get _recording => controller().state == RecorderState.recording;

  /// A guide is being followed: it hears what happens (#1867).
  static GuideEventSink? get _guide => GuideEvents.sink;

  bool get _listening => _guide != null || _recording;

  /// The language labels are matched in; the index is rebuilt on change.
  AppLocalizations? get localizations => _l10n;

  set localizations(AppLocalizations l10n) {
    if (identical(l10n, _l10n)) return;
    _l10n = l10n;
    _labelIndex = null;
  }

  void attach() {
    current = this;
    guardedCommandWatcher = this;
    FocusManager.instance.addListener(_onFocus);
    // The app is only just being built around this: look after the frame.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => typedText.focused(FocusManager.instance.primaryFocus),
    );
    guideListener.attach();
  }

  void detach() {
    if (identical(current, this)) current = null;
    if (identical(guardedCommandWatcher, this)) guardedCommandWatcher = null;
    FocusManager.instance.removeListener(_onFocus);
    guideListener.detach();
  }

  // ── names ───────────────────────────────────────────────────────────

  /// The app message [text] is, by key; null for anything else.
  String? labelKeyOf(String? text) {
    final l10n = _l10n;
    if (text == null || l10n == null || !uiLabelsLoaded) return null;
    final index = _labelIndex ??= () {
      final out = <String, String>{};
      for (final key in uiLabelKeys) {
        final words = uiLabel(l10n, key);
        if (words != null && words.trim().isNotEmpty) {
          out.putIfAbsent(words.trim(), () => key);
        }
      }
      return out;
    }();
    return index[text.trim()];
  }

  /// A key as the recorder may name it: listed, its pattern, or a gap.
  static String nameOfKey(String? key) => nameOfUiKey(key);

  /// #1867 — the one mounted control the recorder would name [target], on the route on top; null otherwise.
  static Element? findControl(String target) => controlNamed(target);

  /// Whether a person sees more than one control named [target], so that only
  /// they can say which one is meant.
  static bool seesSeveral(String target) => controlsNamed(target).length > 1;

  // ── taps ────────────────────────────────────────────────────────────

  void onPointerDown(PointerDownEvent e) => _downs[e.pointer] = (
    e.position,
    e.timeStamp,
    _recording ? controller().currentPage : null,
  );

  void onPointerCancel(PointerCancelEvent e) => _downs.remove(e.pointer);

  void onPointerUp(PointerUpEvent e) {
    final down = _downs.remove(e.pointer);
    if (down == null) return;
    try {
      if ((e.position - down.$1).distance > kTouchSlop ||
          e.timeStamp - down.$2 > kLongPressTimeout ||
          !_listening ||
          protectedNow()) {
        return;
      }
      final hit = HitTestResult();
      WidgetsBinding.instance.hitTestInView(hit, e.position, e.viewId);
      guideListener.onPointer(hit);
      if (!_recording) return;
      final tap = _resolveTap(hit);
      if (tap == null) return;
      final c = controller();
      final before = c.status.stepCount;
      // After the tap's own handlers ran: a seam that noted the tap
      // itself wins, and nothing is noted twice.
      scheduleMicrotask(() {
        if (c.status.stepCount != before) return;
        final toggle = c.capturesValues ? tap.element : null;
        if (toggle == null || toggleStateOf(toggle) == null) {
          c.record(
            RecorderActions.uiTap,
            target: tap.target,
            page: down.$3,
            payload: {'label': ?tap.label},
          );
          return;
        }
        // A switch, a checkbox or a chip: its new state is known once the
        // frame that applies the tap has been built.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          try {
            if (c.status.stepCount != before) return;
            final on = toggle.mounted ? toggleStateOf(toggle) : null;
            c.record(
              RecorderActions.uiTap,
              target: tap.target,
              page: down.$3,
              payload: {'label': ?tap.label},
              values: on == null
                  ? StepValues.none
                  : StepValues.of({'checked': on}),
            );
          } on Object catch (err, st) {
            TraceLogger.instance.warn(
              'recorder',
              'tap not noted',
              stackTrace: st,
            );
          }
        });
      });
    } on Object catch (err, st) {
      TraceLogger.instance.warn('recorder', 'tap not noted', stackTrace: st);
    }
  }

  /// The control a recording notes for the pointer over [result].
  ({String target, String? label, Element? element})? _resolveTap(
    HitTestResult result,
  ) {
    // A switch, a checkbox or a chip has no tap detector of its own that
    // this finds; while a recording captures values their tap is noted too,
    // because their new state is exactly such a value.
    final element =
        tappedElement(result) ??
        (controller().capturesValues
            ? toggleElementAt(result)
            : null);
    if (element == null) return null;
    final keyed = keyedAncestor(element);
    final key = keyed?.key;
    if (isRecorderControlKey(key)) return null;
    return (
      target: nameOfKey(key),
      label: _labelWithin(keyed?.element ?? element) ?? _labelAbove(element),
      element: element,
    );
  }

  /// The first app message shown inside [root].
  String? _labelWithin(Element root) {
    String? label;
    var seen = 0;
    walkElements((e) {
      label ??= labelKeyOf(textOfWidget(e.widget));
      return label == null && ++seen < 400;
    }, from: root);
    return label;
  }

  /// A tooltip or semantics label just above [from] (an icon button's).
  String? _labelAbove(Element from) {
    String? label;
    var steps = 0;
    from.visitAncestorElements((e) {
      label = labelKeyOf(textOfWidget(e.widget));
      return label == null && ++steps < 12;
    });
    return label;
  }

  // ── fields ──────────────────────────────────────────────────────────

  void _onFocus() {
    try {
      final left = _focused;
      final page = _focusedPage;
      _focusedPage = _recording ? controller().currentPage : null;
      _focused = FocusManager.instance.primaryFocus;
      typedText.focused(_focused);
      final context = left?.context;
      if (identical(left, _focused) || context == null || !context.mounted) {
        return;
      }
      if (!_listening || protectedNow()) return;
      final field = context.findAncestorWidgetOfExactType<EditableText>();
      if (field == null) return;
      final element = context as Element;
      if (left != null) guideListener.onFieldLeft(left, element);
      if (!_recording) return;
      final keyed = keyedAncestor(element, control: false);
      if (isRecorderControlKey(keyed?.key)) return;
      final decoration = context
          .findAncestorWidgetOfExactType<TextField>()
          ?.decoration;
      final label =
          labelKeyOf(decoration?.labelText) ?? labelKeyOf(decoration?.hintText);
      final c = controller();
      // What was typed — only when the person started this recording to
      // capture values, and never for a field that hides what is typed or
      // that holds a secret, a payment or a personal contact (step_values).
      var values = StepValues.none;
      if (c.capturesValues) {
        final key = keyed?.key;
        values = StepValues.of({
          'value': valueOfField(
            field.controller.text,
            obscure: field.obscureText,
            hints: field.autofillHints ?? const [],
            numeric: field.keyboardType.index == TextInputType.number.index,
            key: key,
            label: decoration?.labelText ?? decoration?.hintText,
          ),
        });
      }
      c.record(
        RecorderActions.uiCommitField,
        target: nameOfKey(keyed?.key),
        page: page,
        payload: {'label': ?label},
        values: values,
      );
    } on Object catch (err, st) {
      TraceLogger.instance.warn('recorder', 'field not noted', stackTrace: st);
    }
  }

  // ── screens and windows ─────────────────────────────────────────────

  /// A screen was opened: its route pattern and, after the frame that
  /// shows it, the app message its bar carries.
  void screenOpened(String pattern, {String? meTab}) {
    if (!_listening) return;
    _guide?.action(RecorderActions.uiOpenScreen, target: pattern);
    if (!_recording) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        controller().record(
          RecorderActions.uiOpenScreen,
          target: pattern,
          page: pattern == '/me' && meTab != null ? '/me?tab=$meTab' : null,
          payload: {'label': ?_visibleTitle(), 'me_tab': ?meTab},
        );
      } on Object catch (err, st) {
        TraceLogger.instance.warn(
          'recorder',
          'screen not noted',
          stackTrace: st,
        );
      }
    });
  }

  String? _visibleTitle() {
    String? label;
    var seen = 0;
    walkElements((e) {
      final w = e.widget;
      if (w is AppBar && w.title != null) {
        final route = ModalRoute.of(e);
        if (route == null || route.isCurrent) {
          label ??= labelKeyOf(pageNameOf(w.title));
        }
      }
      return label == null && ++seen < 20000;
    }, skip: (w) => w is TickerMode && !w.enabled);
    return label;
  }

  void windowChanged({required bool opened}) {
    try {
      if (!_listening || protectedNow()) return;
      final action = opened
          ? RecorderActions.uiOpenWindow
          : RecorderActions.uiCloseWindow;
      _guide?.action(action);
      if (!_recording) return;
      controller().record(action);
    } on Object catch (err, st) {
      TraceLogger.instance.warn('recorder', 'window not noted', stackTrace: st);
    }
  }

  // ── guarded commands ────────────────────────────────────────────────

  @override
  Object? started(String domain, String message) {
    try {
      final target = uiCommandMessages.contains(message) ? message : null;
      // #1867 — a guide hears the attempt and, later, its real result.
      final guide = protectedNow() ? null : _guide;
      final guideToken = guide?.action(
        RecorderActions.uiCommand,
        target: target,
      );
      final c = controller();
      final OperationToken? token =
          c.state != RecorderState.recording ||
              protectedNow() ||
              c.awaitingOutcome
          ? null
          : c.attempt(RecorderActions.uiCommand, target: target);
      if (guide == null) return token;
      return GuidedCommand(guide, token, guideToken);
    } on Object catch (err, st) {
      TraceLogger.instance.warn(
        'recorder',
        'command not noted',
        stackTrace: st,
      );
      return null;
    }
  }

  @override
  void ended(Object token, {Object? error, bool pending = false}) {
    try {
      if (error == null) typedText.saved();
      final OperationToken? recorded;
      GuideEventSink? guide;
      Object? guideToken;
      switch (token) {
        case GuidedCommand(
          guide: final g,
          token: final t,
          guideToken: final gt,
        ):
          guideToken = gt;
          guide = g;
          recorded = t;
        case OperationToken():
          recorded = token;
        default:
          return;
      }
      final ({String outcome, Map<String, Object?> payload}) o;
      if (pending) {
        o = (outcome: RecorderOutcomes.commandPending, payload: const {});
      } else if (error != null) {
        o = errorObservation(
          error,
          refused: RecorderOutcomes.commandRefused,
          unknown: RecorderOutcomes.commandUnknown,
        );
      } else {
        o = (outcome: RecorderOutcomes.commandDone, payload: const {});
      }
      // Only the guide that saw the attempt, if it still runs.
      if (guide != null && identical(GuideEvents.sink, guide)) {
        guide.outcome(o.outcome, token: guideToken);
      }
      if (recorded != null) {
        controller().outcome(recorded, o.outcome, payload: o.payload);
      }
    } on Object catch (err, st) {
      TraceLogger.instance.warn('recorder', 'result not noted', stackTrace: st);
    }
  }
}
