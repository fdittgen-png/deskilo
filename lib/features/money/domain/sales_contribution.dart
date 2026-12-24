// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a quote or an order is estimated to earn, as the server answers it (sales_contribution_v1): the net sale, what of
// the goods' cost is known and where it comes from, and what has no cost. The server counts and decides; nothing is
// worked out again here, and nothing of it is kept, printed or sent.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import '../../../core/data/enum_wire.dart';

/// The kind of document an estimate is asked for; its name is the word the server knows it by.
enum SalesContributionSource { quote, order }

/// Reads what a document is estimated to earn.
abstract interface class SalesContributionReader {
  /// The estimate for the document [id] of the kind [source]. Null when there is nothing to say: no goods, a return, a
  /// cancelled document, a business that keeps no stock, or a server that does not know the question yet.
  Future<SalesContribution?> contribution(String workspaceId, SalesContributionSource source, String id);
}

/// What one document is estimated to earn, without freight, labour and tax. Amounts are minor units of [currency].
@immutable
class SalesContribution {
  const SalesContribution({
    required this.currency,
    required this.costCents,
    required this.lines,
    this.netCents,
    this.contributionCents,
    this.percent,
  });

  /// Reads the server's answer; null when it says nothing about the document.
  static SalesContribution? read(Object? json) {
    if (json == null) return null;
    final r = JsonReader.of(json, context: 'sales_contribution_v1');
    final complete = r.isTrue('complete');
    return SalesContribution(
      currency: r.string('currency'),
      netCents: r.intOrNull('net_cents'),
      costCents: r.integer('cost_cents'),
      // an answer that is not complete has neither, whatever else it says
      contributionCents: complete ? r.integer('contribution_cents') : null,
      percent: complete ? double.tryParse(r.stringOr('percent')) : null,
      lines: r.objects('lines', SalesContributionLine.fromJson),
    );
  }

  final String currency;

  /// The net sale; null while a line of a draft is not finished.
  final int? netCents;

  /// The known part of the cost.
  final int costCents;

  /// [netCents] less [costCents]; null while a cost or a price is missing.
  final int? contributionCents;

  /// [contributionCents] in percent of [netCents], to one decimal; null while something is missing or nothing is charged.
  final double? percent;
  final List<SalesContributionLine> lines;

  /// The lines whose cost or price is not wholly known.
  List<SalesContributionLine> get gaps => [for (final l in lines) if (l.gap != null) l];
}

/// Why a line has no full cost.
enum ContributionGap {
  /// No cost is recorded.
  none,

  /// The cost is recorded in another currency than the document's.
  currency,

  /// A unit cannot be converted to the unit of the stock.
  unit,

  /// The line of a draft is not finished.
  open;

  /// Reads the server's word. One this app does not know still means that a cost is missing.
  static ContributionGap? read(String? word) =>
      word == null ? null : values.asNameMap()[word] ?? ContributionGap.none;
}

/// One line of the document with the known parts of its cost.
@immutable
class SalesContributionLine {
  const SalesContributionLine({
    required this.lineId,
    required this.description,
    required this.unit,
    this.parts = const [],
    this.withoutCost,
    this.gap,
  });

  /// Reads one line of the answer.
  factory SalesContributionLine.fromJson(JsonReader r) {
    final without = r.stringOrNull('without_cost');
    return SalesContributionLine(
      lineId: r.stringOr('line_id'),
      description: r.stringOr('description'),
      unit: r.stringOr('unit'),
      parts: r.objects('parts', ContributionPart.fromJson),
      withoutCost: without == null ? null : ExactQuantity.parse(without),
      gap: ContributionGap.read(r.stringOrNull('reason')),
    );
  }

  final String lineId;
  final String description;

  /// The unit of every quantity: the item's stock unit, or the line's own where there is none.
  final String unit;
  final List<ContributionPart> parts;

  /// What of the goods has no known cost; null when it cannot be counted, as for a service.
  final ExactQuantity? withoutCost;

  /// Why something is missing; null when the cost of the line is known.
  final ContributionGap? gap;
}

/// Where goods of a line come from; the names are the server's words.
enum ContributionPlace {
  delivered,
  stock,
  supplier,

  /// A place this app does not know yet; its cost counts all the same.
  unknown,
}

/// A part of a line's goods with its known cost.
@immutable
class ContributionPart {
  const ContributionPart({
    required this.place,
    required this.quantity,
    required this.unitCents,
    required this.costCents,
  });

  /// Reads one part of a line. The cost of one unit is exact on the server; here it is only shown, so it is rounded.
  factory ContributionPart.fromJson(JsonReader r) {
    final one = ExactQuantity.parse('1').micro;
    final unit = ExactQuantity.parse(r.string('unit_cost')).micro;
    return ContributionPart(
      place: enumOr(ContributionPlace.values, r.string('from'), ContributionPlace.unknown, area: 'money'),
      quantity: ExactQuantity.parse(r.string('quantity')),
      unitCents: ((unit * BigInt.two + one) ~/ (one * BigInt.two)).toInt(),
      costCents: r.integer('cost_cents'),
    );
  }

  final ContributionPlace place;
  final ExactQuantity quantity;

  /// What one unit costs, rounded to whole minor units for the eye; [costCents] is not worked out from it.
  final int unitCents;
  final int costCents;
}
