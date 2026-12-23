// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One delivery on the page of its document: its day, how many lines it took, where it went, who carries it and its code,
// with the note to print.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../domain/goods_delivery.dart';
import 'widgets/document_handover_lines.dart' show handoverPrintWords, shownHandoverAddress;

/// The row of [delivery].
class GoodsDeliveryRow extends ConsumerWidget {
  const GoodsDeliveryRow({super.key, required this.delivery, required this.onPrint, required this.onTrack});

  final GoodsDelivery delivery;

  /// Prints its note.
  final VoidCallback onPrint;

  /// Says who carries it; null for a person who may not.
  final VoidCallback? onTrack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final facts = [
      handoverPrintWords(l10n, delivery.handover, const [], shownHandoverAddress(ref)).address,
      if (delivery.carriage.carrier.isNotEmpty) l10n.deliveryCarrierLine(delivery.carriage.carrier),
      if (delivery.carriage.trackingCode.isNotEmpty) l10n.deliveryTrackingLine(delivery.carriage.trackingCode),
    ].where((fact) => fact.isNotEmpty);
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(
        l10n.goodsDeliveryRow(
          appFormatOf(context).dates(DateShape.date).format(delivery.deliveredAt),
          delivery.lines.length,
        ),
      ),
      subtitle: facts.isEmpty
          ? null
          : Text(facts.join('\n'), key: ValueKey('goods-delivery-facts-${delivery.id}')),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onTrack case final track?)
            IconButton(
              key: ValueKey('goods-delivery-track-${delivery.id}'),
              tooltip: l10n.deliveryTrackingTitle,
              icon: const Icon(Icons.local_shipping_outlined),
              onPressed: track,
            ),
          IconButton(
            key: ValueKey('goods-delivery-note-${delivery.id}'),
            tooltip: l10n.reportDocDeliveryNote,
            icon: const Icon(Icons.print_outlined),
            onPressed: onPrint,
          ),
        ],
      ),
    );
  }
}
