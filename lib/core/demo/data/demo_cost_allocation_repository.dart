// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3785 — the cost allocation of a Demo space: its rules kept in memory,
// every revision appended as `save_cost_allocation_rule_v1` does (0531), and
// the spread computed with the rules of `kpi_cost_allocation` (0531):
//
//   * the operating lines of the months, at 0532's cost of a line, dated by
//     the document;
//   * for each line and rule, the rule's highest revision whose interval
//     holds the line's day; a retired one applies no more;
//   * a line rule beats a category rule; two live rules of the same reach
//     claim the line and leave it unallocated (`rule_conflict`);
//   * #5208 (1216): each LINE is spread once by largest remainder, a tie to
//     the resource that sorts first (kind, then id), and the shares are added
//     per resource, so a range is the sum of its months: direct when one
//     resource carries weight, shared when several do;
//   * a line that names its resource is placed whole on it before any
//     category rule (a line rule naming it too is a conflict); what no rule
//     spreads of a line naming its site alone is placed on the site; what is
//     left is unallocated, so direct + shared + unallocated = the operating
//     costs;
//   * the part of a site goes to its offices in equal parts and stays on the
//     site while it has none (1449).
//
// A Demo purchase line has no id of its own: a line rule names it as
// `<purchase id>#<line number>`.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../features/money/domain/purchase.dart';
import '../../../features/workspace/domain/cost_allocation.dart';
import '../../../features/workspace/domain/cost_allocation_rules.dart';
import '../../../features/workspace/domain/kpi_contract.dart';
import '../demo_clock.dart';
import 'demo_cost_allocation_place.dart';
import 'demo_cost_kpi_repository.dart';
import 'floor_plan_repository.dart';
import 'purchase_repository.dart';

/// One operating line of the months, with the place it names.
typedef _Line = ({
  String key,
  String purchaseId,
  int lineNo,
  String description,
  String reference,
  String category,
  DateTime dated,
  int cost,
  String? placeKind,
  String? placeId,
  String? siteId,
});

/// How one line was shared: its outcome, the revision that spread it (none
/// when placed), and what each resource or site received; [conflict] when
/// two rules, or a line rule and the place, claim it.
typedef _Shared = ({
  _Line line,
  AllocationOutcome outcome,
  AllocationRule? rule,
  List<AllocationShare> shares,
  bool conflict,
});

/// [shares] with the part of each site on its offices in equal parts, the units left one by one from the first office on.
/// A site without an office keeps its part; an office that takes from two weights is one share with the sum.
List<AllocationShare> _landed(
  List<AllocationShare> shares,
  List<String> Function(String siteId) officesOf,
) {
  final landed = <(String, String), int>{};
  void add(String kind, String id, int minor) => landed[(kind, id)] = (landed[(kind, id)] ?? 0) + minor;
  for (final s in shares) {
    final offices = s.resourceKind == 'site' ? officesOf(s.resourceId) : const <String>[];
    if (offices.isEmpty) add(s.resourceKind, s.resourceId, s.minor);
    final part = s.minor.abs();
    for (final (i, id) in offices.indexed) {
      add('office', id, s.minor.sign * (part ~/ offices.length + (i < part % offices.length ? 1 : 0)));
    }
  }
  final keys = landed.keys.toList()..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  return [for (final k in keys) AllocationShare(resourceKind: k.$1, resourceId: k.$2, minor: landed[k]!)];
}

class DemoCostAllocationRepository implements CostAllocationRepository {
  DemoCostAllocationRepository({
    required this.purchases,
    required this.plan,
    required this.currencyOf,
    required this.now,
    this.timezoneOf,
    this.siteNameOf,
    this.defaultSiteId,
    this.rentBillsOf,
    Iterable<AllocationRule> rules = const [],
  }) : _rules = [...rules];

  final FakePurchaseRepository purchases;
  final FakeFloorPlanRepository plan;

  /// The space's currency, as its workspace record states it.
  final String Function(String workspaceId) currencyOf;

  /// The Demo's clock, an instant.
  final DateTime now;

  /// #3797 — the space's time zone: its month is read on its wall clock, as
  /// the server reads it. Null: [now] as it is (a test).
  final String Function(String workspaceId)? timezoneOf;

  /// The name of a site of the space; null: no names (a test).
  final String Function(String siteId)? siteNameOf;

