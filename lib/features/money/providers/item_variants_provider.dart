// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4544 -- the active variants of one stocked item, for the goods line of an invoice or a quote that sells it. Empty for an item with
// none (or nothing wired): the line then shows no variant picker. The composition root wires it from the stock (the money feature never
// imports the stock).
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/line_variant.dart';

/// One item of one business.
typedef _ItemVariantsKey = ({String workspaceId, String itemId});

final itemVariantsProvider = FutureProvider.autoDispose.family<List<LineVariant>, _ItemVariantsKey>((ref, key) async => const <LineVariant>[], name: 'itemVariantsProvider');
