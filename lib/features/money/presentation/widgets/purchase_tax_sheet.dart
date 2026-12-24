// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The VAT of an approved bill or credit note, stated line by line after its approval. What is paid and owed stays as it is.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/purchase_bill_amounts.dart';
import '../../domain/purchase_tax_repository.dart';
import '../../domain/purchase_tax_start.dart';
import '../../providers/purchase_approval_provider.dart';
import '../../providers/purchase_providers.dart';
import '../../providers/vat_declaration_providers.dart';
import '../own_decision_words.dart';
import 'master_data_pickers.dart';
import 'purchase_bill_lines.dart';
import 'purchase_bill_start.dart';

/// The document the sheet is about, with the presets and one entry for each of its lines.
typedef _TaxForm = ({PurchaseDetail detail, BillPresetReads presets, List<BillLineEntry> entries});

/// The sheet that states the VAT of the document [purchaseId].
class PurchaseTaxSheet extends ConsumerStatefulWidget {
  const PurchaseTaxSheet({required this.workspaceId, required this.purchaseId, super.key});

  final String workspaceId;
  final String purchaseId;

  @override
  ConsumerState<PurchaseTaxSheet> createState() => _PurchaseTaxSheetState();
}

class _PurchaseTaxSheetState extends ConsumerState<PurchaseTaxSheet> {
  /// The read of the document; another one after a failure.
  late final ValueNotifier<Future<_TaxForm>> _form = ValueNotifier(_read());
  final List<BillLineEntry> _entries = [];
  DateTime? _date;
  // the request of the last attempt with what it said: the same words again are the same request
  var _requestId = newRequestId();
  String? _attempted;

  ({String workspaceId, String purchaseId}) get _key => (workspaceId: widget.workspaceId, purchaseId: widget.purchaseId);

  @override
  void dispose() {
    for (final e in _entries) {
      e.dispose();
    }
    _form.dispose();
    super.dispose();
  }

  /// Reads the document and what its lines start at.
  Future<_TaxForm> _read() async {
    final held = ref.listenManual(purchaseDetailProvider(_key), (_, _) {});
    try {
      final detail = await ref.read(purchaseDetailProvider(_key).future);
      final presets = await BillPresetReads.read(ref, widget.workspaceId, detail.summary.supplierId, withItems: false);
      final entries = [for (final line in detail.lines) _entryOf(line, detail.summary.categoryId, presets)];
      _entries.addAll(entries);
      return (detail: detail, presets: presets, entries: entries);
    } finally {
      held.close();
    }
  }

  /// The entry of [line]: what it says itself, else the presets of the bill form.
  BillLineEntry _entryOf(PurchaseLine line, String? categoryId, BillPresetReads presets) {
    final preset = presets.vatOf(purpose: line.purpose, categoryId: categoryId);
    final percent = purchaseTaxStartRate(
      line,
      preset: preset,
      rates: [for (final r in presets.setting.rates) if (r.active) r.percent],
    );
    final share = deductibleShareOf(taxCents: line.taxCents, deductibleCents: line.recoverableTaxCents);
    return BillLineEntry()
      ..purpose = line.purpose
      ..isService = line.isService
      ..start(grossCents: line.grossCents, percent: percent, taxCents: line.taxCents, sharePct: share ?? preset.deductiblePct);
  }

  /// The fields in error, each with its words.
  FieldErrors _validate(AppLocalizations l10n, _TaxForm form) {
    final format = appFormatOf(context);
    final currency = form.detail.summary.currency;
    final money = format.moneyIn(currency);
    final errors = <String, String>{};
    if (form.detail.summary.originalDate == null && _date == null) errors['purchase-tax-date'] = l10n.purchaseTaxDateNeeded;
    for (final (i, e) in form.entries.indexed) {
      final gross = form.detail.lines[i].grossCents;
      for (final problem in e.problems(format, currency, withVat: true)) {
        final worked = billLineAmounts(grossCents: gross, percent: e.percent ?? 0, deductiblePct: 100).taxCents;
        final words = switch (problem) {
          BillLineProblem.vat => l10n.purchaseBillVatUndecided,
          BillLineProblem.tax => l10n.purchaseBillTaxRange(money.formatMinor(worked > 0 ? worked - 1 : 0), money.formatMinor(worked + 1)),
          BillLineProblem.share => l10n.expenseInvalidDeductible,
          // the paper's own figures, which nobody types here
          BillLineProblem.gross || BillLineProblem.quantity => null,
        };
        if (words != null) errors[billLineKey(problem.name, i)] = words;
      }
    }
    return errors;
  }

  /// Saves the VAT; answers the words of a refusal, null when it is saved.
  Future<String?> _submit(AppLocalizations l10n, _TaxForm form) async {
    final format = appFormatOf(context);
    final lines = <PurchaseTaxStatement>[
      for (final (i, e) in form.entries.indexed)
        if (e.amounts(format, form.detail.summary.currency) case final a?)
          (
            lineNo: form.detail.lines[i].lineNo,
            ratePercent: e.percent ?? 0,
            taxCents: a.taxCents,
            deductibleCents: a.deductibleCents,
            isService: e.purpose == PurchasePurpose.operating ? e.isService : null,
          ),
    ];
    final said = '$_date $lines';
    if (_attempted != null && _attempted != said) _requestId = newRequestId();
    _attempted = said;
    try {
      await ref
          .read(purchaseTaxRepositoryProvider)
          .stateTax(widget.workspaceId, widget.purchaseId, lines: lines, requestId: _requestId, originalDate: _date);
    } on PurchaseTaxRefused catch (e) {
      return _refusal(l10n, e);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the tax of a bill was not stated', error: e, stackTrace: st);
      return l10n.workspaceGenericError;
    }
    if (mounted) _refresh();
    return null;
  }

