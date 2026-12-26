// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fields of a purchase order: the supplier first, under it the day, the mail address and the note, then the lines. A pane wide
// enough shows the three side by side and the lines as a table; a narrow one stacks them.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/long_task_page.dart';
import '../../../../core/ui/dropdown_new_item.dart';
import '../../../../core/ui/form_kit.dart';
import 'new_supplier.dart';
import 'purchase_order_form.dart';
import 'purchase_order_lines_editor.dart';
import 'purchase_order_project.dart';

/// The fields of [form].
class PurchaseOrderFields extends ConsumerWidget {
  const PurchaseOrderFields({
    required this.form,
    required this.suppliers,
    required this.onNewSupplier,
    required this.refresh,
    super.key,
  });

  // content-fit: the six columns of a line hold their words from here; the window of 768 leaves the pane 720
  static const double _tableMinWidth = 640;

  final PurchaseOrderForm form;

  /// The suppliers to choose from, as the pages show them.
  final List<Supplier> suppliers;

  /// Reads the suppliers again after one was made.
  final Future<void> Function() onNewSupplier;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth >= _tableMinWidth;
      final details = [_day(context), _email(context), _note(context)];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _supplier(context, ref),
          const FormGap(),
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.md,
              children: [for (final d in details) Expanded(child: d)],
            )
          else
            for (final (i, d) in details.indexed) ...[if (i > 0) const FormGap(), d],
          PurchaseOrderProjectField(project: form.project, workspaceId: form.workspaceId, refresh: refresh),
          const FormGap(),
          PurchaseOrderLinesEditor(form: form, asTable: wide, refresh: refresh),
        ],
      );
    },
  );

  Widget _supplier(BuildContext context, WidgetRef ref) => LongTaskStart(
    active: form.order == null,
    child: WithNewSupplier(
      workspaceId: form.workspaceId,
      onMade: (id) async {
        await onNewSupplier();
        if (context.mounted) await form.chooseSupplier(context, ref, id, refresh);
      },
      builder: (add) => DropdownWithNew(
        dropdownKey: const ValueKey('purchase-order-supplier'),
        newKey: const ValueKey('purchase-order-supplier-new'),
        fieldKey: 'supplier',
        label: context.l10n.purchaseOrderSupplier,
        value: form.supplierId,
        items: [for (final s in suppliers) (s.id, '${s.number} · ${s.name}')],
        newLabel: context.l10n.projectsNewSupplier,
        onNew: add,
        onChanged: (id) => form.chooseSupplier(context, ref, id, refresh),
      ),
    ),
  );

  Widget _day(BuildContext context) => AppDateField(
    key: const ValueKey('purchase-order-expected'),
    fieldKey: 'expected',
    label: context.l10n.purchaseOrderExpected,
    value: form.expectedOn,
    first: DateTime(2000),
    last: DateTime(2100),
    pickerHelpText: context.l10n.purchaseOrderPickDate,
    onChanged: (read) {
      form
        ..expectedOn = read.date
        ..expectedProblem = read.problem;
    },
  );

  Widget _email(BuildContext context) => AppTextField(
    key: const ValueKey('purchase-order-email'),
    controller: form.emailField,
    fieldKey: 'email',
    label: context.l10n.purchaseOrderEmail,
    readOnly: form.starts.standIn != null, // half an invented address would be saved as it stands
    helper: switch (form.recipientFrom) {
      final name? => context.l10n.purchaseOrderRecipientFromContact(name),
      null => null,
    },
    keyboardType: TextInputType.emailAddress,
    autofillHints: const [AutofillHints.email],
    maxLength: TextLimits.orderRecipientEmail,
  );

  Widget _note(BuildContext context) => AppTextField(
    key: const ValueKey('purchase-order-note'),
    controller: form.noteField,
    label: context.l10n.purchaseOrderNote,
    maxLength: TextLimits.orderNote,
  );
}
