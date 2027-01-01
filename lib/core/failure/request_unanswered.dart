// SPDX-License-Identifier: AGPL-3.0-or-later

/// A request failed with [cause] and may be recorded all the same: sent again as it is, it is recorded only once.
class RequestUnanswered implements Exception {
  const RequestUnanswered(this.cause);

  /// What the sending failed with.
  final Object cause;

  @override
  String toString() => 'RequestUnanswered: $cause';
}
