// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person does on ANY screen of the host, read passively and only while
// a recording is live or a guide is followed:
//
//   * a tap: the innermost control that handles taps under the pointer, named
//     by its nearest string key or that key's pattern, labelled by the first
//     of the host's OWN words it shows; never coordinates, never other text;
//   * a field left: the text field that lost focus, named the same way,
//     labelled by its decoration; its value only where the person chose that;
//   * a command: an attempt before it runs and its real result after;
//   * a page opened, and a window opened or closed over it.
//
// The steps stand in the order of the task: the text a person typed, the button
// they pressed after it, the command it started. A screen's own report wins: a
// tap whose handler recorded a step itself, and a command that was already
// attempted, are not noted twice. On a protected page nothing is noted, and the
// recorder's own controls never are. Every call is guarded: the capture can
// fail, the host never does.
import 'dart:async';

import 'package:deskilo_task_recording/recorder_controller.dart';
import 'package:deskilo_task_recording/step_values.dart';
import 'package:deskilo_task_recording/task_log.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'capture_ports.dart';
import 'control_names.dart';
import 'guide_listener.dart';
import 'toggle_capture.dart';
import 'typed_text.dart';
import 'ui_tree.dart';

/// The payload field that holds the key of the words a control shows.
const String _label = 'label';

/// The live capture: the host tells it what happened, it names the control
/// and passes the step on, to the recorder and to who follows.
class ControlCapture {
  /// A capture that knows nothing of its host but what it is given here.
  ControlCapture({
    required this.controller,
    required this.follower,
    required this.protectedNow,
    required this.actions,
    required this.names,
    required this.words,
    required this.log,
  });

  /// The recorder, read when something happens (never kept warm).
  final RecorderController Function() controller;

  /// Who follows each control and page now, a running guide; null while
  /// nobody does.
  final ControlFollower? Function() follower;

  /// Whether the screen on top is protected or the recorder's own.
  final bool Function() protectedNow;

  /// What the host calls each thing a person can do.
  final CaptureActions actions;

  /// What the host calls its controls.
  final ControlNames names;

  /// The host's own words, the only ones a step may name.
  final ControlWords words;

  /// Where it is noted that something could not be captured.
  final TaskLog log;

  /// The text typed on the pages of the host and not saved yet.
  final TypedText typedText = TypedText();

  /// Tells a running guide of controls and fields, in its own way.
  late final GuideListener guideListener = GuideListener(
    follower: follower,
    protectedNow: protectedNow,
    actions: actions,
    names: names,
    log: log,
  );

  /// Where and when each pointer went down, and on which page.
  final Map<int, (Offset, Duration, String?)> _downs = {};
  FocusNode? _focused;
  String? _focusedPage;

  /// In which recording each field was found or noted last, and what it held.
  /// One that keeps the focus while its button is pressed, and is left after
  /// that, is one step.
  final Expando<(int, String)> _knownText = Expando();

  /// Notes the tap whose handlers are running, unless it is noted by then;
  /// null when none is waiting.
  VoidCallback? _tapInHand;

  bool get _recording => controller().state == RecorderState.recording;

  bool get _listening => follower() != null || _recording;

