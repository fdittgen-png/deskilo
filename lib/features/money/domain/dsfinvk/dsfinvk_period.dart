// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4370 -- one period of one business as the server reads it for the DSFinV-K export (`counter_dsfinvk_period_v1`,
// 1191): the master data, the receipts with their lines, tenders and TSE blocks, the cash moved in and out and the
// refunds with their TSE transactions, the day closes, and the TSEs by serial. Every time is an instant; the writer
// reads it on the business's own clock. Amounts are minor units, as frozen: nothing is priced here.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../counter_receipt_tse.dart';

DateTime? _at(JsonReader r, String key) => r.dateTimeOrNull(key)?.toUtc();

/// The business as the export's master data names it.
typedef DsfinvkBusiness = ({String name, String country, String currency, String street, String postalCode, String city, String vatId});

/// A till of the business.
typedef DsfinvkTill = ({String id, String name, bool active});

/// Which day close a record belongs to: the [number] of the close its till session was counted in (empty: none yet) and the
/// [site] of its till (empty: none).
typedef DsfinvkFiledUnder = ({String site, String number});

/// Null from a server that does not say it.
DsfinvkFiledUnder? _filedUnder(JsonReader r) => switch (r.stringOrNull('site_id')) {
  final site? => (site: site, number: r.stringOr('day_close')),
  null => null,
};

/// One line of a receipt: what was sold, at which VAT percent, its gross, net and tax.
typedef DsfinvkLine = ({String label, String quantity, String unit, String vatPercent, int grossMinor, int netMinor, int taxMinor});

/// A tender of a receipt: `cash`, `card`, `other`...
typedef DsfinvkTender = ({String kind, int amountMinor});

/// A finalized receipt: a sale, a correction (citing [corrects]) or a payment of an invoice.
class DsfinvkReceipt {
  const DsfinvkReceipt({
    required this.id,
    required this.kind,
    required this.number,
    required this.at,
    required this.tillId,
    required this.totalMinor,
    required this.taxMinor,
    required this.lines,
    required this.tenders,
    this.corrects = '',
    this.invoice = '',
    this.tse,
    this.filedUnder,
  });

  final String id;

  /// `sale`, `correction` or `payment`.
  final String kind;
  final String number;
  final DateTime at;

  /// The till of the session it was made in; empty when none.
  final String tillId;
  final int totalMinor;
  final int taxMinor;
  final List<DsfinvkLine> lines;
  final List<DsfinvkTender> tenders;

  /// The number of the receipt a correction corrects, or of the payment this one gives back; else empty.
  final String corrects;

  /// The number of the invoice a payment settles; empty for another kind.
  final String invoice;
  final CounterReceiptTse? tse;

  /// A correction is made without a till session: it goes with the receipt it corrects.
  final DsfinvkFiledUnder? filedUnder;

  static DsfinvkReceipt read(Object? json) {
    final r = JsonReader.of(json, context: 'counter_dsfinvk_period.receipts');
    final frozen = r.objectOrNull('frozen');
    return DsfinvkReceipt(
      id: r.string('id'),
      kind: r.string('kind'),
      number: r.stringOr('number'),
      at: _at(r, 'finalized_at')!,
      tillId: r.stringOr('till_id'),
      totalMinor: r.intOrNull('total_minor') ?? 0,
      taxMinor: r.intOrNull('tax_minor') ?? 0,
      lines: [for (final l in frozen?.list('lines') ?? const <Object?>[]) _line(l)],
      tenders: [
        for (final t in r.list('tenders'))
          switch (JsonReader.of(t, context: 'counter_dsfinvk_period.tenders')) {
            final x => (kind: x.string('kind'), amountMinor: x.intOrNull('amount_minor') ?? 0),
          },
      ],
      corrects: r.stringOr('corrects'),
      invoice: frozen?.objectOrNull('settles')?.stringOr('invoice_number') ?? '',
      tse: CounterReceiptTse.read(frozen?.raw('tse')),
      filedUnder: _filedUnder(r),
    );
  }

  static DsfinvkLine _line(Object? json) {
    final r = JsonReader.of(json, context: 'counter_dsfinvk_period.lines');
    final commercial = r.objectOrNull('commercial');
    final amounts = commercial?.objectOrNull('amounts');
    int minor(String key) => int.tryParse('${amounts?.raw(key) ?? 0}') ?? 0;
    return (
      label: r.stringOr('label'),
      quantity: '${commercial?.raw('quantity') ?? r.raw('quantity') ?? '1'}',
      unit: commercial?.objectOrNull('unit')?.stringOr('label') ?? '',
      vatPercent: '${r.raw('vat_percent') ?? ''}',
      grossMinor: minor('gross_minor'),
      netMinor: minor('net_minor'),
      taxMinor: minor('tax_minor'),
    );
  }
}

/// Money moved at a till without a sale: cash paid in or out (`paid_in`, `paid_out`), or a refund (`refund`), with the
/// TSE transaction that signed it.
typedef DsfinvkMovement = ({String id, String kind, int amountMinor, DateTime at, String tillId, String reason, String tender, CounterReceiptTse? tse,
    DsfinvkFiledUnder? filedUnder});

