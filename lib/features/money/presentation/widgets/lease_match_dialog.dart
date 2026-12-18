// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/lease_commitment.dart';
import '../../domain/lease_match.dart';
import '../../domain/purchase.dart';
import '../../providers/premises_lease_providers.dart';
import '../../providers/purchase_providers.dart';

/// Matches a bill of the lessor to [occurrence]: the bill, its line and the
/// amount it covers. True once the server has it; a refusal keeps the dialog
/// and every entry, and a retry of the same entries sends the same request id.
/// #5235 -- only the bills of [lessorSupplierId] (when the contract names it) are offered; a read that is loading or
/// failed says so with Try again in place; a bill of several lines needs its line chosen; one save is in flight at
/// a time, with the entries fixed when it is pressed.
Future<bool?> showLeaseMatchDialog(
  BuildContext context,
  String workspaceId,
  CommitmentOccurrence occurrence,
  String currencyCode, {
  String? lessorSupplierId,
}) => showAppDialog<bool>(
  context: context,
  builder: (_) => _MatchDialog(
    workspaceId: workspaceId,
    occurrence: occurrence,
    currencyCode: currencyCode,
    lessorSupplierId: lessorSupplierId,
  ),
);

class _MatchDialog extends ConsumerStatefulWidget {
  const _MatchDialog({
    required this.workspaceId,
    required this.occurrence,
    required this.currencyCode,
    this.lessorSupplierId,
  });

  final String workspaceId;
  final CommitmentOccurrence occurrence;
  final String currencyCode;
  final String? lessorSupplierId;

  @override
  ConsumerState<_MatchDialog> createState() => _MatchDialogState();
}

class _MatchDialogState extends ConsumerState<_MatchDialog> {
  final _amount = TextEditingController();
  String? _purchaseId;
  int? _lineNo;
  var _invalid = false;
  var _saving = false;
  var _requestId = newRequestId();
  String? _attempted;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  ({String workspaceId, String purchaseId}) _detailKey(String id) =>
      (workspaceId: widget.workspaceId, purchaseId: id);

  void _offer(int cents) => _amount.text = amountInputText(
    cents,
    currency: widget.currencyCode,
    locale: appFormatOf(context).locale,
  );

  void _pick(String? id) => setState(() {
    _purchaseId = id;
    _lineNo = null; // the new bill's own line is chosen, never carried over from another bill
    _invalid = false;
    _offer(widget.occurrence.remainingCents);
  });

  void _pickLine(PurchaseLine line) => setState(() {
    _lineNo = line.lineNo;
    _offer(
      leaseMatchSuggestion(
        occurrenceRemainingCents: widget.occurrence.remainingCents,
        lineGrossCents: line.grossCents,
      ),
    );
  });

