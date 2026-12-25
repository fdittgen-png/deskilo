// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sure matches of a statement, before they are confirmed together: each
// movement with the invoice it pays and a tick, and the total per currency
// (amounts of different currencies are never added). Nothing is written
// before Confirm. What could not be saved stays in the list with its reason,
// and only that is sent again.

import 'package:flutter/material.dart';

import '../../../../core/failure/problem_report.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_dialog.dart';
import '../../../../core/ui/kit/progress_mark.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bank/bank_match.dart';
import '../../domain/bank/bank_records.dart';

/// Sends the matches of a batch and answers what became of each.
typedef BankBatchSend = Future<List<BankBatchLine>> Function(List<BankWorkItem> batch);

/// Shows [batch] and sends what the person confirms of it through [send].
/// Answers what was sent, each movement with its last answer; empty when the
/// person cancelled.
Future<List<BankBatchLine>> showBankBatchDialog(
  BuildContext context,
  List<BankWorkItem> batch, {
  required BankBatchSend send,
}) async =>
    await showAppDialog<List<BankBatchLine>>(
      context: context,
      // A tap beside it would hide what is being saved.
      barrierDismissible: false,
      builder: (_) => _BankBatchDialog(batch: batch, send: send),
    ) ??
    const [];

/// What the button that confirms [batch] says: how many matches, and their total.
String bankSureConfirmLabel(BuildContext context, List<BankWorkItem> batch) => context.l10n.bankSureConfirm(
  batch.length,
  [
    for (final MapEntry(key: currency, value: cents) in bankBatchTotals(batch).entries)
      appFormatOf(context).moneyIn(currency).formatMinor(cents),
  ].join(' + '),
);

/// The list with its ticks and, once sent, with what became of each movement.
class _BankBatchDialog extends StatefulWidget {
  const _BankBatchDialog({required this.batch, required this.send});

  final List<BankWorkItem> batch;
  final BankBatchSend send;

  @override
  State<_BankBatchDialog> createState() => _BankBatchDialogState();
}

class _BankBatchDialogState extends State<_BankBatchDialog> {
  /// The movements the person took out of the batch.
  final Set<String> _left = {};

  /// What was sent, by movement, each with its last answer.
  final Map<String, BankBatchLine> _sent = {};
  bool _sending = false;

  /// What the button sends: all that is ticked and, after a first answer, what was not saved of it.
  List<BankWorkItem> get _toSend => [
    for (final item in widget.batch)
      if (!_left.contains(item.line.id) && (_sent.isEmpty || _sent[item.line.id]?.error != null)) item,
  ];

  /// Sends [_toSend]. The dialog closes when every match is booked; it stays
  /// for one that failed or that waits for an approval.
  Future<void> _confirm() async {
    setState(() => _sending = true);
    final answers = await widget.send(_toSend);
    if (!mounted) return;
    setState(() {
      _sending = false;
      for (final a in answers) {
        _sent[a.item.line.id] = a;
      }
    });
    if (_sent.values.every((l) => l.error == null && l.status != BankLineStatus.pending)) _close();
  }

