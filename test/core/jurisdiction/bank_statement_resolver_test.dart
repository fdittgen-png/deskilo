// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bank statement rules of a country behind their own contract: one provider per country, written against the
// current contract. A country without a part keeps the file as it is read; a wrong composition is a programming error.
import 'package:deskilo/core/jurisdiction/installed_bank_statements.dart';
import 'package:deskilo/core/jurisdiction/jurisdiction_resolver.dart';
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';
import 'package:deskilo_jurisdiction_fr/deskilo_jurisdiction_fr.dart';
import 'package:flutter_test/flutter_test.dart';

/// A French part written against another version of the contract.
class _OtherVersion extends BankStatementContribution {
  const _OtherVersion();

  @override
  CapabilityDescriptor get descriptor => const CapabilityDescriptor(
    moduleId: 'other.bank_statement',
    implementationVersion: '1',
    contractVersion: '0',
    formatVersion: 'x',
    capabilityId: 'bank_statement.FR',
  );

  @override
  String? ibanOfParts({required String bank, required String branch, required String account}) => null;

  @override
  List<(String, String)> get labelPrefixes => const [];
}

void main() {
  const france = LegalContext(countryCode: 'FR');

  test('France has its rules, and the country is read from the descriptor', () {
    final fr = resolveBankStatement(france, installedBankStatements)!;
    expect(fr.descriptor.capabilityId, 'bank_statement.FR');
    expect(fr.country, 'FR');
    expect(bankLabelPrefixesOf('fr'), bankLabelPrefixesOf('FR'));
    expect(bankLabelPrefixesOf('FR'), hasLength(fr.labelPrefixes.length));
    expect(
      bankIbanOfParts(bank: '30006', branch: '00001', account: '12345678901'),
      fr.ibanOfParts(bank: '30006', branch: '00001', account: '12345678901'),
    );
  });

  test('a country without a part has no rules, and never another country\'s', () {
    for (final c in ['DE', 'GB', '', '  ', 'XX']) {
      expect(resolveBankStatement(LegalContext(countryCode: c), installedBankStatements), isNull, reason: c);
      expect(bankLabelPrefixesOf(c), isEmpty, reason: c);
    }
    expect(bankIbanOfParts(bank: '1', branch: '2', account: '3'), isNull);
  });

  test('two parts for one country are refused', () {
    expect(
      () => resolveBankStatement(france, const [FrBankStatement(), FrBankStatement()]),
      throwsA(isA<StateError>().having((e) => e.message, 'message', contains('conflictingBankStatement'))),
    );
  });

  test('a part of another contract version is refused', () {
    expect(
      () => resolveBankStatement(france, const [_OtherVersion()]),
      throwsA(isA<StateError>().having((e) => e.message, 'message', contains('contractMismatch'))),
    );
  });
}
