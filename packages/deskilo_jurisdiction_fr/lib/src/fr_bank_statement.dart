// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5067 -- how French banks name things in their statement files. An account is given as the RIB: the bank code (5
// digits), the branch code (5 digits) and the account number (11 letters or digits); its key and its IBAN follow by
// the published rules (the RIB key modulo 97 over the letters' digit values; the IBAN check digits ISO 13616). A
// bank's own label starts with a prefix naming the kind of movement (VIR INST, PRLV SEPA, IMPAYE...).
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';

/// Bumped in the same commit as any change of what these rules read or match.
const frBankStatementImplementationVersion = '1';

/// The bank statement conventions of France.
class FrBankStatement extends BankStatementContribution {
  const FrBankStatement();

  @override
  CapabilityDescriptor get descriptor => const CapabilityDescriptor(
    moduleId: 'fr.bank_statement',
    implementationVersion: frBankStatementImplementationVersion,
    contractVersion: bankStatementContractVersion,
    formatVersion: '1',
    capabilityId: 'bank_statement.FR',
  );

  @override
  String? ibanOfParts({
    required String bank,
    required String branch,
    required String account,
  }) => frenchIbanOf(bank: bank, branch: branch, account: account);

  @override
  List<(String, String)> get labelPrefixes => const [
    ('VIR INST RE', 'instantTransfer'),
    ('VIR INST', 'instantTransfer'),
    ('VIREMENT INSTANTANE', 'instantTransfer'),
    ('VIR SEPA RECU', 'transfer'),
    ('VIR SEPA EMIS', 'transfer'),
    ('VIR SEPA', 'transfer'),
    ('VIR RECU', 'transfer'),
    ('VIR EMIS', 'transfer'),
    ('VIREMENT', 'transfer'),
    ('VIR', 'transfer'),
    ('IMPAYE PRLV', 'returnedDirectDebit'),
    ('IMPAYE', 'returnedDirectDebit'),
    ('PRLV SEPA', 'directDebit'),
    ('PRELEVEMENT', 'directDebit'),
    ('PRLV', 'directDebit'),
    ('CARTE', 'card'),
    ('CB', 'card'),
    ('REM CHQ', 'cheque'),
    ('REMISE CHEQUE', 'cheque'),
    ('CHEQUE', 'cheque'),
    ('CHQ', 'cheque'),
    ('RETRAIT DAB', 'cashWithdrawal'),
    ('RETRAIT', 'cashWithdrawal'),
    ('FRAIS', 'fee'),
    ('COMMISSION', 'fee'),
    ('COTIS', 'fee'),
    ('ABON', 'fee'),
  ];
}

/// The IBAN of a French RIB, or null when the parts do not have its shape. An [account] of 13 characters carries its
/// own key: it must be the right one.
String? frenchIbanOf({
  required String bank,
  required String branch,
  required String account,
}) {
  final b = bank.trim();
  final g = branch.trim();
  var a = account.trim().toUpperCase();
  String? key;
  if (a.length == 13 && RegExp(r'\d{2}$').hasMatch(a)) {
    key = a.substring(11);
    a = a.substring(0, 11);
  }
  if (!RegExp(r'^\d{5}$').hasMatch(b) ||
      !RegExp(r'^\d{5}$').hasMatch(g) ||
      !RegExp(r'^[0-9A-Z]{11}$').hasMatch(a)) {
    return null;
  }
  final computed = ribKey(b, g, a);
  if (key != null && key != computed) return null;
  final bban = '$b$g$a$computed';
  return 'FR${ibanCheckDigits('FR', bban)}$bban';
}

/// The two-digit key of a RIB: 97 - ((89 x bank + 15 x branch + 3 x account) mod 97), a letter of the account read as
/// its digit (A and J 1, B, K and S 2, ... I, R and Z 9).
String ribKey(String bank, String branch, String account) {
  final digits = account.split('').map(_ribDigit).join();
  final sum =
      (BigInt.from(89) * BigInt.parse(bank) +
          BigInt.from(15) * BigInt.parse(branch) +
          BigInt.from(3) * BigInt.parse(digits)) %
      BigInt.from(97);
  return (97 - sum.toInt()).toString().padLeft(2, '0');
}

String _ribDigit(String c) {
  if (RegExp(r'\d').hasMatch(c)) return c;
  const groups = ['AJ', 'BKS', 'CLT', 'DMU', 'ENV', 'FOW', 'GPX', 'HQY', 'IRZ'];
  for (final (i, g) in groups.indexed) {
    if (g.contains(c)) return '${i + 1}';
  }
  throw ArgumentError.value(c, 'account', 'not a RIB character');
}

/// The ISO 13616 check digits of an IBAN of [country] with [bban]: 98 - (the number of bban + country + 00, letters
/// as 10..35) mod 97.
String ibanCheckDigits(String country, String bban) {
  final rearranged = '$bban${country}00'.toUpperCase().split('').map((c) {
    final u = c.codeUnitAt(0);
    return u >= 65 && u <= 90 ? '${u - 55}' : c;
  }).join();
  final mod = (BigInt.parse(rearranged) % BigInt.from(97)).toInt();
  return (98 - mod).toString().padLeft(2, '0');
}
