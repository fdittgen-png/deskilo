// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's answer to the check of a period, worked out from the Demo's own rows with the server's words: what customers
// owe at two instants from the open amounts, what moved in between from the documents and payments themselves, the
// entries the Demo's book makes, and the files its log holds. The Demo credits a payment at once and holds one business
// in each store, so a provider's payment without a credit, or a row of another business, cannot arise in it.
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:meta/meta.dart' show visibleForTesting;

import '../../../../features/money/providers/period_check_providers.dart';
import '../../../settings/setting_defaults.g.dart';
import '../../demo_fixture.dart';
import '../../demo_space_pick.dart';
import '../book_period_repository.dart';
import '../book_profile_repository.dart';
import '../demo_money.dart';
import '../workspace_repository.dart';
import 'demo_payment_apply.dart' show demoAccountLeft, demoCreditUsedUp, demoKeptCredit;
import 'demo_payment_day.dart' show demoLastPaymentDay;

/// One figure at the start of a period, what moved it by the server's names, and the figure at its end.
class _Balance {
  int opening = 0;
  int closing = 0;
  final Map<String, int> moves = {};

  /// Adds [cents] to the movement [what].
  void move(String what, int cents) => moves[what] = (moves[what] ?? 0) + cents;

  /// The figure as the server writes it.
  Map<String, Object?> toJson() => {
    'opening_cents': opening,
    'movements': moves,
    'closing_cents': closing,
  };
}

/// Checks a period over one space's money, its book and its log of files.
@visibleForTesting
class DemoPeriodCheckReader implements PeriodCheckReader {
  const DemoPeriodCheckReader({
    required this.space,
    required this.books,
    required this.periods,
    required this.now,
  });

  final DemoSpaceParts space;
  final FakeBookProfileRepository books;
  final FakeBookPeriodRepository periods;

  /// The moment the check is read.
  final DateTime Function() now;

  DemoMoney get _money => space.money;

  @override
  Future<PeriodCheck> read(
    String workspaceId,
    String issuerSiteId,
    DateTime from,
    DateTime to,
  ) async {
    final start = DateTime(from.year, from.month, from.day);
    final end = DateTime(to.year, to.month, to.day + 1);
    final invoices = [
      for (final i in await _money.invoiceQueries.fetchInvoices(workspaceId))
        if (i.totalCents != 0) i,
    ];
    final matches = await _money.invoiceQueries.fetchInvoiceMatches(
      workspaceId,
    );
    // the Demo's documents name no site: the default one answers for them
    final own =
        space.workspaces.sites.any((s) => s.id == issuerSiteId && s.isDefault)
        ? invoices
        : const <Invoice>[];
    final sections = {
      'receivables': _receivables(invoices, matches, start, end),
      'postings': await _postings(workspaceId, issuerSiteId, own, from, to),
      'provider': _part(const []),
      'checks': _part(const []),
      'exports': await _exports(workspaceId, own, matches, start, end),
    };
    final states = {for (final s in sections.values) s['state']};
    final answer = {
      'workspace_id': workspaceId,
      'issuer_site_id': issuerSiteId,
      'from': isoDay(start),
      'to': isoDay(to),
      'state': states.contains('unavailable')
          ? 'unavailable'
          : states.contains('differences')
          ? 'differences'
          : 'clean',
      ...sections,
    };
    return PeriodCheck.fromJson({
      ...answer,
      'digest': sha256.convert(utf8.encode(jsonEncode(answer))).toString(),
      'read_at': now().toIso8601String(),
    });
  }

  /// A part with [differences]; clean without any.
  static Map<String, Object?> _part(
    List<Map<String, Object?>> differences, [
    Map<String, Object?> more = const {},
  ]) => {
    'state': differences.isEmpty ? 'clean' : 'differences',
    'differences': differences,
    'known': const <Object?>[],
    ...more,
  };

