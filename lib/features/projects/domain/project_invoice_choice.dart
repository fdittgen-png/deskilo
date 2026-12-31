// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The choice of the work of a project that goes on one invoice, without widgets: what is offered and what is ticked, the
// rest with its reason, what the ticked lines come to, the bills of their suppliers and the service date.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactDecimal;

import 'project.dart';
import 'project_amount.dart';
import 'project_rules.dart';

/// The bill of one [supplier] that the ticked work asks for: what it comes to, and how many of its costs come from before
/// and hold their VAT, so that the total is not one before VAT.
typedef ProjectChoiceBill = ({String supplier, ExactDecimal total, int withVat});

/// Which time and sales of a project go on its next invoice. Every change answers a new choice.
class ProjectInvoiceChoice {
  const ProjectInvoiceChoice._({
    required this.today,
    required this.now,
    required this.later,
    required this.withheld,
    required this.invoiced,
    required this.ticked,
  });

  /// The choice a person starts with over [entries] on the day [today]: what is ready up to today is ticked, the oldest
  /// first, as far as an invoice has lines. With [milestone] only the work of that one is; with [only] the entries of these
  /// ids that are ready, also with a later day.
  factory ProjectInvoiceChoice.of(
    List<ProjectEntry> entries, {
    required String today,
    String? milestone,
    Set<String>? only,
  }) {
    final choice = ProjectInvoiceChoice._over(entries, today: today, ticks: const {});
    if (only != null) {
      return choice._ticking({for (final e in choice.offered.where((e) => only.contains(e.id)).take(most)) e.id});
    }
    final asked = milestone == null ? choice.now : choice.now.where((e) => e.milestone == milestone);
    return choice._ticking({for (final e in asked.take(most)) e.id});
  }

  /// [entries] in the groups the choice shows, with those of [ticks] ticked that are ready.
  factory ProjectInvoiceChoice._over(List<ProjectEntry> entries, {required String today, required Set<String> ticks}) {
    final work = [
      for (final e in entries)
        if (e.kind == ProjectKind.time || e.kind == ProjectKind.sale) e,
    ]..sort(_byDay);
    final ready = projectInvoiceable(work);
    return ProjectInvoiceChoice._(
      today: today,
      now: [for (final e in ready) if (e.day.compareTo(today) <= 0) e],
      later: [for (final e in ready) if (e.day.compareTo(today) > 0) e],
      withheld: [for (final e in work) if (!e.invoiceable && e.state != ProjectEntryState.invoiced) e],
      invoiced: work.where((e) => e.state == ProjectEntryState.invoiced).length,
      ticked: {for (final e in ready) if (ticks.contains(e.id)) e.id},
    );
  }

  /// The lines one invoice holds at most, as the server counts them.
  static const most = 100;

  /// The day in the business, `yyyy-mm-dd`.
  final String today;

  /// What is ready: up to today, and with a later day. The oldest first.
  final List<ProjectEntry> now, later;

  /// What is not offered and why its state says: on a draft, not billable, or in a state this app does not know.
  final List<ProjectEntry> withheld;

  /// How many entries are on an issued invoice already.
  final int invoiced;

  /// The ids of the entries that go on the invoice.
  final Set<String> ticked;

  /// Everything a person may tick, in the order it is shown.
  List<ProjectEntry> get offered => [...now, ...later];

  /// What is ready up to today by the milestone it is for, in the order of [milestones], the ids known; what is for none of
  /// them comes last, under null. One group under null when no work names a milestone.
  List<({String? milestone, List<ProjectEntry> work})> nowBy(Iterable<String> milestones) {
    final known = milestones.toSet();
    String? groupOf(ProjectEntry e) => known.contains(e.milestone) ? e.milestone : null;
    return [
      for (final id in [...known, null])
        if ([for (final e in now) if (groupOf(e) == id) e] case final work when work.isNotEmpty)
          (milestone: id, work: work),
    ];
  }

  /// The entries that go on the invoice, in the order they are shown.
  List<ProjectEntry> get chosen => [for (final e in offered) if (ticked.contains(e.id)) e];

  /// No further entry finds room on the invoice.
  bool get full => ticked.length >= most;

  /// Whether all that may go on one invoice is ticked; null when only a part is.
  bool? get all => switch (ticked.length) {
    0 => false,
    final n when n == offered.length || full => true,
    _ => null,
  };

