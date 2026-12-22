// SPDX-License-Identifier: AGPL-3.0-or-later

/// What an invoice prints of the two people behind it, beyond what it froze.
/// The frozen issuer name is the name the person shows in the app, which may
/// be a nickname, and the frozen buyer does not say whether it is a member.
class InvoicePrintPeople {
  /// Nobody named, the customer taken for a member.
  const InvoicePrintPeople({this.issuedBy = '', this.customerIsMember = true});

  /// The first and last name the issuer stated; '' when they stated none or
  /// the reader may not see it: the document then names nobody.
  final String issuedBy;

  /// Whether the customer is a member: only a member has a member number
  /// worth printing, a customer's is an internal key.
  final bool customerIsMember;

  /// The two placeholders these people decide, laid over the invoice's data.
  Map<String, Object?> get data => {
    'issued_by': issuedBy,
    if (!customerIsMember) 'client_member_number': '',
  };
}