  /// What customers owe at [start] and at [end], and what moved it, one table per currency. A document whose movements
  /// do not explain what is left of it is a difference.
  Map<String, Object?> _receivables(
    List<Invoice> invoices,
    Map<String, InvoiceMatch> matches,
    DateTime start,
    DateTime end,
  ) {
    final owed = <String, _Balance>{};
    final differences = <Map<String, Object?>>[];
    final groupedAt = {for (final i in invoices) i.id: i.issuedAt};
    for (final i in invoices) {
      final table = owed.putIfAbsent(i.currency, _Balance.new);
      int usedUp(DateTime at) => _usedUpAt(i, invoices, matches, groupedAt, at);
      final opening = _leftAt(i, matches[i.id], groupedAt, start) + usedUp(start);
      final closing = _leftAt(i, matches[i.id], groupedAt, end) + usedUp(end);
      table
        ..opening += opening
        ..closing += closing;
      var moved = 0;
      final moves = _movesOf(i, matches[i.id], groupedAt)
          .followedBy(_usedUpMoves(i, matches[i.creditOfInvoiceId]?.writeoffAt, groupedAt, usedUp));
      for (final (what, cents, at) in moves) {
        if (at.isBefore(start) || !at.isBefore(end)) continue;
        table.move(what, cents);
        moved += cents;
      }
      if (opening + moved == closing) continue;
      differences.add({
        'reason': 'does_not_add_up',
        'customer_id': i.memberId,
        'document_id': i.id,
        'number': i.number,
        'currency': i.currency,
        'difference_cents': closing - opening - moved,
      });
    }
    final unspent = _unspent(matches, start, end);
    return _part(differences, {
      'reconstructed_before': false,
      'currencies': [
        for (final MapEntry(key: currency, value: table) in owed.entries)
          {
            'currency': currency,
            ...table.toJson(),
            if (currency == _ledgerCurrency) 'unspent': unspent.toJson(),
          },
      ],
    });
  }

  /// The currency the space keeps its customer accounts in.
  String get _ledgerCurrency =>
      space.workspaces.workspaces.firstOrNull?.currencyCode ?? '';

  /// What is owed on [i] just before [at]; a voided document, and one that went onto a collective invoice, owes nothing.
  int _leftAt(
    Invoice i,
    InvoiceMatch? match,
    Map<String, DateTime> groupedAt,
    DateTime at,
  ) {
    bool before(DateTime? t) => t != null && t.isBefore(at);
    if (!before(i.issuedAt) ||
        before(i.voidedAt) ||
        before(groupedAt[i.settledByInvoiceId])) {
      return 0;
    }
    final parts = _partsOf(i);
    if (parts.isNotEmpty) {
      return parts
          .where((p) => before(_countedAt(p)))
          .fold(i.totalCents, (left, p) => left + p.amountCents);
    }
    final paid = before(match?.matchedAt) ? match : null;
    return demoAccountLeft(
      i,
      before(paid?.writeoffAt) ? paid : paid?.copyWith(writeoffAt: null),
      kept: demoKeptCredit(_money, i.id, before: before),
    );
  }

  /// What the written-off invoice of credit note [i] had used up of it just before [at]; nothing for another document.
  int _usedUpAt(
    Invoice i,
    List<Invoice> invoices,
    Map<String, InvoiceMatch> matches,
    Map<String, DateTime> groupedAt,
    DateTime at,
  ) {
    final match = matches[i.creditOfInvoiceId];
    if (!(match?.writeoffAt?.isBefore(at) ?? false)) return 0;
    return demoCreditUsedUp(
      i,
      documents: invoices,
      match: match,
      openOf: (note) => -_leftAt(note, matches[note.id], groupedAt, at),
    );
  }

  /// The movements of what its invoice used up of credit note [i]: with the write-off at [off], or when the credit note
  /// was issued after it. One cancelled or grouped later gives it back.
  static Iterable<(String, int, DateTime)> _usedUpMoves(
    Invoice i,
    DateTime? off,
    Map<String, DateTime> groupedAt,
    int Function(DateTime at) usedUp,
  ) sync* {
    if (off == null || !i.isCreditNote) return;
    final since = off.isAfter(i.issuedAt) ? off : i.issuedAt;
    final gone = i.voidedAt ?? groupedAt[i.settledByInvoiceId];
    if (gone != null && !gone.isAfter(since)) return;
    final cents = usedUp(gone ?? since.add(const Duration(microseconds: 1)));
    yield ('written_off', cents, since);
    if (gone != null) yield (i.voidedAt != null ? 'voided' : 'grouped', -cents, gone);
  }

  /// The parts in which credit note [i] was paid back or kept as credit, those that stand; none for any other document.
  List<CreditNoteRefund> _partsOf(Invoice i) => [
    for (final p in _money.creditNoteRefundsStore[i.id] ?? const <CreditNoteRefund>[])
      if (!p.pending) p,
  ];

  /// When [part] began to count on the customer's account, which can be after the day it is booked on.
  static DateTime _countedAt(CreditNoteRefund part) => part.recordedAt ?? part.paidAt;

  /// The day of each payment under [match], and when it was entered.
  Iterable<(DateTime, DateTime)> _paymentDays(InvoiceMatch match) =>
      (_money.invoiceMatchPaymentsStore[match.invoiceId] ?? [match])
          .where((p) => !p.pending)
          .map((p) => (p.matchedAt, _enteredAt(p)));