  /// The site a floor without one belongs to; null: such a floor has none (a test).
  final String? defaultSiteId;

  /// The bills linked to the rent of a lease; null: the space links none (a test).
  final Future<Set<String>> Function(String workspaceId, String leaseId)? rentBillsOf;
  final List<AllocationRule> _rules;
  final Map<String, AllocationRule> _answers = {};
  var _next = 1;

  static const _kinds = {'site', 'level', 'office', 'desk', 'seat'};

  /// The key a Demo line rule names a purchase line by.
  static String lineKey(String purchaseId, int lineNo) => '$purchaseId#$lineNo';

  @override
  Future<List<AllocationRule>> rules(String workspaceId) async =>
      [..._rules]..sort(
        (a, b) => a.ruleId != b.ruleId
            ? a.ruleId.compareTo(b.ruleId)
            : b.revision.compareTo(a.revision),
      );

  @override
  Future<AllocationRule> save(
    String workspaceId, {
    required String? ruleId,
    required int expectedRevision,
    required AllocationRuleDraft draft,
    required String requestId,
  }) async {
    final replay = _answers[requestId];
    if (replay != null) return replay;
    final revisions = [
      for (final r in _rules)
        if (r.ruleId == ruleId) r.revision,
    ];
    final latest = revisions.isEmpty
        ? 0
        : revisions.reduce((a, b) => a > b ? a : b);
    if (ruleId != null && revisions.isEmpty) {
      throw StateError('unknown allocation rule');
    }
    if (latest != expectedRevision) {
      throw StateError('the rule changed meanwhile: reload it');
    }
    _check(draft);
    final rule = AllocationRule(
      ruleId: ruleId ?? 'demo-allocation-rule-${_next++}',
      revision: latest + 1,
      category: draft.purchaseLineId == null ? draft.category.trim() : '',
      purchaseLineId: draft.purchaseLineId,
      effectiveFrom: draft.effectiveFrom,
      effectiveTo: draft.effectiveTo,
      basis: draft.basis,
      weights: [...draft.weights]
        ..sort(
          (a, b) => a.resourceKind != b.resourceKind
              ? a.resourceKind.compareTo(b.resourceKind)
              : a.resourceId.compareTo(b.resourceId),
        ),
      retired: draft.retired,
    );
    _rules.add(rule);
    return _answers[requestId] = rule;
  }

  /// The checks `save_cost_allocation_rule_v1` makes before it appends.
  void _check(AllocationRuleDraft draft) {
    if ((draft.purchaseLineId == null) == draft.category.trim().isEmpty) {
      throw StateError('a rule scopes one purchase line or one category');
    }
    if (draft.weights.length > 100 ||
        (!draft.retired && draft.weights.isEmpty)) {
      throw StateError('a rule names between 1 and 100 resources');
    }
    final seen = <String>{};
    for (final w in draft.weights) {
      if (!_kinds.contains(w.resourceKind) || w.weight < 0) {
        throw StateError(
          'a weight names a level, office, desk or seat and a whole number '
          'from 0',
        );
      }
      if (!seen.add('${w.resourceKind}:${w.resourceId}')) {
        throw StateError('a resource is named twice');
      }
      if (_nameOf(w.resourceKind, w.resourceId) == null) {
        throw StateError('unknown resource ${w.resourceKind}:${w.resourceId}');
      }
    }
  }

  String? _nameOf(String kind, String id) => switch (kind) {
    'level' => plan.levels.where((x) => x.id == id).firstOrNull?.name,
    'office' => plan.offices.where((x) => x.id == id).firstOrNull?.name,
    'desk' => plan.desks.where((x) => x.id == id).firstOrNull?.name,
    'seat' => plan.seats.where((x) => x.id == id).firstOrNull?.name,
    'site' => switch (siteNameOf?.call(id)) {
      '' => null,
      final name => name,
    },
    _ => null,
  };

  String _currency(String workspaceId) {
    final currency = currencyOf(workspaceId).trim().toUpperCase();
    if (currency.isEmpty) {
      throw const KpiUnavailable('the workspace has no currency');
    }
    return currency;
  }

