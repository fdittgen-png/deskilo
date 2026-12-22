// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a waiting request would change, as figures: the new one, the one it replaces, and the day it starts. Read from the
// payload of the event, which only somebody who may read that kind of request receives.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import 'event_payload_from_json.dart';
import 'workspace_event.dart';

/// What one figure of a proposal is.
enum ProposalUnit {
  /// An amount for each month.
  month,

  /// An amount for each half-day beyond the subscription.
  halfDay,

  /// An amount for a period the figure does not name.
  amount,

  /// A percentage off the prices.
  discount,

  /// The share of the full time a member subscribes to, in percent.
  share,
}

/// One figure: [after] in the smallest unit of the currency or in percent, and [before] when it replaces another one.
typedef ProposalFigure = ({ProposalUnit unit, num after, num? before});

/// The figures of a request, and the first day they would count.
class RequestProposal {
  const RequestProposal({required this.figures, this.from});

  /// What [event] proposes; null for a kind of request whose own line already says all of it.
  static RequestProposal? of(WorkspaceEvent event) {
    final row = JsonReader(event.payload, context: 'proposal');
    final figures = switch (event.type) {
      EventType.priceNegotiation => _deal(row),
      EventType.leaseChange when !event.leaseNotice => [
        ?_figure(
          (row.intOrNull('every_months') ?? 1) == 1 ? ProposalUnit.month : ProposalUnit.amount,
          row.numOrNull('new_amount_cents'),
          row.numOrNull('previous_amount_cents'),
        ),
      ],
      EventType.subscriptionChange => [?_figure(ProposalUnit.share, row.numOrNull('after'), row.numOrNull('before'))],
      _ => const <ProposalFigure>[],
    };
    if (figures.isEmpty) return null;
    final from = switch (event.type) {
      EventType.priceNegotiation => 'valid_from',
      EventType.leaseChange => 'effective_from',
      _ => 'effective_on',
    };
    return RequestProposal(figures: figures, from: DateTime.tryParse(row.stringOr(from)));
  }

  final List<ProposalFigure> figures;

  /// The first day; null when the request starts with its decision.
  final DateTime? from;

  /// The figures of a member's own prices, against what everybody pays.
  static List<ProposalFigure> _deal(JsonReader row) {
    final tariff = row.objectOrAbsent('default');
    return [
      ?_figure(ProposalUnit.share, row.numOrNull('subscription_pct'), row.numOrNull('previous_subscription_pct')),
      ?_figure(ProposalUnit.month, row.numOrNull('fee_cents'), tariff.numOrNull('fee_cents')),
      ?_figure(ProposalUnit.halfDay, row.numOrNull('overage_fee_cents'), tariff.numOrNull('overage_fee_cents')),
      ?_figure(ProposalUnit.discount, row.numOrNull('discount_percent'), null),
    ];
  }

  /// A figure that changes something: none without a new value, and no old one where both are the same.
  static ProposalFigure? _figure(ProposalUnit unit, num? after, num? before) =>
      after == null ? null : (unit: unit, after: after, before: before == after ? null : before);
}
