// SPDX-License-Identifier: AGPL-3.0-or-later

/// How many characters a text field takes: one name per field, so a form never writes `maxLength: n`
/// itself (business_literals_census_test) and the same field is never clipped at two widths.
///
/// These are technical widths, not business values: nobody responsible for a workspace chooses them.
/// Where the server caps the same text (a column check, a refusal, a clip), the width is the
/// server's and test/lint/mirrored_bounds_test.dart compares the two; a width the server does not
/// hold says so with `// not-mirrored:` and why.
abstract final class TextLimits {
  // Addresses and identity.

  /// The region or state code beside an address (column check of 0785).
  static const int addressRegion = 10;

  /// The postal address on a person's invoice identity (profiles.address, 0060).
  static const int profileAddress = 400;

  // Requests and reasons a person writes for someone else to decide.

  /// The reason given when asking to delete a reservation (request_reservation_deletion, 0121).
  static const int reservationDeletionReason = 300;

  /// The reason an operator gives for an assistant eligibility grant (0360).
  static const int instanceGrantReason = 500;

  /// The details of a data-rights request (rights_requests.details, 0327).
  static const int rightsRequestDetails = 2000;

  /// The note of a recorded privacy incident (record_privacy_incident, 0666).
  static const int privacyIncidentNote = 1000;

  // Names and short texts.

  /// An accessory's name on the plan (accessories.name, 0022).
  static const int accessoryName = 80;

  /// The title of a group conversation (create_account_group, 0384).
  static const int conversationGroupTitle = 60;

  // not-mirrored: the name of a group of spaces on the Me screen is kept on the device only
  static const int meGroupName = 40;

  /// A text field of a workspace's public page (save_workspace_public_page, 0812).
  static const int publicPageField = 4000;

  // Stock.

  /// The lot code of a received piece (stock_lots.lot_code, 0747).
  static const int lotCode = 64;
}