  void _close() => Navigator.of(context).pop([..._sent.values]);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final toSend = _toSend;
    final answered = _sent.isNotEmpty;
    final heading = Text(
      answered
          ? l10n.bankBatchResultTitle(_sent.values.where((l) => l.error == null).length)
          : l10n.bankBatchTitle,
    );
    final rows = [
      if (answered)
        for (final line in _sent.values) _answer(l10n, line)
      else
        for (final item in widget.batch) _choice(l10n, format, item),
      const Divider(),
      for (final MapEntry(key: currency, value: cents) in bankBatchTotals(toSend).entries)
        ListTile(
          key: ValueKey('bank-batch-total-$currency'),
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.bankBatchTotal(currency, format.moneyIn(currency).formatMinor(cents))),
        ),
    ];
    final actions = _actions(l10n, toSend, answered: answered);
    final key = ValueKey(answered ? 'bank-batch-result' : 'bank-batch');
    return PopScope(
      canPop: !_sending && !answered,
      child: _fillsWindow(context)
          ? _filling(context, key: key, heading: heading, rows: rows, actions: actions)
          : AlertDialog(
              key: key,
              title: heading,
              content: SizedBox(
                width: double.maxFinite,
                child: ListView(shrinkWrap: true, children: rows),
              ),
              actions: actions,
            ),
    );
  }

  /// Whether the list takes the whole window. On a phone a dialog with large
  /// text leaves its list less room than one movement needs.
  bool _fillsWindow(BuildContext context) => MediaQuery.sizeOf(context).shortestSide < 600;

  /// The list over the whole window: the title moves with the [rows], the
  /// [actions] stay at the bottom.
  Widget _filling(
    BuildContext context, {
    required Key key,
    required Widget heading,
    required List<Widget> rows,
    required List<Widget> actions,
  }) => AppDialog.fullscreen(
    key: key,
    child: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              padding: AppSpacing.lgAll,
              children: [
                Semantics(
                  namesRoute: true,
                  container: true,
                  child: DefaultTextStyle.merge(style: Theme.of(context).textTheme.headlineSmall, child: heading),
                ),
                const SizedBox(height: AppSpacing.lg),
                ...rows,
              ],
            ),
          ),
          Padding(
            padding: AppSpacing.lgAll,
            child: OverflowBar(
              alignment: MainAxisAlignment.end,
              overflowAlignment: OverflowBarAlignment.end,
              spacing: AppSpacing.sm,
              overflowSpacing: AppSpacing.sm,
              children: actions,
            ),
          ),
        ],
      ),
    ),
  );

  /// The way out, and the press that sends [toSend] while something is left to send.
  List<Widget> _actions(AppLocalizations l10n, List<BankWorkItem> toSend, {required bool answered}) => [
    TextButton(
      key: ValueKey(answered ? 'bank-batch-result-ok' : 'bank-batch-cancel'),
      onPressed: _sending ? null : _close,
      child: Text(
        answered
            ? MaterialLocalizations.of(context).closeButtonLabel
            : MaterialLocalizations.of(context).cancelButtonLabel,
      ),
    ),
    if (!answered || toSend.isNotEmpty)
      FilledButton(
        key: ValueKey(answered ? 'bank-batch-retry' : 'bank-batch-confirm'),
        onPressed: _sending || toSend.isEmpty ? null : _confirm,
        child: _sending ? const ProgressMark() : Text(answered ? l10n.commonRetry : bankSureConfirmLabel(context, toSend)),
      ),
  ];

  /// One movement with its tick, before anything is sent.
  Widget _choice(AppLocalizations l10n, AppFormat format, BankWorkItem item) {
    final id = item.line.id;
    final invoice = item.sureMatch?.invoice;
    return CheckboxListTile(
      key: ValueKey('bank-batch-line-$id'),
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: !_left.contains(id),
      onChanged: _sending ? null : (on) => setState(() => on ?? false ? _left.remove(id) : _left.add(id)),
      title: Text(
        l10n.bankBatchLine(
          format.moneyIn(item.line.currency).formatMinor(item.line.amountCents),
          format.dates(DateShape.date).format(item.line.valueDate),
        ),
      ),
      subtitle: Text(l10n.bankBatchSettles(invoice?.number ?? '', invoice?.memberName ?? '')),
    );
  }

  /// What became of one movement: booked, waiting for an approval, or why not.
  Widget _answer(AppLocalizations l10n, BankBatchLine line) {
    final number = line.item.sureMatch?.invoice.number ?? '';
    final waits = line.status == BankLineStatus.pending;
    return ListTile(
      key: ValueKey('bank-batch-result-${line.item.line.id}'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        line.error != null
            ? Icons.error_outline
            : waits
            ? Icons.hourglass_empty
            : Icons.check_circle_outline,
      ),
      title: Text(switch (line.error) {
        final e? => l10n.bankBatchLineNotSaved(
          number,
          guardedFailureText(l10n, e, otherwise: causeUnknown(l10n, l10n.bankMatchFailed)),
        ),
        null => waits ? l10n.bankLinePending(number) : l10n.bankBatchLineConfirmed(number),
      }),
    );
  }
}
