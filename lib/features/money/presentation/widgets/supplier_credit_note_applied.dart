// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On the page of an applied credit note: what a corrected price did to the value of the goods, and the way to take the note
// back.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/purchase.dart';
import '../../providers/purchase_approval_provider.dart';
import '../../providers/purchase_providers.dart';

/// What the applied credit note [detail] did to its goods, and the button that takes it back; nothing on any other document,
/// nor on the withdrawal of a bill, which stands with the invoice that replaced it.
class SupplierCreditNoteApplied extends ConsumerWidget {
  const SupplierCreditNoteApplied({required this.workspaceId, required this.detail, required this.canDecide, super.key});

  final String workspaceId;
  final PurchaseDetail detail;

  /// False where the page only shows the document.
  final bool canDecide;

  /// What became of the value of the goods, one sentence for those there and one for those gone.
  List<Widget> _goods(BuildContext context, CreditedGoods goods) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(null);
    final said = [
      if (goods.onHandMinor > 0) l10n.supplierCreditNoteStockLess(money.formatMinor(goods.onHandMinor)),
      if (goods.goneMinor > 0) l10n.supplierCreditNoteSoldLess(money.formatMinor(goods.goneMinor)),
    ];
    if (said.isEmpty) said.add(goods.aboveOrderCents > 0 ? l10n.supplierCreditNoteStockAtOrder : l10n.supplierCreditNoteStockSame);
    return [for (final (i, text) in said.indexed) Text(text, key: ValueKey('credit-note-goods-$i'))];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = detail.summary;
    if (s.kind != PurchaseKind.creditNote || s.state != PurchaseState.approved || s.withdrawal != null) return const SizedBox.shrink();
    final mayDecide = canDecide && ref.watch(purchaseApprovalAccessProvider(workspaceId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (detail.creditedGoods case final goods?) ..._goods(context, goods),
        if (mayDecide)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: OutlinedButton.icon(
              key: const ValueKey('credit-note-take-back'),
              onPressed: () => _takeBack(context, workspaceId, detail),
              icon: const Icon(Icons.undo),
              label: Text(context.l10n.supplierCreditNoteTakeBack),
            ),
          ),
      ],
    );
  }
}

/// Asks why the note [detail] is taken back and takes it back.
Future<void> _takeBack(BuildContext context, String workspaceId, PurchaseDetail detail) async {
  final done = await showAppDialog<bool>(
    context: context,
    builder: (_) => TakeBackCreditNoteDialog(workspaceId: workspaceId, detail: detail),
  );
  if (done == true && context.mounted) AppSnack.success(context, context.l10n.supplierCreditNoteTakenBack);
}

/// Asks for the reason why an applied credit note is taken back, and takes it back; closes with true once that is done.
@visibleForTesting
class TakeBackCreditNoteDialog extends ConsumerStatefulWidget {
  const TakeBackCreditNoteDialog({required this.workspaceId, required this.detail, super.key});

  final String workspaceId;
  final PurchaseDetail detail;

  @override
  ConsumerState<TakeBackCreditNoteDialog> createState() => _TakeBackCreditNoteDialogState();
}

class _TakeBackCreditNoteDialogState extends ConsumerState<TakeBackCreditNoteDialog> {
  final _reason = TextEditingController();
  bool _busy = false;

  // the reason of the last attempt and the id it was sent under
  String? _attempted;
  String _requestId = newRequestId();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  /// Takes the note back. A lost answer keeps the dialog open, and the same reason is sent again as the same request.
  Future<void> _save() async {
    final reason = _reason.text.trim();
    if (_attempted != null && _attempted != reason) _requestId = newRequestId();
    _attempted = reason;
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    final saves = SavedTables(ref, const ['purchase_documents']);
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'a credit note was not taken back',
      requestId: _requestId,
      errorText: context.l10n.supplierCreditNoteTakeBackRefused,
      action: () async => ref
          .read(purchaseCommandProvider)
          .takeBackCredit(widget.workspaceId, widget.detail, reason: reason, requestId: _requestId),
    );
    if (ok) await saves.readAgain();
    if (!mounted) return;
    ok ? navigator.pop(true) : setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.supplierCreditNoteTakeBack),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.supplierCreditNoteTakeBackNote),
          const FormGap(),
          AppTextField(
            key: const ValueKey('credit-note-take-back-reason'),
            controller: _reason,
            autofocus: true,
            label: l10n.supplierCreditNoteTakeBackReason,
            maxLength: TextLimits.purchaseRejectReason,
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('credit-note-take-back-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel),
        ),
        ValueListenableBuilder(
          valueListenable: _reason,
          builder: (context, typed, _) => FilledButton(
            key: const ValueKey('credit-note-take-back-save'),
            onPressed: _busy || typed.text.trim().isEmpty ? null : _save,
            child: Text(l10n.supplierCreditNoteTakeBack),
          ),
        ),
      ],
    );
  }
}
