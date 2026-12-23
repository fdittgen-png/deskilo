// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4892 — the reminder path and the Invoices summary read what is still owed
// ([invoiceBalanceOf]): a credit note takes its part off what the journey,
// the reminder queue and the reminder message ask for, so a fully credited
// invoice is never reminded; and the summary ("N open · … due") counts a
// partly paid invoice as open, with its remainder as due.
import 'package:deskilo/features/money/application/receivables.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/presentation/invoice_journey.dart';
import 'package:deskilo/features/money/presentation/invoicing/receivables_adapter.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_overview.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

final _issued = DateTime(2026, 7, 31);

/// Long past the term: an open invoice is due its first reminder.
final _late = DateTime(2026, 10, 15, 12);

Invoice _invoice(String id, int totalCents, {String? creditOf}) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: 'INV-$id',
  issuedAt: _issued,
  title: '2026-07',
  period: creditOf == null ? '2026-07' : null,
  lines: const [],
  totalCents: totalCents,
  currency: 'EUR',
  memberName: 'Ana Martin',
  memberAddress: '',
  workspaceName: 'Test Space',
  workspaceAddress: '',
  issuerName: 'Flo',
  signature: 'sig',
  creditOfInvoiceId: creditOf,
);

InvoiceMatch _partly(String id, int paid) => InvoiceMatch(
  invoiceId: id,
  paidCents: paid,
  resolution: 'under_accepted',
  matchedAt: DateTime(2026, 8, 10),
);

const _rules = DunningRules();

DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

final _invoice120 = _invoice('i', 12000);
final _fullCredit = _invoice('cn', -12000, creditOf: 'i');
final _partCredit = _invoice('cn', -2000, creditOf: 'i');

InvoiceJourney _journey(Iterable<Invoice> all) => InvoiceJourney.of(
  invoice: _invoice120,
  match: null,
  reminder: null,
  rules: _rules,
  at: (now: _late, today: _day(_late)),
  dayOf: _day,
  facts: withCredits(journeyFactsOf(_invoice120, null, const []), all),
);

ReceivablesReader get _reader => ReceivablesReader(
  matches: const {},
  reminders: const {},
  rules: _rules,
  now: _late,
  dayOf: _day,
);

void main() {
  group('the reminder path counts the credit notes', () {
    test('what is still owed is the total less what was credited', () {
      expect(invoiceRemainingCents(_invoice120, null), 12000);
      expect(
        invoiceRemainingCents(_invoice120, null, all: [_invoice120, _partCredit]),
        10000,
      );
      expect(
        invoiceRemainingCents(_invoice120, null, all: [_invoice120, _fullCredit]),
        0,
      );
    });

    test('an open invoice past its term is due a reminder; '
        'fully credited, it is not', () {
      expect(_journey([_invoice120]).reminderDue, 1);
      expect(_journey([_invoice120, _partCredit]).reminderDue, 1);
      expect(_journey([_invoice120, _partCredit]).remainingCents, 10000);
      final credited = _journey([_invoice120, _fullCredit]);
      expect(credited.reminderDue, isNull);
      expect(credited.remainingCents, 0);
    });

    test('the reminder queue does not list a fully credited invoice', () {
      Receivable of(List<Invoice> all) =>
          _reader.read(all).firstWhere((r) => r.invoiceId == 'i');
      expect(of([_invoice120]).reminderDueLevel, 1);
      expect(of([_invoice120, _partCredit]).openMinor, 10000);
      final credited = of([_invoice120, _fullCredit]);
      expect(credited.reminderDueLevel, isNull);
      expect(credited.openMinor, 0);
    });
  });

  group('the Invoices summary', () {
    InvoiceExposure exposure(
      List<Invoice> invoices, [
      Map<String, InvoiceMatch> matches = const {},
    ]) => InvoiceExposure.of(
      invoices: invoices,
      matches: matches,
      rules: _rules,
      now: _late,
      fallbackCurrency: 'EUR',
    );

    test('counts a partly paid invoice as open, its remainder as due', () {
      final other = _invoice('j', 3000);
      final e = exposure([_invoice120, other], {'i': _partly('i', 5000)});
      expect(e.open.map((i) => i.id), ['i', 'j']);
      expect(e.dueCents, 7000 + 3000);
      expect(e.overdue.map((i) => i.id), ['i', 'j']);
      expect(e.overdueCents, 10000);
    });

    test('does not count a fully credited invoice, and a partly credited one '
        'for what remains', () {
      expect(exposure([_invoice120, _fullCredit]).isEmpty, isTrue);
      final partly = exposure([_invoice120, _partCredit]);
      expect(partly.open.map((i) => i.id), ['i']);
      expect(partly.dueCents, 10000);
    });

    test('a paid invoice is not open', () {
      final paid = InvoiceMatch(
        invoiceId: 'i',
        paidCents: 12000,
        resolution: 'exact',
        matchedAt: DateTime(2026, 8, 10),
      );
      expect(exposure([_invoice120], {'i': paid}).isEmpty, isTrue);
    });
  });

  // #4959 -- a payment matched under a resolution this app does not know (a newer wire value): never reminded, never
  // counted in the amount due, and said beside it; read again under a known resolution, it is what it always was.
  group('#4959 -- an invoice awaiting verification', () {
    final unknown = InvoiceMatch(invoiceId: 'i', paidCents: 3000, resolution: 'over_split_future', matchedAt: DateTime(2026, 8, 10));
    ReceivablesReader reader(Map<String, InvoiceMatch> matches) =>
        ReceivablesReader(matches: matches, reminders: const {}, rules: _rules, now: _late, dayOf: _day);

    test('is not reminded and owes nothing collectable', () {
      final r = reader({'i': unknown}).read([_invoice120]).single;
      expect(r.reminderDueLevel, isNull);
      expect(r.openMinor, 0);
      expect(reminderToShare(r, ReminderMode.byHand), isFalse);
    });

    test('is left out of the amount due and listed apart', () {
      final other = _invoice('j', 3000);
      final e = InvoiceExposure.of(
        invoices: [_invoice120, other], matches: {'i': unknown},
        rules: _rules, now: _late, fallbackCurrency: 'EUR');
      expect(e.open.map((i) => i.id), ['j']);
      expect(e.dueCents, 3000);
      expect(e.unverified.map((i) => i.id), ['i']);
      expect(e.isEmpty, isFalse, reason: 'never "nothing open" while one awaits verification');
    });

    test('read again under a known resolution, it is reminded for its remainder once', () {
      final known = InvoiceMatch(invoiceId: 'i', paidCents: 3000, resolution: 'under_accepted', matchedAt: DateTime(2026, 8, 10));
      final r = reader({'i': known}).read([_invoice120]).single;
      expect(r.openMinor, 9000);
      expect(r.reminderDueLevel, 1);
      final e = InvoiceExposure.of(invoices: [_invoice120], matches: {'i': known},
          rules: _rules, now: _late, fallbackCurrency: 'EUR');
      expect(e.dueCents, 9000);
      expect(e.unverified, isEmpty);
    });
  });
}
