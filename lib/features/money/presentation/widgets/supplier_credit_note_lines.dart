// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines of a supplier's credit note: what of each line of the bill is taken back, goods or part of their price, as a card
// on a phone and as a table on a wide form, with the total and what is owed afterwards.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/format/cents.dart';
import '../../../../core/format/decimal_input.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/purchase.dart';
import 'purchase_labels.dart';

/// Why what stands on a line cannot be taken back.
enum CreditLineProblem { unreadable, tooMuch }

/// What the credit of a line with a quantity is for: goods that go back, or their price while the goods stay.
enum CreditedFor { goods, price }

/// One line of the bill, with the quantity or amount a person takes back of it.
class CreditNoteLineEntry {
  /// Starts with what the bill charged beyond the accepted goods, or above the price of the order where every piece was
  /// accepted; empty where that is nothing.
  CreditNoteLineEntry(this.of)
    : text = TextEditingController(
        text: of.start.isZero
            ? ''
            : of.byAmount
            ? centsToMajor(of.centsOf(of.start))
            : of.start.text,
      ),
      price = TextEditingController(text: of.startNetCents > 0 ? centsToMajor(of.startNetCents) : ''),
      creditedFor = ValueNotifier(of.start.isZero && of.startNetCents > 0 ? CreditedFor.price : CreditedFor.goods);

  final CreditableLine of;

  /// The quantity that goes back, or the amount of a line without one.
  final TextEditingController text;

  /// The amount off the price, before VAT.
  final TextEditingController price;

  /// Which of the two holds, for a line with a quantity.
  final ValueNotifier<CreditedFor> creditedFor;

  /// Tells of every change to the entry.
  late final Listenable changes = Listenable.merge([text, price, creditedFor]);

  /// Whether the entry is an amount off the price of goods that stay.
  bool get ofPrice => !of.byAmount && creditedFor.value == CreditedFor.price;

  /// Whether earlier notes left nothing of the line.
  bool get exhausted => of.leftCents <= 0 || (!of.byAmount && of.left.isZero);

  /// The quantity typed; null when it cannot be read.
  ExactQuantity? get _quantity {
    if (text.text.trim().isEmpty) return ExactQuantity.zero;
    final read = parseDecimalInput(text.text, grouping: false);
    return read == null || read < 0 ? null : ExactQuantity.tryParse(read.toString()).value;
  }

  /// The cents typed for the price, or for a line without a quantity; null when they cannot be read.
  int? _cents(AppFormat format, String currency) {
    final typed = (ofPrice ? price : text).text;
    return typed.trim().isEmpty ? 0 : format.readAmount(typed, currency: currency, allowNegative: false).minor;
  }

  /// What is wrong with the entry; null for nothing, an empty one included.
  CreditLineProblem? problem(AppFormat format, String currency) {
    if (exhausted) return null;
    if (of.byAmount || ofPrice) {
      final cents = _cents(format, currency);
      if (cents == null || cents < 0) return CreditLineProblem.unreadable;
      return cents > (ofPrice ? of.leftNetCents : of.leftCents) ? CreditLineProblem.tooMuch : null;
    }
    final quantity = _quantity;
    if (quantity == null) return CreditLineProblem.unreadable;
    return quantity > of.left ? CreditLineProblem.tooMuch : null;
  }

  /// The line as the note states it; null when nothing is taken back of it, or the entry is refused.
  PurchaseLineDraft? draft(AppFormat format, String currency) {
    if (exhausted || problem(format, currency) != null) return null;
    final line = ofPrice
        ? of.draftOfPrice(_cents(format, currency)!)
        : of.byAmount
        ? of.draftOfAmount(_cents(format, currency)!)
        : of.draftOf(_quantity!);
    return line.grossCents > 0 ? line : null;
  }

  /// Lets go of the fields.
  void dispose() {
    text.dispose();
    price.dispose();
    creditedFor.dispose();
  }
}

/// What is owed once a note of [noteCents] is applied to a bill that still owes [owedCents]: by the bill, or by the supplier
/// when the note goes beyond it.
@visibleForTesting
String creditNoteOutcomeText(AppLocalizations l10n, MoneyFormat money, {required int owedCents, required int noteCents}) {
  final after = afterCreditNote(billLeftCents: owedCents, noteCents: noteCents);
  return after.supplierOwesCents > 0
      ? l10n.supplierCreditNoteSupplierOwes(money.formatMinor(after.supplierOwesCents))
      : l10n.supplierCreditNoteBillOwes(money.formatMinor(after.billOwesCents));
}

/// The lines with their fields, their total, and what is owed afterwards.
class SupplierCreditNoteLines extends StatelessWidget {
  const SupplierCreditNoteLines({
    required this.lines,
    required this.currency,
    required this.owedCents,
    this.nothing = false,
    super.key,
  });

  final List<CreditNoteLineEntry> lines;
  final String currency;

  /// What the bill still owes before the note.
  final int owedCents;

