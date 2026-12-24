// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3785 — the overview's own figures of a Demo space, read now from that
// space's members, requests and invoices with the server's rules:
//
//   * people.active_memberships_current (`kpi_memberships_current`, 0536):
//     the active people with a plan above 0 or a running membership,
//     each once, and the active people beside them;
//   * sessions.places_booked_ahead and sessions.passes_ending, counted from
//     the two lists of the Demo's classes (`DemoSessionAnalysis`);
//   * operations.pending_actions_current (`kpi_pending_actions_current`,
//     0598): the requests whose status is still pending plus the people
//     whose membership is still pending, the whole space's, not one
//     reader's list;
//   * sales.overdue_receivables (`kpi_overdue_receivables`, 0536): the
//     collectible remainder of every issued invoice in the overdue phase of
//     `invoice_dunning_state_core` (0331) without a hold; an unknown due
//     date and a hold are counted apart; an overdue invoice in another
//     currency leaves the amount unknown (`currency_mix`).
//
// A period that is not the current month gets today's value, said as such
// (`not_recorded` / `current_state`): no history is kept.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../features/events/domain/workspace_event.dart';
import '../../../features/money/domain/invoice_due.dart';
import '../../../features/workspace/domain/kpi_contract.dart';
import '../../../features/workspace/domain/kpi_overview.dart';
import '../../../features/workspace/domain/member.dart';
import '../demo_clock.dart';
import '../seed/demo_course_features.dart' show ClassAhead;
import 'demo_money.dart';
import 'demo_session_analysis.dart';
import 'event_repository.dart';
import 'workspace_repository.dart';

/// Where an invoice stands in the dunning rules (0331), as far as the
/// overview reads it.
enum _DunningPhase { settled, unknownMaturity, preDue, dueToday, overdue }

/// One invoice's state by `invoice_dunning_state_core`.
typedef _DunningFacts = ({
  _DunningPhase phase,
  int collectible,
  String? hold,
  String currency,
});

/// The resolutions that settle an invoice whatever was paid (0331).
const _settling = {
  MatchResolution.exact,
  MatchResolution.overForced,
  MatchResolution.overCreditNote,
  MatchResolution.refunded,
};

/// The credit notes that credit [invoice]: what they give back in its
/// currency, less what was paid back on them, and how many are in another one
/// (`v_credits` less `v_refunded`, `v_foreign`).
({int credited, int foreign}) _creditsOf(
  Invoice invoice,
  DemoMoney money,
) {
  var credited = 0, foreign = 0;
  for (final c in money.invoices) {
    if (c.creditOfInvoiceId != invoice.id ||
        c.totalCents >= 0 ||
        c.voidedAt != null ||
        c.settledByInvoiceId != null) {
      continue;
    }
    if (c.currency == invoice.currency) {
      final match = money.invoiceMatchesStore[c.id];
      final refunded = match != null && !match.pending && match.settles == MatchResolution.refunded;
      credited -= c.totalCents + (refunded ? match.paidCents.abs() : 0);
    } else {
      foreign++;
    }
  }
  return (credited: credited, foreign: foreign);
}

/// What is still collectible on [invoice] (0331 `v_collectible`): nothing
/// once voided, regrouped, written off or settled by its match; else the
/// total less the confirmed payment and the credits, never below 0.
int _collectible(Invoice invoice, InvoiceMatch? match, int credited) {
  final confirmed = match != null && !match.pending ? match : null;
  if (invoice.voidedAt != null ||
      invoice.settledByInvoiceId != null ||
      confirmed?.writeoffAt != null ||
      _settling.contains(confirmed?.settles)) {
    return 0;
  }
  final left = invoice.totalCents - (confirmed?.paidCents ?? 0) - credited;
  return left > 0 ? left : 0;
}

/// The phase of an invoice with [collectible] left, due on [due], on
/// [today] (`v_phase`): the due day itself is "due today", not overdue.
_DunningPhase _phase(int collectible, DateTime? due, DateTime today) {
  if (collectible == 0) return _DunningPhase.settled;
  if (due == null) return _DunningPhase.unknownMaturity;
  return switch (dueStateOn(due, today)) {
    DueState.beforeTerm => _DunningPhase.preDue,
    DueState.dueToday => _DunningPhase.dueToday,
    DueState.late => _DunningPhase.overdue,
  };
}

/// `invoice_dunning_state_core` (0331) over the Demo's money, as of [today]:
/// what is still collectible on [invoice], in which phase, and the hold
/// that keeps it from the reminders (a recorded one, else another
/// currency's credit, else a payment waiting for its validation).
_DunningFacts _dunningFactsOf(
  Invoice invoice,
  DemoMoney money,
  DateTime today,
) {
  final (:credited, :foreign) = _creditsOf(invoice, money);
  final match = money.invoiceMatchesStore[invoice.id];
  final collectible = _collectible(invoice, match, credited);
  final pending = match != null && match.pending && match.paidCents > 0;
  return (
    phase: _phase(collectible, invoice.dueOn, today),
    collectible: collectible,
    hold:
        money.dunningHolds[invoice.id] ??
        (foreign > 0 ? 'mixed_currency' : (pending ? 'pending_payment' : null)),
    currency: invoice.currency,
  );
}