  /// Starts noting.
  void attach() {
    FocusManager.instance.addListener(_onFocus);
    // The host is only just being built around this: look after the frame.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => typedText.focused(FocusManager.instance.primaryFocus),
    );
    guideListener.attach();
  }

  /// Stops noting.
  void detach() {
    FocusManager.instance.removeListener(_onFocus);
    guideListener.detach();
  }

  // ── taps ────────────────────────────────────────────────────────────

  /// A pointer went down somewhere on the host.
  void onPointerDown(PointerDownEvent e) => _downs[e.pointer] = (
    e.position,
    e.timeStamp,
    _recording ? controller().currentPage : null,
  );

  /// The pointer was taken over by something else: it is no tap.
  void onPointerCancel(PointerCancelEvent e) => _downs.remove(e.pointer);

  /// A pointer was released: when it was a tap, the control is noted.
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
      final control = controlAt(hit);
      if (control == null) return;
      _noteFocusedField(next: control);
      _noteTap(control, page: down.$3);
    } on Object catch (_, st) {
      log.warn('tap_not_noted', stackTrace: st);
    }
  }

  /// Notes the tap on [element] after its own handlers ran: a screen that
  /// noted the tap itself wins, and nothing is noted twice. A command that a
  /// handler starts at once is noted after its tap: see [_noteCommand].
  void _noteTap(Element element, {required String? page}) {
    final keyed = keyedAncestor(element);
    if (names.isOwn(keyed?.key)) return;
    final label = _labelWithin(keyed?.element ?? element) ?? _labelAbove(element);
    final c = controller();
    final before = c.status.stepCount;
    void note([StepValues values = StepValues.none]) {
      _tapInHand = null;
      if (c.status.stepCount != before) return;
      c.record(
        actions.tap,
        target: names.nameOf(keyed?.key),
        page: page,
        payload: {_label: ?label},
        values: values,
      );
    }

    _tapInHand = note;
    scheduleMicrotask(() {
      if (!c.capturesValues || toggleStateOf(element) == null) {
        note();
        return;
      }
      // A switch, a checkbox or a chip: its new state is a value, and known
      // once the frame that applies the tap has been built.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          final on = element.mounted ? toggleStateOf(element) : null;
          note(on == null ? StepValues.none : StepValues.of({'checked': on}));
        } on Object catch (_, st) {
          log.warn('tap_not_noted', stackTrace: st);
        }
      });
    });
  }

  /// The key of the first message of the host shown inside [root].
  String? _labelWithin(Element root) {
    String? label;
    var seen = 0;
    walkElements((e) {
      label ??= words.keyOf(textOfWidget(e.widget));
      return label == null && ++seen < 400;
    }, from: root);
    return label;
  }

  /// A tooltip or semantics label just above [from] (an icon button's).
  String? _labelAbove(Element from) {
    String? label;
    var steps = 0;
    from.visitAncestorElements((e) {
      label = words.keyOf(textOfWidget(e.widget));
      return label == null && ++steps < 12;
    });
    return label;
  }

  // ── fields ──────────────────────────────────────────────────────────

  /// The focus moved: the field it left is noted.
  void _onFocus() {
    try {
      final left = _focused;
      final page = _focusedPage;
      _focusedPage = _recording ? controller().currentPage : null;
      _focused = FocusManager.instance.primaryFocus;
      typedText.focused(_focused);
      if (identical(left, _focused)) return;
      _findField(_focused?.context);
      final context = left?.context;
      if (context == null || !context.mounted) return;
      if (!_listening || protectedNow()) return;
      final field = context.findAncestorWidgetOfExactType<EditableText>();
      if (field == null) return;
      final element = context as Element;
      if (left != null) guideListener.onFieldLeft(left, element);
      if (_recording) _noteField(element, page: page);
    } on Object catch (_, st) {
      log.warn('field_not_noted', stackTrace: st);
    }
  }

  /// The person came to the field shown at [context]: what it holds now, they
  /// did not type.
  void _findField(BuildContext? context) {
    if (context == null || !context.mounted) return;
    final state = context.findAncestorStateOfType<EditableTextState>();
    if (state == null) return;
    _knownText[state] = (controller().epoch, _textOf(state.widget));
  }

  /// What [field] holds, without the blanks around it.
  String _textOf(EditableText field) => field.controller.text.trim();

  /// Notes the field the person is still in and goes on from: on a touch
  /// screen it keeps the focus while they press [next]. A press into the field
  /// itself is not going on.
  void _noteFocusedField({Element? next}) {
    final context = FocusManager.instance.primaryFocus?.context;
    if (context is! Element || !context.mounted) return;
    if (next != null && isWithin(context, next)) return;
    _noteField(context, page: _focusedPage);
  }

  /// Notes the field shown at [element], once for each text the person gave
  /// it. One left as it was found is no step: a reader would be asked for what
  /// nobody typed.
  void _noteField(Element element, {required String? page}) {
    final state = element.findAncestorStateOfType<EditableTextState>();
    final key = keyedAncestor(element, control: false)?.key;
    if (state == null || names.isOwn(key)) return;
    final field = state.widget;
    final c = controller();
    // A field nothing is known of in this recording counts as empty.
    final (epoch, known) = _knownText[state] ?? (c.epoch, '');
    final text = _textOf(field);
    if (text == (epoch == c.epoch ? known : '')) return;
    _knownText[state] = (c.epoch, text);
    final decoration = element
        .findAncestorWidgetOfExactType<TextField>()
        ?.decoration;
    final label =
        words.keyOf(decoration?.labelText) ?? words.keyOf(decoration?.hintText);
    // What was typed — only when the person started this recording to
    // capture values, and never for a field that hides what is typed or
    // that holds a secret, a payment or a personal contact (step_values).
    var values = StepValues.none;
    if (c.capturesValues) {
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
      actions.commitField,
      target: names.nameOf(key),
      page: page,
      payload: {_label: ?label},
      values: values,
    );
  }

  // ── pages and windows ───────────────────────────────────────────────

  /// A page was opened: its address [pattern] and, after the frame that shows
  /// it, the message its bar carries. [page] says where the step stands when
  /// the pattern alone does not, [payload] what else the host says of it.
  void screenOpened(
    String pattern, {
    String? page,
    Map<String, Object?> payload = const {},
  }) {
    if (!_listening) return;
    follower()?.step(actions.openScreen, target: pattern);
    if (!_recording) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        controller().record(
          actions.openScreen,
          target: pattern,
          page: page,
          payload: {_label: ?_visibleTitle(), ...payload},
        );
      } on Object catch (_, st) {
        log.warn('screen_not_noted', stackTrace: st);
      }
    });
  }

  /// The key of the title in the bar of the page on top.
  String? _visibleTitle() {
    String? label;
    var seen = 0;
    walkElements((e) {
      final w = e.widget;
      if (w is AppBar) {
        final title = w.title;
        final route = title == null ? null : ModalRoute.of(e);
        if (title != null && (route == null || route.isCurrent)) {
          label ??= words.keyOf(words.titleOf(title));
        }
      }
      return label == null && ++seen < 20000;
    }, skip: (w) => w is TickerMode && !w.enabled);
    return label;
  }

  /// A dialog, a sheet or a menu was opened or closed.
  void windowChanged({required bool opened}) {
    try {
      if (!_listening || protectedNow()) return;
      final action = opened ? actions.openWindow : actions.closeWindow;
      follower()?.step(action);
      if (!_recording) return;
      controller().record(action);
    } on Object catch (_, st) {
      log.warn('window_not_noted', stackTrace: st);
    }
  }

  // ── commands ────────────────────────────────────────────────────────

  /// A command is about to run, listed as [target] or as nothing the host
  /// lists. The answer is handed back in [commandEnded]; null when neither a
  /// recording nor a follower waits for the result.
  Object? commandStarted(String? target) {
    try {
      final typed = typedText.unsaved;
      final guide = protectedNow() ? null : follower();
      if (guide != null) guideListener.beforeCommand(typed: typed);
      final told = guide?.attempt(actions.command, target: target);
      final c = controller();
      final recorded =
          c.state != RecorderState.recording ||
              protectedNow() ||
              c.awaitingOutcome
          ? null
          : _noteCommand(target, typed: typed);
      if (guide == null && recorded == null) return null;
      return _Command(told, recorded);
    } on Object catch (_, st) {
      log.warn('command_not_noted', stackTrace: st);
      return null;
    }
  }

  /// Notes the command [target] after what the person did for it: the tap that
  /// starts it or, when the key of the keyboard sent what they [typed], the
  /// field they are still in.
  OperationToken? _noteCommand(String? target, {required bool typed}) {
    if (_tapInHand case final tap?) {
      tap();
    } else if (typed) {
      _noteFocusedField();
    }
    return controller().attempt(actions.command, target: target);
  }

  /// The command that was answered with [token] ended with [outcome]; the
  /// recording also keeps the categories in [payload].
  void commandEnded(
    Object token,
    String outcome, {
    Map<String, Object?> payload = const {},
  }) {
    if (token is! _Command) return;
    try {
      token.told?.call(outcome);
      final recorded = token.recorded;
      if (recorded != null) {
        controller().outcome(recorded, outcome, payload: payload);
      }
    } on Object catch (_, st) {
      log.warn('result_not_noted', stackTrace: st);
    }
  }
}

/// A command on its way, for those who wait for its result.
class _Command {
  /// The attempt as the follower and the recording know it.
  const _Command(this.told, this.recorded);

  /// Takes the outcome for the follower; null when it waits for none.
  final void Function(String outcome)? told;

  /// The recording's own token when one was live.
  final OperationToken? recorded;
}
