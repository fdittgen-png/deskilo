// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2380 — which invoice money in settles: the suggestions first, with why;
// then every other open invoice in its currency; how an overpayment resolves
// and the note a difference needs. It is a form, so it opens as a task.
// BK1 (#5213) — before any invoice, the payments customers declared of the
// movement's amount: one alone is chosen for the person, two or more are
// shown and none is chosen; a person always confirms.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/radio_row.dart';
import '../../domain/bank/bank_match.dart';
import '../../domain/bank/bank_records.dart';
import '../bank_labels.dart';

/// #5136 -- what money in becomes when it settles no invoice: a customer's
/// payment with no invoice yet (L3), a provider's payout arrived (L6), or set
/// aside (L8).
enum BankOtherEnd { payment, payout, setAside }

/// The invoice chosen for a movement, how an overpayment resolves, and
/// the note a difference needs; or #5136 [other], with no invoice; or BK1
/// (#5213) the payment a customer declared that it is ([declared]).
typedef BankMatchChoice = ({
  OpenInvoice? invoice,
  MatchResolution overResolution,
  String note,
  BankOtherEnd? other,
  DeclaredPayment? declared,
});

/// BK1 (#5213) -- the choice of the declared payment [id] in the task, also
/// as the proposal chosen beside the movement at the desk.
String bankDeclaredChoice(String id) => 'declared:$id';

/// Asks which invoice [line] settles, as a task (a sheet on a phone, a side panel at the desk): [suggestions] first,
/// then [others]; [proposed] is the invoice chosen beside the movement at the desk. Null when left.
Future<BankMatchChoice?> showBankMatchTask(
  BuildContext context, {
  required StoredBankLine line,
  required List<BankMatchSuggestion> suggestions,
  required List<OpenInvoice> others,
  String? proposed,
  bool offerPayment = false,
}) => showTask<BankMatchChoice>(
  context,
  size: TaskSize.standard,
  builder: (_) => _BankMatchTask(
    line: line,
    suggestions: suggestions,
    others: others,
    proposed: proposed,
    offerPayment: offerPayment,
  ),
);

class _BankMatchTask extends StatefulWidget {
  const _BankMatchTask({
    required this.line,
    required this.suggestions,
    required this.others,
    this.proposed,
    this.offerPayment = false,
  });

  /// #5136 -- the movement is open: it may be taken as a customer's payment
  /// instead, set aside, or (with a payout to offer) a payout's arrival.
  final bool offerPayment;

  final StoredBankLine line;
  final List<BankMatchSuggestion> suggestions;

  /// #3616 — the invoice chosen beside the movement at the desk: a
  /// proposal the person still confirms here, with the difference's note
  /// when the amounts differ.
  final String? proposed;

  /// The other open invoices in the movement's currency.
  final List<OpenInvoice> others;

  @override
  State<_BankMatchTask> createState() => _BankMatchTaskState();
}

class _BankMatchTaskState extends State<_BankMatchTask> {
  final _note = TextEditingController();
  late String? _invoiceId =
      widget.proposed ??
      switch (widget.line.declaredCandidates) {
        [final only] => bankDeclaredChoice(only.id),
        [] => widget.suggestions.firstOrNull?.invoice.id,
        // Two declared payments of one amount: the person picks.
        _ => null,
      };
  MatchResolution _over = MatchResolution.overCreditNote;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  OpenInvoice? get _invoice {
    for (final i in [
      for (final s in widget.suggestions) s.invoice,
      ...widget.others,
    ]) {
      if (i.id == _invoiceId) return i;
    }
    return null;
  }

  /// BK1 (#5213) -- the declared payment chosen, if one is.
  DeclaredPayment? get _declared =>
      widget.line.declaredCandidates.where((p) => bankDeclaredChoice(p.id) == _invoiceId).firstOrNull;

  void _submit() {
    if (_declared case final declared?) {
      Navigator.of(context).pop<BankMatchChoice>((
        invoice: null,
        overResolution: _over,
        note: '',
        other: null,
        declared: declared,
      ));
      return;
    }
    final invoice = _invoice;
    if (invoice == null) return;
    final paid = widget.line.amountCents;
    final needsNote =
        paid < invoice.dueCents ||
        (paid > invoice.dueCents && _over == MatchResolution.overForced);
    if (needsNote && _note.text.trim().isEmpty) {
      setState(() => _error = context.l10n.invoiceMatchNoteRequired);
      return;
    }
    Navigator.of(context).pop<BankMatchChoice>((
      invoice: invoice,
      overResolution: _over,
      note: _note.text.trim(),
      other: null,
      declared: null,
    ));
  }

