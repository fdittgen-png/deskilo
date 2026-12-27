// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question on the sheet of a fee: does a confirmed statement of this supplier write the bill, or is the invoice awaited.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../providers/session_fee_providers.dart';

/// What the sheet holds of the choice: what the person chose, or null while they chose nothing.
class FeeOnConfirmEdit {
  /// [proposes] is false on the sheet of a fee that was paid already: ending it is no occasion to change the bills.
  FeeOnConfirmEdit({required this.proposes});

  final bool proposes;
  FeeOnConfirm? chosen;

  /// The choice shown as made over what was [read].
  FeeOnConfirm shown(FeeOnConfirmChoice read) => chosen ?? (proposes ? read.proposed : read.holds);

  /// What saving the fee keeps: what the person chose, or the waiting proposed to them for the VAT number. Null leaves the
  /// supplier as it is, and with that the setting of the business in force where nobody chose.
  FeeOnConfirm? toSave(FeeOnConfirmChoice? read) =>
      chosen ?? (proposes && (read?.proposesWaiting ?? false) ? read!.proposed : null);
}

/// The two ways for the bills of [supplierId], with the reason of the one proposed and whom the choice is for.
class FeeOnConfirmField extends ConsumerWidget {
  const FeeOnConfirmField({
    super.key,
    required this.workspaceId,
    required this.supplierId,
    required this.edit,
    required this.onChanged,
  });

  final String workspaceId;
  final String supplierId;
  final FeeOnConfirmEdit edit;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final provider = feeOnConfirmProvider((workspaceId: workspaceId, supplierId: supplierId));
    return AsyncReadBody<FeeOnConfirmChoice>.part(
      value: ref.watch(provider),
      retryKey: const ValueKey('fee-on-confirm-retry'),
      onRetry: () => ref.invalidate(provider),
      data: (read) => Column(
        key: const ValueKey('fee-on-confirm'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.sessionFeeOnConfirmTitle, style: Theme.of(context).textTheme.labelLarge),
          const FormGap.small(),
          AppChoiceChips<FeeOnConfirm>(
            key: const ValueKey('fee-on-confirm-choice'),
            choices: [
              for (final c in FeeOnConfirm.values)
                AppChoice(
                  value: c,
                  label: switch (c) {
                    FeeOnConfirm.writeBill => l10n.settingChoiceSessionsFeeOnConfirmGenerate,
                    FeeOnConfirm.awaitInvoice => l10n.settingChoiceSessionsFeeOnConfirmAwait,
                  },
                  key: ValueKey('fee-on-confirm-${c.wire}'),
                ),
            ],
            selected: edit.shown(read),
            onSelected: (c) {
              edit.chosen = c;
              onChanged();
            },
          ),
          const FormGap.small(),
          if (edit.proposes && edit.chosen == null && read.proposesWaiting)
            Text(l10n.sessionFeeOnConfirmVat, key: const ValueKey('fee-on-confirm-vat')),
          Text(l10n.sessionFeeOnConfirmScope, key: const ValueKey('fee-on-confirm-scope')),
        ],
      ),
    );
  }
}
