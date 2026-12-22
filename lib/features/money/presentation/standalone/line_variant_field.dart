// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4544 -- the variant a goods line sells: shown when the item has active variants, one is required (the server asks it of an invoice
// and of a quote), and picking one takes its own price while the price is empty or still the one this form filled in.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/amount_input.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart' show FormGap;
import '../../domain/line_variant.dart';
import '../../providers/item_variants_provider.dart';
import '../../providers/money_providers.dart' show invoicingBusinessProvider;
import 'line_pricing.dart';
import 'standalone_line_form.dart';

class LineVariantField extends ConsumerWidget {
  const LineVariantField({super.key, required this.index, required this.workspaceId, required this.form, required this.enabled, required this.onChanged, this.pricing});

  final int index;
  final String workspaceId;
  final StandaloneLineForm form;
  final bool enabled;
  final VoidCallback onChanged;

  /// The configured prices of a quotation's or an order's lines; null on an invoice.
  final LinePricing? pricing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = form.itemId;
    if (item == null) return const SizedBox.shrink();
    final variants = ref.watch(itemVariantsProvider((workspaceId: workspaceId, itemId: item))).value ?? const <LineVariant>[]; // empty-ok: only the choice; an unread list shows no picker
    if (variants.isEmpty) return const SizedBox.shrink();
    final l = context.l10n;
    final held = form.variantId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        AppDropdownField<String>(
        key: ValueKey('standalone-line-$index-variant'),
        label: l.standaloneFieldVariant,
        hint: l.standaloneInvoiceLineVariantHint,
        value: variants.any((v) => v.id == held) ? held : null,
        items: [for (final v in variants) (v.id, v.label)],
        onChanged: enabled
            ? (id) {
                final picked = variants.where((v) => v.id == id).firstOrNull;
                form.variantId = picked?.id;
                if (pricing case final prices?) {
                  unawaited(prices.ask(form));
                  onChanged();
                  return;
                }
                final cents = picked?.priceCents;
                final typed = form.price.text.trim();
                if (cents != null && (typed.isEmpty || typed == form.autoPrice)) {
                  final text = amountInputText(cents, currency: ref.read(invoicingBusinessProvider).currency, locale: appFormatOf(context).locale);
                  form.price.text = text;
                  form.autoPrice = text;
                }
                onChanged();
              }
            : null,
        ),
      ],
    );
  }
}
