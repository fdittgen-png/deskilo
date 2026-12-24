// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines of a supplier's bill on the page: a row each where there is room, a card each on a phone.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/purchase.dart';
import '../../domain/purchase_bill_amounts.dart';
import 'master_data_pickers.dart';
import 'purchase_bill_lines.dart';
import 'purchase_item_fields.dart';
import 'purchase_labels.dart';
import 'purchase_place_field.dart';

// content-fit: amount, rate and purpose beside each other hold their words from here; a window of 768 leaves the form more
const double _tableMinWidth = 640;

/// One line of the bill with all its fields.
class PurchaseBillLineFields extends StatefulWidget {
  const PurchaseBillLineFields({
    required this.workspaceId,
    required this.line,
    required this.index,
    required this.currency,
    required this.withVat,
    required this.rates,
    required this.showProblems,
    required this.onChanged,
    required this.onRemove,
    super.key,
  });

  final String workspaceId;
  final BillLineEntry line;
  final int index;
  final String currency;

  /// Whether the business charges VAT: without it no rate, share or sentence is shown.
  final bool withVat;

  /// The rates of the business: the line shows the one of its percent.
  final List<VatRate> rates;
  final bool showProblems;

  /// A rate, a purpose, a place or an item was chosen.
  final VoidCallback onChanged;

  /// Removes the line; null while it is the only one.
  final VoidCallback? onRemove;

  @override
  State<PurchaseBillLineFields> createState() => _PurchaseBillLineFieldsState();
}

class _PurchaseBillLineFieldsState extends State<PurchaseBillLineFields> {
  /// Whether the rarely used fields are open.
  var _open = false;

  BillLineEntry get _line => widget.line;

  /// The key of the field [name] of this line.
  String _key(String name) => billLineKey(name, widget.index);

  /// Whether the line is refused for [problem], once the form was sent.
  bool _refused(BillLineProblem problem) =>
      widget.showProblems && _line.problems(appFormatOf(context), widget.currency, withVat: widget.withVat).contains(problem);

  Widget _gross() => AppAmountField(
    key: ValueKey(_key('purchase-gross')),
    fieldKey: _key(BillLineProblem.gross.name),
    controller: _line.gross,
    label: context.l10n.purchasesGross,
    currency: widget.currency,
    allowNegative: false,
    showProblem: widget.showProblems,
    textInputAction: TextInputAction.next,
  );

