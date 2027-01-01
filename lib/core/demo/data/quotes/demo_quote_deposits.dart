// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The deposit of an accepted quote in the Demo: the same split over the rates, the same order of refusals and the same
// words as prepare_quote_deposit_v1 and issue_quote_deposit_v1, issued through the space's own money.
import 'dart:math';

import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import '../../../documents/deposit_wording.dart';
import '../../demo_workspace_context.dart';
import '../demo_line_prices.dart';
import '../demo_workspace_domain.dart';
import '../money/demo_standalone_invoice_commands.dart';
import '../money/standalone/demo_charge_facts.dart';
import 'demo_invoice_through_money.dart';
import 'demo_quote_book.dart';
import 'demo_quote_records.dart';
import 'demo_quotes_domain.dart';

/// Refuses a deposit asked before its money in [country] where none can be asked, by the server's rule: the refusal says
/// whether money received on an order would get its deposit invoice there.
void refuseDepositBeforeMoney(String country) {
  final reference = demoTaxReference();
  if (reference.quoteDepositSupported(country)) return;
  throw QuoteDepositRefusal(
    reference.depositOnlyReceived(country) ? QuoteDepositRefusalKind.receivedOnly : QuoteDepositRefusalKind.country);
}

/// One part of a deposit: what is asked at one rate and category, for goods or for a service. Its `sells` is the word
/// all its lines agree on, where at least one of them was asked and answered.
typedef DemoDepositPart = ({
  num percent,
  String category,
  String kind,
  bool property,
  String? sells,
  String? rateId,
  int cents,
});

/// What a frozen line of a quote says it sells, by its supply or by its answer; null for a line nobody asked.
String? _saidOf(Map<Object?, Object?> facts) => switch (facts['supply']) {
  'goods' => 'goods',
  'property' => 'service',
  _ => facts['sells'] as String?,
};

/// [amount] shared over the frozen lines [frozen], one part per rate, category and kind, in proportion to their gross.
/// Whole cents: each part is rounded down, and the cents left over go one by one to the largest remainders, a tie to
/// the part whose line comes first. [typed] are the same lines as they were typed: they name the rate. [taken] is what the
/// deposits that stand took of each part: only what a part still has takes a share.
List<DemoDepositPart> demoDepositSplit(
  List<Map<String, Object?>> frozen,
  List<StandaloneLine> typed,
  int amount, {
  Map<(num, String, String), int> taken = const {},
}) {
  final parts = <
    (num, String, String),
    ({int gross, bool property, bool answered, Set<String?> said, String? rateId})
  >{};
  for (final l in frozen) {
    final facts = l['commercial']! as Map;
    // a delivery charge that belongs to the goods counts as goods
    final charged = demoChargeOfGoods(facts, typed);
    final kind = facts['supply'] == 'goods' || charged ? 'goods' : 'service';
    final key = (l['vat_percent']! as num, '${l['vat_category'] ?? ''}', kind);
    final before = parts[key];
    parts[key] = (
      gross: (before?.gross ?? 0) + int.parse((facts['amounts']! as Map)['gross_minor']! as String),
      property: (before?.property ?? true) && facts['supply'] == 'property',
      answered: (before?.answered ?? false) || charged || facts['sells'] != null,
      said: {...?before?.said, if (charged) 'goods' else _saidOf(facts)},
      rateId: before?.rateId ?? typed.where((t) => t.lineId == facts['line_id']).firstOrNull?.vatRateId,
    );
  }
  final entries = parts.entries.toList();
  final has = [for (final e in entries) max(0, e.value.gross - (taken[e.key] ?? 0))];
  final whole = has.fold(0, (sum, gross) => sum + gross);
  if (whole <= 0) return const [];
  final byRemainder = [for (var i = 0; i < entries.length; i++) i]
    ..sort((a, b) {
      final order = (amount * has[b] % whole).compareTo(amount * has[a] % whole);
      return order == 0 ? a.compareTo(b) : order;
    });
  final cents = [for (final gross in has) amount * gross ~/ whole];
  final left = amount - cents.fold<int>(0, (sum, c) => sum + c);
  for (final i in byRemainder.take(left)) {
    cents[i]++;
  }
  return [
    for (final (i, MapEntry(key: (percent, category, kind), :value)) in entries.indexed)
      if (cents[i] > 0)
        (
          percent: percent,
          category: category,
          kind: kind,
          property: value.property,
          sells: value.answered && value.said.length == 1 ? value.said.single : null,
          rateId: value.rateId,
          cents: cents[i],
        ),
  ];
}

