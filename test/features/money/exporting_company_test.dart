// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The business an accounting file is written for. A French month whose invoices were issued before the registration number
// was entered could not get its accounting file: the refusal asked for a number the business had entered by then, because
// only the copy on the last invoice was read, and that copy never changes.
import 'package:deskilo/features/money/presentation/e_invoice_identity.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/linked_invoices.dart' show soldTo;
import '../../helpers/mock_providers.dart' show FakeWorkspaceRepository;

void main() {
  final workspace = FakeWorkspaceRepository.withWorkspace().workspaces.first.copyWith(
    countryCode: 'FR', legalId: '999999915', vatId: 'FR53999999915',
  );
  final seller = workspaceParty(workspace);

  String numberOf({required String legalId, String country = 'FR'}) => exportingCompany([
    soldTo('member-1').copyWith(sellerParty: seller.copyWith(legalId: legalId, country: country, name: 'As it was')),
  ], workspace).legalId;

  test('a number entered after the invoices is the one of the file, under the name of the invoice', () {
    expect(numberOf(legalId: ''), '999999915');
    expect(
      exportingCompany([soldTo('member-1').copyWith(sellerParty: seller.copyWith(legalId: '', name: 'As it was'))], workspace).name,
      'As it was',
    );
  });

  test('the number an invoice was issued with stays', () => expect(numberOf(legalId: '123456782'), '123456782'));

  test('an invoice of another country never takes the number of this one', () => expect(numberOf(legalId: '', country: 'DE'), ''));

  test('without an invoice the business is named as it is now', () => expect(exportingCompany(const [], workspace), seller));
}
