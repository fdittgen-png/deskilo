// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The way from the till to what is on sale. The composition root wires it to the stock's list (the money feature never
// imports the stock).
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens the list of what the business has on sale. [page] is the page of the layout without an item it was opened from, and
/// [tillId] the till whose layout that is.
typedef TillItemChooser = Future<void> Function(BuildContext context, WidgetRef ref, {required String workspaceId, String? page, String? tillId});

/// Null for whoever may not change what is on sale, and while the business keeps no stock.
final tillItemChooserProvider = Provider<TillItemChooser?>((ref) => null);