class DemoOverviewKpiRepository implements OverviewKpiRepository {
  DemoOverviewKpiRepository({
    required this.workspaces,
    required this.events,
    required this.money,
    required this.now,
    this.timezoneOf,
    this.analysis,
    this.firstFigures,
  });

  /// The figures counted from the lists of the money, the till and the stock; null in a space asked for none of them.
  final DemoFirstFigures? firstFigures;

  /// What the business's classes, passes and memberships are read from; null in a space asked for nothing of them.
  final DemoSessionAnalysis? analysis;

  /// The space's record and its memberships.
  final FakeWorkspaceRepository workspaces;
  final FakeEventRepository events;
  final DemoMoney money;

  /// The Demo's clock, an instant.
  final DateTime now;

  /// #3797 — the space's time zone: its month and its day are read on its
  /// wall clock, as the server reads them. Null: [now] as it is (a test).
  final String Function(String workspaceId)? timezoneOf;

  @override
  Future<OverviewFigure> figure(
    String workspaceId,
    String kpiId, {
    required String fromMonth,
    required String toMonth,
  }) async {
    final today = demoWallClockOr(now, timezoneOf?.call(workspaceId));
    final month = yearMonth(today.year, today.month);
    final current =
        month.compareTo(fromMonth) >= 0 && month.compareTo(toMonth) <= 0;
    final members = [
      for (final m in await workspaces.fetchMembers(workspaceId))
        if (m.workspaceId == workspaceId) m,
    ];
    int count(bool Function(Member) where) => members.where(where).length;
    return switch (kpiId) {
      activeMembershipsKpiId => await _memberships(workspaceId, members, current),
      classPlacesKpiId => await _classPlaces(workspaceId, current),
      passesEndingKpiId => await _passesEnding(workspaceId, current),
      'operations.pending_actions_current' => _count(
        events.events
                .where(
                  (e) =>
                      e.workspaceId == workspaceId &&
                      e.status == EventStatus.pending,
                )
                .length +
            count((m) => m.status == MemberStatus.pending),
        current,
      ),
      'sales.overdue_receivables' => _overdue(workspaceId, current, today),
      _ => await (firstFigures ?? (throw KpiUnavailable('no overview figure $kpiId'))).figure(
        workspaceId,
        kpiId,
        analysis: _analysis,
        currency: _currencyOf(workspaceId),
        now: now,
        current: current,
      ),
    };
  }

  /// The active people with a plan above 0 or a running membership, each once, and the active people beside them.
  Future<OverviewFigure> _memberships(String workspaceId, List<Member> members, bool current) async {
    final holders = await analysis?.membershipHolders(workspaceId) ?? const <String>{};
    final people = [for (final m in members) if (m.status == MemberStatus.active && !m.isKiosk) m];
    final n = people.where((m) => m.subscriptionPct > 0 || holders.contains(m.id)).length;
    return _count(n, current, people: people.length);
  }

  /// The places taken of the classes of the coming days.
  Future<OverviewFigure> _classPlaces(String workspaceId, bool current) async {
    final ahead = await _analysis.classesAhead(workspaceId);
    int sum(int Function(ClassAhead c) of) => ahead.classes.fold(0, (s, c) => s + of(c));
    return _count(sum((c) => c.taken), current, ahead: (places: sum((c) => c.places), days: ahead.days));
  }

  /// The passes with few classes or few days left.
  Future<OverviewFigure> _passesEnding(String workspaceId, bool current) async {
    final ending = await _analysis.passesEnding(workspaceId);
    return _count(ending.passes.length, current, ending: (sessions: ending.maxSessions, days: ending.maxDays));
  }

  DemoSessionAnalysis get _analysis =>
      analysis ?? (throw const KpiUnavailable('no classes are read here'));

  OverviewFigure _count(
    int n,
    bool current, {
    int? people,
    ({int places, int days})? ahead,
    ({int sessions, int days})? ending,
  }) => OverviewFigure(
    people: people,
    places: ahead?.places,
    days: ahead?.days,
    maxSessions: ending?.sessions,
    maxDays: ending?.days,
    value: n,
    count: n,
    currency: '',
    quality: {if (!current) KpiQuality.notRecorded},
    reasons: [if (!current) 'current_state'],
    computedAt: now,
  );

  /// #4621 -- the issued invoices of [workspaceId] with something still to collect on [today], as the server's summary
  /// counts them (the same invoices and the same collectible remainder as the overdue figure).
  int unpaidCount(String workspaceId, DateTime today) => money.invoices
      .where((i) => i.workspaceId == workspaceId && i.voidedAt == null)
      .where((i) => i.kind != InvoiceKind.settlement && i.totalCents > 0)
      .where((i) => _dunningFactsOf(i, money, today).phase != _DunningPhase.settled)
      .length;

