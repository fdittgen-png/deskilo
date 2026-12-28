// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The tables of the stock the workspace workbook writes whole: the tags, the goods in their places, the counts, the
// transfers, the item groups and the deliveries that took goods out. They stand in workspaceExportSources.
import 'workspace_export_sources.dart';

/// The stock's tables of the workspace workbook.
const List<ExportSource> workspaceStockExportSources = [
  // #4362 — the tags bound to items, places and pieces, and the named pieces.
  ExportSource.everyColumn('stock_tags'), ExportSource.everyColumn('stock_tagged_units'),
  ExportSource.everyColumn('stock_handling_units'), ExportSource.everyColumn('stock_handling_unit_lines'), ExportSource.everyColumn('stock_handling_unit_pieces'), // #4435
  ExportSource.everyColumn('stock_movement_handling_units'), ExportSource.everyColumn('stock_repacks'), ExportSource.everyColumn('stock_repack_lines'),
  ExportSource.everyColumn('stock_movement_units'),
  // #4172 — the returns, and what each line reversed.
  ExportSource.everyColumn('stock_returns'),
  ExportSource.everyColumn('stock_reversals'),
  // Goods that were to be sent again and were credited instead.
  ExportSource.everyColumn('goods_again_credited'),
  // #4172 — the counts of stock and their decisions.
  ExportSource.everyColumn('stock_counts'),
  // #4295 — the cycle count plans, their tasks and the lines of each.
  ExportSource.everyColumn('stock_count_plans'),
  ExportSource.everyColumn('stock_count_tasks'),
  ExportSource.everyColumn('stock_count_task_lines'),
  // #4170 — the transfers between sites and what each loaded.
  ExportSource.everyColumn('stock_transfers'),
  ExportSource.everyColumn('stock_transfer_lines'),
  // #4294 — the reorder points of a business.
  ExportSource.everyColumn('stock_reorder_points'),
  // #4361 — the item groups and the history of their changes.
  ExportSource.everyColumn('item_groups'),
  ExportSource.everyColumn('item_group_history'),
  ExportSource.everyColumn('stock_locations'),
  ExportSource.everyColumn('stock_lots'),
  // the VAT that cannot be deducted inside the cost of a lot, and the day each part counts from
  ExportSource.everyColumn('stock_lot_vat_changes'),
  ExportSource.everyColumn('stock_movements'),
  ExportSource.everyColumn('stock_balances'),
  // what the items are made of: every revision with its components
  ExportSource.everyColumn('item_compositions'),
  ExportSource.everyColumn('item_composition_parts'),
  // #4561 — the deliveries that took goods out, their lines and the movements each line took.
  ExportSource.everyColumn('goods_deliveries'),
  ExportSource.everyColumn('goods_delivery_lines'),
  ExportSource.everyColumn('goods_delivery_movements'),
];
