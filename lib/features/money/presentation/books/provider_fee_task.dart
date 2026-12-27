// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the fee of one payment provider is taxed: the three kinds and the day the choice holds from, in a small task. The day
// proposed is the first one whose books are open; a day that reaches a closed period is refused with the reason under it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors_money.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/help_row.dart';
import '../../../../l10n/app_localizations.dart';
import '../../providers/provider_fee_providers.dart';
import '../payment_provider_labels.dart';

/// The name of [kind]; a kind this build does not know is told as such.
String providerFeeKindLabel(AppLocalizations l10n, ProviderFeeKind? kind) => switch (kind) {
  ProviderFeeKind.reverseCharge => l10n.providerFeeReverseCharge,
  ProviderFeeKind.vatOnInvoice => l10n.providerFeeVatOnInvoice,
  ProviderFeeKind.vatFree => l10n.providerFeeVatFree,
  null => l10n.providerFeeUnknownKind,
};

/// What [kind] does in the books of a business that charges VAT.
String _effectOf(AppLocalizations l10n, ProviderFeeKind kind) => switch (kind) {
  ProviderFeeKind.reverseCharge => l10n.providerFeeReverseChargeEffect,
  ProviderFeeKind.vatOnInvoice => l10n.providerFeeVatOnInvoiceEffect,
  ProviderFeeKind.vatFree => l10n.providerFeeVatFreeEffect,
};

/// The choice for [provider] as a task, beside the page at the desk and a sheet on a phone; it closes with true when saved.
class ProviderFeeTask extends ConsumerStatefulWidget {
  const ProviderFeeTask({
    super.key,
    required this.workspaceId,
    required this.provider,
    required this.choices,
    required this.firstOpenDay,
  });

  final String workspaceId;
  final PaymentProvider provider;

  /// What was chosen so far, the latest day first.
  final List<ProviderFeeChoice> choices;

  /// The day the task proposes.
  final DateTime firstOpenDay;

  @override
  ConsumerState<ProviderFeeTask> createState() => _ProviderFeeTaskState();
}

class _ProviderFeeTaskState extends ConsumerState<ProviderFeeTask> {
  /// Nothing is chosen beforehand: the app does not know the provider's contract.
  late ProviderFeeKind? _kind = widget.choices.firstOrNull?.kind;
  late DateTime? _from = widget.firstOpenDay;
  /// Kept for the life of the form: the same choice sent again is one request.
  late final _commands = ref.read(providerFeeCommandsProvider)();

  /// Why the server refused the day; null while it did not.
  String? _dayRefused;

  Future<String?> _save(String name) async {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final kind = _kind!;
    final from = _from!;
    final saved = SavedTables(ref, const ['provider_fee_kinds']);
    _dayRefused = null;
    final answer = await _commands.choose(widget.workspaceId, provider: widget.provider, kind: kind, from: from);
    if (!answer.saved) {
      _dayRefused = switch (answer.closedTo) {
        null => l10n.providerFeeDayClosed,
        final day => l10n.providerFeeDayClosedTo(format.date(day)),
      };
      return '';
    }
    await saved.readAgain();
    if (mounted) {
      AppSnack.success(context, l10n.providerFeeSaved(name, providerFeeKindLabel(l10n, kind), format.shortDate(from)));
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final name = paymentProviderLabel(l10n, widget.provider);
    return AppFormSheet(
      title: l10n.providerFeeTaskTitle(name),
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('provider-fee-save'),
      validate: () => {
        if (_kind == null) 'kind': l10n.providerFeeKindMissing,
        if (_from == null) 'from': l10n.bookMappingFrom,
      },
      refusedFields: () => {'from': ?_dayRefused},
      onSubmit: () => _save(name),
      builder: (context, refresh) => [
        HelpRow(
          title: l10n.providerFeeQuestion,
          topic: l10n.booksStepFees,
          anchor: MoneyHelpAnchor.moneyProviderFees,
          contentPadding: EdgeInsets.zero,
        ),
        AppRadioRows<ProviderFeeKind?>(
          key: const ValueKey('provider-fee-kinds'),
          selected: _kind,
          onSelected: (kind) {
            _kind = kind;
            refresh();
          },
          rows: [
            for (final kind in ProviderFeeKind.values)
              AppRadioRow(
                value: kind,
                key: ValueKey('provider-fee-${kind.name}'),
                title: Text(providerFeeKindLabel(l10n, kind)),
                subtitle: Text(_effectOf(l10n, kind)),
              ),
          ],
        ),
        const FieldProblem(fieldKey: 'kind'),
        const FormGap(),
        AppDateField(
          key: const ValueKey('provider-fee-from'),
          fieldKey: 'from',
          label: l10n.bookMappingFrom,
          value: _from,
          isRequired: true,
          onChanged: (read) => _from = read.date,
        ),
        // the field shows its own helper only while it is empty, and it opens with a day
        Text(
          l10n.providerFeeFirstOpenDay(format.date(widget.firstOpenDay)),
          key: const ValueKey('provider-fee-first-open-day'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (widget.choices.isNotEmpty)
          ExpansionTile(
            key: const ValueKey('provider-fee-history'),
            tilePadding: EdgeInsets.zero,
            title: Text(l10n.bookMappingHistory),
            children: [
              for (final c in widget.choices)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.providerFeeChoice(providerFeeKindLabel(l10n, c.kind), format.shortDate(c.from))),
                ),
            ],
          ),
      ],
    );
  }
}
