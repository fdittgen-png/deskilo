// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1913 — the app reads the due date the server froze at issue and the
// amount that is still owed, so the journey, the printed document and the
// reminder never disagree with `invoice_dunning_state`.
import 'package:deskilo/core/time/business_day.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/presentation/invoice_journey.dart';
import 'package:deskilo/features/money/presentation/invoicing/receivables_adapter.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

Map<String, dynamic> _row(Map<String, dynamic> extra) => {
  'id': 'i1',
  'workspace_id': 'ws-1',
  'member_id': 'm1',
  'number': 'INV-2026-0001',
  'issued_at': '2026-09-01T08:00:00Z',
  'title': '2026-09',
  'lines': const <dynamic>[],
  'total_cents': 12000,
  'currency': 'EUR',
  'member_name': 'Flo',
  'workspace_name': 'Space',
  'issuer_name': 'Owner',
  'signature': 'abc',
  ...extra,
};

void main() {
  setUpAll(tzdata.initializeTimeZones);

  group('the frozen maturity travels with the invoice', () {
    test('an embedded object gives the due date and its basis', () {
      final invoice = Invoice.fromRow(
        _row({
          'invoice_maturities': {
            'due_on': '2026-10-01',
            'basis': 'document_term',
          },
        }),
        clock: (at) => at,
      );
      expect(invoice.dueOn, DateTime(2026, 10));
      expect(invoice.maturityBasis, 'document_term');
    });

    test('a list-shaped embed reads the same', () {
      final invoice = Invoice.fromRow(
        _row({
          'invoice_maturities': [
            {'due_on': '2026-03-02', 'basis': 'default_term'},
          ],
        }),
        clock: (at) => at,
      );
      expect(invoice.dueOn, DateTime(2026, 3, 2));
      expect(invoice.maturityBasis, 'default_term');
    });

    test('an invoice from before the migration has no invented date', () {
      final unknown = Invoice.fromRow(
        _row({
          'invoice_maturities': {'due_on': null, 'basis': 'unknown'},
        }),
        clock: (at) => at,
      );
      expect(unknown.dueOn, isNull);
      expect(unknown.maturityBasis, 'unknown');
      expect(Invoice.fromRow(_row(const {}), clock: (at) => at).dueOn, isNull);
    });
  });

  group('dueReminderLevel follows the frozen due date', () {
    const rules = DunningRules(firstAfterDays: 3);
    int? level(DateTime now, {DateTime? dueOn}) => dueReminderLevel(
      issuedAt: DateTime(2026, 9, 1, 10),
      reminderCount: 0,
      lastReminderOn: null,
      rules: rules,
      at: (now: now, today: _day(now)),
      dueOn: dueOn,
    );

    test('issued 1 September, due 1 October: 20 September is not overdue', () {
      expect(
        level(DateTime(2026, 9, 20, 12), dueOn: DateTime(2026, 10)),
        isNull,
      );
      // The whole due day still counts as in time; the next day is late.
      expect(
        level(DateTime(2026, 10, 1, 23, 59), dueOn: DateTime(2026, 10)),
        isNull,
      );
      expect(
        level(DateTime(2026, 10, 2, 0, 30), dueOn: DateTime(2026, 10)),
        1,
      );
    });

    test('the current rules no longer move an issued invoice', () {
      // Three days after issue the CURRENT rule says "due"; the frozen
      // date says not yet.
      expect(level(DateTime(2026, 9, 5)), 1);
      expect(level(DateTime(2026, 9, 5), dueOn: DateTime(2026, 10)), isNull);
    });
  });

  group('the next reminder counts the business\'s calendar days', () {
    /// The level due at [now] when the first reminder left at [sent], both
    /// read on the calendar of [zone].
    int? level(String zone, DateTime sent, DateTime now) {
      DateTime dayOf(DateTime instant) => businessTodayAt(instant, zone).date!;
      return ReceivablesReader(
        matches: const {},
        reminders: {'i1': (count: 1, last: sent)},
        rules: DunningRules.defaults,
        now: now,
        dayOf: dayOf,
      ).read([
        Invoice.fromRow(_row(const {'invoice_maturities': {'due_on': '2026-10-01', 'basis': 'document_term'}}), clock: (at) => at),
      ]).single.reminderDueLevel;
    }

    for (final zone in ['Europe/Zurich', 'America/Los_Angeles']) {
      test('sent at 23:30 in $zone: due when the fourteenth day starts', () {
        final at = tz.getLocation(zone);
        final sent = tz.TZDateTime(at, 2026, 11, 20, 23, 30).toUtc();
        expect(level(zone, sent, tz.TZDateTime(at, 2026, 12, 3, 23, 59).toUtc()), isNull);
        // Thirteen days and forty minutes later, and fourteen calendar days.
        expect(level(zone, sent, tz.TZDateTime(at, 2026, 12, 4, 0, 10).toUtc()), 2);
      });
    }

    test('one instant is another day in each zone, whatever the device\'s zone is', () {
      // The 21st in Zurich, still the 20th in Los Angeles; the device can be in one of them at most.
      final sent = DateTime.utc(2026, 11, 20, 23, 30);
      final now = DateTime.utc(2026, 12, 4, 12);
      expect(level('Europe/Zurich', sent, now), isNull);
      expect(level('America/Los_Angeles', sent, now), 2);
    });
  });

  group('what is still owed', () {
    final invoice = Invoice.fromRow(_row(const {}), clock: (at) => at);
    InvoiceMatch match(String status, int paid, String resolution) =>
        InvoiceMatch(
          invoiceId: 'i1',
          paidCents: paid,
          resolution: resolution,
          status: status,
          matchedAt: DateTime(2026, 9, 10),
        );

    test('120 with 60 confirmed is 60, not 120 and not 0', () {
      expect(
        invoiceRemainingCents(
          invoice,
          match('confirmed', 6000, 'under_accepted'),
        ),
        6000,
      );
    });

    test('a pending payment does not make the balance disappear', () {
      expect(
        invoiceRemainingCents(invoice, match('pending', 12000, 'exact')),
        12000,
      );
    });

    test('paid is nothing owed', () {
      expect(
        invoiceRemainingCents(invoice, match('confirmed', 12000, 'exact')),
        0,
      );
      expect(invoiceRemainingCents(invoice, null), 12000);
    });
  });
}

/// The calendar day of [t], on the test's own calendar.
DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);
