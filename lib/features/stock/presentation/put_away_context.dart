// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4171 (B), #4379 -- what the put-away of a delivery reads before its sheet opens: the places, the stock
// configuration and variants of each delivered line's item, and which lines are tagged piece by piece.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../application/stock_reads.dart';
import '../domain/item_groups.dart';
import '../domain/put_away_homes.dart';
import '../domain/put_away_progress.dart';
import '../domain/stock_config.dart';
import '../domain/stock_config_commands.dart';
import '../domain/stock_page.dart';
import '../domain/stock_queries.dart';
import '../domain/stock_receiving.dart';
import '../domain/stock_variants.dart';

/// What the put-away asks of the stock and of the business, read from the
/// providers by the pane and handed over whole.
class PutAwayServices {
  const PutAwayServices({
    required this.commands,
    required this.config,
    required this.queries,
    required this.currency,
    this.groups,
  });

  final StockReceivingCommands commands;

  /// #4379 -- where an item's effective tag mode is read; null when the business uses no tags.
  final ItemGroups? groups;
  final StockConfigCommands config;
  final StockQueries queries;

  /// The business's currency, for the rate of an order in another one.
  final String currency;
}

/// What the form needs of the stock side, read before it opens.
class PutAwayContext {
  const PutAwayContext({
    required this.places,
    required this.items,
    required this.variants,
    required this.currency,
    this.homes = const PutAwayHomes(),
    this.perUnit = const {},
    this.receive = const {},
    this.workspaceId = '',
  });

  /// The places goods can be put at; the server's own are never among them.
  final List<StockPlace> places;

  /// Where each line belongs.
  final PutAwayHomes homes;

  /// The stock configuration of the item each line names (by line number),
  /// when it is a stock item the business keeps.
  final Map<int, StockItemConfig> items;
  final Map<int, List<StockVariant>> variants;

  /// The business's currency, for the rate of an order in another one.
  final String currency;

  /// #4379 -- the lines whose item is tagged piece by piece: one tag per piece is read as it is put away.
  final Set<int> perUnit;

  /// #4479 -- the unit goods are received in, by line number: offered besides the line's own.
  final Map<int, String> receive;

  /// #4545 -- the business, for the picker of a line's unit.
  final String workspaceId;
}

/// Reads what the form needs for [lines]; null when the stock side could not
/// be read (the caller says so).
Future<PutAwayContext?> loadPutAwayContext(
  BuildContext context,
  PutAwayServices services, {
  required String workspaceId,
  required List<DeliveredLineProgress> lines,
}) async {
  final config = services.config;
  return guardRead<PutAwayContext?>(
    domain: 'stock',
    message: 'the put-away could not read the stock side',
    read: () async {
      final read = await StockReads(config, queries: services.queries, groups: services.groups)
          .putAway(workspaceId, {for (final l in lines) l.lineNo: l.serviceId});
      return PutAwayContext(places: read.places, homes: read.homes, items: read.items, variants: read.variants, currency: services.currency, perUnit: read.perUnit, receive: read.receive, workspaceId: workspaceId);
    },
    fallback: (_) {
      if (context.mounted) AppSnack.error(context, context.l10n.stockReadFailed);
      return null;
    },
  );
}