  /// Reads again what shows the VAT of the document.
  void _refresh() => ref
    ..invalidate(purchaseDetailProvider(_key))
    ..invalidate(purchaseDecisionProvider(_key))
    ..invalidate(purchasesProvider(widget.workspaceId))
    ..invalidate(vatLeftOutProvider)
    ..invalidate(vatDeclarationsProvider)
    ..invalidate(vatReturnBoxesProvider);

  /// The words of the refusal [e]; one's own bill names who can state it.
  String _refusal(AppLocalizations l10n, PurchaseTaxRefused e) => switch (e.why) {
    PurchaseTaxRefusal.noRight => l10n.purchaseTaxNoRight,
    PurchaseTaxRefusal.notApproved => l10n.purchaseTaxNotApproved,
    PurchaseTaxRefusal.ownBill => ownDecisionRefusedText(l10n, e.waits),
    PurchaseTaxRefusal.requestReused => l10n.purchaseTaxAlreadySent,
    PurchaseTaxRefusal.field when e.field == 'original_date' => l10n.purchaseTaxDateNeeded,
    PurchaseTaxRefusal.field || PurchaseTaxRefusal.badPeriod => l10n.purchaseTaxFieldRefused,
  };

  /// The fields of line [i]: the paper's words and amount, the rate, the VAT, the share, and what they come to.
  List<Widget> _line(AppLocalizations l10n, _TaxForm form, int i, VoidCallback refresh) {
    final line = form.detail.lines[i];
    final e = form.entries[i];
    final currency = form.detail.summary.currency;
    final money = appFormatOf(context).moneyIn(currency);
    return [
      const FormGap(),
      Text(
        [if (line.description.isNotEmpty) line.description, money.formatMinor(line.grossCents)].join(' · '),
        key: ValueKey('purchase-tax-line-$i'),
        style: Theme.of(context).textTheme.titleSmall,
      ),
      const FormGap.small(),
      VatRatePicker(
        key: ValueKey(billLineKey('purchase-vat', i)),
        rateId: e.percent == 0 ? null : form.presets.setting.rates.where((r) => r.active && r.percent == e.percent).firstOrNull?.id,
        percent: e.percent == 0 ? null : e.percent,
        label: l10n.expenseVatRate,
        fieldKey: billLineKey(BillLineProblem.vat.name, i),
        percentFirst: true,
        undecided: e.percent == null,
        // recorder-key-exempt: a data callback; the picker is keyed.
        onChanged: (rate) {
          e.pickVat(rate);
          refresh();
        },
      ),
      if (e.percent != 0) ...[
        const FormGap.small(),
        AppAmountField(
          key: ValueKey(billLineKey('purchase-tax', i)),
          fieldKey: billLineKey(BillLineProblem.tax.name, i),
          controller: e.tax,
          label: l10n.purchaseBillOptional(l10n.purchasesTaxField),
          helper: l10n.purchaseBillTaxHelper,
          currency: currency,
          allowNegative: false,
        ),
        const FormGap.small(),
        AppTextField(
          key: ValueKey(billLineKey('purchase-share', i)),
          fieldKey: billLineKey(BillLineProblem.share.name, i),
          controller: e.share,
          label: l10n.expenseVatDeductible,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
        ),
      ],
      if (line.purpose == PurchasePurpose.operating)
        CheckboxListTile(
          key: ValueKey(billLineKey('purchase-service', i)),
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.purchasesPurposeService),
          value: e.isService,
          onChanged: (v) {
            e.isService = v ?? false;
            refresh();
          },
        ),
      ListenableBuilder(
        listenable: e.changes,
        builder: (context, _) => switch (e.amounts(appFormatOf(context), currency)) {
          final a? => Text(
            e.percent == 0
                ? l10n.expenseVatNone
                : l10n.purchaseBillVatLine(
                    appFormatOf(context).ratePercent(e.percent ?? 0),
                    money.formatMinor(a.taxCents),
                    money.formatMinor(a.deductibleCents),
                  ),
            key: ValueKey(billLineKey('purchase-vat-line', i)),
          ),
          null => const SizedBox.shrink(),
        },
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final today = ref.watch(clockProvider).now();
    return ValueListenableBuilder(
      valueListenable: _form,
      builder: (context, read, _) => FutureBuilder(
        future: read,
        builder: (context, answer) {
          if (answer.hasError && answer.connectionState == ConnectionState.done) {
            return Padding(
              padding: AppSpacing.lgAll,
              child: ReadFailureBanner(error: answer.error!, onRetry: () => _form.value = _read()),
            );
          }
          final form = answer.data;
          if (form == null) return const LoadingView();
          return AppFormSheet(
            title: l10n.purchaseTaxState,
            submitLabel: l10n.commonSave,
            submitKey: const ValueKey('purchase-tax-save'),
            validate: () => _validate(l10n, form),
            onSubmit: () => _submit(l10n, form),
            builder: (context, refresh) => [
              Text(l10n.purchaseTaxGrossStays),
              if (form.detail.summary.originalDate == null) ...[
                const FormGap(),
                AppDateField(
                  key: const ValueKey('purchase-tax-date'),
                  fieldKey: 'purchase-tax-date',
                  label: l10n.purchaseTaxDate,
                  value: _date,
                  last: DateTime(today.year, today.month, today.day),
                  isRequired: true,
                  // recorder-key-exempt: a data callback; the field is keyed.
                  onChanged: (day) {
                    _date = day.date;
                    refresh();
                  },
                ),
              ],
              for (var i = 0; i < form.entries.length; i++) ..._line(l10n, form, i, refresh),
            ],
          );
        },
      ),
    );
  }
}
