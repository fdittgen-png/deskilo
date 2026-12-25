// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which invoices name an account to ask about: every one that is paid, whatever its type; a credit note names none.
import 'package:deskilo/features/money/domain/linked_invoice.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/linked_invoice_kit.dart';

/// How many accounts an invoice of [type] asks about where the account is [state].
int _asked(String type, String state) => LinkedInvoiceEntry.of(linkedAnswer({
  'document_type': type,
  'account': state,
  'accounts': [
    {'account': 'FR7630006000011234567890189', 'bank_code': 'AGRIFRPP'},
  ],
})).accountsToAsk.length;

void main() {
  for (final state in ['first', 'changed']) {
    test('an invoice, a corrected one and any other that is paid ask about an account that is $state', () {
      expect({for (final type in ['380', '384', '389', '751']) type: _asked(type, state)}, {'380': 1, '384': 1, '389': 1, '751': 1});
    });

    test('a credit note asks about none that is $state', () {
      expect({for (final type in ['381', '396', '261']) type: _asked(type, state)}, {'381': 0, '396': 0, '261': 0});
    });
  }

  test('a known account is never asked about', () => expect(_asked('384', 'same'), 0));
}
