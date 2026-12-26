// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One delivery on the page of its document: its day, how many lines it took, where it went, who carries it and its code,
// the lots and pieces that left, with the note to print.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../domain/goods_delivery.dart';
import 'widgets/document_handover_lines.dart' show handoverPrintWords, shownHandoverAddress;

/// The row of [delivery].
class GoodsDeliveryRow extends ConsumerWidget {
  const GoodsDeliveryRow({super.key, required this.delivery, required this.onPrint, required this.onTrack, this.tracked = const [], this.below = const [], this.focusNode});

  /// Takes the focus when something else on the page leads to this row, which is framed while it has it.
  final FocusNode? focusNode;

  final GoodsDelivery delivery;

  /// The lots and pieces that left on it, a sentence per line that has any.
  final List<String> tracked;

  /// What stands under the row: the customer's codes of its units, where some were recorded.
  final List<Widget> below;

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
      ...tracked,
    ].where((fact) => fact.isNotEmpty);
    final tile = ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(
        l10n.goodsDeliveryRow(
          appFormatOf(context).dates(DateShape.date).format(delivery.day),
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
    final row = below.isEmpty ? tile : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [tile, ...below]);
    if (focusNode == null) return row;
    return Focus(
      focusNode: focusNode,
      child: Builder(
        builder: (context) => DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            border: Border.all(
              width: 2,
              color: Focus.of(context).hasPrimaryFocus ? Theme.of(context).colorScheme.primary : Colors.transparent,
            ),
          ),
          child: row,
        ),
      ),
    );
  }
}

/// The rows of a page's deliveries by the id of the delivery, so that what names one elsewhere on the page leads to it.
class DeliveryRows {
  final _rows = <String, FocusNode>{};

  /// The section of the deliveries: where the page goes while the row asked for is not there.
  final section = GlobalKey();

  /// What the row of the delivery [id] takes the focus with; a person who tabs through the page does not stop at it.
  FocusNode nodeOf(String id) => _rows.putIfAbsent(id, () => FocusNode(debugLabel: 'delivery $id', skipTraversal: true));

  /// Scrolls to the row of the delivery [id] and gives it the focus; to the section, when its row is not read.
  void show(String id) {
    final node = _rows[id];
    final row = node?.context;
    if (row != null) node!.requestFocus();
    if (row ?? section.currentContext case final target?) {
      unawaited(Scrollable.ensureVisible(target, alignment: 0.5));
    }
  }

  /// Lets go of the rows, when the page closes.
  void dispose() {
    for (final node in _rows.values) {
      node.dispose();
    }
  }
}