  /// #5136 -- no invoice: [end] instead.
  void _other(BankOtherEnd end) =>
      Navigator.of(context).pop<BankMatchChoice>((invoice: null, overResolution: _over, note: '', other: end, declared: null));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(widget.line.currency);
    final invoice = _invoice;
    final paid = widget.line.amountCents;
    Widget option(OpenInvoice i, String? why) => RadioRow<String>(
      key: ValueKey('bank-match-invoice-${i.id}'),
      value: i.id,
      title: Text('${i.number} · ${money.formatMinor(i.dueCents)}'),
      subtitle: Text(why == null ? i.memberName : '${i.memberName} · $why'),
    );
    final day = appFormatOf(context).dates(DateShape.date);
    final declared = widget.line.declaredCandidates;
    // BK1 (#5213) -- a payment a customer declared: who, when, and how many invoices it settled.
    Widget declaredOption(DeclaredPayment p) => RadioRow<String>(
      key: ValueKey('bank-match-declared-${p.id}'),
      value: bankDeclaredChoice(p.id),
      title: Text('${p.payer} · ${money.formatMinor(p.amountCents)}'),
      subtitle: Text(
        l10n.bankMatchDeclaredLine(
          p.paidOn == null ? '' : day.format(p.paidOn!),
          p.invoiceNumbers.length,
        ),
      ),
    );
    return TaskChoice(
      title: l10n.bankMatchTitle(money.formatMinor(paid)),
      content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.bankMatchPick, style: Theme.of(context).textTheme.bodySmall),
            if (widget.suggestions.isEmpty && widget.others.isEmpty && declared.isEmpty)
              Text(l10n.bankMatchNoInvoice, key: const ValueKey('bank-match-none'))
            else
              RadioGroup<String>(
                key: const ValueKey('bank-match-invoice-group'),
                groupValue: _invoiceId,
                onChanged: (v) => setState(() {
                  TaskSession.maybeOf(context)?.markChanged();
                  _invoiceId = v;
                  _error = null;
                }),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (declared.isNotEmpty)
                      Text(
                        l10n.bankMatchDeclaredHeading,
                        key: const ValueKey('bank-match-declared-heading'),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    for (final p in declared) declaredOption(p),
                    for (final s in widget.suggestions)
                      option(s.invoice, bankMatchBasisLabel(l10n, s.basis)),
                    for (final i in widget.others) option(i, null),
                  ],
                ),
              ),
            if (invoice != null && paid > invoice.dueCents) ...[
              const FormGap.small(),
              Text(l10n.invoiceMatchOver(money.formatMinor(paid - invoice.dueCents))),
              RadioGroup<MatchResolution>(
                key: const ValueKey('bank-match-over-group'),
                groupValue: _over,
                onChanged: (v) => setState(() {
                  TaskSession.maybeOf(context)?.markChanged();
                  _over = v ?? _over;
                }),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RadioRow<MatchResolution>(
                      key: const ValueKey('bank-match-credit-note'),
                      value: MatchResolution.overCreditNote,
                      title: Text(l10n.invoiceMatchCreditNote),
                    ),
                    RadioRow<MatchResolution>(
                      key: const ValueKey('bank-match-force'),
                      value: MatchResolution.overForced,
                      title: Text(l10n.invoiceMatchForce),
                    ),
                  ],
                ),
              ),
            ],
            if (invoice != null && paid < invoice.dueCents) ...[
              const FormGap.small(),
              Text(l10n.invoiceMatchUnder(money.formatMinor(invoice.dueCents - paid))),
            ],
            const FormGap.small(),
            AppTextField(
              key: const ValueKey('bank-match-note'),
              controller: _note,
              label: l10n.invoiceMatchNoteLabel,
              error: _error,
              maxLines: 2,
            ),
            // #5136 L6, L8 -- the other ends of money in that settles no invoice.
            if (widget.offerPayment) ...[
              const FormGap.small(),
              Wrap(
                spacing: AppSpacing.sm,
                children: [
                  if (widget.line.payoutCandidates.isNotEmpty)
                    OutlinedButton(
                      key: const ValueKey('bank-match-as-payout'),
                      onPressed: () => _other(BankOtherEnd.payout),
                      child: Text(l10n.bankMatchAsPayout),
                    ),
                  OutlinedButton(
                    key: const ValueKey('bank-match-set-aside'),
                    onPressed: () => _other(BankOtherEnd.setAside),
                    child: Text(l10n.bankSetAsideAction),
                  ),
                ],
              ),
            ],
          ],
        ),
      actions: [
        if (widget.offerPayment)
          TextButton(
            key: const ValueKey('bank-match-as-payment'),
            onPressed: () => _other(BankOtherEnd.payment),
            child: Text(l10n.bankMatchAsPayment),
          ),
        TextButton(
          key: const ValueKey('bank-match-cancel'),
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('bank-match-confirm'),
          onPressed: invoice == null && _declared == null ? null : _submit,
          child: Text(l10n.bankMatchConfirm),
        ),
      ],
    );
  }
}