/// [percent] of [total] in whole cents, half up; a share that may not be is refused. Two decimals at most.
int demoDepositShare(int total, num percent) {
  final hundredths = (percent * 100).round();
  if (percent <= 0 || percent >= 100 || (percent * 100 - hundredths).abs() > 1e-6) {
    throw const QuoteDepositRefusal(QuoteDepositRefusalKind.share);
  }
  return (total * hundredths + 5000) ~/ 10000;
}

/// The lines of the deposit invoice over [parts], each saying [label] and named by [id] and its place.
List<StandaloneLine> demoDepositLines(
  List<DemoDepositPart> parts,
  String label,
  String id, {
  required String currency,
}) => [
  for (final (i, p) in parts.indexed)
    StandaloneLine(
      lineId: '$id-${i + 1}',
      description: label,
      quantity: '1',
      unitCode: 'piece',
      unitLabel: 'pc',
      unEceCode: 'H87',
      unitPrice: demoAmountText(p.cents, currency: currency),
      grossPrice: true,
      supply: p.property ? 'property' : 'general',
      sells: p.property ? null : p.sells,
      vatRateId: p.rateId,
    ),
];

/// What a deposit's draft says, to see whether it still matches what is in force.
String demoDepositSaying(List<StandaloneLine> lines) =>
    lines.map((l) => [l.description, l.unitPrice, l.supply, l.vatRateId].join('|')).join('\n');

/// The draft a deposit was prepared with.
typedef _Prepared = ({String draftId, int revision, DepositAsk ask, String said, String digest});

/// The two deposit commands over the quotes of a Demo space.
class DemoQuoteDeposits implements QuoteDepositPort {
  DemoQuoteDeposits(this._b);

  final DemoQuoteBook _b;
  final Map<String, _Prepared> _open = {};

  /// The draft a deposit of [quoteId] was prepared with and not issued; null without one.
  String? draftOf(String quoteId) => _open[quoteId]?.draftId;

  /// Lets go of that draft: its quote was set aside.
  void forgetDraft(String quoteId) => _open.remove(quoteId);

  /// Whether what is asked now happened before the visitor came.
  bool _past = false;

  /// Runs [body] as something that happened before the visitor came: it asks no function of the business, so that the
  /// deposit is there also for somebody who switched quotes or standalone invoices off first.
  Future<void> beforeTheVisit(Future<void> Function() body) async {
    _past = true;
    try {
      await body();
    } finally {
      _past = false;
    }
  }

  /// Refuses, in the server's order, everybody while quotes are off in [workspaceId], which they also are while
  /// standalone invoices are, then whoever may not issue invoices; notes [call].
  void _check(String call, String workspaceId) {
    final functions = switch (_b.invoicing) {
      final DemoStandaloneInvoiceCommands c => c.money.functions,
      _ => null,
    };
    if (!_past && functions != null && !functions.isOn(WorkspaceFeature.customerQuotes, workspaceId)) {
      throw const QuoteRefusal(QuoteRefusalKind.featureOff);
    }
    _b.check(call, write: true);
  }

  /// The space's money; a quote book without one asks no deposit.
  DemoStandaloneInvoiceCommands get _commands => switch (_b.invoicing) {
    final DemoStandaloneInvoiceCommands c => c,
    _ => throw const QuoteRefusal(QuoteRefusalKind.state),
  };

  /// The quote a deposit may be asked on, refused in the server's order: the country, what is invoiced, what is not
  /// accepted, and a deposit that stands.
  DemoQuote _askable(String workspaceId, String quoteId) {
    final q = _b.find(workspaceId, quoteId);
    final deposits = _commands.deposits;
    refuseDepositBeforeMoney(deposits.countryOf(workspaceId));
    if (q.status != QuoteStatus.accepted ||
        _b.orderOf(workspaceId, quoteId)?.status == 'invoiced' ||
        deposits.standing(quoteId) != null) {
      throw const QuoteRefusal(QuoteRefusalKind.state);
    }
    return q;
  }

