// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The legal forms a country lists for a business: what an invoice mentions add-on contributes. A legal form is a
// national legal term: SARL stays SARL in every language, as the national invoice mentions are printed. The mention
// printed from one is composed by the application (lib/core/jurisdiction/legal_mention.dart).

/// One legal form of a country's list.
class LegalFormEntry {
  const LegalFormEntry({
    required this.code,
    required this.abbreviation,
    required this.name,
    this.takesCapital = false,
    this.association = false,
  });

  /// Never changes once released: it is what a workspace stores.
  final String code;

  /// As printed on an invoice: `SARL`, `GmbH`, `e.V.`.
  final String abbreviation;

  /// The national term, as the register writes it: `Société à responsabilité limitée`.
  final String name;

  /// Whether the form has a share capital the invoice may state.
  final bool takesCapital;

  /// A non-profit form (loi 1901, e.V.): offered first to a seller of kind association.
  final bool association;
}
