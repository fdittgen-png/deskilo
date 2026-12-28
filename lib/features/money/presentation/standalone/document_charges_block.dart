// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The block "Delivery charges" under the lines of a quote or an order: one row per charge, what each costs and how it is
// taxed, and the codes of the business to add; or one sentence that says who stops the charges.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show minorToText;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/charge_code.dart';
import '../../domain/sales_policy.dart';
import '../../domain/standalone_missing.dart';
import '../../providers/charge_code_providers.dart';
import '../../providers/line_unit_offer.dart' show flatRateLineUnit;
import '../../providers/money_providers.dart' show vatRatesProvider;
import '../../providers/sales_policy_providers.dart';
import '../orders/partial_delivery_field.dart' show partialDeliverySourceText;
import '../widgets/delivery_term_field.dart' show DeliveryTermStops;
import 'commercial_document_draft.dart';
import 'document_charges.dart';
import 'document_section_head.dart';
import 'line_unit_text.dart' show freeLineUnitName;

/// Says why a save was refused because of the delivery charges of a document.
extension RefusedCharges on CommercialDocumentDraft {
  /// The words for the keys of [missing] that name a charge, and the keys that name something else. The level that stops
  /// the charges is kept, so that the block says it too.
  ({String? said, List<String> others}) takeRefusal(AppLocalizations l10n, List<String> missing) {
    final said = <String>{};
    final others = <String>[];
    for (final key in missing) {
      final stopped = stoppedCharge(key);
      final place = int.tryParse(stopped?.position ?? standaloneLineMissing(key)?.position ?? '');
      final row = place == null || place <= lines.length ? null : charges.rowAt(place - lines.length - 1);
      if (row == null) {
        others.add(key);
      } else if (stopped == null) {
        row.asked = true;
        said.add(l10n.documentChargeIncomplete(row.label));
      } else {
        charges.refusedBy = stopped.source;
        said.add(
          stopped.source == stoppedChargeFeature
              ? l10n.documentChargesSwitchedOff
              : l10n.documentChargeRefused(row.label, _sourceText(l10n, stopped.source)),
        );
      }
    }
    return (said: said.isEmpty ? null : said.join(' '), others: others);
  }
}

/// What a page says of a refused save: the delivery term or the charges in their own words when only they are refused, else
/// [otherwise].
extension RefusalOfCharges on CommercialDocumentDraft {
  /// See [RefusalOfCharges]; the block and the field of the term keep what [missing] says of them in every case.
  String refusalText(AppLocalizations l10n, List<String> missing, String Function() otherwise) {
    final refused = takeRefusal(l10n, missing);
    if (takeTermRefusal(l10n, missing) case final said?) return said;
    return refused.said != null && refused.others.isEmpty ? refused.said! : otherwise();
  }
}

/// The level [word] names, in words.
String _sourceText(AppLocalizations l10n, String word) =>
    partialDeliverySourceText(l10n, PartialDelivery(allowed: false, source: SalesPolicySource.of(word), sourceWord: word));

/// The charges of [draft]. Its keys start with [keyPrefix].
class DocumentChargesBlock extends ConsumerWidget {
  const DocumentChargesBlock({
    super.key,
    required this.workspaceId,
    required this.keyPrefix,
    required this.draft,
    required this.own,
    required this.locked,
    required this.onChanged,
  });

  final String workspaceId;
  final String keyPrefix;
  final CommercialDocumentDraft draft;

  /// What the document itself says of the charges; null: its customer's word holds.
  final bool? own;
  final bool locked;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final charges = draft.charges;
    if (!charges.on) return _block(context, stopped: l.documentChargesSwitchedOff);
    final subject = draft.subject;
    final held = ref.watch(deliveryChargesPolicyProvider((
      workspaceId: workspaceId,
      scope: subject == null ? SalesPolicyScope.workspace : SalesPolicyScope.customer,
      id: subject,
    ))).value; // empty-ok: not read, the save still refuses a charge that is stopped
    final now = (held ?? PartialDelivery.standard).under(SalesPolicySource.order, own: own);
    final stopped = switch (charges.refusedBy) {
      stoppedChargeFeature => l.documentChargesSwitchedOff,
      final word? => l.documentChargesStoppedBy(_sourceText(l, word)),
      null when !now.allowed => l.documentChargesStoppedBy(partialDeliverySourceText(l, now)),
      null => null,
    };
    final offered = [
      for (final code in ref.watch(chargeCodesProvider(workspaceId)).settled ?? const <ChargeCode>[]) // empty-ok: the codes only offer a choice
        if (code.active && !charges.has(code.code)) code,
    ];
    return _block(context, stopped: stopped, offered: offered, labelOf: (code) => _labelOf(ref, code));
  }

  /// The block itself: the sentence [stopped] that says why there are no charges, each charge with the way to take it
  /// off, those asked for again by the name [labelOf] gives them, and the codes [offered] while nothing stops them.
  Widget _block(
    BuildContext context, {
    required String? stopped,
    List<ChargeCode> offered = const [],
    String Function(String code)? labelOf,
  }) {
    final l = context.l10n;
    final charges = draft.charges;
    return Column(
      key: ValueKey('$keyPrefix-charges'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap.large(),
        DocumentSectionHead(icon: Icons.local_shipping_outlined, title: l.documentChargesTitle),
        const FormGap.small(),
        if (stopped != null)
          Text(
            stopped,
            key: ValueKey('$keyPrefix-charges-stopped'),
            style: charges.refusedBy == null ? null : TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        for (final (i, row) in charges.shown.indexed)
          _ChargeRow(
            key: ObjectKey(row),
            keyPrefix: '$keyPrefix-charge-$i',
            row: row,
            locked: locked,
            onChanged: onChanged,
            onRemove: () {
              charges.remove(row);
              onChanged();
            },
          ),
        for (final code in charges.on ? charges.asked : const <String>{})
          Text(
            l.documentChargeNextSave(labelOf?.call(code) ?? code),
            key: ValueKey('$keyPrefix-charge-asked-$code'),
          ),
        if (stopped == null && offered.isNotEmpty) ...[
          const FormGap.small(),
          _AddCharge(
            keyPrefix: keyPrefix,
            offered: offered,
            onChosen: locked ? null : (code) => _add(context, code),
          ),
        ],
      ],
    );
  }

  /// The name of the charge [code], or its word while the codes are not read.
  String _labelOf(WidgetRef ref, String code) =>
      (ref.read(chargeCodesProvider(workspaceId)).settled ?? const <ChargeCode>[]) // empty-ok: the word of the code stands for its name
          .where((c) => c.code.toLowerCase() == code.toLowerCase())
          .firstOrNull
          ?.label ??
      code;

  /// Puts [code] on the document. One that was removed and comes by itself is asked for again instead: the server works
  /// it out.
  void _add(BuildContext context, ChargeCode code) {
    final charges = draft.charges;
    if (code.auto && charges.declines(code.code)) {
      charges.askAgain(code.code);
    } else {
      final format = appFormatOf(context);
      charges.add(
        code,
        amountText: switch (code.amountMinor) {
          final minor? => minorToText(minor, format.currencyCode),
          null => '',
        },
        unit: flatRateLineUnit,
        unitName: freeLineUnitName(context.l10n, flatRateLineUnit),
      );
    }
    onChanged();
  }
}

