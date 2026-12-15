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

/// What kind of modal is asked for: part of its default identity.
enum ModalKind { dialog, sheet, picker }

final _presenting = <NavigatorState, Object>{};
final Map<Object, Future<Object?>> _held = {};

/// Opens what [open] shows, once per identity: [id] when given, else the
/// [context] it is asked from with its [kind]. While that identity is held, a
/// request answers the held request's future and runs nothing.
Future<T?> openModal<T>(
  BuildContext context,
  Future<T?> Function() open, {
  ModalKind kind = ModalKind.dialog,
  Object? id,
  bool presenting = false,
  bool preparing = false,
  bool shareResult = true,
}) {
  if (!context.mounted) return Future<T?>.value();
  final scope = Navigator.of(context, rootNavigator: true);
  final identity = (scope, id ?? (context, kind));
  final held = _held[identity];
  if (held != null) {
    if (!shareResult) return Future<T?>.value();
    return held is Future<T?> ? held : held.then((answer) => answer is T ? answer : null);
  }
  if (_presenting.containsKey(scope)) return Future<T?>.value();
  final result = Completer<T?>();
  _held[identity] = result.future;
  void releaseFrame() {
    if (identical(_presenting[scope], result)) _presenting.remove(scope);
  }

  if (preparing || presenting) _presenting[scope] = result;
  if (presenting && !preparing) {
    WidgetsBinding.instance.addPostFrameCallback((_) => releaseFrame());
  }

  Future<void> run() async {
    try {
      result.complete(await open());
    } on Object catch (error, stack) {
      result.completeError(error, stack);
    } finally {
      releaseFrame();
      _held.remove(identity);
    }
  }

  unawaited(run());
  return result.future;
}

/// Own the entire operation, including any write after a confirmation.
/// A second invocation must never consume the first invocation's approval.
Future<void> runModalAction(BuildContext context, Object id, Future<void> Function() action) =>
    openModal<void>(context, action, id: (#action, id), shareResult: false);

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
  presenting: true,
);

/// [showTimePicker] through the gate: the same parameters the app gives it, opened once.
Future<TimeOfDay?> showAppTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
  String? helpText,
  Object? id,
}) => openModal<TimeOfDay>(
  context,
  () => showTimePicker(context: context, initialTime: initialTime, helpText: helpText),
  kind: ModalKind.picker,
  id: id,
  presenting: true,
);
