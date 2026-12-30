// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../core/cache/cache_store.dart';
import '../core/time/clock.dart';
import '../core/trace/trace_logger.dart';
import '../features/auth/providers/auth_providers.dart';
import '../features/plan/domain/level.dart';
import '../features/plan/providers/floor_plan_providers.dart';
import '../features/reservations/providers/reservation_providers.dart';
import '../features/workspace/providers/workspace_clock_providers.dart' show workspaceClockProvider;
import '../features/workspace/providers/workspace_providers.dart';

part 'boot.g.dart';

/// Overall cap on the warm-up: a slow or broken backend may only ever
/// DELAY the app by this much — the screens keep their own loading and
/// error states as the fallback.
const Duration _bootBudget = Duration(seconds: 6);

/// Warm-up of everything the first screen needs (field request: the
/// user must never watch the form being constructed). The boot splash
/// stays up until this resolves; each step is failure-proof, so boot
/// can be slow but never stuck or fatal.
@Riverpod(keepAlive: true)
Future<void> bootReady(Ref ref) async {
  final started = DateTime.now(); // how long the start took, not a time of the business
  try {
    await _warm(ref).timeout(_bootBudget);
  } on Object catch (e, st) {
    // Purely a warm-up — the app opens regardless and the screens
    // surface their own errors; still traced for diagnosis.
    TraceLogger.instance
        .warn('boot', 'warm-up incomplete', error: e, stackTrace: st);
  }
  TraceLogger.instance.log(
    TraceLevel.info,
    'boot',
    'warm-up finished in ${DateTime.now().difference(started).inMilliseconds} ms',
  );
  // Bounded cache eviction after boot (the tankstellen 3×TTL rule) —
  // never on the critical path, failures only trace.
  unawaited(
    ref.read(cacheStoreProvider).evictExpired().then((evicted) {
      if (evicted > 0) {
        TraceLogger.instance
            .log(TraceLevel.info, 'cache', 'evicted $evicted stale entries');
      }
    }).catchError((Object e, StackTrace st) {
      TraceLogger.instance
          .warn('cache', 'eviction failed', error: e, stackTrace: st);
    }),
  );
}

Future<void> _warm(Ref ref) async {
  // Individual steps never throw out of the warm-up: a failed piece just
  // loads late behind its screen's own state.
  Future<void> tolerant(Future<Object?> future) =>
      future.then<void>((_) {}, onError: (Object e, StackTrace st) {
        TraceLogger.instance.warn('boot', 'warm-up step skipped: $e');
      });

  // Auth first — everything below depends on the session.
  await tolerant(ref.read(authStateProvider.future));
  // The active workspace decides what home shows; null (signed out or
  // onboarding) means there is nothing more to warm.
  final workspace = await ref.read(currentWorkspaceProvider.future).catchError((Object e, StackTrace st) {
    // #5150 -- a warm-up only: home reads the workspace itself and says a failure.
    TraceLogger.instance.warn('boot', 'warm-up: workspace not read', error: e, stackTrace: st);
    return null;
  });
  if (workspace == null) return;

  // The Reserve hub's data, in parallel: levels then the plan of the first
  // level (the canvas), today's reservations (seat states), membership and
  // granularity (window chips and gates). #3102 — only the plan waits for
  // the levels; the rest no longer waits behind them.
  Future<void> levelsThenPlan() async {
    final levels = await ref.read(levelsProvider.future).catchError((Object e, StackTrace st) {
      // #5150 -- the Reserve hub reads the levels itself and says a failure; here the plan is just not warmed.
      TraceLogger.instance.warn('boot', 'warm-up: levels not read', error: e, stackTrace: st);
      return const <Level>[]; // empty-ok: a warm-up only, never shown; the Reserve hub reads the levels again
    });
    if (levels.isNotEmpty) {
      await tolerant(ref.read(floorPlanProvider(levels.first.id).future));
    }
  }

  // The day of the business: a test business may stand on a chosen date, which is read first. A real one is not asked about it.
  Future<void> bookingsOfToday() async {
    await tolerant(ref.read(workspaceClockProvider(workspace.id).future));
    final today = ref.read(businessDateOfProvider)(ref.read(clockProvider).now());
    await tolerant(ref.read(reservationsForDayProvider(dayKeyOf(today)).future));
  }

  await Future.wait([
    levelsThenPlan(),
    bookingsOfToday(),
    tolerant(ref.read(myMemberProvider.future)),
    tolerant(ref.read(bookingGranularityProvider.future)),
  ]);
}