  /// When [part] was written, which can be after the day it counts on: a file made before then does not hold it.
  DateTime _enteredAt(InvoiceMatch part) => demoLastPaymentDay(
    part.matchedAt,
    _money.ledger.where((e) => e.id == part.paymentLedgerId).firstOrNull?.createdAt ?? part.matchedAt,
  );

  /// Everything that moved what is owed on [i]: the movement by the server's name, its amount and its moment.
  Iterable<(String, int, DateTime)> _movesOf(
    Invoice i,
    InvoiceMatch? match,
    Map<String, DateTime> groupedAt,
  ) sync* {
    final issued = i.kind == InvoiceKind.settlement
        ? 'grouped'
        : i.isCreditNote
        ? 'credited'
        : 'invoiced';
    yield (issued, i.totalCents, i.issuedAt);
    var left = i.totalCents;
    final parts = _partsOf(i);
    if (parts.isNotEmpty) {
      for (final p in parts) {
        yield ('refunded', p.amountCents, _countedAt(p));
        left += p.amountCents;
      }
    } else if (match != null && !match.pending) {
      if (i.isCreditNote) {
        // paid back, or taken off an invoice: either way this much of it is used up
        final used = match.settles == MatchResolution.refunded
            ? match.paidCents.abs().clamp(0, -left)
            : -left;
        yield ('refunded', used, match.matchedAt);
        left += used;
      } else {
        final kept = demoKeptCredit(_money, i.id);
        final paid = match.paidCents - kept;
        yield ('paid', -paid, match.matchedAt);
        // more than was asked for, accepted: the invoice is paid and does not turn negative
        if (paid > left) yield ('overpaid', paid - left, match.matchedAt);
        left -= paid.clamp(0, left);
      }
      if (match.writeoffAt case final at?) {
        yield ('written_off', -left, at);
        left = 0;
      }
    }
    if (i.voidedAt case final at?) {
      yield ('voided', -left, at);
    } else if (groupedAt[i.settledByInvoiceId] case final at?) {
      yield ('grouped', -left, at);
    }
  }

  /// The money of customers that no invoice has taken: received in the period, and applied in it. A payment counts as
  /// applied when the document it paid was matched.
  _Balance _unspent(
    Map<String, InvoiceMatch> matches,
    DateTime start,
    DateTime end,
  ) {
    final usedAt = {
      for (final m in matches.values) ?m.paymentLedgerId: m.matchedAt,
    };
    final balance = _Balance();
    for (final e in _money.ledger) {
      final money =
          e.kind == LedgerKind.credit &&
          (e.category == LedgerCategory.payment ||
              e.category == LedgerCategory.adjustment);
      if (!money) continue;
      final used = e.amountCents - _money.remainingOf(e);
      int leftAt(DateTime at) => !e.createdAt.isBefore(at)
          ? 0
          : (usedAt[e.id] ?? e.createdAt).isBefore(at)
          ? e.amountCents - used
          : e.amountCents;
      final opening = leftAt(start);
      final closing = leftAt(end);
      final received = !e.createdAt.isBefore(start) && e.createdAt.isBefore(end)
          ? e.amountCents
          : 0;
      balance
        ..opening += opening
        ..closing += closing
        ..move(
          _money.keptRefundCredits.contains(e.id) ? 'credited' : 'received',
          received,
        )
        ..move('applied', closing - opening - received);
    }
    return balance;
  }

  /// The documents of the period the Demo's book made no entry for, and what holds entries up.
  Future<Map<String, Object?>> _postings(
    String workspaceId,
    String issuerSiteId,
    List<Invoice> own,
    DateTime from,
    DateTime to,
  ) async {
    final start = DateTime(from.year, from.month, from.day);
    final end = DateTime(to.year, to.month, to.day + 1);
    final book = await books.fetchPostings(
      workspaceId,
      issuerSiteId,
      start,
      end.subtract(const Duration(microseconds: 1)),
    );
    final booked = {for (final p in book.postings) p.documentId};
    String wire(PostingBlock block) =>
        block == PostingBlock.documentsWithoutIssuer
        ? 'documents_without_issuer'
        : block.name;
    return _part([
      for (final i in own)
        if (!i.isVoided &&
            i.kind != InvoiceKind.settlement &&
            !i.issuedAt.isBefore(start) &&
            i.issuedAt.isBefore(end) &&
            !booked.contains(i.id))
          {
            'reason': 'no_posting',
            'document_id': i.id,
            'number': i.number,
            'currency': i.currency,
            'total_cents': i.totalCents,
            'block': '',
          },
      for (final b in book.blockers)
        {'reason': 'blocked', 'block': wire(b.block), 'subject': b.subject},
      ?_unpaid(end, kind: 'card', reason: 'till_cards_unpaid', days: SettingDefaults.bankCardDaysUnpaid),
      ?_unpaid(
        end,
        kind: 'meal_voucher',
        reason: 'till_vouchers_unpaid',
        days: SettingDefaults.bankMealVoucherDaysUnpaid,
      ),
    ]);
  }