/// A day close of the business, or of its one [site].
typedef DsfinvkClose = ({String number, DateTime businessDate, DateTime closedAt, String site});

/// A TSE as its signed transactions name it; [replacedAt] when a successor began signing after its last use.
typedef DsfinvkTseUnit = ({String serial, String algorithm, String publicKey, DateTime? firstUse, DateTime? lastUse, DateTime? replacedAt});

/// A till's client at a TSE.
typedef DsfinvkTseClient = ({String serial, String client, String tillId, DateTime? firstUse, DateTime? lastUse});

/// One period of one business.
class DsfinvkPeriod {
  const DsfinvkPeriod({
    required this.from,
    required this.to,
    required this.timeZone,
    required this.business,
    required this.tills,
    required this.receipts,
    required this.movements,
    required this.closes,
    required this.units,
    required this.clients,
  });

  /// The business days covered, first and last.
  final DateTime from;
  final DateTime to;
  final String timeZone;
  final DsfinvkBusiness business;
  final List<DsfinvkTill> tills;
  final List<DsfinvkReceipt> receipts;
  final List<DsfinvkMovement> movements;
  final List<DsfinvkClose> closes;
  final List<DsfinvkTseUnit> units;
  final List<DsfinvkTseClient> clients;

  static DateTime _day(String text) => DateTime.utc(int.parse(text.substring(0, 4)), int.parse(text.substring(5, 7)), int.parse(text.substring(8, 10)));

  factory DsfinvkPeriod.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counter_dsfinvk_period');
    final period = JsonReader.of(r.raw('period'), context: 'counter_dsfinvk_period.period');
    final b = JsonReader.of(r.raw('business'), context: 'counter_dsfinvk_period.business');
    final tse = r.objectOrNull('tse');
    DsfinvkMovement movement(Object? m, String kind) {
      final x = JsonReader.of(m, context: 'counter_dsfinvk_period.movements');
      return (
        id: x.string('id'),
        kind: kind.isEmpty ? x.string('kind') : kind,
        amountMinor: x.intOrNull('amount_minor') ?? 0,
        at: _at(x, 'at')!,
        tillId: x.stringOr('till_id'),
        reason: x.stringOr('reason', x.stringOr('receipt')),
        tender: kind.isEmpty ? 'cash' : x.stringOr('kind'),
        tse: CounterReceiptTse.read(x.raw('tse')),
        filedUnder: _filedUnder(x),
      );
    }

    return DsfinvkPeriod(
      from: _day(period.string('from')),
      to: _day(period.string('to')),
      timeZone: period.string('time_zone'),
      business: (
        name: b.stringOr('name'),
        country: b.stringOr('country'),
        currency: b.stringOr('currency'),
        street: b.stringOr('street'),
        postalCode: b.stringOr('postal_code'),
        city: b.stringOr('city'),
        vatId: b.stringOr('vat_id'),
      ),
      tills: [
        for (final t in r.list('tills'))
          switch (JsonReader.of(t, context: 'counter_dsfinvk_period.tills')) {
            final x => (id: x.string('id'), name: x.stringOr('name'), active: x.boolOr('active', fallback: true)),
          },
      ],
      receipts: [for (final x in r.list('receipts')) DsfinvkReceipt.read(x)],
      movements: [
        for (final m in r.list('cash_entries')) movement(m, ''),
        for (final m in r.list('refunds')) movement(m, 'refund'),
      ]..sort((a, b) => a.at.compareTo(b.at) != 0 ? a.at.compareTo(b.at) : a.id.compareTo(b.id)),
      closes: [
        for (final c in r.list('day_closes'))
          switch (JsonReader.of(c, context: 'counter_dsfinvk_period.day_closes')) {
            final x => (
              number: x.string('number'),
              businessDate: _day(x.string('business_date')),
              closedAt: _at(x, 'closed_at')!,
              site: x.stringOr('site_key'),
            ),
          },
      ],
      units: [
        for (final u in tse?.list('units') ?? const <Object?>[])
          switch (JsonReader.of(u, context: 'counter_dsfinvk_period.tse.units')) {
            final x => (
              serial: x.string('serial'),
              algorithm: x.stringOr('algorithm'),
              publicKey: x.stringOr('public_key'),
              firstUse: _at(x, 'first_use'),
              lastUse: _at(x, 'last_use'),
              replacedAt: _at(x, 'replaced_at'),
            ),
          },
      ],
      clients: [
        for (final c in tse?.list('clients') ?? const <Object?>[])
          switch (JsonReader.of(c, context: 'counter_dsfinvk_period.tse.clients')) {
            final x => (
              serial: x.string('serial'),
              client: x.stringOr('client'),
              tillId: x.stringOr('till_id'),
              firstUse: _at(x, 'first_use'),
              lastUse: _at(x, 'last_use'),
            ),
          },
      ],
    );
  }
}
