// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a storage of recordings can do, and how its logs are named. It says
// nothing of what stands in a log (recorder_store.dart), so the app can ask a
// storage whether it holds anything without the recorder being there.
import '../../../core/cache/cache_scope.dart' show cacheDigest;

/// Byte-level persistence the store appends to.
abstract interface class RecorderLogBackend {
  /// Appends [text] to [key], creating it. Throws on failure.
  Future<void> append(String key, String text);

  /// Replaces a complete value atomically, preserving the old value on failure.
  Future<void> replace(String key, String text);

  /// The whole log, or null when there is none.
  Future<String?> read(String key);

  /// The names of the logs that begin with [prefix], in order.
  Future<List<String>> keys(String prefix);

  /// Deletes the log [key] with everything that belongs to it.
  Future<void> delete(String key);
}

/// A storage that keeps one log in several places, so that parts can outlive
/// the log they belong to.
abstract interface class RecorderLogLeftovers {
  /// Whether there are parts whose log no longer exists. It only reads.
  Future<bool> hasLeftovers();

  /// Deletes the parts whose log no longer exists. Nobody can read them, and
  /// their recording was deleted.
  Future<void> removeLeftovers();
}

/// Store keys only ever contain these characters.
final RegExp recorderKeyPattern = RegExp(r'^tr1\.[0-9a-f]{32}\.[0-9a-f]{32}$');

/// What the names of all logs of the account [namespace] begin with.
String recorderKeyPrefix(String namespace) => 'tr1.$namespace.';

/// The account part alone: names the private store's namespace.
String recorderAccountNamespace({
  required String backendUrl,
  required String userId,
}) => cacheDigest('task-recorder-account-v1', [backendUrl, userId], 32);
