// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question what a line typed freely sells, asked where the invoices of the seller's country state it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/jurisdiction/installed_invoice_rules.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../providers/credit_providers.dart';
import 'standalone_line_form.dart';

/// Whether [form] is asked what it sells: a free line of a business that charges VAT, in a country whose invoices say it.
bool asksGoodsOrService(WidgetRef ref, StandaloneLineForm form) =>
    form.asksWhatItSells &&
    ref.watch(businessChargesVatProvider) &&
    statesGoodsOrServices(ref.watch(invoicingBusinessProvider).country);

/// Goods or service, for line [index]: nothing is chosen until a person says it, and a second tap takes the answer back.
class LineSellsField extends StatelessWidget {
  const LineSellsField({super.key, required this.index, required this.form, required this.enabled, required this.onChanged});

  final int index;
  final StandaloneLineForm form;
  final bool enabled;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    AppChoice<String> choice(String word, String label) =>
        AppChoice(value: word, label: label, key: ValueKey('standalone-line-$index-sells-$word'), enabled: enabled);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.lineSellsQuestion, style: text.labelLarge),
        const FormGap.small(),
        AppChoiceChips<String>(
          key: ValueKey('standalone-line-$index-sells'),
          choices: [choice('goods', l10n.lineSellsGoods), choice('service', l10n.lineSellsService)],
          selected: form.sellsAnswer,
          onSelected: (word) {
            form.sellsAnswer = form.sellsAnswer == word ? null : word;
            onChanged();
          },
        ),
        Text(l10n.lineSellsHelp, style: text.bodySmall),
      ],
    );
  }
}
