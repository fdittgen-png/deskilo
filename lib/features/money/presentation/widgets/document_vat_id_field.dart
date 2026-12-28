// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which VAT number of the customer a quote or an order is sold with, on its form beside who sends the goods.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/customer_vat_number.dart';
import '../../domain/document_handover.dart';
import '../../providers/customer_vat_number_providers.dart' show shownVatId;

/// The choice of the number; "by itself" comes first and names the number it leads to.
class DocumentVatIdField extends ConsumerWidget {
  const DocumentVatIdField({
    super.key,
    required this.handover,
    required this.numbers,
    required this.byItself,
    required this.onChanged,
  });

  final DocumentHandover handover;

  /// Every number the customer has, the first one of the record first.
  final List<CustomerVatId> numbers;

  /// The number the document is sold with while none is chosen, '' for none.
  final String byItself;

  /// Takes the document's handover as changed; null locks the choice.
  final ValueChanged<DocumentHandover>? onChanged;

  /// Stands for no choice in the list, which has no entry without a value.
  static const _itself = '';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final recording = ref.watch(recordingPrivacyProvider);
    String shown(String vatId) => shownVatId(vatId, recording: recording);
    final chosen = handover.chosenVatId;
    final held = vatIdAmong(numbers, chosen)?.vatId;
    final change = onChanged;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        AppDropdownField<String>(
          key: const ValueKey('document-vat-id'),
          label: l10n.documentVatIdField,
          help: HelpDot(l10n.documentVatIdField, anchor: MoneyHelpAnchor.moneyGoodsAbroad),
          value: chosen == null ? _itself : held,
          items: [
            (_itself, l10n.documentVatIdByItself(byItself.isEmpty ? '–' : shown(byItself))),
            for (final number in numbers) (number.vatId, shown(number.vatId)),
          ],
          itemKey: (vatId) => ValueKey('document-vat-id-${vatId == _itself ? 'itself' : vatId}'),
          helper: l10n.documentVatIdHelper,
          error: chosen != null && held == null ? l10n.documentVatIdGone(shown(chosen)) : null,
          onChanged: change == null
              ? null
              : (vatId) => change(handover.withVatId(vatId == null || vatId == _itself ? null : vatId)),
        ),
      ],
    );
  }
}
