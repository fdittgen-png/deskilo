// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the core notes that something of its own went wrong. The host decides
// where that is written; the message never holds what a person entered.

/// The log of the host, as the recorder uses it.
abstract interface class TaskLog {
  /// Notes [message]: the recorder went on, or stopped, after a fault.
  void warn(String message, {Object? error, StackTrace? stackTrace});
}

/// A log that keeps nothing, for a host that has none.
class SilentTaskLog implements TaskLog {
  /// The one silent log.
  const SilentTaskLog();

  @override
  void warn(String message, {Object? error, StackTrace? stackTrace}) {}
}
