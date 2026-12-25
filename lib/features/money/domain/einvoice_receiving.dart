// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the e-invoicing platform says of a business's access, how receiving suppliers' invoices stands, and when a good
// check turns it on.

/// Why a check of the connection found none.
enum ConnectionFailure {
  /// The platform refused the client id or the client secret.
  accessRefused,

  /// The platform did not answer.
  notReachable,

  /// Something answered that is not a platform of the standard interface.
  unexpectedAnswer,

  /// The person may not manage the integrations.
  notAllowed,

  /// A field of the stored access is missing.
  incomplete,

  /// Nothing here can check it yet: it says nothing about the access.
  notYet,
}

/// What a check of the connection found: a [failure], or an account with what the platform says of it, each part null
/// where it says nothing.
class EInvoiceConnection {
  const EInvoiceConnection({this.failure, this.companyName, this.live, this.numberMatches});

  /// Why there is no connection; null when there is one.
  final ConnectionFailure? failure;

  /// The company the account belongs to.
  final String? companyName;

  /// Whether the account is a live one; false for a test account.
  final bool? live;

  /// Whether the account's company number is this business's.
  final bool? numberMatches;

  /// Whether the account is another company's.
  bool get ofAnotherCompany => failure == null && numberMatches == false;
}

/// Why the platform was last not read to the end.
enum ReceivingProblem {
  accessRefused,
  notReachable,
  addressRefused,
  notFinished;

  /// The problem a stored kind means; one this app does not know says only that the reading did not finish.
  static ReceivingProblem fromWire(Object? kind) => switch (kind) {
    'refused' => accessRefused,
    'unreachable' => notReachable,
    'address_refused' => addressRefused,
    _ => notFinished,
  };
}

/// How receiving suppliers' invoices stands for one business.
class EInvoiceReceiving {
  const EInvoiceReceiving({this.receiving = false, this.lastAskedAt, this.problem});

  final bool receiving;

  /// When the platform was last asked and answered to the end.
  final DateTime? lastAskedAt;

  /// What went wrong the last time, or null.
  final ReceivingProblem? problem;

  /// Whether the platform was ever read for this business: receiving was on then.
  bool get wasRead => lastAskedAt != null || problem != null;
}

/// Whether a check that found [connection] turns receiving on by itself. Only a live account that is not another
/// company's does, and only the first time: where receiving was on before ([seenOn] on this device, or by what the
/// server read), a person turned it off, and that stands. A [copy] of a business never starts by itself.
bool checkTurnsReceivingOn({
  required EInvoiceConnection connection,
  required EInvoiceReceiving receiving,
  required bool seenOn,
  required bool copy,
}) =>
    connection.failure == null &&
    connection.live == true &&
    !connection.ofAnotherCompany &&
    !receiving.receiving &&
    !receiving.wasRead &&
    !seenOn &&
    !copy;
