// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5067 -- the bank statement conventions this build installs: a static list, compiled in, like the other
// capabilities. A country not listed keeps the file as it is read: its account as written, its labels whole.
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';
import 'package:deskilo_jurisdiction_fr/deskilo_jurisdiction_fr.dart';

/// Every installed country's bank statement conventions.
const List<BankStatementContribution> installedBankStatements = [
  FrBankStatement(),
];

/// The IBAN of an account a file names by its national parts, by the first installed country whose shape they have;
/// null when none.
String? bankIbanOfParts({
  required String bank,
  required String branch,
  required String account,
}) {
  for (final c in installedBankStatements) {
    if (c.ibanOfParts(bank: bank, branch: branch, account: account)
        case final iban?) {
      return iban;
    }
  }
  return null;
}

/// The label prefixes of [country]'s banks, longest first, each with the name of the kind it names; none for a country
/// not installed.
List<(String, String)> bankLabelPrefixesOf(String country) {
  final code = country.toUpperCase();
  return [
    for (final c in installedBankStatements)
      if (c.country == code) ...c.labelPrefixes,
  ]..sort((a, b) => b.$1.length.compareTo(a.$1.length));
}
