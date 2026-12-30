// SPDX-License-Identifier: AGPL-3.0-or-later

/// How long the app waits for an answer before it treats the other side as
/// unreachable. One name per kind of wait; a call site never writes
/// `.timeout(const Duration(...))` itself (business_literals_census_test).
///
/// These are technical waits, not business values: nobody responsible for
/// a workspace decides them, and each refusal path they lead to is the same
/// whatever the number.
abstract final class NetTimeouts {
  /// The start-up version checks (schema version, app floor): short, because
  /// the app starts without them and asks again later.
  static const Duration versionProbe = Duration(seconds: 8);

  /// The auth server's provider settings, read before the sign-in choices.
  static const Duration authSettings = Duration(seconds: 10);

  /// One read that says whether a server answers: its public descriptor,
  /// its identity authority, one workspace row, a personal home probe.
  static const Duration serverRead = Duration(seconds: 12);

  /// A request a person waits on: a one-time code, an action on a connected
  /// installation, an inbox page, a request through the origin-only client.
  static const Duration request = Duration(seconds: 20);

  /// The word to a server that this device leaves, at sign-out or when a
  /// connection ends: short, because the person leaves without its answer too.
  static const Duration leaving = Duration(seconds: 5);

  /// A file the platform's save dialog writes (a workspace backup).
  static const Duration fileSave = Duration(seconds: 30);

  /// A local platform read that has a fallback (the app version in a
  /// support bundle).
  static const Duration platformRead = Duration(seconds: 3);

  /// A free public service the feature works without (public holidays,
  /// a street address's place on the map): asked once, then left.
  static const Duration publicService = Duration(seconds: 10);

  /// An answer from the platform's management API while it provisions a
  /// server: creating a project or a function can take minutes.
  static const Duration provisioning = Duration(minutes: 3);

  /// How long a call that may write waits for the date of its test business
  /// before it is given up.
  static const Duration businessDate = Duration(seconds: 15);

  /// After which time a date that is still on its way is said to be missing.
  static const Duration businessDateLate = Duration(seconds: 1);
}
