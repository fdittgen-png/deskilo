// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet that proposes a member's own prices: it opens on the tap and fills in when the deal of today, the levels, the
// services and the packages are read; what is sent goes through validation like every deal.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/cents.dart';
import '../../../../core/format/decimal_input.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/read_task.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../providers/money_providers.dart';

/// What the sheet proposes; a null field keeps the tariff.
typedef _Deal = ({
  int? feeCents,
  int? overageCents,
  double? discountPercent,
  int? subscriptionPct,
  String note,
  Map<String, Map<String, int>> items,
});

/// The proposal sheet an owner or finance admin uses for a member
/// (#739): each field optional, the tariff shown as placeholder, the
/// deal goes through validation. [waitingDeal] draws the request that still
/// waits for a decision, from the feature that owns requests; it calls back
/// once the request is over, and the sheet closes.
Future<void> showPriceNegotiationSheet(
  BuildContext context,
  WidgetRef ref, {
  required ({String id, String name}) member,
  required MoneyFormat currency,
  required Widget Function(VoidCallback onDone) waitingDeal,
  bool readOnly = false,
}) async {
  final l10n = context.l10n;
  final deal = await showReadTask<_Deal>(
    context,
    size: TaskSize.standard,
    title: '${l10n.negotiationProposeTitle} · ${member.name}',
    reads: [priceNegotiationProvider(member.id), subscriptionLevelsProvider, servicesProvider, packagesProvider],
    builder: (_, ref) => _PriceForm(ref: ref, memberId: member.id, currency: currency, readOnly: readOnly, waitingDeal: waitingDeal),
  );
  if (deal == null || readOnly || !context.mounted) return;
  if (deal.feeCents == null &&
      deal.overageCents == null &&
      deal.subscriptionPct == null &&
      deal.discountPercent == null &&
      deal.items.isEmpty) {
    return;
  }
  if (!await runGuarded(
    context,
    domain: 'money',
    message: 'propose price negotiation failed',
    errorText: l10n.negotiationNotProposed,
    action: () => ref.read(commercialTermsProvider).proposePriceNegotiation(
          memberId: member.id,
          feeCents: deal.feeCents,
          overageFeeCents: deal.overageCents,
          discountPercent: deal.discountPercent,
          note: deal.note,
          subscriptionPct: deal.subscriptionPct,
          items: deal.items,
        ),
  )) {
    return;
  }
  ref.invalidate(priceNegotiationProvider(member.id));
  if (!context.mounted) return;
  AppSnack.success(context, l10n.negotiationProposed);
}

/// The fields of the proposal, filled once from what the sheet has read ([ref]); it pops the [_Deal] to send.
class _PriceForm extends StatefulWidget {
  const _PriceForm({required this.ref, required this.memberId, required this.currency, required this.readOnly, required this.waitingDeal});

  final WidgetRef ref;
  final String memberId;
  final MoneyFormat currency;
  final bool readOnly;
  final Widget Function(VoidCallback onDone) waitingDeal;

  @override
  State<_PriceForm> createState() => _PriceFormState();
}

class _PriceFormState extends State<_PriceForm> {
  late final _current = widget.ref.read(priceNegotiationProvider(widget.memberId)).requireValue;
  late final _services = widget.ref.read(servicesProvider).requireValue;
  late final _packages = widget.ref.read(packagesProvider).requireValue;
  late final _currency = widget.currency;
  late int? _pct = _current.active?.subscriptionPct;

  /// The occupations offered, with the one of today even when it is offered no more (#744).
  late final _options = {
    ...widget.ref.read(subscriptionLevelsProvider).requireValue.offeredLevels,
    ?_pct,
  }.toList()..sort();

  late final _fee = _amount(_current.active?.feeCents);
  late final _overage = _amount(_current.active?.overageFeeCents);
  late final _discount = TextEditingController(text: _typedPercent(_current.active?.discountPercent));
  late final _note = TextEditingController(text: _current.active?.note ?? '');

  /// The own price of each service and package, by `kind:id` (#744).
  late final _items = <String, TextEditingController>{
    for (final s in _services) 'services:${s.id}': _amount(_current.active?.itemPrice('services', s.id)),
    for (final p in _packages) 'packages:${p.id}': _amount(_current.active?.itemPrice('packages', p.id)),
  };

