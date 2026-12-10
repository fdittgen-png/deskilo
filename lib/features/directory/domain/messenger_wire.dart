// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- how the messenger's rows read the server's stamps and texts (#1824): one reading for the inbox, the
// conversations and the requests.

/// A stamp the server wrote, in UTC; the epoch for an unreadable one.
DateTime wireAt(Object? value) {
  if (value is String) {
    final parsed = DateTime.tryParse(value);
    if (parsed != null) return parsed.toUtc();
  }
  // The epoch sorts an unreadable stamp to the bottom of a newest-first
  // list rather than over what somebody actually just wrote.
  return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}

/// A stamp that may be absent.
DateTime? wireAtOrNull(Object? value) => value == null ? null : wireAt(value);

/// A text the server wrote; empty when it wrote none.
String wireText(Object? value) => value is String ? value : '';
