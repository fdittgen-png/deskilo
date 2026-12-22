// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the goods of one line of a quote or an order go when it is not where the document's go: a choice among the
// customer's addresses, shown on a goods line of a document that is delivered.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../domain/document_handover.dart';
import '../screens/money_view_data.dart';
import '../standalone/standalone_line_form.dart' show StandaloneLineForm;
import 'customer_address_menu.dart';

/// The address of the line [line], which stands at [index] in the editor of the [document]; nothing for a line without
/// goods, a document that is not delivered or has no customer yet, and a business that delivers no goods.
class LineAddressField extends ConsumerWidget {
  const LineAddressField({
    super.key,
    required this.index,
    required this.line,
    required this.workspaceId,
    required this.document,
    required this.locked,
    required this.onChanged,
  });

  final int index;
  final StandaloneLineForm line;
  final String workspaceId;

  /// The document's customer and how its goods change hands, as the form stands.
  final ({String? subjectId, DocumentHandover handover}) document;

  /// While a save runs nothing changes.
  final bool locked;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subject = document.subjectId;
    if (subject == null ||
        line.itemId == null ||
        document.handover.mode != DeliveryMode.delivered ||
        !MoneyViewData.gates(ref).goodsDeliveryOn) {
      return const SizedBox.shrink();
    }
    return CustomerAddressMenu(
      keyPrefix: 'line-$index-delivery',
      label: context.l10n.lineAddressField,
      workspaceId: workspaceId,
      subjectId: subject,
      held: line.deliveryAddress,
      noneLabel: context.l10n.lineAddressAsDocument,
      // recorder-key-exempt: hands the callback on; the menu inside carries its key
      onChanged: locked
          ? null
          : (address) {
              line.deliveryAddress = address;
              onChanged();
            },
    );
  }
}
