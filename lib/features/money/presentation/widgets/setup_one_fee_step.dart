// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup step "prices" of a business without places whose members all pay the same: the one field of the fees page,
// saved with that page's own write as the one band from 0 to 100 %. A typed fee that is not saved is kept as the step's
// draft.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/setup_draft_form.dart';
import '../../domain/fee_band.dart';
import '../../providers/money_providers.dart';
import 'billing_bands_table.dart';
import 'billing_one_fee.dart';

/// Asks for the monthly fee everybody pays.
class SetupOneFeeStep extends ConsumerStatefulWidget {
  const SetupOneFeeStep({
    super.key,
    required this.workspaceId,
    required this.currencyCode,
    required this.stored,
    required this.draft,
  });

  final String workspaceId;
  final String currencyCode;

  /// The fee as stored; null while none is, and then the field is empty.
  final FeeBand? stored;

  /// Keeps a typed fee that is not saved.
  final SetupDraftFrameBuilder draft;

  @override
  ConsumerState<SetupOneFeeStep> createState() => _SetupOneFeeStepState();
}

/// Holds what is typed until it is saved.
class _SetupOneFeeStepState extends ConsumerState<SetupOneFeeStep> {
  late final _fee = ValueNotifier<BillingBandDraft>(_band(widget.stored?.feeCents));
  final _busy = ValueNotifier<bool>(false);

  /// Counts the drafts put back: the field reads its text once, so a new one shows it.
  int _filled = 0;

  late final _kept = SetupDraftForm(
    edits: _fee,
    answers: () => {'fee': _fee.value.feeCents},
    fill: (answers) {
      _filled++;
      _fee.value = _band(switch (answers) {
        null => widget.stored?.feeCents,
        {'fee': final int cents} => cents,
        _ => null,
      });
    },
  );

  /// The one band with [feeCents]; its price beyond the share stays as stored.
  BillingBandDraft _band(int? feeCents) =>
      BillingBandDraft(toPct: 100, feeCents: feeCents, overageCents: widget.stored?.overageFeeCents ?? 0);

  @override
  void dispose() {
    _fee.dispose();
    _busy.dispose();
    super.dispose();
  }

  /// Saves the fee as the one band; without an amount the field says what is wrong and nothing is sent.
  Future<void> _save() async {
    final cents = _fee.value.feeCents;
    if (cents == null) {
      _fee.value = _band(null)..problems.add(BillingBandField.fee);
      return;
    }
    final l10n = context.l10n;
    final saves = SavedTables(ref, const ['fee_bands']);
    _busy.value = true;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'setup monthly fee failed',
      errorText: l10n.setupPricingSaveFailed,
      action: () => ref.read(commercialTermsProvider).replaceFeeBands(widget.workspaceId, [
        FeeBand(
          id: '',
          workspaceId: '',
          fromPct: 0,
          toPct: 100,
          feeCents: cents,
          overageFeeCents: _fee.value.overageCents ?? 0,
        ),
      ]),
    );
    unawaited(saves.refresh());
    if (!mounted) return;
    _busy.value = false;
    if (!ok) return;
    AppSnack.success(context, l10n.billingSaved);
    await _kept.applied();
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: AppSpacing.lgAll,
    children: [
      widget.draft(
        form: _kept,
        child: ListenableBuilder(
          listenable: Listenable.merge([_fee, _busy]),
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BillingOneFee(
                key: ValueKey('setup-one-fee-$_filled'),
                draft: _fee.value,
                currencyCode: widget.currencyCode,
                onChanged: (typed) => _fee.value = typed,
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                key: const ValueKey('setup-one-fee-save'),
                onPressed: _busy.value ? null : _save,
                child: Text(context.l10n.commonSave),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