  /// The currency the business keeps its books in.
  String _currencyOf(String workspaceId) =>
      workspaces.workspaces.where((w) => w.id == workspaceId).firstOrNull?.currencyCode.trim().toUpperCase() ?? '';

  OverviewFigure _overdue(String workspaceId, bool current, DateTime today) {
    final currency = _currencyOf(workspaceId);
    var amount = 0, overdue = 0, unknown = 0, held = 0;
    var mixed = false;
    for (final i in money.invoices) {
      if (i.workspaceId != workspaceId ||
          i.voidedAt != null ||
          i.kind == InvoiceKind.settlement ||
          i.totalCents <= 0) {
        continue;
      }
      final s = _dunningFactsOf(i, money, today);
      if (s.phase == _DunningPhase.unknownMaturity) unknown++;
      if (s.phase != _DunningPhase.overdue) continue;
      if (s.currency.toUpperCase() != currency) mixed = true;
      if (s.hold != null) {
        held++;
      } else {
        amount += s.collectible;
        overdue++;
      }
    }
    return OverviewFigure(
      value: mixed ? null : amount,
      count: overdue,
      currency: currency,
      unknownDueCount: unknown,
      heldCount: held,
      quality: {
        if (mixed) KpiQuality.unavailable,
        if (!current) KpiQuality.notRecorded,
      },
      reasons: [if (mixed) 'currency_mix', if (!current) 'current_state'],
      computedAt: now,
    );
  }
}

/// Counts the figures the Overview puts first from the Demo's own lists, so that a tile and the list it opens say the
/// same number. Each list is asked for only when its figure is, so a space without a
/// till or a stock never builds one.
class DemoFirstFigures {
  const DemoFirstFigures({
    required this.receivables,
    required this.payables,
    required this.sales,
    required this.openQuotes,
    required this.toReorder,
  });

  final Future<List<OverviewAmount>> Function(String workspaceId) receivables;
  final Future<List<OverviewAmount>> Function(String workspaceId) payables;

  /// The finished sales of the till, each with the instant it was finished.
  final Future<List<({String currency, int minor, DateTime at})>> Function(String workspaceId) sales;
  final Future<int> Function(String workspaceId) openQuotes;
  final Future<int> Function(String workspaceId) toReorder;

  /// The figure [kpiId] of [workspaceId], whose own currency is [currency], read at [now]; [current] is false for a
  /// past period, which gets today's value and says so.
  Future<OverviewFigure> figure(
    String workspaceId,
    String kpiId, {
    required DemoSessionAnalysis analysis,
    required String currency,
    required DateTime now,
    required bool current,
  }) async {
    OverviewFigure count(int n, {int? days}) =>
        _figure(value: n, count: n, days: days, read: (now: now, current: current));
    OverviewFigure money(Iterable<OverviewAmount> parts) {
      final sums = <String, int>{};
      for (final p in parts) {
        if (p.minor != 0) sums.update(p.currency, (s) => s + p.minor, ifAbsent: () => p.minor);
      }
      return _figure(
        value: sums.length > 1 ? null : sums.values.firstOrNull ?? 0,
        count: parts.length,
        currency: sums.length == 1 ? sums.keys.single : currency,
        amounts: [for (final c in sums.keys.toList()..sort()) (currency: c, minor: sums[c]!)],
        read: (now: now, current: current),
      );
    }

    return switch (kpiId) {
      openReceivablesKpiId => money(await receivables(workspaceId)),
      openPayablesKpiId => money(await payables(workspaceId)),
      counterTodayKpiId => money([
        for (final s in await sales(workspaceId))
          if (analysis.isToday(workspaceId, s.at)) (currency: s.currency, minor: s.minor),
      ]),
      openQuotesKpiId => count(await openQuotes(workspaceId)),
      appointmentsAheadKpiId => switch (await analysis.appointmentsAhead(workspaceId)) {
        (count: final n, :final days) => count(n, days: days),
      },
      stockBelowMinimumKpiId => count(await toReorder(workspaceId)),
      _ => throw KpiUnavailable('no overview figure $kpiId'),
    };
  }

  /// One answer in the server's words; [read] says when it was read and whether the period asked for is running.
  OverviewFigure _figure({
    required int? value,
    required int count,
    required ({DateTime now, bool current}) read,
    String currency = '',
    int? days,
    List<OverviewAmount> amounts = const [],
  }) => OverviewFigure(
    value: value,
    count: count,
    currency: currency,
    days: days,
    amounts: amounts,
    quality: {if (value == null) KpiQuality.unavailable, if (!read.current) KpiQuality.notRecorded},
    reasons: [if (value == null) 'several_currencies', if (!read.current) 'current_state'],
    computedAt: read.now,
  );
}
