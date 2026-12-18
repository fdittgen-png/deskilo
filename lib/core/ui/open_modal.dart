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
// modal closes, whatever it answers, a failure included: what a caller awaits
// before the modal is shown (a read) is inside the hold. A different modal
// asked from inside an open one (a confirm inside a form) has another identity
// and opens.
import 'dart:async';

import 'package:flutter/material.dart';

import '../i18n/format_controller.dart' show appFormatOf;

/// What kind of modal is asked for: part of its default identity.
enum ModalKind { dialog, sheet, picker }

final Map<Object, Future<Object?>> _held = {};

/// Opens what [open] shows, once per identity: [id] when given, else the
/// [context] it is asked from with its [kind]. While that identity is held, a
/// request answers the held request's future and runs nothing.
Future<T?> openModal<T>(
  BuildContext context,
  Future<T?> Function() open, {
  ModalKind kind = ModalKind.dialog,
  Object? id,
}) {
  final identity = id ?? (context, kind);
  final held = _held[identity];
  if (held != null) {
    return held is Future<T?> ? held : held.then((answer) => answer is T ? answer : null);
  }
  // an opener that fails before it returns holds nothing: its failure is the caller's
  final opened = open();
  _held[identity] = opened;
  // The identity is freed when the modal closes, whatever it answers; the
  // caller still sees the failure through its own future.
  // (the callback returns nothing: returning the removed future would make whenComplete wait on it and rethrow a
  // failed modal's error, unhandled; the removed future is the caller's to await)
  unawaited(
    opened.then<void>((_) {}, onError: (Object _) {}).whenComplete(() {
      _held.remove(identity)?.ignore();
    }),
  );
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