  @override
  Future<CostAllocationKpi> summary(
    String workspaceId, {
    required String fromMonth,
    required String toMonth,
  }) async {
    final currency = _currency(workspaceId);
    final (lines, mixed) = _lines(
      await demoPurchaseDocuments(purchases, workspaceId),
      currency,
      fromMonth,
      toMonth,
    );
    final shared = [for (final l in lines) _share(l)];
    final total = lines.fold<int>(0, (s, l) => s + l.cost);
    var direct = 0, spread = 0, placed = 0;
    for (final x in shared) {
      final minor = x.shares.fold<int>(0, (s, y) => s + y.minor);
      if (x.rule == null) {
        placed += minor;
        direct += minor;
        continue;
      }
      // the places that receive something in the end
      final positive = _landed([
        for (final w in x.rule!.weights)
          if (w.weight > 0) AllocationShare(resourceKind: w.resourceKind, resourceId: w.resourceId, minor: 0),
      ], _officesOn(x.line.dated)).length;
      if (positive == 1) direct += minor;
      if (positive > 1) spread += minor;
    }
    final conflicts = shared.where((x) => x.conflict).length;
    final today = demoWallClockOr(now, timezoneOf?.call(workspaceId));
    final partial =
        toMonth.compareTo(yearMonth(today.year, today.month)) >= 0;
    final used = <AllocationRule>{
      for (final x in shared)
        if (x.rule case final r? when x.shares.isNotEmpty) r,
    }.toList()
      ..sort(
        (a, b) => a.ruleId != b.ruleId
            ? a.ruleId.compareTo(b.ruleId)
            : a.revision.compareTo(b.revision),
      );
    return CostAllocationKpi(
      fromMonth: fromMonth,
      toMonth: toMonth,
      currency: currency,
      operatingCostsMinor: total,
      directMinor: direct,
      sharedMinor: spread,
      unallocatedMinor: total - direct - spread,
      placedMinor: placed,
      sites: _sites(shared),
      conflictingLines: conflicts,
      resources: _resources(shared),
      rulesUsed: [for (final r in used) (r.basis, r.revision)],
      quality: {
        if (mixed) KpiQuality.unavailable,
        if (partial) KpiQuality.partial,
      },
      reasons: [
        if (mixed) 'currency_mix',
        if (partial) 'period_not_over',
        if (conflicts > 0) 'rule_conflict',
        if (total - direct - spread != 0) 'unallocated',
      ],
      computedAt: now,
    );
  }

  @override
  Future<CostAllocationLines> lines(
    String workspaceId, {
    required String fromMonth,
    required String toMonth,
    required String resourceKind,
    required String resourceId,
  }) async {
    final currency = _currency(workspaceId);
    final (lines, _) = _lines(
      await demoPurchaseDocuments(purchases, workspaceId),
      currency,
      fromMonth,
      toMonth,
    );
    // A resource's shares; a site's placed lines and its resources' shares.
    bool behind(AllocationShare s, DateTime day) =>
        s.minor != 0 &&
        ((s.resourceKind == resourceKind && s.resourceId == resourceId) ||
            (resourceKind == 'site' &&
                s.resourceKind != 'site' &&
                _site(s, day) == resourceId));
    final out = <CostAllocationLine>[
      for (final x in lines.map(_share))
        for (final s in x.shares)
          if (behind(s, x.line.dated))
            CostAllocationLine(
              purchaseLineId: x.line.key,
              purchaseId: x.line.purchaseId,
              lineNo: x.line.lineNo,
              description: x.line.description,
              reference: x.line.reference,
              dated: x.line.dated,
              lineCostMinor: x.line.cost,
              shareMinor: s.minor,
              outcome: x.outcome,
              ruleId: x.rule?.ruleId,
              revision: x.rule?.revision,
              basis: x.rule?.basis ?? '',
              resourceKind: s.resourceKind,
              resourceId: s.resourceId,
            ),
    ]..sort((a, b) {
        final d = a.dated.compareTo(b.dated);
        return d != 0 ? d : a.purchaseLineId.compareTo(b.purchaseLineId);
      });
    return CostAllocationLines(
      currency: currency,
      lines: out.take(_linesLimit).toList(),
      lineCount: out.length,
      truncated: out.length > _linesLimit,
    );
  }