  /// A field that starts with [cents], or empty when the tariff applies.
  static TextEditingController _amount(int? cents) =>
      TextEditingController(text: cents == null ? '' : centsToMajor(cents));

  /// [v] as it is typed: without decimals when it has none.
  static String _typedPercent(double? v) => v == null
      ? ''
      : v == v.roundToDouble()
      ? v.toInt().toString()
      : v.toStringAsFixed(1);

  @override
  void dispose() {
    for (final field in [_fee, _overage, _discount, _note, ..._items.values]) {
      field.dispose();
    }
    super.dispose();
  }

  /// What the fields say now.
  _Deal _deal() {
    int? cents(String raw) {
      final t = raw.trim();
      if (t.isEmpty) return null;
      // #1140 — the currency's own minor digits, never a literal 100.
      return appFormatOf(context).parseMinor(t);
    }

    final items = <String, Map<String, int>>{};
    for (final e in _items.entries) {
      final v = cents(e.value.text);
      if (v == null) continue;
      final kind = e.key.split(':').first;
      (items[kind] ??= {})[e.key.substring(kind.length + 1)] = v;
    }
    return (
      feeCents: cents(_fee.text),
      overageCents: cents(_overage.text),
      discountPercent: parseDecimalInput(_discount.text, grouping: false)?.toDouble(),
      subscriptionPct: _pct,
      note: _note.text.trim(),
      items: items,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
          Text(
            l10n.negotiationProposeHint,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (_current.pending != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(l10n.negotiationPending, key: const ValueKey('negotiation-sheet-pending'),
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
            // what this sheet read is over once the request is: it closes
            widget.waitingDeal(() => Navigator.of(context).pop()),
          ],
          const SizedBox(height: AppSpacing.md),
          AppDropdownField<int?>(
            key: const ValueKey('negotiation-occupation'),
            value: _pct,
            label: l10n.negotiationOccupation,
            helper: l10n.negotiationOccupationHint,
            items: [
              (null, l10n.negotiationKeepCurrent),
              for (final v in _options) (v, appFormatOf(context).ratePercent(v)),
            ],
            onChanged: widget.readOnly ? null : (v) => setState(() => _pct = v),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            key: const ValueKey('negotiation-fee'),
            controller: _fee,
            label: l10n.negotiationFee,
            readOnly: widget.readOnly,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            hint: _currency.formatMinor(_current.defaultFeeCents),
            suffixText: _currency.currencyName,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            key: const ValueKey('negotiation-overage'),
            controller: _overage,
            label: l10n.negotiationOverage,
            readOnly: widget.readOnly,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            hint: _currency.formatMinor(_current.defaultOverageFeeCents),
            suffixText: _currency.currencyName,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            key: const ValueKey('negotiation-discount'),
            controller: _discount,
            label: l10n.negotiationDiscount,
            readOnly: widget.readOnly,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            hint: '0',
            suffixText: '%',
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            key: const ValueKey('negotiation-note'),
            controller: _note,
            label: l10n.invoiceMatchNoteLabel,
            readOnly: widget.readOnly,
          ),
          if (_services.isNotEmpty || _packages.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text(l10n.negotiationItems,
                style: Theme.of(context).textTheme.titleSmall),
            Text(
              l10n.negotiationItemsHint,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            for (final s in _services)
              AppTextField(
                key: ValueKey('negotiation-item-services-${s.id}'),
                controller: _items['services:${s.id}']!,
                label: s.name,
                readOnly: widget.readOnly,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                hint: _currency.formatMinor(s.priceCents),
                suffixText: _currency.currencyName,
              ),
            for (final p in _packages)
              AppTextField(
                key: ValueKey('negotiation-item-packages-${p.id}'),
                controller: _items['packages:${p.id}']!,
                label: p.name,
                readOnly: widget.readOnly,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                hint: _currency.formatMinor(p.priceCents),
                suffixText: _currency.currencyName,
              ),
          ],
          const SizedBox(height: AppSpacing.lg),
          FilledButton(
            key: const ValueKey('negotiation-submit'),
            onPressed: widget.readOnly || _current.pending != null
                ? null
                : () => Navigator.of(context).pop(_deal()),
            child: Text(l10n.negotiationSubmit),
          ),
      ],
    );
  }
}
