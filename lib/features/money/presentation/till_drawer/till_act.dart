// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4626 -- a till's act (open, pay in or out, count and close, the TSE) reads from the server before its sheet opens. A
// second tap while the act runs opens nothing more; a read that fails is said where the person tapped, with Try again.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/cache/read_failure.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';

/// The acts running now in each app (its provider container), by till and act: one at a time each.
final Expando<Set<String>> _runningIn = Expando('till acts running');

/// Runs [act] under [key] (the till and the act) unless it already runs; a failure is said with a way to try again.
Future<void> runTillAct(BuildContext context, String key, Future<void> Function() act) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final running = _runningIn[container] ??= <String>{};
  if (!running.add(key)) return;
  try {
    await act();
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'a till act could not read what it needs', error: e, stackTrace: st);
    if (!context.mounted) return;
    final l10n = context.l10n;
    AppSnack.error(context, switch (classifyReadFailure(e)) {
      ReadFailure.transient => l10n.readStateOffline,
      ReadFailure.denied => l10n.readStateDenied,
      ReadFailure.other => l10n.readStateFailed,
    }, action: SnackBarAction(key: ValueKey('till-act-retry-$key'), label: l10n.commonRetry, onPressed: () => runTillAct(context, key, act)));
  } finally {
    running.remove(key);
  }
}