  /// The rate, or "No VAT"; a rate still to be chosen says so once the form was sent.
  Widget _vat() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      VatRatePicker(
        key: ValueKey(_key('purchase-vat')),
        rateId: _line.percent == 0 ? null : widget.rates.where((r) => r.active && r.percent == _line.percent).firstOrNull?.id,
        percent: _line.percent == 0 ? null : _line.percent,
        label: context.l10n.expenseVatRate,
        fieldKey: _key(BillLineProblem.vat.name),
        percentFirst: true,
        undecided: _line.percent == null,
        onChanged: (rate) {
          _line.pickVat(rate);
          widget.onChanged();
        },
      ),
      if (_refused(BillLineProblem.vat))
        Text(
          context.l10n.purchaseBillVatUndecided,
          key: ValueKey(_key('purchase-vat-undecided')),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
    ],
  );

  /// What the line was bought for; a bought service is day-to-day use that says so.
  Widget _purpose() {
    final l10n = context.l10n;
    const service = 'service';
    return AppDropdownField<String>(
      key: ValueKey(_key('purchase-purpose')),
      value: _line.isService && _line.purpose == PurchasePurpose.operating ? service : _line.purpose.wire,
      label: l10n.purchasesPurpose,
      items: [
        for (final p in PurchasePurpose.values) ...[
          (p.wire, purchasePurposeLabel(l10n, p)),
          if (p == PurchasePurpose.operating) (service, l10n.purchasesPurposeService),
        ],
      ],
      onChanged: (v) {
        _line
          ..isService = v == service
          ..purpose = v == service ? PurchasePurpose.operating : PurchasePurpose.fromWire(v ?? _line.purpose.wire)
          ..purposeTouched = true;
        widget.onChanged();
      },
    );
  }

  /// "VAT 20 % · 444.00 · deductible 444.00", following what is typed.
  Widget _sentence() => ListenableBuilder(
    listenable: _line.changes,
    builder: (context, _) {
      final format = appFormatOf(context);
      final amounts = _line.amounts(format, widget.currency);
      if (amounts == null) return const SizedBox.shrink();
      final money = format.moneyIn(widget.currency);
      final l10n = context.l10n;
      return Text(
        _line.percent == 0
            ? l10n.expenseVatNone
            : l10n.purchaseBillVatLine(
                format.ratePercent(_line.percent ?? 0),
                money.formatMinor(amounts.taxCents),
                money.formatMinor(amounts.deductibleCents),
              ),
        key: ValueKey(_key('purchase-vat-line')),
      );
    },
  );

  /// The words of the VAT amounts that are allowed at this rate.
  String? _taxRefusal() {
    if (!_refused(BillLineProblem.tax)) return null;
    final format = appFormatOf(context);
    final gross = _line.grossCents(format, widget.currency);
    if (gross == null) return context.l10n.expenseInvalidStatedVat;
    final worked = billLineAmounts(grossCents: gross, percent: _line.percent ?? 0, deductiblePct: 100).taxCents;
    final money = format.moneyIn(widget.currency);
    return context.l10n.purchaseBillTaxRange(money.formatMinor(worked > 0 ? worked - 1 : 0), money.formatMinor(worked + 1));
  }

  /// The fields few bills need: the printed VAT, the share, the description, the item and the place.
  List<Widget> _more() {
    final l10n = context.l10n;
    return [
      if (widget.withVat && _line.percent != 0) ...[
        AppAmountField(
          key: ValueKey(_key('purchase-tax')),
          fieldKey: _key(BillLineProblem.tax.name),
          controller: _line.tax,
          label: l10n.purchaseBillOptional(l10n.purchasesTaxField),
          helper: l10n.purchaseBillTaxHelper,
          error: _taxRefusal(),
          currency: widget.currency,
          allowNegative: false,
          showProblem: widget.showProblems,
        ),
        const FormGap(),
        AppTextField(
          key: ValueKey(_key('purchase-share')),
          fieldKey: _key(BillLineProblem.share.name),
          controller: _line.share,
          label: l10n.expenseVatDeductible,
          helper: l10n.expenseVatDeductibleHint,
          error: _refused(BillLineProblem.share) ? l10n.expenseInvalidDeductible : null,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
        ),
        const FormGap(),
      ],
      AppTextField(
        key: ValueKey(_key('purchase-description')),
        controller: _line.description,
        label: l10n.purchaseBillOptional(l10n.purchasesDescription),
        maxLength: TextLimits.purchaseLineDescription,
      ),
      const FormGap(),
      PurchaseItemFields(workspaceId: widget.workspaceId, entry: _line.item, index: widget.index),
      const FormGap(),
      PurchasePlaceField(
        fieldKey: _key('purchase-place'),
        workspaceId: widget.workspaceId,
        value: _line.place,
        // recorder-key-exempt: a data callback; the field is keyed.
        onChanged: (p) {
          _line.place = p;
          widget.onChanged();
        },
      ),
    ];
  }

  /// The amount and the rate, on a row of the table also the purpose, in the [width] of the line. Beside each other, but with
  /// large text or before a rate is chosen below each other: their words would be cut.
  Widget _amounts(double width, {required bool wide}) {
    final fields = [_gross(), if (widget.withVat) _vat(), if (wide) _purpose()];
    final beside = MediaQuery.textScalerOf(context).scale(1) < 1.5 && !(widget.withVat && _line.percent == null);
    final room = width - (wide ? AppSpacing.xl * 2 + AppSpacing.sm : AppSpacing.md * 2 + AppSpacing.sm);
    final share = (room - AppSpacing.sm * (fields.length - 1)) / fields.length;
    // one parent in every arrangement: a field keeps its focus when the rate arrives
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.md,
      children: [
        for (final field in fields) SizedBox(width: beside ? share : double.infinity, child: field),
        if (wide && widget.onRemove != null) _remove(),
      ],
    );
  }

  /// Opens and closes the rarely used fields.
  Widget _moreButton({required bool open}) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton.icon(
      key: ValueKey(_key('purchase-line-more')),
      onPressed: () => setState(() => _open = !_open),
      icon: Icon(open ? Icons.expand_less : Icons.expand_more),
      label: Text(context.l10n.purchaseBillMore),
    ),
  );

  /// The number of a card and the way to remove it.
  Widget _cardHead() => Row(
    children: [
      Expanded(child: Text(context.l10n.purchaseOrderLine('${widget.index + 1}'), style: Theme.of(context).textTheme.titleSmall)),
      _remove(),
    ],
  );

  /// Removes the line.
  Widget _remove() => IconButton(
    key: ValueKey('purchase-remove-line-${widget.index}'),
    tooltip: context.l10n.purchaseOrderRemoveLine,
    icon: const Icon(Icons.delete_outline),
    onPressed: widget.onRemove,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth >= _tableMinWidth;
      // a refused field is never hidden
      final open = _open || const [BillLineProblem.tax, BillLineProblem.share, BillLineProblem.quantity].any(_refused);
      final fields = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!wide && widget.onRemove != null) _cardHead(),
          _amounts(box.maxWidth, wide: wide),
          if (widget.withVat) _sentence(),
          if (!wide) ...[const FormGap(), _purpose()],
          _moreButton(open: open),
          if (open) ..._more(),
        ],
      );
      return wide ? fields : Card(margin: EdgeInsets.zero, child: Padding(padding: const EdgeInsets.all(AppSpacing.md), child: fields));
    },
  );
}