  /// The costs of the months and the part of each site: the site a line names, or the one its place stood at on its day.
  Future<({String currency, int total, Map<String, int> sites})> bySite(
    String workspaceId, {
    required String fromMonth,
    required String toMonth,
  }) async {
    final currency = _currency(workspaceId);
    final (lines, _) = _lines(await demoPurchaseDocuments(purchases, workspaceId), currency, fromMonth, toMonth);
    final sites = <String, int>{};
    for (final x in lines.map(_share)) {
      for (final s in x.shares) {
        final site = s.resourceKind == 'site' ? s.resourceId : _site(s, x.line.dated);
        if (site != null) sites[site] = (sites[site] ?? 0) + s.minor;
      }
    }
    return (currency: currency, total: lines.fold(0, (sum, l) => sum + l.cost), sites: sites);
  }

  /// The most shares one answer holds, as `kpi_cost_allocation_lines`.
  static const _linesLimit = 200;

  /// The operating lines of the months, and whether one is in another
  /// currency.
  (List<_Line>, bool) _lines(
    List<PurchaseDetail> documents,
    String currency,
    String from,
    String to,
  ) {
    final out = <_Line>[];
    var mixed = false;
    for (final doc in documents) {
      final s = doc.summary;
      final dated = s.originalDate ?? s.receivedOn;
      if (s.state != PurchaseState.approved || dated == null) continue;
      final month = yearMonth(dated.year, dated.month);
      if (month.compareTo(from) < 0 || month.compareTo(to) > 0) continue;
      final sign = s.kind == PurchaseKind.creditNote ? -1 : 1;
      for (final l in doc.lines) {
        if (l.recognitionKind != 'operating') continue;
        mixed |= s.currency.toUpperCase() != currency;
        out.add((
          key: lineKey(s.id, l.lineNo),
          purchaseId: s.id,
          lineNo: l.lineNo,
          description: l.description,
          reference: s.reference,
          category: s.category,
          dated: DateTime(dated.year, dated.month, dated.day),
          cost: sign * DemoCostKpiRepository.lineCost(l),
          placeKind: l.resourceId == null ? null : l.resourceKind,
          placeId: l.resourceKind == null ? null : l.resourceId,
          siteId: l.costSiteId,
        ));
      }
    }
    return (out, mixed);
  }

  /// The revision of each rule that governs [line] on its day, if any.
  List<AllocationRule> _governing(_Line line) {
    final byRule = <String, AllocationRule>{};
    for (final r in _rules) {
      final reaches = r.purchaseLineId != null
          ? r.purchaseLineId == line.key
          : r.category == line.category;
      final inForce =
          !line.dated.isBefore(r.effectiveFrom) &&
          (r.effectiveTo == null || !line.dated.isAfter(r.effectiveTo!));
      if (!reaches || !inForce) continue;
      final known = byRule[r.ruleId];
      if (known == null || r.revision > known.revision) byRule[r.ruleId] = r;
    }
    return [
      for (final r in byRule.values)
        if (!r.retired) r,
    ];
  }

  /// How [line] is shared: placed on the resource it names, spread once by
  /// the one rule that claims it, else placed on the site it names alone.
  _Shared _share(_Line line) {
    final live = _governing(line);
    final byLine = live.any((r) => r.purchaseLineId != null);
    final claims =
        live.where((r) => (r.purchaseLineId != null) == byLine).toList()
          ..sort((a, b) => a.ruleId.compareTo(b.ruleId));
    _Shared none({bool conflict = false}) => (
      line: line,
      outcome: AllocationOutcome.rule,
      rule: null,
      shares: const <AllocationShare>[],
      conflict: conflict,
    );
    _Shared whole(AllocationOutcome outcome, String kind, String id) => (
      line: line,
      outcome: outcome,
      rule: null,
      shares: [
        AllocationShare(resourceKind: kind, resourceId: id, minor: line.cost),
      ],
      conflict: false,
    );
    if (line.placeKind case final kind?) {
      return byLine
          ? none(conflict: true)
          : whole(AllocationOutcome.placed, kind, line.placeId!);
    }
    if (claims.length > 1) return none(conflict: true);
    if (claims.length == 1) {
      final rule = claims.single;
      final shares = allocateByLargestRemainder(line.cost, rule.weights);
      return (
        line: line,
        outcome: AllocationOutcome.rule,
        rule: rule,
        shares: _landed(shares ?? const [], _officesOn(line.dated)),
        conflict: false,
      );
    }
    if (line.siteId case final site?) {
      return whole(AllocationOutcome.site, 'site', site);
    }
    return none();
  }