  /// This choice with the entry [id] ticked or no longer ticked; null when the invoice has no room for it.
  ProjectInvoiceChoice? toggled(String id) {
    if (ticked.contains(id)) return _ticking({...ticked}..remove(id));
    return full ? null : _ticking({...ticked, id});
  }

  /// This choice with everything ticked an invoice has room for, or with nothing.
  ProjectInvoiceChoice withAll({required bool ticked}) =>
      _ticking(ticked ? {for (final e in offered.take(most)) e.id} : const {});

  /// This choice without the entries [ids].
  ProjectInvoiceChoice without(Iterable<String> ids) => _ticking(ticked.difference(ids.toSet()));

  /// The same ticks over [entries] as they stand now; what is no longer ready loses its tick.
  ProjectInvoiceChoice onto(List<ProjectEntry> entries, {required String today}) =>
      ProjectInvoiceChoice._over(entries, today: today, ticks: ticked);

  /// What the ticked lines come to before VAT, in a currency with [digits] decimals; null while one of them has a price whose
  /// amount before VAT is not known.
  ExactDecimal? total(int digits) {
    final amounts = [for (final e in chosen) if (e.sell != null) projectEntrySales(e, digits)];
    return amounts.contains(null) ? null : projectAmountSum(amounts.nonNulls.toList());
  }

  /// The latest day of the ticked work, which is the service date of the invoice; null while nothing is ticked.
  String? get serviceDay => chosen.map((e) => e.day).fold(null, (a, b) => a == null || b.compareTo(a) > 0 ? b : a);

  /// The service date lies after today.
  bool get servedLater => (serviceDay ?? today).compareTo(today) > 0;

  /// The bills the ticked work of suppliers still needs, one for each, in the order of the work.
  List<ProjectChoiceBill> bills(int digits) {
    final work = <String, List<ProjectEntry>>{};
    for (final e in chosen) {
      if (e.supplier case final supplier? when e.bill == null) (work[supplier] ??= []).add(e);
    }
    return [
      for (final MapEntry(key: supplier, value: entries) in work.entries)
        (
          supplier: supplier,
          total: projectAmountSum([
            for (final e in entries)
              if (e.costNet ?? e.cost case final cost?) projectEntryTotal(e, cost, digits),
          ]),
          withVat: entries.where((e) => e.costNet == null && e.cost != null).length,
        ),
    ];
  }

  /// This choice with exactly [ids] ticked.
  ProjectInvoiceChoice _ticking(Set<String> ids) => ProjectInvoiceChoice._(
    today: today,
    now: now,
    later: later,
    withheld: withheld,
    invoiced: invoiced,
    ticked: ids,
  );

  /// The order the work was done in; work of the same moment in the order of its ids, as the server takes it.
  static int _byDay(ProjectEntry a, ProjectEntry b) => switch (a.day.compareTo(b.day)) {
    0 => a.id.compareTo(b.id),
    final days => days,
  };
}

/// The request for an invoice whose answer did not come yet. The same choice asks again under the same id, so it makes
/// one draft however often it is sent; another choice is another request.
class ProjectInvoiceRequest {
  ({String choice, String id})? _asked;

  /// The milestone whose work alone is ticked when the choice opens; null for all that is ready.
  String? milestone;

  /// The ids of the work that alone is ticked when the choice opens; null where the person chose none before.
  Set<String>? only;

  /// Whether a request was sent and nobody knows what came of it.
  bool get open => _asked != null;

  /// Whether that request was for this very choice, so that the next press asks for the same draft.
  bool asks(String project, Set<String> entries, {required bool bills}) =>
      _asked?.choice == _choiceOf(project, entries, bills);

  /// The id for the choice of [entries] on [project], with or without the [bills]; [newId] makes one for a new choice.
  String idFor(String project, Set<String> entries, {required bool bills, required String Function() newId}) {
    final choice = _choiceOf(project, entries, bills);
    final kept = _asked;
    if (kept != null && kept.choice == choice) return kept.id;
    final id = newId();
    _asked = (choice: choice, id: id);
    return id;
  }

  /// The server answered: the next press is a new request.
  void answered() => _asked = null;

  /// One text for one choice, in whatever order its [entries] were ticked.
  static String _choiceOf(String project, Set<String> entries, bool bills) =>
      [project, '$bills', ...entries.toList()..sort()].join(' ');
}
