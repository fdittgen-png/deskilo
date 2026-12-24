// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1865 — how the app holds its one task recorder.
//
// The controller lives for the whole run (keepAlive) and is created
// lazily, the first time the recorder screen asks for it. Nothing on the
// start-up path reads it: the indicator only listens to its status once
// it exists, so the first frame never waits on the recorder (#2033).
//
// The scope a recording belongs to is the installation, the signed-in
// account and the active workspace, as one digest. When any of them
// changes, the live recording ends before anything of the new scope can
// enter it.

import 'package:deskilo_task_recording/recording_sink.dart';
import 'package:deskilo_task_recording/task_recording.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart' show FutureProvider, Provider;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/backend/backend_settings.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/trace_logger.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/recorder_controller.dart';
import '../data/guide_store.dart';
import '../data/recorder_log_backends.dart';
import '../data/recorder_store.dart';
import '../domain/stored_guide.dart';
import '../export/output_registry.dart';
import '../guide/guide_replay.dart';
import '../package/task_output.dart';

part 'recorder_providers.g.dart';

/// Where recordings are kept on this device: a file per recording, or
/// the browser's own storage.
@Riverpod(keepAlive: true)
RecorderLogBackend recorderLogBackend(Ref ref) =>
    kIsWeb ? PrefsRecorderLogBackend() : FileRecorderLogBackend();

/// The signed-in account's private recordings; null when signed out.
/// Kept alive with the recorder that reads it.
@Riverpod(keepAlive: true)
RecorderStore? recorderStore(Ref ref) {
  final account = ref.watch(currentAccountIdProvider);
  if (account == null || account.isEmpty) return null;
  return RecorderStore(
    backend: ref.watch(recorderLogBackendProvider),
    namespace: RecorderScope.accountNamespace(
      backendUrl: ref.watch(bootedBackendUrlProvider),
      userId: account,
    ),
    clock: ref.watch(clockProvider),
  );
}

/// The signed-in account's own guides on this device (the task wizard's
/// library); null when signed out.
@Riverpod(keepAlive: true)
GuideStore? guideStore(Ref ref) {
  final account = ref.watch(currentAccountIdProvider);
  if (account == null || account.isEmpty) return null;
  return GuideStore(
    backend: ref.watch(recorderLogBackendProvider),
    accountNamespace: RecorderScope.accountNamespace(
      backendUrl: ref.watch(bootedBackendUrlProvider),
      userId: account,
    ),
    now: ref.watch(clockProvider).now,
  );
}

/// The guides of the library, newest first.
@riverpod
Future<GuideLibrary> myGuides(Ref ref) async {
  final store = ref.watch(guideStoreProvider);
  if (store == null) return const GuideLibrary();
  return store.library();
}

/// The scope a new recording would belong to; null when signed out.
/// Kept alive with the recorder that listens to it.
@Riverpod(keepAlive: true)
RecorderScope? recorderScope(Ref ref) {
  final account = ref.watch(currentAccountIdProvider);
  if (account == null || account.isEmpty) return null;
  return RecorderScope.of(
    backendUrl: ref.watch(bootedBackendUrlProvider),
    userId: account,
  );
}

/// Whether this workspace lets its people record a task here. Kept alive
/// with the feature set it reads, so a running guide (#1867) can listen.
@Riverpod(keepAlive: true)
bool taskRecorderAvailable(Ref ref) => ref
    .watch(enabledFeaturesSyncProvider)
    .contains(WorkspaceFeature.taskRecorder);

/// The platform family a recording names. Never a device model.
RecordingPlatform _currentRecordingPlatform() {
  if (kIsWeb) return RecordingPlatform.web;
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => RecordingPlatform.android,
    TargetPlatform.iOS => RecordingPlatform.ios,
    TargetPlatform.macOS => RecordingPlatform.macos,
    TargetPlatform.windows => RecordingPlatform.windows,
    TargetPlatform.linux => RecordingPlatform.linux,
    TargetPlatform.fuchsia => RecordingPlatform.unknown,
  };
}

/// The one recorder of this run.
@Riverpod(keepAlive: true)
RecorderController recorderController(Ref ref) {
  final controller = RecorderController(
    sink: _AccountSink(() => ref.read(recorderStoreProvider)),
    platform: _currentRecordingPlatform(),
  );
  ref
    ..listen(recorderScopeProvider, (_, next) => controller.scopeChanged(next))
    ..onDispose(controller.dispose);
  return controller;
}

/// The recorder's status, for the indicator and the controls.
@Riverpod(keepAlive: true)
Stream<RecorderStatus> recorderStatus(Ref ref) async* {
  final controller = ref.watch(recorderControllerProvider);
  // The current status first: a listener that arrives mid-recording
  // must not wait for the next step to know.
  yield controller.status;
  yield* controller.changes;
}

/// Takes this account's expired recordings away, once after each start of the
/// app and again when another account signs in, and answers how many went. The
/// root of the app listens to it: a page that lists the recordings never
/// deletes. A storage that fails now is asked at the next start.
final expiredRecordingsGoneProvider = FutureProvider<int>((ref) async {
  final store = ref.watch(recorderStoreProvider);
  if (store == null) return 0;
  try {
    return await store.purgeExpired();
  } on Object catch (e, st) {
    TraceLogger.instance.warn(
      'recorder',
      'expired recordings stay for now (${e.runtimeType})',
      error: e, stackTrace: st,
    );
    return 0;
  }
});

/// This account's recordings on this device, newest first. It only reads.
@riverpod
Future<List<StoredRecording>> myRecordings(Ref ref) async {
  final store = ref.watch(recorderStoreProvider);
  if (store == null) return const <StoredRecording>[];
  return store.list();
}

/// Opens recordings in whichever account is signed in when Start is
/// pressed — never one chosen earlier.
class _AccountSink implements RecordingSink {
  _AccountSink(this._store);

  final RecorderStore? Function() _store;

  @override
  Future<RecordingWriter> begin(RecordingHeader header) {
    final store = _store();
    if (store == null) throw StateError('no account to record in');
    return store.begin(header);
  }
}

/// Whether the recorder was opened in this run. Until it was, the
/// indicator renders its child and nothing else, and reads nothing.
@Riverpod(keepAlive: true)
class RecorderOpened extends _$RecorderOpened {
  @override
  bool build() => false;

  void open() => state = true;
}

/// #1872 — the outputs the workbench offers. Capability-detected by each
/// generator, never workspace-gated.
@riverpod
List<TaskOutputGenerator> taskOutputGenerators(Ref ref) =>
    taskOutputGeneratorList();

/// The facts as the app has them now; null when signed out.
final guideReplayFactsProvider = Provider<GuideReplayFacts?>((ref) {
  final scope = ref.watch(recorderScopeProvider);
  if (scope == null) return null;
  final member = ref.watch(myMemberProvider);
  // On the way from one business to another the old one is still held as the
  // value: until the new one is there, the business is unknown.
  final workspace = ref.watch(currentWorkspaceProvider);
  final open = workspace.isLoading ? null : workspace.value;
  return GuideReplayFacts(
    accountDigest: scope.digest,
    workspaceId: open?.id,
    workspaceName: open?.name,
    featureOn: ref.watch(taskRecorderAvailableProvider),
    activeMember:
        member.isLoading ||
        !member.hasValue ||
        member.value?.status.name == 'active',
    actsForReservations: ref.watch(actsForReservationsProvider),
  );
});
