// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rules of recording a payment on an invoice, without a page: which button the invoice has first and which come
// after it, what may be entered, and what the entered amount leads to.
import 'package:deskilo/features/money/application/receivables.dart';
import 'package:deskilo/features/money/domain/invoice_payment.dart';
import 'package:deskilo/features/money/domain/invoice_payment_entry.dart';
import 'package:deskilo/features/money/domain/payment_method.dart';
import 'package:flutter_test/flutter_test.dart';

final _today = DateTime(2026, 11, 10);

/// An invoice of 100.00, due ten days from now unless [late].
Receivable _r({
  ReceivableStage stage = ReceivableStage.open,
  int open = 10000,
  bool late = false,
  bool declared = false,
  bool toMatch = false,
  bool approval = false,
  bool customerConfirms = false,
  bool hold = false,
  bool rejected = false,
}) => Receivable(
  invoiceId: 'i1',
  customerId: 'c1',
  customerName: 'Ada',
  number: 'F-1',
  currency: 'EUR',
  totalMinor: 10000,
  openMinor: open,
  issuedOn: DateTime(2026, 10),
  dueOn: late ? DateTime(2026, 11, 9) : DateTime(2026, 11, 20),
  stage: stage,
  paymentDeclared: declared,
  paymentToMatch: toMatch,
  awaitingSecondApproval: approval,
  awaitingCustomerConfirmation: customerConfirms,
  onHold: hold,
  eInvoiceRejected: rejected,
  reminderDueLevel: 1,
);

List<InvoiceAction> _actions(Receivable r, {bool mayIssue = true, ReminderMode mode = ReminderMode.byHand}) =>
    pageActionsOf(r, _today, mode, mayIssue: mayIssue);

void main() {
  group('the buttons of an invoice', () {
    test('open: the payment first, the reminder second and only when late', () {
      expect(_actions(_r()), [InvoiceAction.receivePayment]);
      expect(_actions(_r(late: true)), [InvoiceAction.receivePayment, InvoiceAction.shareReminder]);
      expect(_actions(_r(late: true), mode: ReminderMode.automatic), [InvoiceAction.receivePayment]);
      expect(_actions(_r(stage: ReceivableStage.partlyPaid, open: 1)), [InvoiceAction.receivePayment]);
      expect(_actions(_r(late: true, hold: true)), [InvoiceAction.receivePayment]);
    });

    test('a payment to match is matched first; another one can still be received', () {
      expect(_actions(_r(toMatch: true, late: true)), [InvoiceAction.match, InvoiceAction.receivePayment]);
      expect(_actions(_r(toMatch: true), mayIssue: false), [InvoiceAction.match]);
    });

    test('a refused e-invoice is corrected first', () {
      expect(_actions(_r(rejected: true, late: true)), [InvoiceAction.fix, InvoiceAction.receivePayment]);
    });

    test('no payment is received while one waits', () {
      expect(_actions(_r(declared: true, late: true)), [InvoiceAction.confirmPayment]);
      expect(_actions(_r(approval: true, late: true)), isEmpty);
      expect(_actions(_r(customerConfirms: true, late: true)), isEmpty);
    });

    test('nor on a document whose story ended, a credit note, a draft, or with nothing due', () {
      for (final stage in ReceivableStage.values) {
        if (stage == ReceivableStage.open || stage == ReceivableStage.partlyPaid) continue;
        expect(_actions(_r(stage: stage)), isNot(contains(InvoiceAction.receivePayment)), reason: '$stage');
      }
      expect(_actions(_r(open: 0)), isEmpty);
    });

    test('nor by a person who may not issue invoices', () {
      expect(_actions(_r(), mayIssue: false), isEmpty);
      expect(_actions(_r(late: true), mayIssue: false), [InvoiceAction.shareReminder]);
    });
  });

  group('what is entered', () {
    Set<InvoicePaymentProblem> problems(int? cents, DateTime? day) =>
        invoicePaymentProblems(amountCents: cents, paidOn: day, today: _today);

    test('an amount above zero and a day up to today', () {
      expect(problems(1, _today), isEmpty);
      expect(problems(1, DateTime(2025)), isEmpty);
      expect(problems(0, _today), {InvoicePaymentProblem.amount});
      expect(problems(-1, _today), {InvoicePaymentProblem.amount});
      expect(problems(null, DateTime(2026, 11, 11)), {InvoicePaymentProblem.amount, InvoicePaymentProblem.day});
      expect(problems(1, null), {InvoicePaymentProblem.day});
    });

    test('leads to a paid invoice, a rest or a credit', () {
      expect(invoicePaymentLeadsTo(10000, dueCents: 10000), (result: InvoicePaymentResult.paid, cents: 0));
      expect(invoicePaymentLeadsTo(4000, dueCents: 10000), (result: InvoicePaymentResult.rest, cents: 6000));
      expect(invoicePaymentLeadsTo(12000, dueCents: 10000), (result: InvoicePaymentResult.credit, cents: 2000));
      expect(invoicePaymentLeadsTo(0, dueCents: 10000), isNull);
      expect(invoicePaymentLeadsTo(null, dueCents: 10000), isNull);
    });

    test('a state this app does not know is not a booked payment', () {
      expect(InvoicePaymentState.of('booked'), InvoicePaymentState.booked);
      expect(InvoicePaymentState.of('waiting'), InvoicePaymentState.waiting);
      expect(InvoicePaymentState.of('held_by_bank'), InvoicePaymentState.unknown);
    });

    test('the way proposed: the invoice, else the last one used, else the first offered', () {
      PaymentMethod way(String invoice, List<Object?> used) => proposedPaymentMethod(invoiceMethod: invoice, used: used);
      expect(way('cheque', ['cash']), PaymentMethod.cheque);
      expect(way('', [null, '', 'unknown', 'cash', 'card']), PaymentMethod.cash);
      expect(way('unknown', const []), PaymentMethod.displayOrder.first);
    });
  });
}
