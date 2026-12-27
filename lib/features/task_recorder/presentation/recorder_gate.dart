// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The recorder as a separate download on the web, like the in-app help. Its
// pages, its live layer and its packages are one deferred library: the web
// app's first download leaves them out, and the first use fetches them once.
// On the other platforms a deferred library is part of the binary and the fetch
// completes at once.
//
// The one place that imports recorder_library.dart. What may be reached without
// it is listed in test/features/task_recorder/recorder_gate_test.dart.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/backend/backend_settings.dart';
import '../../../core/session/session_source.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/deferred_gate.dart';
import '../providers/recorder_alive.dart';
import '../providers/recordings_on_device.dart';
import 'recorder_library.dart' deferred as recorder;

bool _loaded = false;
Future<void>? _loading;

/// Fetches the recorder's library (once; a failed fetch is asked for again).
@visibleForTesting
Future<void> loadRecorder() async {
  // A flag, not the finished future: a future keeps the zone it completed in,
  // and a test's zone is gone by the next test.
  if (_loaded) return;
  try {
    await (_loading ??= recorder.loadLibrary());
    _loaded = true;
  } on Object {
    _loading = null;
    rethrow;
  }
}

/// How the recorder's library is fetched. Tests override it to hold or fail the
/// fetch; an override that lets the recorder open ends in [loadRecorder], since
/// its code is reachable only once the library is loaded.
@visibleForTesting
final recorderLoaderProvider = Provider<Future<void> Function()>(
  (ref) => loadRecorder,
);

/// Whether the library is there already. Tests that hold or fail the fetch
/// answer no.
@visibleForTesting
final recorderThereProvider = Provider<bool Function()>((ref) => () => _loaded);

/// The pages of the recorder that have an address of their own.
enum RecorderGatePage {
  /// Guides, recordings and tools in one place.
  wizard,

  /// This account's recordings on this device.
  recorder,

  /// The local task workbench.
  workbench,
}

/// One page of the recorder, once its library is there.
class RecorderGate extends ConsumerWidget {
  /// The door to [page].
  const RecorderGate(this.page, {super.key});

  static const Key loadingKey = Key('recorder-gate-loading');
  static const Key failedKey = Key('recorder-gate-failed');
  static const Key retryKey = Key('recorder-gate-retry');

  final RecorderGatePage page;

  @override
  Widget build(BuildContext context, WidgetRef ref) => DeferredGate(
    load: ref.watch(recorderLoaderProvider),
    loadingKey: loadingKey,
    failedKey: failedKey,
    retryKey: retryKey,
    builder: (context) => switch (page) {
      RecorderGatePage.wizard => recorder.wizardPage(),
      RecorderGatePage.recorder => recorder.recorderPage(),
      RecorderGatePage.workbench => recorder.workbenchPage(),
    },
  );
}

/// The app's frame: [child] alone until the recorder is opened or a guide
/// starts, then the recorder's live layer over it. It stays out of the start of
/// the app: until then it reads one flag, and it never keeps [child] waiting.
class RecorderFrame extends ConsumerStatefulWidget {
  const RecorderFrame({super.key, required this.router, required this.child});

  final GoRouter router;
  final Widget child;

  @override
  ConsumerState<RecorderFrame> createState() => _RecorderFrameState();
}

/// Fetches the live layer when it is needed and puts it over the app.
class _RecorderFrameState extends ConsumerState<RecorderFrame> {
  /// Carries the app with all its state from one shape to the other when the
  /// layer comes over it.
  final _app = GlobalKey();

  bool _live = false;
  bool _fetching = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(recorderOpenedProvider, (_, opened) {
      if (opened) unawaited(_bringLayer());
    });
    // The app was left for the Demo and is back: the layer is needed at once.
    if (ref.read(recorderOpenedProvider)) {
      _live = ref.read(recorderThereProvider)();
      if (!_live) unawaited(_bringLayer());
    }
  }

  /// Puts the live layer over the app, fetching it first when it is not there.
  /// Without it the app goes on as before; the next opening asks again.
  Future<void> _bringLayer() async {
    if (_live || _fetching) return;
    if (ref.read(recorderThereProvider)()) {
      setState(() => _live = true);
      return;
    }
    _fetching = true;
    try {
      await ref.read(recorderLoaderProvider)();
      if (mounted) setState(() => _live = true);
    } on Object catch (e, st) {
      TraceLogger.instance.warn(
        'recorder',
        'the live layer was not fetched, the app goes on without it '
            '(${e.runtimeType})',
        error: e, stackTrace: st,
      );
    } finally {
      _fetching = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = KeyedSubtree(key: _app, child: widget.child);
    return _live ? recorder.liveLayer(router: widget.router, child: app) : app;
  }
}

/// Takes this account's expired recordings away, once after each start of the
/// app and again when another account signs in, and answers how many went. The
/// root of the app listens to it. The many who keep no recording never fetch
/// the recorder for it: a light question comes first. What fails now is asked
/// at the next start.
final recordingsCleanedProvider = FutureProvider<int>((ref) async {
  // The stored session names the account before the sign-in has answered.
  final session = ref.watch(sessionStateProvider);
  final account = session.hasValue
      ? session.value
      : ref.watch(sessionSourceProvider).currentUserId;
  final backendUrl = ref.watch(bootedBackendUrlProvider);
  final there = ref.watch(recorderThereProvider);
  final load = ref.watch(recorderLoaderProvider);
  try {
    // Once the recorder is there the question would save nothing.
    if (!there()) {
      if (account == null || account.isEmpty) return 0;
      final kept = await keepsRecordings(
        ref.read(recorderLogBackendProvider),
        backendUrl: backendUrl,
        account: account,
      );
      if (!kept) return 0;
      await load();
    }
    // Another account signed in meanwhile: its own clean-up is on the way.
    if (!ref.mounted) return 0;
    return await recorder.takeExpiredAway(ref);
  } on Object catch (e, st) {
    TraceLogger.instance.warn(
      'recorder',
      'expired recordings stay for now (${e.runtimeType})',
      error: e, stackTrace: st,
    );
    return 0;
  }
}, name: 'recordingsCleanedProvider');