  /// The deposit [ask] makes of what is in force: the confirmed order made from the quote, else the accepted revision.
  ({int amount, List<DemoDepositPart> parts, List<StandaloneLine> lines}) _made(
    String workspaceId,
    DemoQuote q,
    DepositAsk ask,
  ) {
    final accepted = q.revisions.firstWhere((r) => r.revision == q.decision!.revision);
    final base = _b.inForceOfQuote(workspaceId, q.id) ?? (lines: accepted.lines, frozen: accepted.frozen);
    final total = base.frozen.fold(0, (sum, l) => sum + (l['amount_cents']! as int));
    final amount = switch (ask) {
      DepositShare(:final percent) => demoDepositShare(total, percent),
      DepositAmount(:final cents) => cents,
    };
    // what the payments of its order already took is not asked again
    final taken = _commands.deposits.takenOf(_b.orderOf(workspaceId, q.id)?.id, q.id);
    final below = min(total, total + 1 - taken.values.fold<int>(0, (sum, cents) => sum + cents));
    if (amount <= 0 || amount >= below) {
      throw QuoteDepositRefusal(QuoteDepositRefusalKind.amount, belowCents: below);
    }
    final deposits = _commands.deposits;
    final language = deposits.languageOf(workspaceId, q.subjectId);
    final label = depositLineLabel(
      quoteDepositSubject(q.reference ?? '', percent: switch (ask) {
        DepositShare(:final percent) => percent,
        DepositAmount() => null,
      }, language: language),
      language: language,
      arrhes: deposits.isArrhes(workspaceId, q.subjectId),
    );
    final parts = demoDepositSplit(base.frozen, base.lines, amount, taken: taken);
    return (
      amount: amount,
      parts: parts,
      lines: demoDepositLines(parts, label, 'deposit-${q.id}-${deposits.asked.length + 1}', currency: _b.currency),
    );
  }

  @override
  Future<QuoteConversionPrep> prepare(
    String workspaceId,
    String quoteId, {
    required DepositAsk ask,
    required DateTime dueOn,
  }) async {
    _check('prepareDeposit', workspaceId);
    final q = _askable(workspaceId, quoteId);
    final made = _made(workspaceId, q, ask);
    final commands = _commands;
    final accepted = q.revisions.firstWhere((r) => r.revision == q.decision!.revision);
    final before = _open[quoteId];
    final prepared = await demoPrepareInvoice(
      commands,
      workspaceId,
      StandaloneDraft(
        draftId: before?.draftId,
        revision: before?.revision,
        subjectMemberId: q.subjectId,
        serviceDate: commands.today,
        dueOn: dueOn,
        buyerReference: accepted.buyerReference,
        purchaseOrder: accepted.purchaseOrder,
        lines: made.lines,
      ),
      (totalCents: made.amount, currency: _b.currency, digestKey: 'deposit-$quoteId'),
      deposit: (kinds: [for (final p in made.parts) p.kind], quoteId: quoteId, orderId: null),
    );
    _open[quoteId] = (
      draftId: prepared.draftId,
      revision: prepared.prep.draftRevision,
      ask: ask,
      said: demoDepositSaying(made.lines),
      digest: prepared.digest,
    );
    return prepared.prep;
  }

  @override
  Future<QuoteConverted> issue(
    String workspaceId,
    String quoteId, {
    required int draftRevision,
    required String requestId,
    String? reviewedDigest,
  }) async {
    _check('issueDeposit', workspaceId);
    final commands = _commands;
    final deposits = commands.deposits;
    // a request answered before gives the same answer, also after the deposit was given back
    if (commands.money.invoiceReceipts['$workspaceId|$requestId'] case final known?) {
      final number = commands.money.invoices.firstWhere((i) => i.id == known).number;
      return QuoteConverted(invoiceId: known, number: number, replayed: true);
    }
    final q = _askable(workspaceId, quoteId);
    final open = _open[quoteId] ?? (throw const QuoteRefusal(QuoteRefusalKind.state));
    if (open.revision != draftRevision) throw const QuoteRefusal(QuoteRefusalKind.stale);
    final made = _made(workspaceId, q, open.ask);
    // an order amended since the preview makes another deposit
    if (demoDepositSaying(made.lines) != open.said) throw const QuoteRefusal(QuoteRefusalKind.stale);
    if (open.digest.isNotEmpty && reviewedDigest != open.digest) {
      throw QuoteRefusal(QuoteRefusalKind.needsReview, detail: open.digest);
    }
    final lines = commands.build(workspaceId, open.draftId).preview?['lines'] as List<Map<String, Object?>>?;
    final issued = await commands.issue(
      workspaceId: workspaceId,
      draftId: open.draftId,
      revision: draftRevision,
      requestId: requestId,
    );
    deposits.asked.add((
      quoteId: quoteId,
      orderId: null,
      paymentId: null,
      invoiceId: issued.invoiceId,
      percent: switch (open.ask) {
        DepositShare(:final percent) => percent,
        DepositAmount() => null,
      },
      amountCents: made.amount,
      askedOn: commands.today,
      lines: lines ?? const [],
    ));
    _open.remove(quoteId);
    return QuoteConverted(invoiceId: issued.invoiceId, number: issued.number, replayed: false);
  }
}
