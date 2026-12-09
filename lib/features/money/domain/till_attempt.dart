// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- one call of the till as it was sent: the same call again (a retry after a lost answer) reuses its request
// id, so the server answers the first one instead of making a second.

/// A call under its request id, and the [key] that says what it was.
class TillAttempt {
  const TillAttempt(this.key, this.requestId);

  final String key;
  final String requestId;

  /// [prior] when it was the same call ([key]); otherwise a new attempt under a new id from [ids].
  static TillAttempt again(
    TillAttempt? prior,
    String key,
    String Function() ids,
  ) => prior != null && prior.key == key ? prior : TillAttempt(key, ids());
}
