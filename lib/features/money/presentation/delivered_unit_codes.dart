// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customer's codes on a delivery that was made: how many a line bears, the list of them to copy together, and the way to
// their labels. They stand on the record alone, not on the delivery note and not on the invoice.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/open_modal.dart';
import '../domain/delivery_facts.dart';
import '../domain/goods_delivery.dart' show GoodsLine;
import '../providers/goods_delivery_providers.dart' show unitLabelPrinterProvider;

/// The buttons under the delivery [deliveryId], one for each of its [lines] that recorded codes.
List<Widget> deliveredUnitCodes(DeliveryFacts? facts, String deliveryId, Iterable<GoodsLine> lines) => [
  if (facts != null)
    for (final line in lines)
      if (facts.codesOn(deliveryId, line.lineId) case final codes when codes.isNotEmpty)
        _UnitCodesLine(id: '$deliveryId-${line.lineId}', name: line.label, codes: codes),
];

/// "Mugs · 3 codes", which opens them.
class _UnitCodesLine extends StatelessWidget {
  const _UnitCodesLine({required this.id, required this.name, required this.codes});

  /// The delivery and the line, for the key of the button.
  final String id;
  final String name;
  final List<String> codes;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton(
      key: ValueKey('goods-delivery-codes-$id'),
      onPressed: () => showAppDialog<void>(context: context, builder: (_) => UnitCodesDialog(name: name, codes: codes)),
      child: Text('$name · ${context.l10n.goodsUnitCodesCount(codes.length)}'),
    ),
  );
}

/// The codes of one delivered line, in the order they were read. Opened from its line; public for a test alone.
@visibleForTesting
class UnitCodesDialog extends ConsumerWidget {
  const UnitCodesDialog({required this.name, required this.codes, super.key});

  final String name;
  final List<String> codes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final printer = ref.watch(unitLabelPrinterProvider);
    return AlertDialog(
      key: const ValueKey('unit-codes'),
      title: Text(l10n.goodsUnitCodesTitle),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: Theme.of(context).textTheme.titleSmall),
              SelectableText(codes.join('\n'), key: const ValueKey('unit-codes-list')),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('unit-codes-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
        TextButton(
          key: const ValueKey('unit-codes-copy'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: codes.join('\n')));
            if (context.mounted) AppSnack.success(context, l10n.kitCopied);
          },
          child: Text(l10n.goodsUnitCodesCopy),
        ),
        if (printer != null)
          TextButton(
            key: const ValueKey('unit-codes-print'),
            onPressed: () => printer(context, [for (final code in codes) (name: name, code: code)]),
            child: Text(l10n.printLabelsAction),
          ),
      ],
    );
  }
}
