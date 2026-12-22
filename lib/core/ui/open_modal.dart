// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4722 -- every dialog, sheet and picker opens once. A tap, a double click or a
// repeated Enter asks again for a modal that is still being prepared or is on
// screen; the second request is the first one: it gets the same answer and
// pushes nothing. This file is the only place that calls Flutter's modal
// openers, with app_sheet.dart (a sheet) and app_date_picker.dart (a date), each
// through [openModal] (test/lint/modal_once_test.dart).
//
// A modal's identity is its opener (the context it was asked from) and its kind,
// or an explicit id a caller gives (one per record, or one for an opener that
// prepares before it shows). The identity is held from the request until the
// modal closes, whatever it answers, a failure included: it is recorded before
// the opener runs, so an opener that asks for itself again is refused too, and
// what the opener awaits before the modal is shown (a read) is inside the hold. A different modal
// asked from inside an open one (a confirm inside a form) has another identity
// and opens.
import 'dart:async';

import 'package:flutter/material.dart';

import '../i18n/format_controller.dart' show appFormatOf;

/// What kind of modal is asked for: part of its default identity.
enum ModalKind { dialog, sheet, picker, menu, task }

/// One held identity: the answer its modal will give.
class _Hold {
  /// Null while the opener is still running, before it has returned a future.
  Future<Object?>? answer;

  /// What a repeated request hears: the held answer when [share], else null
  /// once the held modal has closed.
  Future<T?> repeat<T>({required bool share}) {
    final answer = this.answer;
    // the opener itself is asking: waiting for its own answer would never end
    if (answer == null) return Future.value();
    if (!share) return answer.then((_) => null, onError: (Object _) => null);
    return answer is Future<T?> ? answer : answer.then((value) => value is T ? value : null);
  }
}

final Map<Object, _Hold> _held = {};

/// Opens what [open] shows, once per identity: [id] when given, else the
/// [context] it is asked from with its [kind]. While that identity is held, a
/// request runs nothing and answers the held request's future.
///
/// With [shareAnswer] false a repeated request hears null once the held modal
/// has closed, as if it had been cancelled: for a modal whose callers act on
/// the answer, so one answer is acted on once.
Future<T?> openModal<T>(
  BuildContext context,
  Future<T?> Function() open, {
  ModalKind kind = ModalKind.dialog,
  Object? id,
  bool shareAnswer = true,
}) {
  final identity = id ?? (context, kind);
  final held = _held[identity];
  if (held != null) return held.repeat<T>(share: shareAnswer);
  final hold = _held[identity] = _Hold();
  final Future<T?> opened;
  try {
    hold.answer = opened = open();
  } finally {
    // an opener that throws before it returns holds nothing: its failure is the caller's
    if (hold.answer == null) _held.remove(identity);
  }
  // Freed before the caller hears the answer, so it may open the same modal
  // again at once. The caller still sees a failure through its own future.
  unawaited(opened.then<void>((_) => _held.remove(identity), onError: (Object _) => _held.remove(identity)));
  return opened;
}

/// [showDialog] through the gate, with the parameters the app gives it: opened once.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Object? id,
}) => openModal<T>(
  context,
  () => showDialog<T>(context: context, builder: builder, barrierDismissible: barrierDismissible),
  id: id,
);

/// [showTimePicker] through the gate: the same parameters the app gives it, opened once.
Future<TimeOfDay?> showAppTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
  String? helpText,
  Object? id,
}) => openModal<TimeOfDay>(
  context,
  () => showTimePicker(
    context: context,
    initialTime: initialTime,
    helpText: helpText,
    // #5002 -- the dial follows the person's clock (their choice, or the business's convention), not the device's
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: !appFormatOf(context).twelveHourClock),
      child: child!,
    ),
  ),
  kind: ModalKind.picker,
  id: id,
);