  /// Whether a save was refused because no line takes anything back.
  final bool nothing;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([for (final l in lines) l.changes]),
    builder: (context, _) {
      final l10n = context.l10n;
      final format = appFormatOf(context);
      final money = format.moneyIn(currency);
      final theme = Theme.of(context);
      final total = lines.fold(0, (sum, l) => sum + (l.draft(format, currency)?.grossCents ?? 0));
      // a phone shows a card per line, every wider window a table
      final wide = WindowClass.of(context) != WindowClass.compact;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          for (final (i, line) in lines.indexed)
            if (wide) _row(context, format, line, i) else _card(context, format, line, i),
          if (nothing && total == 0)
            Text(
              l10n.supplierCreditNoteNothing,
              key: const ValueKey('credit-note-nothing'),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          Text(
            l10n.labelWithValue(l10n.purchasesTotal, money.formatMinor(total)),
            key: const ValueKey('credit-note-total'),
            style: theme.textTheme.titleSmall,
          ),
          Text(
            creditNoteOutcomeText(l10n, money, owedCents: owedCents, noteCents: total),
            key: const ValueKey('credit-note-outcome'),
          ),
        ],
      );
    },
  );

  /// What the line is and what the bill charges for it.
  Widget _what(BuildContext context, AppFormat format, CreditNoteLineEntry entry) {
    final l10n = context.l10n;
    final line = entry.of.line;
    final amount = format.moneyIn(currency).formatMinor(line.grossCents);
    final quantity = ExactQuantity.tryParse(line.quantity.toString()).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (line.description.isNotEmpty) Text(line.description, style: Theme.of(context).textTheme.titleSmall),
        Text(
          l10n.supplierCreditNoteBilled(
            entry.of.byAmount || quantity == null
                ? amount
                : [purchaseQuantityInUnit(l10n, format, quantity, line.unit), amount].join(' · '),
          ),
        ),
      ],
    );
  }

  /// What the credit of the line [entry] is for, over its field; that nothing of the line is left where that is so.
  Widget _entry(BuildContext context, AppFormat format, CreditNoteLineEntry entry, int i) {
    final l10n = context.l10n;
    if (entry.exhausted) return Text(l10n.supplierCreditNoteNothingLeft, key: ValueKey('credit-note-done-$i'));
    if (entry.of.byAmount) return _field(context, format, entry, i);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        Text(l10n.supplierCreditNoteFor, style: Theme.of(context).textTheme.labelMedium),
        AppChoiceChips<CreditedFor>(
          key: ValueKey('credit-note-for-$i'),
          choices: [
            AppChoice(
              value: CreditedFor.goods,
              label: l10n.supplierCreditNoteForGoods,
              key: ValueKey('credit-note-for-goods-$i'),
            ),
            AppChoice(
              value: CreditedFor.price,
              label: l10n.supplierCreditNoteForPrice,
              key: ValueKey('credit-note-for-price-$i'),
            ),
          ],
          selected: entry.creditedFor.value,
          onSelected: (chosen) => entry.creditedFor.value = chosen,
        ),
        _field(context, format, entry, i),
      ],
    );
  }

  /// The field of the line [entry]: a quantity, or an amount.
  Widget _field(BuildContext context, AppFormat format, CreditNoteLineEntry entry, int i) {
    final l10n = context.l10n;
    final money = format.moneyIn(currency);
    final error = switch (entry.problem(format, currency)) {
      null => null,
      CreditLineProblem.unreadable => l10n.supplierCreditNoteUnreadable,
      CreditLineProblem.tooMuch => l10n.supplierCreditNoteAtMost(
        entry.ofPrice
            ? money.formatMinor(entry.of.leftNetCents)
            : entry.of.byAmount
            ? money.formatMinor(entry.of.leftCents)
            : purchaseQuantityInUnit(l10n, format, entry.of.left, entry.of.line.unit),
      ),
    };
    if (entry.ofPrice) {
      return AppAmountField(
        key: ValueKey('credit-note-price-$i'),
        controller: entry.price,
        // a VAT nobody stated cannot be left out of the amount
        label: entry.of.line.taxCents == null ? l10n.supplierCreditNoteAmount : l10n.supplierCreditNotePriceAmount,
        currency: currency,
        allowNegative: false,
        helper: l10n.supplierCreditNotePriceHint,
        textInputAction: TextInputAction.next,
        error: error,
      );
    }
    final key = ValueKey('credit-note-take-$i');
    if (entry.of.byAmount) {
      return AppAmountField(
        key: key,
        controller: entry.text,
        label: l10n.supplierCreditNoteAmount,
        currency: currency,
        allowNegative: false,
        textInputAction: TextInputAction.next,
        error: error,
      );
    }
    return AppTextField(
      key: key,
      controller: entry.text,
      label: l10n.supplierCreditNoteQuantity,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
      textInputAction: TextInputAction.next,
      error: error,
    );
  }

  /// What the entry of the line comes to.
  Widget _comesTo(AppFormat format, CreditNoteLineEntry entry, int i) => Text(
    format.moneyIn(currency).formatMinor(entry.draft(format, currency)?.grossCents ?? 0),
    key: ValueKey('credit-note-cents-$i'),
    textAlign: TextAlign.end,
  );

  /// The line as a row of the table.
  Widget _row(BuildContext context, AppFormat format, CreditNoteLineEntry entry, int i) => Row(
    key: ValueKey('credit-note-row-$i'),
    spacing: AppSpacing.md,
    children: [
      Expanded(flex: 3, child: _what(context, format, entry)),
      Expanded(flex: 2, child: _entry(context, format, entry, i)),
      Expanded(child: _comesTo(format, entry, i)),
    ],
  );

  /// The line as a card of its own.
  Widget _card(BuildContext context, AppFormat format, CreditNoteLineEntry entry, int i) => Card(
    key: ValueKey('credit-note-card-$i'),
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [_what(context, format, entry), _entry(context, format, entry, i), _comesTo(format, entry, i)],
      ),
    ),
  );
}