  /// The takings of [kind] at the till before [end] that the bank should have by now, more than [days] days later, as one
  /// line for [reason]; null without any.
  Map<String, Object?>? _unpaid(DateTime end, {required String kind, required String reason, required int days}) {
    final last = now().subtract(Duration(days: days + 1));
    final late = [
      for (final d in _money.till()?.cardsOpen(_money.cardsPaid) ?? const <({DateTime day, String kind, int cents})>[])
        if (d.kind == kind && isoDay(d.day).compareTo(isoDay(end)) < 0 && isoDay(d.day).compareTo(isoDay(last)) <= 0) d,
    ];
    if (late.isEmpty) return null;
    return {
      'reason': reason,
      'day': isoDay(late.first.day),
      'last_day': isoDay(late.last.day),
      'count': late.length,
      'days': days,
      'total_cents': late.fold<int>(0, (sum, d) => sum + d.cents),
      'currency': _ledgerCurrency,
    };
  }

  /// The documents that no file of the log holds as they are now. A space that keeps neither periods nor connected
  /// systems keeps no such log, and what was sent is then not known.
  Future<Map<String, Object?>> _exports(
    String workspaceId,
    List<Invoice> own,
    Map<String, InvoiceMatch> matches,
    DateTime start,
    DateTime end,
  ) async {
    if (!space.workspaces.keepsFileLog(workspaceId)) {
      return const {
        'state': 'unavailable',
        'reason': 'exports_not_logged',
        'code': 'exports_not_logged',
      };
    }
    final files = (await periods.fetch(workspaceId)).exports;
    final differences = [
      for (final i in own)
        if (i.kind != InvoiceKind.settlement)
          ?_unsent(i, matches[i.id], files, start, end),
    ];
    return _part(differences, {
      'last_export_at': _latest([
        for (final f in files)
          if (f.from.isBefore(end) && !f.to.isBefore(start)) f.exportedAt,
      ])?.toIso8601String(),
    });
  }

  /// [i] as a difference when one of its days in the period is in no file made after that day's last change.
  Map<String, Object?>? _unsent(
    Invoice i,
    InvoiceMatch? match,
    List<BookExport> files,
    DateTime start,
    DateTime end,
  ) {
    final confirmed = match != null && !match.pending ? match : null;
    final parts = _partsOf(i);
    final open = [
      for (final (day, at) in [
        (i.issuedAt, i.voidedAt ?? i.issuedAt),
        for (final p in parts) (p.paidAt, _countedAt(p)),
        if (confirmed != null && parts.isEmpty) ..._paymentDays(confirmed),
        if (confirmed?.writeoffAt case final off?) (off, off),
      ])
        if (!day.isBefore(start) && day.isBefore(end))
          if (_lastFileOf(day, files) case final file
              when file == null || !file.isAfter(at))
            (at: at, file: file),
    ];
    if (open.isEmpty) return null;
    final sent = _latest([for (final o in open) ?o.file]);
    // a cancelled document that was in no file is in none: nothing is missing
    if (i.isVoided && (sent == null || !sent.isAfter(i.issuedAt))) return null;
    return {
      'reason': sent == null ? 'never_exported' : 'changed_after_export',
      'document_id': i.id,
      'number': i.number,
      'changed_at': _latest([for (final o in open) o.at])!.toIso8601String(),
      'exported_at': sent?.toIso8601String(),
    };
  }

  /// When the last of [files] that covers [day] was made; null when none does.
  static DateTime? _lastFileOf(DateTime day, List<BookExport> files) =>
      _latest([
        for (final f in files)
          if (!day.isBefore(f.from) &&
              day.isBefore(DateTime(f.to.year, f.to.month, f.to.day + 1)))
            f.exportedAt,
      ]);

  /// The latest of [moments]; null without any.
  static DateTime? _latest(Iterable<DateTime> moments) => moments.fold(
    null,
    (last, t) => last == null || t.isAfter(last) ? t : last,
  );
}

/// The check of the space the scope is looking at, over that space's own money, book and log.
Override demoPeriodCheckOverride(DemoFixture fixture) =>
    periodCheckReaderProvider.overrideWith((ref) {
      final open = demoOpenSpace(ref);
      final stores = fixture.stores.at(open);
      return DemoPeriodCheckReader(
        space: fixture.space(open),
        books: stores.books,
        periods: stores.periods,
        now: () => fixture.seededAt,
      );
    });