  Future<void> _save(PurchaseDetail detail, int lineNo) async {
    if (_saving) return; // a second press or Enter while the first is in flight sends nothing
    final cents = appFormatOf(context)
        .readAmount(
          _amount.text,
          currency: widget.currencyCode,
          allowNegative: false,
        )
        .minor;
    if (cents == null || cents <= 0 || cents > widget.occurrence.remainingCents) {
      setState(() => _invalid = true);
      return;
    }
    // the entries are fixed here: the request sent is the one these entries make, whatever changes while it runs
    final entries = '${detail.summary.id}|${detail.revision}|$lineNo|$cents';
    if (_attempted != null && _attempted != entries) _requestId = newRequestId();
    _attempted = entries;
    final command = CommitmentMatchCommand(
      purchaseId: detail.summary.id,
      revision: detail.revision,
      allocations: [
        CommitmentAllocation(
          occurrenceId: widget.occurrence.id,
          lineNo: lineNo,
          cents: cents,
        ),
      ],
      requestId: _requestId,
    );
    setState(() => _saving = true);
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'commitment match failed',
      errorText: context.l10n.leaseMatchRefused,
      action: () async {
        await ref
            .read(commitmentCommandProvider)
            .match(widget.workspaceId, command);
      },
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      // a refusal may come from a bill changed since it was read: read it again before the next try
      ref.invalidate(purchaseDetailProvider(_detailKey(detail.summary.id)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final material = MaterialLocalizations.of(context);
    final money = appFormatOf(context).moneyIn(widget.currencyCode);
    final billsRead = ref.watch(purchasesProvider(widget.workspaceId));
    final bills = switch (billsRead.value) {
      final all? => eligibleLeaseBills(all, currency: widget.currencyCode, lessorSupplierId: widget.lessorSupplierId),
      null => null,
    };
    final chosen = _purchaseId;
    final stale = chosen != null && bills != null && !bills.any((b) => b.id == chosen);
    final detailRead = chosen == null || stale ? null : ref.watch(purchaseDetailProvider(_detailKey(chosen)));
    final detail = detailRead?.value;
    final lineNo = detail == null ? null : leaseMatchLine(detail.lines, _lineNo);
    final ready = detail != null && lineNo != null && !stale && !_saving;
    return AlertDialog(
      title: Text(l10n.leaseMatchTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.leaseMatchHint(money.formatMinor(widget.occurrence.remainingCents)),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            // #5235 -- a read in flight or failed says so, with Try again in place; never "no bills"
            AsyncReadBody<List<PurchaseSummary>>.part(
              value: billsRead,
              onRetry: () => ref.invalidate(purchasesProvider(widget.workspaceId)),
              retryKey: const ValueKey('match-bills-retry'),
              data: (_) => _billPicker(context, bills ?? const [], stale: stale),
            ),
            if (detailRead != null)
              AsyncReadBody<PurchaseDetail>.part(
                value: detailRead,
                onRetry: () => ref.invalidate(purchaseDetailProvider(_detailKey(chosen!))),
                retryKey: const ValueKey('match-detail-retry'),
                data: (d) => _lineAndAmount(context, d, lineNo),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('match-cancel'),
          // closing while the save runs would leave its answer with nobody to read it
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: Text(material.cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('match-save'),
          onPressed: ready ? () => _save(detail, lineNo) : null,
          child: Text(l10n.leaseMatchSave),
        ),
      ],
    );
  }

  /// The lessor's bills to choose from, each told by its reference, date and total; a choice no longer offered
  /// says so.
  Widget _billPicker(BuildContext context, List<PurchaseSummary> bills, {required bool stale}) {
    final l10n = context.l10n;
    if (bills.isEmpty) return Text(l10n.leaseMatchNoBills, key: const ValueKey('match-no-bills'));
    final money = appFormatOf(context).moneyIn(widget.currencyCode);
    final day = appFormatOf(context).dates(DateShape.date);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          key: const ValueKey('match-bill'),
          initialValue: stale ? null : _purchaseId,
          isExpanded: true,
          decoration: InputDecoration(labelText: l10n.leaseMatchBill),
          items: [
            for (final b in bills)
              DropdownMenuItem(
                value: b.id,
                child: Text(
                  [
                    b.reference,
                    if (b.originalDate ?? b.receivedOn case final on?) day.format(on),
                    money.formatMinor(b.grossCents),
                  ].join(' · '),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: _saving ? null : _pick,
        ),
        if (stale)
          Text(
            l10n.leaseMatchBillGone,
            key: const ValueKey('match-bill-stale'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    );
  }

  /// The chosen bill's supplier, its line (chosen when it has several, named when it has one) and the amount.
  Widget _lineAndAmount(BuildContext context, PurchaseDetail detail, int? lineNo) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(widget.currencyCode);
    String lineText(PurchaseLine line) =>
        '${line.lineNo} · ${line.description} · ${money.formatMinor(line.grossCents)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (detail.supplierName case final supplier?)
          Text(
            l10n.leaseMatchFrom(supplier),
            key: const ValueKey('match-bill-supplier'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        if (detail.lines.length > 1)
          DropdownButtonFormField<int>(
            key: const ValueKey('match-line'),
            initialValue: lineNo,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: l10n.leaseMatchLine,
              helperText: lineNo == null ? l10n.leaseMatchLineChoose : null,
            ),
            items: [
              for (final line in detail.lines)
                DropdownMenuItem(
                  value: line.lineNo,
                  child: Text(lineText(line), overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: _saving
                ? null
                : (v) {
                    final line = detail.lines.where((l) => l.lineNo == v).firstOrNull;
                    if (line != null) _pickLine(line);
                  },
          )
        else if (detail.lines.isNotEmpty)
          Text(lineText(detail.lines.single), key: const ValueKey('match-line-single')),
        AppAmountField(
          key: const ValueKey('match-amount'),
          controller: _amount,
          label: l10n.leaseMatchAmount,
          currency: widget.currencyCode,
          allowNegative: false,
          isRequired: true,
          showProblem: _invalid,
        ),
        if (_invalid)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              l10n.leaseMatchInvalid(money.formatMinor(widget.occurrence.remainingCents)),
              key: const ValueKey('match-invalid'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    );
  }
}
