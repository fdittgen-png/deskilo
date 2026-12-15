// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'loading_view.dart';
import 'open_modal.dart';

const _grace = Duration(milliseconds: 100);
const _readLimit = Duration(seconds: 30);

/// A temporary route takes focus and shields the background during a read.
/// Back/Escape cancels presentation. A late read never pops a newer route.
/// Null means cancelled, while (null,) is a completed read of a missing record.
Future<(T,)?> prepareModal<T>(
  BuildContext context, {
  required Future<T> Function() read,
  required bool Function() stillCurrent,
  required String loadingLabel,
}) => openModal<(T,)>(
  context,
  () => _prepare<T>(context, read, stillCurrent, loadingLabel),
  id: #preparingModal,
  shareResult: false,
  preparing: true,
);

Future<(T,)?> _prepare<T>(
  BuildContext context,
  Future<T> Function() read,
  bool Function() stillCurrent,
  String loadingLabel,
) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final source = ModalRoute.of(context);
  final visible = ValueNotifier(false);
  final barrier = RawDialogRoute<void>(
    barrierDismissible: false,
    barrierColor: Colors.transparent,
    transitionDuration: Duration.zero,
    requestFocus: true,
    pageBuilder: (context, animation, secondary) => CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).pop(),
      },
      child: Focus(
        autofocus: true,
        child: ValueListenableBuilder<bool>(
          valueListenable: visible,
          builder: (context, show, child) => !show
              ? const SizedBox.expand()
              : ColoredBox(
                  color: Theme.of(context).colorScheme.scrim.withValues(alpha: 0.08),
                  child: Semantics(label: loadingLabel, liveRegion: true, child: const LoadingView()),
                ),
        ),
      ),
    ),
  );
  final closed = navigator.push<void>(barrier);
  final delay = Timer(_grace, () => visible.value = true);
  bool valid() => context.mounted && navigator.mounted && (source?.isActive ?? true) && stillCurrent();
  final watch = Timer.periodic(const Duration(milliseconds: 250), (_) {
    if (navigator.mounted && barrier.isActive && !valid()) navigator.removeRoute(barrier);
  });
  try {
    final answer = await Future.any<(T,)?>(
      [closed.then<(T,)?>((_) => null), Future<T>.sync(read).timeout(_readLimit).then((value) => (value,))],
    );
    return barrier.isCurrent && valid() ? answer : null;
  } finally {
    delay.cancel();
    watch.cancel();
    if (navigator.mounted && barrier.isActive) navigator.removeRoute(barrier);
    unawaited(barrier.completed.then((_) => visible.dispose()));
  }
}
