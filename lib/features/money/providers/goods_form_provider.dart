// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form for goods, as the services reach it: a service whose stock is kept is changed as goods, not as a service.
// The composition root wires it to the stock's form (the money feature never imports the stock); with nothing wired
// the service editor opens.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens the form for goods on the item the service [serviceId] is, with [onServiceSettings] for what only the service
/// editor asks; true when something was saved.
typedef GoodsFormOpener = Future<bool> Function(
  BuildContext context,
  WidgetRef ref, {
  required String workspaceId,
  required String serviceId,
  required Future<void> Function() onServiceSettings,
});

/// Null while the business keeps no stock.
final goodsFormOpenerProvider = Provider<GoodsFormOpener?>((ref) => null);

/// Opens the form for goods on a new item; the id of the item it made, null when the form was left.
typedef NewGoodsForm = Future<String?> Function(BuildContext context, WidgetRef ref, {required String workspaceId});

/// Null while the business keeps no stock, and for whoever may not make an item kept in stock.
final newGoodsFormProvider = Provider<NewGoodsForm?>((ref) => null);
