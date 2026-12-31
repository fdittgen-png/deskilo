// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form in which a business asks its linked supplier to change an order that was sent. The order stays as it is until
// the supplier confirms.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;

import '../../../../core/failure/app_failure.dart';
import '../../../../core/help/help_anchors_money.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/counterpart.dart';
import '../../domain/purchase_match.dart' show orderQuantityOf;
import '../../domain/purchase_order.dart';
import '../../providers/counterpart_providers.dart';
import '../widgets/line_unit_picker.dart';
import '../widgets/purchase_labels.dart';
import 'counterpart_answer.dart';
import 'counterpart_wish_form.dart';

/// Whether a change of [purchase] can be asked of the business that shares it as [order]: it was sent and is not
/// complete, the link stands, and the other document was not cancelled.
bool takesCounterpartWish(Counterpart order, PurchaseOrder purchase) =>
    order.side == CounterpartSide.buyer &&
    order.state == CounterpartState.linked &&
    (purchase.state == PurchaseOrderState.sent || purchase.state == PurchaseOrderState.partlyReceived) &&
    // the ids of the lines are read with the shared order, what arrived with the order itself
    order.sync?.mine.terms?.lines.length == purchase.lines.length &&
    switch (order.sync?.theirs?.state) {
      null || CounterpartDocumentState.cancelled || CounterpartDocumentState.unknown => false,
      _ => true,
    };

/// Asks what is to change of [purchase], shared as [order], and sends it to the business called [name]. What the server
/// answered, or null when the person sent nothing.
Future<CommandOutcome<void>?> showCounterpartWish(
  BuildContext context, {
  required String workspaceId,
  required Counterpart order,
  required PurchaseOrder purchase,
  required String name,
}) async {
  final l10n = context.l10n;
  final form = CounterpartWishForm(purchase, order.sync!, appFormatOf(context));
  CommandOutcome<void>? answer;
  await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.counterpartWish,
      submitLabel: l10n.linkedInvoiceSendTo(name),
      submitKey: const ValueKey('counterpart-wish-send'),
      onDispose: form.dispose,
      validate: () => form.errors(l10n),
      refusedFields: () => form.refused,
      onSubmit: () async {
        if (form.problem(l10n) case final problem?) return problem;
        final outcome = await ref
            .read(counterpartCommandProvider)
            .wish(workspaceId, order.id, revision: purchase.revision, lines: form.wishes, wantedOn: form.wantedOn);
        answer = outcome;
        final said = counterpartSaid(l10n, outcome);
        if (outcome case CommandRefused(:final refusal)) form.refuse(refusal.details?.toString(), said ?? '');
        return said;
      },
      builder: (context, refresh) => [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(l10n.counterpartWishHint(name))),
            HelpDot(l10n.counterpartWish, anchor: MoneyHelpAnchor.moneyOrdersWish),
          ],
        ),
        if (form.replaces) ...[const FormGap.small(), Text(l10n.counterpartWishReplaces)],
        const FormGap(),
        AppDateField(
          key: const ValueKey('counterpart-wish-day'),
          fieldKey: CounterpartWishForm.dayField,
          label: l10n.counterpartWishDay,
          value: form.wantedOn,
          first: DateTime(2000),
          last: DateTime(2100),
          pickerHelpText: l10n.purchaseOrderPickDate,
          onChanged: (read) => form
            ..wantedOn = read.date
            ..dayProblem = read.problem,
        ),
        for (final line in form.lines) ...[
          const FormGap(),
          _WishLine(key: ValueKey('counterpart-wish-line-${line.key}'), workspaceId: workspaceId, form: form, line: line, refresh: refresh),
        ],
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const ValueKey('counterpart-wish-add'),
            onPressed: form.takesMore
                ? () {
                    form.add();
                    refresh();
                  }
                : null,
            icon: const Icon(Icons.add),
            label: Text(l10n.purchaseOrderAddLine),
          ),
        ),
      ],
    ),
  );
  return answer;
}

/// One line of the form: what it is, how many, and the way to take it out or to keep it after all.
class _WishLine extends StatelessWidget {
  const _WishLine({required this.workspaceId, required this.form, required this.line, required this.refresh, super.key});

  final String workspaceId;
  final CounterpartWishForm form;
  final CounterpartWishLine line;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.sm,
    children: [
      if (line.own case final own?) ..._ordered(context, own) else _words(context),
      if (line.removed) ..._takenOut(context) else _quantity(context),
    ],
  );

  /// What the order says of the line [own], and what of it arrived.
  List<Widget> _ordered(BuildContext context, CounterpartLine own) {
    final (l10n, format) = (context.l10n, form.format);
    final ordered = purchaseQuantityInUnit(l10n, format, orderQuantityOf(own.quantity), own.unit);
    return [
      Text(own.description, style: Theme.of(context).textTheme.titleSmall),
      Text(
        line.stays
            ? l10n.counterpartWishOrderedArrived(ordered, purchaseQuantityInUnit(l10n, format, line.arrived, own.unit))
            : l10n.counterpartWishOrdered(ordered),
      ),
    ];
  }

  /// The words of a new line.
  Widget _words(BuildContext context) => AppTextField(
    key: ValueKey('counterpart-wish-desc-${line.key}'),
    controller: form.fields[CounterpartWishForm.wordsField(line)],
    fieldKey: CounterpartWishForm.wordsField(line),
    label: context.l10n.purchaseOrderDescription,
    maxLength: TextLimits.orderLineDescription,
  );

  /// How many are asked for, in which unit where the line is new, and the button that takes the line out.
  Widget _quantity(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: AppSpacing.sm,
    children: [
      Expanded(
        child: AppTextField(
          key: ValueKey('counterpart-wish-qty-${line.key}'),
          controller: form.fields[CounterpartWishForm.quantityField(line)],
          fieldKey: CounterpartWishForm.quantityField(line),
          label: context.l10n.purchasesQuantity,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
        ),
      ),
      if (line.own == null)
        Expanded(
          child: LineUnitPicker(
            use: LineUnitUse.buy,
            key: ValueKey('counterpart-wish-unit-${line.key}'),
            workspaceId: workspaceId,
            value: line.unit,
            label: context.l10n.scheduleUnitLabel,
            onChanged: (code) {
              line.unit = code;
              refresh();
            },
          ),
        ),
      if (!line.stays)
        IconButton(
          key: ValueKey('counterpart-wish-remove-${line.key}'),
          tooltip: context.l10n.purchaseOrderRemoveLine,
          icon: const Icon(Icons.delete_outline),
          onPressed: () {
            form.remove(line);
            refresh();
          },
        ),
    ],
  );

  /// Says that the line is taken out and why that was refused, with the way to keep it.
  List<Widget> _takenOut(BuildContext context) => [
    Row(
      children: [
        Expanded(child: Text(context.l10n.counterpartWishTakenOut)),
        TextButton(
          key: ValueKey('counterpart-wish-keep-${line.key}'),
          onPressed: () {
            line.removed = false;
            refresh();
          },
          child: Text(context.l10n.counterpartWishKeep),
        ),
      ],
    ),
    if (form.refused[CounterpartWishForm.quantityField(line)] case final refused?)
      Semantics(
        liveRegion: true,
        child: Text(refused, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ),
  ];
}
