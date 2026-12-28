// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an invoice written free says about its goods, before it is checked and beside what the check finds missing.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/state/settled_value.dart';
import '../../providers/goods_abroad_providers.dart';
import '../widgets/goods_abroad_notice.dart';

/// The notice of goods for the customer [subjectId]. The invoice knows no delivery address, so only the customer's country is
/// asked for. A read that failed says nothing here: the check of the invoice names what is missing.
class FreeInvoiceGoodsNotice extends ConsumerWidget {
  const FreeInvoiceGoodsNotice({super.key, required this.workspaceId, required this.subjectId, required this.onAnswered});

  final String workspaceId;
  final String subjectId;

  /// Called after the country was given: the invoice is checked again.
  final VoidCallback onAnswered;

  @override
  Widget build(BuildContext context, WidgetRef ref) => GoodsAbroadNotice(
    document: (workspaceId: workspaceId, subjectId: subjectId, isOrder: false, id: ''),
    answer: ref
        .watch(goodsAbroadFactsProvider((workspaceId: workspaceId, subjectId: subjectId)))
        .settled
        ?.ofFreeInvoice(),
    onAnswered: onAnswered,
    orderCan: ref.watch(goodsOrderCanProvider((workspaceId: workspaceId, subjectId: subjectId))).settled ?? false,
  );
}
