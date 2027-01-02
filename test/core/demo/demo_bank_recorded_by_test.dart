// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's bank says who of the business recorded the payment of a movement, as the server does, and nobody for a payment
// the customer declared.
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/money/demo_payment_apply.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/payment_claims.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_outbox_journeys.dart';
import '../../helpers/demo_payment_journeys.dart';

/// The movements of the Demo's business, as its page reads them.
Future<List<StoredBankLine>> _lines(ProviderContainer c) async {
  final bank = c.read(bankStatementRepositoryProvider);
  return [for (final s in await bank.fetchStatements('ws-1')) ...await bank.fetchLines(s.id)];
}

/// The open bill of Bruno.
Invoice _bill(DemoFixture f) => f.money.invoices.firstWhere((i) => i.id == 'demo-invoice-bruno');

void main() {
  test('a movement matched by the owner says who recorded its payment', () async {
    await withDemoSession((f, outbox, c) async {
      final open = (await _lines(c)).firstWhere((l) => l.isMoneyIn && l.status == BankLineStatus.open);
      expect(open.booked.recordedBy, isEmpty);
      await c.read(bankStatementRepositoryProvider).matchLine(
        open.id,
        invoiceId: _bill(f).id,
        resolution: switch (open.amountCents.compareTo(demoStillDue(f.money, _bill(f)))) {
          0 => MatchResolution.exact,
          < 0 => MatchResolution.underAccepted,
          _ => MatchResolution.overForced,
        },
        note: 'agreed on the phone',
      );
      final now = (await _lines(c)).singleWhere((l) => l.id == open.id);
      expect(now.booked.recordedBy, f.workspaces.memberNames['member-1']);
      expect(now.booked.recordedBy, isNotEmpty);
    });
  });

  test('a movement of a payment the customer declared names nobody', () async {
    await withDemoSession((f, outbox, c) async {
      f.becomePersona(DemoPersona.member);
      final id = await f.money.accountCommands.declareInvoicesPaid(
        workspaceId: 'ws-1',
        memberId: bruno,
        claim: InvoiceClaim(period: brunoPeriod(f), amountCents: 10080, invoiceIds: [_bill(f).id]),
      );
      f.becomePersona(DemoPersona.owner);
      await f.events.respond(id, accept: true);
      final credit = f.money.ledger.last.id;
      final open = (await _lines(c)).firstWhere((l) => l.isMoneyIn && l.status == BankLineStatus.open);
      (c.read(bankStatementRepositoryProvider) as FakeBankStatementRepository).paymentsByLine[open.id] = credit;
      expect((await _lines(c)).singleWhere((l) => l.id == open.id).booked.recordedBy, isEmpty);
    });
  });
}
