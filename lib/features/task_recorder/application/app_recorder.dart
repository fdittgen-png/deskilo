// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The recorder of this app: the recording package's controller, bound once to
// the actions and the pages of this build and to the app's log, and the two
// digests that say whose a recording is.
import 'package:deskilo_task_recording/recorder_controller.dart' as core;
import 'package:deskilo_task_recording/task_log.dart';

import '../../../core/cache/cache_scope.dart' show cacheDigest;
import '../../../core/trace/trace_logger.dart';
import '../domain/action_registry.dart';
import '../domain/page_catalogue.dart';

export 'package:deskilo_task_recording/recorder_controller.dart'
    hide RecorderController;

/// The recorder of this app: it names only the actions and pages of this build.
class RecorderController extends core.RecorderController {
  /// A recorder that writes to [sink], on a device of the family [platform].
  RecorderController({
    required super.sink,
    required super.platform,
    super.clock,
    super.limits,
    super.dedupeWindowMs,
    super.newId,
    super.initialPage,
  }) : super(
         registry: recorderRegistry,
         pages: pageCatalogue,
         log: const RecorderTaskLog(),
       );
}

/// Writes what the recorder and its capture note to the app's trace.
class RecorderTaskLog implements TaskLog {
  /// The one trace of the app.
  const RecorderTaskLog();

  @override
  void warn(String message, {Object? error, StackTrace? stackTrace}) =>
      TraceLogger.instance.warn(
        'recorder',
        message,
        error: error,
        stackTrace: stackTrace,
      );
}

/// The account on one installation. The active workspace is NOT part of it: a
/// recording follows the person from Me into a space, from one space into
/// another and back, as one task. Steps name pages and controls, never a
/// workspace, so nothing of a space travels.
core.RecorderScope recorderScopeOf({
  required String backendUrl,
  required String userId,
}) => core.RecorderScope(
  cacheDigest('task-recorder-scope-v2', [backendUrl, userId], 32),
);

/// The account part alone: names the private store's namespace.
String recorderAccountNamespace({
  required String backendUrl,
  required String userId,
}) => cacheDigest('task-recorder-account-v1', [backendUrl, userId], 32);
