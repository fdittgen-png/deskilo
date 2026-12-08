// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4731 T2 -- form timings, composed where the session, the business, the settings, the router and the installation's
// client meet. They run only while somebody is signed in, never in the Demo, only where the business turned
// `performanceTraces` on, and only while the person's Privacy switch allows error reports (the server checks the
// feature again, 1127). Rebuilt when any of those changes, so switching one off stops the measuring at once.
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../core/app_info.dart';
import '../core/demo/demo_entry.dart';
import '../core/instance/schema_compatibility.dart';
import '../core/settings/active_settings.dart';
import '../core/settings/setting_defaults.g.dart';
import '../core/time/clock.dart';
import '../core/trace/timings/timing_hooks.dart';
import '../core/trace/timings/timing_recorder.dart';
import '../core/trace/timings/timing_sender.dart';
import '../core/trace/trace_logger.dart';
import '../core/trace/trace_report_device.dart';
import '../features/auth/providers/auth_providers.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/providers/operation_context_providers.dart'
    show selectedWorkspaceClientProvider;
import '../features/workspace/providers/workspace_providers.dart'
    show currentWorkspaceProvider, enabledFeaturesSyncProvider;
import 'router.dart';
import 'trace_reporting_wiring.dart';

/// The trace area this measuring writes its own lines under.
const timingArea = 'trace-timing';

/// Where the spans go: the business's installation.
@visibleForTesting
final timingSubmitProvider = Provider<TimingSubmit>((ref) {
  final SupabaseClient client = ref.watch(selectedWorkspaceClientProvider);
  return (spaceId, meta, rows) async =>
      '${await client.rpc<Object?>('submit_trace_timings_v1', params: {'p_space_id': spaceId, 'p_meta': meta, 'p_rows': rows})}';
});

/// Whether form timings are measured now, and for which business; null while they are off.
@visibleForTesting
final timingSpaceProvider = Provider<String?>((ref) {
  final signedIn = ref.watch(authStateProvider).value != null;
  final demo = ref.watch(demoEntryProvider);
  // Until the switch is read nothing is measured: off is the safe side of unknown.
  final allowed = ref.watch(traceReportsSwitchProvider).value ?? false;
  final on = ref
      .watch(enabledFeaturesSyncProvider)
      .contains(WorkspaceFeature.performanceTraces);
  if (!signedIn || demo || !allowed || !on) return null;
  return ref.watch(currentWorkspaceProvider.select((w) => w.value?.id));
});

/// What the app reports to its installation: the errors (#4416) and the form timings (#4731), watched by the
/// composition root as one.
final diagnosticsReportingProvider = Provider<void>((ref) {
  ref
    ..watch(traceReportingProvider)
    ..watch(timingReportingProvider);
});

/// Builds to nothing while form timings are off.
final timingReportingProvider = Provider<void>((ref) {
  final spaceId = ref.watch(timingSpaceProvider);
  if (spaceId == null) return;
  final settings = ref.watch(platformSettingsProvider).value;
  int setting(String key, int registryDefault) =>
      settings != null && settings.definitions.containsKey(key)
      ? settings.read<int>(key)
      : registryDefault;
  final clock = ref.read(clockProvider);
  final trace = ref.read(traceLoggerProvider);
  final recorder = TimingRecorder(
    now: clock.now,
    minMs: () =>
        setting('trace.timing_min_ms', SettingDefaults.traceTimingMinMs),
  );
  final launch = _launchId();
  final store = ref.read(traceReportDeviceStoreProvider);
  Future<Map<String, Object>> meta() async => {
    'device_id': await store.deviceId(),
    'launch_id': launch,
    'app_version': await ref.read(appVersionProvider.future),
    'schema_version': requiredSchemaVersion,
    'platform': kIsWeb ? 'web' : defaultTargetPlatform.name.toLowerCase(),
  };
  final sender = TimingSender(
    recorder: recorder,
    send: (rows) async =>
        ref.read(timingSubmitProvider)(spaceId, await meta(), rows),
    batchMax: () => setting(
      'trace.timings_batch_max',
      SettingDefaults.traceTimingsBatchMax,
    ),
    warn: (message, [error, stack]) =>
        trace.warn(timingArea, message, error: error, stackTrace: stack),
  );
  // the form open: the pattern the router matched, never the ids in it; its first frame closes its showing
  final router = ref.read(routerProvider);
  void opened() {
    final pattern = router.routerDelegate.currentConfiguration.fullPath;
    if (pattern.isEmpty) return;
    recorder.open(pattern);
    SchedulerBinding.instance.addPostFrameCallback((_) => recorder.shown());
  }

  // a slow frame: its slower part, when it took longer than the shortest kept
  void frames(List<FrameTiming> timings) {
    for (final t in timings) {
      final ms = t.totalSpan.inMilliseconds;
      if (ms >= recorder.minMs()) {
        recorder.frame(
          t.buildDuration > t.rasterDuration ? 'build' : 'raster',
          ms,
        );
      }
    }
  }

  TimingHooks.recorder = recorder;
  router.routerDelegate.addListener(opened);
  SchedulerBinding.instance.addTimingsCallback(frames);
  opened();
  ref.onDispose(() {
    router.routerDelegate.removeListener(opened);
    SchedulerBinding.instance.removeTimingsCallback(frames);
    sender.dispose();
    if (identical(TimingHooks.recorder, recorder)) TimingHooks.recorder = null;
  });
});

/// A launch's own id: random, never derived from the device or the person.
String _launchId() {
  final r = Random.secure();
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  return 'launch-${List.generate(16, (_) => chars[r.nextInt(chars.length)]).join()}';
}
