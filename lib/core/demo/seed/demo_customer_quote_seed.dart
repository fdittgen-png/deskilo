// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 (cut 2) -- the reference organisation's quotes: one sent to Atelier Lumi
// (1.5 hours of consulting, valid for a month), one draft for Hanna Weiss that
// was never sent. They are synthetic and belong to the Demo's seller space alone.
import 'package:deskilo/core/time/calendar_days.dart';

import '../../../features/money/domain/quote_validity.dart';
import '../../../features/money/domain/standalone_invoice.dart';
import '../data/fake_customer_quotes.dart';

const _consulting = StandaloneLine(
  description: 'Consulting',
  quantity: '1.5',
  unitCode: 'hour',
  unitLabel: 'h',
  unEceCode: 'HUR',
  unitPrice: '80',
);

const _workshop = StandaloneLine(
  description: 'Workshop day',
  quantity: '1',
  unitCode: 'day',
  unitLabel: 'd',
  unEceCode: 'DAY',
  unitPrice: '650',
);

FakeCustomerQuoteRepository seedDemoCustomerQuotes(
  String workspaceId, {
  required DateTime now,
}) {
  final today = DateTime(now.year, now.month, now.day);
  return FakeCustomerQuoteRepository(clock: () => now)
    ..seedSent(
      workspaceId,
      subjectId: 'demo-customer-lumi',
      lines: const [_consulting],
      issuedOn: addCalendarDays(today, -5),
      validUntil: addCalendarDays(today, 25),
      extras: (notes: 'Payable within 30 days of the invoice.', amendments: const []),
    )
    ..seedDraft(
      workspaceId,
      subjectId: 'demo-customer-weiss',
      lines: const [_workshop],
      issuedOn: today,
      validUntil: const QuoteValidity().defaultEnd(today),
    )
    // a third offer the customer answered: the issuer recorded its acceptance,
    // and it waits to be invoiced
    ..seedSent(
      workspaceId,
      subjectId: 'demo-customer-nordlicht',
      lines: const [_workshop],
      issuedOn: addCalendarDays(today, -12),
      validUntil: addCalendarDays(today, 18),
    )
    ..seedAccepted(workspaceId, 2, decidedOn: addCalendarDays(today, -3));
}