  /// What each resource received, with the revisions behind it, by kind
  /// then id; a resource without a share is left out, one whose
  /// shares net to zero is listed at 0.
  List<ResourceAllocation> _resources(List<_Shared> shared) {
    final minor = <(String, String), int>{};
    final placed = <(String, String), int>{};
    final revisions = <(String, String), Set<(String, int)>>{};
    for (final x in shared) {
      // What stands on a site is no resource; a zero share is no share; shares that net to zero are (0531).
      for (final s in x.shares) {
        if (s.minor == 0 || s.resourceKind == 'site') continue;
        final key = (s.resourceKind, s.resourceId);
        minor[key] = (minor[key] ?? 0) + s.minor;
        revisions[key] ??= {};
        if (x.rule case final r?) {
          revisions[key]!.add((r.ruleId, r.revision));
        } else {
          placed[key] = (placed[key] ?? 0) + s.minor;
        }
      }
    }
    final keys = minor.keys.toList()
      ..sort(
        (a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2),
      );
    return [
      for (final k in keys)
        ResourceAllocation(
          resourceKind: k.$1,
          resourceId: k.$2,
          name: _nameOf(k.$1, k.$2) ?? '',
          allocatedMinor: minor[k],
          placedMinor: placed[k] ?? 0,
          revisions: revisions[k]!.toList(),
        ),
    ];
  }

  /// The site the place of a share stood at on [day], the day of its line.
  String? _site(AllocationShare s, DateTime day) =>
      demoResourceSite(plan, s.resourceKind, s.resourceId, day) ?? defaultSiteId;

  /// The offices that take the part of a site on [day].
  List<String> Function(String siteId) _officesOn(DateTime day) =>
      (siteId) => demoSiteOffices(plan, siteId, day, defaultSiteId: defaultSiteId);

  @override
  Future<LeaseRentSpread> rentSpread(String workspaceId, String leaseId) async {
    final bills = await rentBillsOf?.call(workspaceId, leaseId) ?? const <String>{};
    final documents = await demoPurchaseDocuments(purchases, workspaceId);
    final (all, _) = _lines(documents, _currency(workspaceId), '0000-01', '9999-12');
    final linked = [
      for (final l in all)
        if (bills.contains(l.purchaseId)) l,
    ]..sort((a, b) => b.dated.compareTo(a.dated));
    if (linked.isEmpty) return const LeaseRentSpread(state: RentSpreadState.noBill);
    final newest = linked.first;
    final ways = <(RentSpreadState, AllocationRule?)>{
      for (final x in linked.where((l) => l.purchaseId == newest.purchaseId).map(_share))
        if (x.conflict)
          (RentSpreadState.conflict, null)
        else if (x.outcome == AllocationOutcome.placed)
          (RentSpreadState.placed, null)
        else if (x.outcome == AllocationOutcome.site)
          (RentSpreadState.site, null)
        else if (x.rule != null && x.shares.isNotEmpty)
          (RentSpreadState.rule, x.rule)
        else
          (RentSpreadState.none, null),
    };
    final (state, rule) = ways.length == 1 ? ways.single : (RentSpreadState.mixed, null);
    return LeaseRentSpread(
      state: state,
      billedOn: newest.dated,
      category: newest.category,
      ruleId: rule?.ruleId,
      revision: rule?.revision,
      basis: rule?.basis ?? '',
    );
  }

  /// Per site, what was placed on it and what its resources received.
  List<SiteAllocation> _sites(List<_Shared> shared) {
    final placed = <String, int>{};
    final received = <String, int>{};
    for (final x in shared) {
      for (final s in x.shares) {
        if (s.minor == 0) continue;
        if (s.resourceKind == 'site') {
          placed[s.resourceId] = (placed[s.resourceId] ?? 0) + s.minor;
        } else if (_site(s, x.line.dated) case final site?) {
          received[site] = (received[site] ?? 0) + s.minor;
        }
      }
    }
    final ids = {...placed.keys, ...received.keys}.toList()..sort();
    return [
      for (final id in ids)
        SiteAllocation(
          siteId: id,
          name: siteNameOf?.call(id) ?? '',
          placedMinor: placed[id] ?? 0,
          resourcesMinor: received[id] ?? 0,
        ),
    ];
  }
}
