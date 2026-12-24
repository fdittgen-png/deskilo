// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where recordings are kept on this device, and the one question the app asks
// at its start: is there any. Both are answered without the recorder.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/recorder_log.dart';
import '../data/recorder_log_backends.dart';

/// Where recordings are kept on this device: a file per recording, or
/// the browser's own storage.
final recorderLogBackendProvider = Provider<RecorderLogBackend>(
  (ref) => kIsWeb ? PrefsRecorderLogBackend() : FileRecorderLogBackend(),
);

/// Whether [storage] holds a recording that [account] made on the installation
/// at [backendUrl], or parts of recordings that were deleted. Guides are kept
/// under a namespace of their own and do not count.
Future<bool> keepsRecordings(
  RecorderLogBackend storage, {
  required String backendUrl,
  required String account,
}) async {
  final namespace = recorderAccountNamespace(
    backendUrl: backendUrl,
    userId: account,
  );
  if ((await storage.keys(recorderKeyPrefix(namespace))).isNotEmpty) {
    return true;
  }
  return storage is RecorderLogLeftovers &&
      await (storage as RecorderLogLeftovers).hasLeftovers();
}
