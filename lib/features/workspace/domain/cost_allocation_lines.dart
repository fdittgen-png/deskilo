// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5208 — what stands behind an amount of the cost allocation (1216): per
// site, what was placed on it and what its resources received; and, for one
// resource or one site, each share with its purchase line, its document and
// the rule revision that spread it (none when the line names its place).
// A missing amount is null, never 0.
//
// Pure Dart: no Flutter, no l10n.
library;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'kpi_contract.dart';

/// One site's part of the allocation; never added to the resources'.
class SiteAllocation {
  const SiteAllocation({
    required this.siteId,
    required this.name,
    required this.placedMinor,
    required this.resourcesMinor,
  });

  final String siteId;
  final String name;

  /// Lines that name the site alone and that no rule spreads.
  final int? placedMinor;

  /// What the site's levels, offices, desks and seats received.
  final int? resourcesMinor;
}

/// Parses one entry of the answer's `sites`.
SiteAllocation siteAllocationFromJson(Object? raw) {
  final r = JsonReader.of(raw, context: 'cost_allocation_site');
  return SiteAllocation(
    siteId: r.string('site_id'),
    name: r.stringOr('name'),
    placedMinor: exactMinor(r.raw('placed_minor')),
    resourcesMinor: exactMinor(r.raw('resources_minor')),
  );
}

/// How a share came to a resource or a site.
enum AllocationOutcome {
  /// A rule revision spread the line.
  rule,

  /// The line names this resource.
  placed,

  /// The line names this site alone and no rule spreads it.
  site,

  /// A way this app does not know yet: shown without a reason.
  unknown;

  static AllocationOutcome of(String wire) =>
      values.firstWhere((v) => v.name == wire, orElse: () => unknown);
}

/// One share behind an amount.
class CostAllocationLine {
  const CostAllocationLine({
    required this.purchaseLineId,
    required this.purchaseId,
    required this.lineNo,
    required this.description,
    required this.reference,
    required this.dated,
    required this.lineCostMinor,
    required this.shareMinor,
    required this.outcome,
    required this.ruleId,
    required this.revision,
    required this.basis,
    required this.resourceKind,
    required this.resourceId,
  });

  final String purchaseLineId;
  final String purchaseId;
  final int lineNo;
  final String description;

  /// The supplier's reference of the document.
  final String reference;
  final DateTime dated;
  final int? lineCostMinor;
  final int? shareMinor;
  final AllocationOutcome outcome;

  /// The rule and revision that spread the line; null when it was placed.
  final String? ruleId;
  final int? revision;
  final String basis;

  /// The resource (or `site`) the share went to.
  final String resourceKind;
  final String resourceId;
}

/// The shares behind one resource's or one site's amount: the earliest of
/// [lineCount] when the answer is [truncated].
class CostAllocationLines {
  const CostAllocationLines({
    required this.currency,
    required this.lines,
    required this.lineCount,
    required this.truncated,
  });

  final String currency;
  final List<CostAllocationLine> lines;
  final int lineCount;

  /// More shares than the answer holds: [lines] are the earliest.
  final bool truncated;
}

CostAllocationLine _lineFromJson(Object? raw) {
  final r = JsonReader.of(raw, context: 'cost_allocation_line');
  return CostAllocationLine(
    purchaseLineId: r.string('purchase_line_id'),
    purchaseId: r.string('purchase_id'),
    lineNo: r.integer('line_no'),
    description: r.stringOr('description'),
    reference: r.stringOr('reference'),
    dated: DateTime.parse(r.string('dated')),
    lineCostMinor: exactMinor(r.raw('line_cost_minor')),
    shareMinor: exactMinor(r.raw('share_minor')),
    outcome: AllocationOutcome.of(r.stringOr('outcome')),
    ruleId: r.stringOrNull('rule_id'),
    revision: r.intOrNull('revision'),
    basis: r.stringOr('basis'),
    resourceKind: r.stringOr('resource_kind'),
    resourceId: r.stringOr('resource_id'),
  );
}

/// Parses `kpi_cost_allocation_lines`'s jsonb.
CostAllocationLines costAllocationLinesFromJson(Map<String, Object?> json) {
  final r = JsonReader(json, context: 'kpi_cost_allocation_lines');
  return CostAllocationLines(
    currency: r.stringOr('currency'),
    lines: [for (final x in r.list('lines')) _lineFromJson(x)],
    lineCount: r.integer('line_count'),
    truncated: r.boolOr('truncated', fallback: false),
  );
}
