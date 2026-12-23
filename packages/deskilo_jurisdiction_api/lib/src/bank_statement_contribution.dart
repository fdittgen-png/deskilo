// SPDX-License-Identifier: AGPL-3.0-or-later
import 'capability_descriptor.dart';

/// #5067 -- how a country's banks name things in their statement files: an account given as national parts (a French
/// RIB: bank, branch, account) and the prefixes their own labels start with. Data and one pure rule, no behaviour of
/// the app.
abstract class BankStatementContribution {
  const BankStatementContribution();

  /// Who provides these rules, and at which versions (`bank_statement.FR`).
  CapabilityDescriptor get descriptor;

  /// The ISO 3166 country of the accounts and labels this contribution reads.
  String get country => descriptor.country;

  /// The IBAN of an account a file names by its national [bank], [branch] and [account] parts; null when they do not
  /// have this country's shape.
  String? ibanOfParts({
    required String bank,
    required String branch,
    required String account,
  });

  /// The prefixes a bank label of this country starts with, each with the kind of movement it names (`transfer`,
  /// `instantTransfer`, `directDebit`, `returnedDirectDebit`, `card`, `cheque`, `cashWithdrawal`, `fee`).
  List<(String prefix, String kind)> get labelPrefixes;
}