/// The button that offers the codes of the business.
class _AddCharge extends StatelessWidget {
  const _AddCharge({required this.keyPrefix, required this.offered, required this.onChosen});

  final String keyPrefix;
  final List<ChargeCode> offered;

  /// Takes the code chosen; null locks the button.
  final ValueChanged<ChargeCode>? onChosen;

  @override
  Widget build(BuildContext context) => MenuAnchor(
    menuChildren: [
      for (final code in offered)
        MenuItemButton(
          key: ValueKey('$keyPrefix-add-charge-${code.code}'),
          onPressed: onChosen == null ? null : () => onChosen!(code),
          child: Text(code.label),
        ),
    ],
    builder: (context, menu, _) => OutlinedButton.icon(
      key: ValueKey('$keyPrefix-add-charge'),
      onPressed: onChosen == null ? null : () => menu.isOpen ? menu.close() : menu.open(),
      icon: const Icon(Icons.add),
      label: Text(context.l10n.documentChargeAdd),
    ),
  );
}

/// One charge: its name and how it is taxed, its amount (a field on a typed one) and the way to take it off.
class _ChargeRow extends ConsumerWidget {
  const _ChargeRow({
    super.key,
    required this.keyPrefix,
    required this.row,
    required this.locked,
    required this.onChanged,
    required this.onRemove,
  });

  final String keyPrefix;
  final DocumentChargeRow row;
  final bool locked;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final format = appFormatOf(context);
    final currency = format.currencyCode;
    final small = Theme.of(context).textTheme.bodySmall;
    final rates = ref.watch(vatRatesProvider).settled ?? const <VatRate>[]; // empty-ok: a rate not read is not named
    final total = row.totalMinorIn(currency);
    if (total != null) row.showTotal(minorToText(total, currency));
    String? rateOf(String? id) {
      final rate = rates.where((r) => id == null ? r.isDefault : r.id == id).firstOrNull;
      return rate == null ? null : format.ratePercent(rate.percent);
    }

    final part = row.parts.first;
    // a charge not saved yet has the rate of its code alone: one that follows the goods gets its rate with the save
    final known = part.lineId != null || part.vatRateId != null;
    final own = row.parts.length == 1 && known ? rateOf(part.vatRateId) : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: AppSpacing.md, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(row.label),
            Text(own != null ? l.documentChargeVatOwn(own) : l.documentChargeVatFollows, style: small),
            if (row.parts.length > 1)
              Text(
                [
                  for (final part in row.parts)
                    if (part.unitPriceMinorIn(currency) case final minor?)
                      l.documentChargePart(format.money(minor, currency: currency), rateOf(part.vatRateId) ?? '?'),
                ].join(', '),
                key: ValueKey('$keyPrefix-parts'),
                style: small,
              ),
            if (row.charge.auto) Text(l.documentChargeAutomatic, key: ValueKey('$keyPrefix-automatic'), style: small),
          ]),
        ),
        if (row.charge.auto)
          Text(total == null ? '' : format.money(total, currency: currency), key: ValueKey('$keyPrefix-total'))
        else
          SizedBox(
            // content-fit: the longest amount of the app with its currency
            width: MediaQuery.textScalerOf(context).scale(150),
            child: AppAmountField(
              key: ValueKey('$keyPrefix-amount'),
              controller: row.amount,
              label: l.documentChargeAmount,
              currency: currency,
              allowNegative: false,
              isRequired: true,
              showProblem: row.asked,
              enabled: !locked,
              onChanged: (_) => onChanged(),
            ),
          ),
        IconButton(
          key: ValueKey('$keyPrefix-remove'),
          tooltip: l.documentChargeRemove(row.label),
          onPressed: locked ? null : onRemove,
          icon: const Icon(Icons.delete_outline),
        ),
      ]),
    );
  }
}
