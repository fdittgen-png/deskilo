// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customers' codes on two cards: on an article, each with the customer's name, and in a customer's record, each with the
// article's. A row opens the form; a code no longer used stands under a heading of its own.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/kit_metrics.dart';
import '../../domain/customer_item_code.dart';
import '../../providers/customer_item_code_providers.dart';
import '../../providers/line_unit_offer.dart' show watchBusinessUnits;
import '../customer_name_text.dart';
import '../widgets/billing_party_link_texts.dart' show filmedName;
import 'customer_code_form.dart';
import 'customer_code_text.dart';

/// The codes [owner] names: those of one customer or of one article. Nothing where the person may not see them.
class CustomerCodesSection extends ConsumerWidget {
  const CustomerCodesSection({required this.owner, this.titled = true, this.takesNew = true, super.key});

  final CustomerCodesKey owner;

  /// Whether the card says its own title; off where the page's frame says it.
  final bool titled;

  /// Whether a code can be added; an archived customer gets none.
  final bool takesNew;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(customerCodesReadableProvider)) return const SizedBox.shrink();
    final l10n = context.l10n;
    final read = ref.watch(customerItemCodesProvider(owner));
    final editable = ref.watch(customerCodesEditableProvider);
    return Column(
      key: const ValueKey('customer-codes'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (titled) ...[
          const FormGap(),
          Row(
            children: [
              Expanded(child: Text(l10n.customerCodesOwnTitle, style: Theme.of(context).textTheme.titleSmall)),
              HelpDot(l10n.customerCodesOwnTitle, anchor: MoneyHelpAnchor.moneyCustomerCodes),
            ],
          ),
          const FormGap.small(),
        ],
        AsyncReadBody<List<CustomerItemCode>>.part(
          value: read,
          retryKey: const ValueKey('customer-codes-retry'),
          onRetry: () => ref.invalidate(customerItemCodesProvider(owner)),
          data: (codes) => _list(context, ref, codes, editable: editable),
        ),
        if (editable && takesNew)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('customer-code-add'),
              style: TextButton.styleFrom(minimumSize: const Size(KitMetrics.minTarget, KitMetrics.minTarget)),
              onPressed: () => showCustomerCodeForm(context, owner: owner),
              icon: const Icon(Icons.add),
              label: Text(l10n.customerCodeAdd),
            ),
          ),
      ],
    );
  }

  /// The codes in use, then those no longer used.
  Widget _list(BuildContext context, WidgetRef ref, List<CustomerItemCode> codes, {required bool editable}) {
    final l10n = context.l10n;
    final used = [for (final c in codes) if (c.active) c];
    final stopped = [for (final c in codes) if (!c.active) c];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (used.isEmpty)
          Text(
            stopped.isNotEmpty
                ? l10n.customerCodesNoneInUse
                : owner.itemId == null
                ? l10n.customerCodesOwnNone
                : l10n.customerCodesOfItemNone,
            key: const ValueKey('customer-codes-none'),
          ),
        for (final c in used) _row(context, ref, c, editable: editable),
        if (stopped.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Semantics(
            header: true,
            child: Text(l10n.stockMappingNoLongerUsed, style: Theme.of(context).textTheme.labelLarge),
          ),
          for (final c in stopped) _row(context, ref, c, editable: editable),
        ],
      ],
    );
  }

  /// One code over whose it is or what it stands for; with the right to change, it opens its form.
  Widget _row(BuildContext context, WidgetRef ref, CustomerItemCode code, {required bool editable}) {
    final l10n = context.l10n;
    final units = watchBusinessUnits(ref, owner.workspaceId);
    // a card behind the row would hide what a tap shows
    return Material(type: MaterialType.transparency, child: ListTile(
      key: ValueKey('customer-code-${code.id}'),
      contentPadding: EdgeInsets.zero,
      title: Text(code.code),
      subtitle: Text(
        [
          if (owner.itemId == null)
            code.article.name
          else
            customerNameText(l10n, filmedName(ref, code.customerId, code.customerName)),
          ?code.variant?.label,
          if (code.unit case final unit?) customerCodeUnitText(l10n, units, unit),
          customerCodeKindText(l10n, code.kind),
          if (code.preferred) l10n.customerCodePreferredMark,
          if (code.perUnit) l10n.customerCodePerUnitMark,
        ].join(' · '),
      ),
      onTap: editable ? () => showCustomerCodeForm(context, owner: owner, code: code) : null,
    ));
  }
}
