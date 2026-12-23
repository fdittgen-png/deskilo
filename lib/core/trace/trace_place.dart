// SPDX-License-Identifier: AGPL-3.0-or-later

/// Where in the app an error happened. The router is the app's and the trace is below it, so the app hands in the
/// question here.
abstract final class TracePlace {
  /// The pattern of the page on the screen ("/members/:id"), never the address itself: that can hold the id of a person
  /// or a record. Null before the router stands.
  static String? Function()? pattern;
}
