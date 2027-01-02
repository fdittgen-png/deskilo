// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4185 (CS2) -- what can still be done to one counter receipt, as one row of buttons: share it, correct it by a NEW
// receipt, give money back and take goods back against a correction, record a card answer that was lost, reconcile
// a card; a sale the card paid that has no receipt brings its two ways out (counter_hanging_acts.dart). #4795 slice 8 -- the same buttons in the receipt's card on a phone and in its
// row of the table at the desk.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/sent_requests.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/money_format.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/share/text_sharer.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/open_modal.dart';
import '../domain/counter_book.dart';
import '../domain/counter_hanging.dart';
import '../domain/till_invoice_payment.dart';
import '../domain/till_second_person.dart';
import '../providers/counter_book_providers.dart';
import '../providers/till_invoice_payment_providers.dart';
import '../providers/till_second_person_providers.dart';
import 'counter_hanging_acts.dart';
import 'counter_receipt_sheets.dart';
import 'till_invoice_payment_task.dart' show tillOpenSessionId;
import 'till_second_person_dialog.dart';
import 'till_text.dart';
import 'widgets/purchase_labels.dart' show quantityTextInUnit;

/// The request id of each one-tap act, per receipt revision, for as long as the app runs.
final Map<String, String> _onceIds = {};

/// The acts still open on [receipt] of [book], in the business [workspaceId].
class CounterReceiptActs extends ConsumerWidget {
  const CounterReceiptActs({super.key, required this.workspaceId, required this.book, required this.receipt, this.hanging});

  final String workspaceId;
  final CounterBook book;
  final CounterBookReceipt receipt;

  /// Set for a sale the card paid that has no receipt: its two ways out stand with the other acts.
  final HangingSale? hanging;

  CounterBookPort _port(WidgetRef ref) => ref.read(counterBookPortProvider);

  /// Reads the book and the paid sales without a receipt again.
  void _readAgain(WidgetRef ref) => unawaited(savedTo(ref, const ['counter_receipts']));

  /// After an act: the book is read again, and the act is said.
  void _done(BuildContext context, WidgetRef ref, String text) {
    _readAgain(ref);
    if (context.mounted) AppSnack.success(context, text);
  }

  Future<void> _correct(BuildContext context, WidgetRef ref) async {
    final number = await showCounterCorrectSheet(
      context,
      book: book,
      sale: receipt,
      correct: (id, lines, reason) => sentRequests.send(id, () => _port(ref).correct(workspaceId, requestId: id, originalId: receipt.id, lines: lines, reason: reason)),
    );
    if (number != null && context.mounted) _done(context, ref, context.l10n.counterSaleCorrected(number));
  }

  Future<void> _refund(BuildContext context, WidgetRef ref) async {
    final sale = book.byId(receipt.correctsId ?? '');
    final ok = await showCounterRefundSheet(
      context,
      correction: receipt,
      tillId: sale?.tillId,
      paidByCard: sale?.tenders.any((t) => t.kind == TenderKind.card.wire) ?? false,
      vouchers: book.voucherSplitOf(receipt),
      refund: (id, part) => sentRequests.send(
        id,
        () => _giveBack(
          context,
          ref,
          id,
          part.amountMinor,
          (approval) => _port(ref).refund(workspaceId, requestId: id, correctionId: receipt.id, parts: [part], approvalId: approval),
        ),
      ),
    );
    if (ok && context.mounted) _done(context, ref, context.l10n.counterSaleRefundDone);
  }

  /// Money given back on this receipt with [send] under the request [id]: a second person is asked where the business
  /// wants one, and the same request goes again with their approval.
  Future<T> _giveBack<T>(BuildContext context, WidgetRef ref, String id, int amountMinor, Future<T> Function(String? approvalId) send) =>
      sendWithSecondPerson(
        context,
        port: ref.read(tillSecondPersonPortProvider),
        workspaceId: workspaceId,
        ask: TillSecondPersonAsk(requestId: id, action: TillSecondPersonAction.refund, subjectId: receipt.id, amountMinor: amountMinor),
        currency: receipt.currency,
        send: send,
      );

  Future<void> _return(BuildContext context, WidgetRef ref) async {
    final ok = await showCounterReturnSheet(
      context,
      correction: receipt,
      sale: book.byId(receipt.correctsId ?? ''),
      takeBack: (id, lines) => sentRequests.send(id, () => _port(ref).returnGoods(workspaceId, requestId: id, correctionId: receipt.id, lines: lines)),
    );
    if (ok && context.mounted) _done(context, ref, context.l10n.counterSaleReturnDone);
  }

  Future<void> _answer(BuildContext context, WidgetRef ref, CounterBookTender t) async {
    final ok = await showCounterTenderAnswerSheet(
      context,
      tender: t,
      currency: receipt.currency,
      resolve: (id, outcome, providerRef) =>
          sentRequests.send(id, () => _port(ref).resolveTender(workspaceId, requestId: id, tenderId: t.id, outcome: outcome, providerRef: providerRef)),
    );
    if (ok && context.mounted) _done(context, ref, context.l10n.counterSaleRecordAnswer);
  }

  /// A one-tap act (reconcile, reverse): the same act on the same receipt revision goes under the same request id, so
  /// a tap again after a lost answer is answered by the act already made; a refusal is said in words.
  Future<void> _act(BuildContext context, WidgetRef ref, String what, Future<String> Function(String requestId) act) async {
    final l10n = context.l10n;
    try {
      final id = _onceIds['$what|${receipt.id}|${receipt.revision}'] ??= newRequestId();
      final said = await sentRequests.send(id, () => act(id));
      if (context.mounted) _done(context, ref, said);
    } on Object catch (e, st) {
      TraceLogger.instance.error('money', 'counter $what refused', error: e, stackTrace: st);
      if (context.mounted) AppSnack.error(context, tillProblemText(l10n, e));
      _readAgain(ref);
    }
  }

  /// #5031 -- a payment of an invoice reversed, once asked: the same tenders paid back at the open till.
  Future<void> _reverse(BuildContext context, WidgetRef ref, TillInvoicePaymentPort port) async {
    final l10n = context.l10n;
    final agreed = await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l10n.counterPaymentReverse),
        content: Text(l10n.counterPaymentReverseConfirm(receipt.number)),
        actions: [
          TextButton(
            key: const ValueKey('counter-reverse-cancel'),
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
          ),
          FilledButton(
            key: const ValueKey('counter-reverse-confirm'),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(l10n.counterPaymentReverse),
          ),
        ],
      ),
    );
    if (agreed != true || !context.mounted) return;
    await _act(context, ref, 'reverse', (id) async {
      final session = tillOpenSessionId(ref, workspaceId);
      final reversed = await _giveBack(
        context,
        ref,
        id,
        receipt.totalMinor,
        (approval) => port.reverse(workspaceId, requestId: id, sessionId: session, receiptId: receipt.id, approvalId: approval),
      );
      return l10n.counterPaymentReversed(reversed.number);
    });
  }

  Future<void> _share(BuildContext context, WidgetRef ref, MoneyFormat money) async {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final text = counterReceiptText(
      receipt,
      words: (title: l10n.counterSaleShareTitle, total: l10n.counterSaleTotalLabel, tax: l10n.counterSaleTaxLabel),
      money: money.formatMinor,
      quantity: (line) => quantityTextInUnit(l10n, format, line.quantity, line.unit),
      time: format.dateTime,
    );
    try {
      await ref.read(textSharerProvider)(text);
    } on Object catch (e, st) {
      TraceLogger.instance.error('money', 'counter receipt not shared', error: e, stackTrace: st);
      if (context.mounted) AppSnack.error(context, l10n.tillFailed);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(receipt.currency);
    final r = receipt;
    final canCorrect = r.isSale && r.finalized && r.lines.any((l) => counterQuantityUnits(book.leftOf(l)) > 0);
    final canReturn = r.isCorrection && r.lines.any((l) => l.goods && counterQuantityUnits(r.returnLeft(l)) > 0);
    // #5031 -- a payment of an invoice not yet reversed, where the till can reverse one
    final reverser = ref.watch(tillInvoicePaymentPortProvider);
    final canReverse = reverser != null && r.isPayment && r.finalized && r.correctsId == null
        && !book.receipts.any((x) => x.isPayment && x.correctsId == r.id);
    final acts = Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        if (r.finalized)
          OutlinedButton.icon(
            key: ValueKey('counter-share-${r.id}'),
            onPressed: () => unawaited(_share(context, ref, money)),
            icon: const Icon(Icons.share_outlined),
            label: Text(l10n.counterSaleShare),
          ),
        if (canCorrect)
          OutlinedButton(key: ValueKey('counter-correct-${r.id}'), onPressed: () => unawaited(_correct(context, ref)), child: Text(l10n.counterSaleCorrect)),
        if (r.isCorrection && r.refundLeftMinor > 0)
          OutlinedButton(key: ValueKey('counter-refund-${r.id}'), onPressed: () => unawaited(_refund(context, ref)), child: Text(l10n.counterSaleRefund)),
        if (canReturn)
          OutlinedButton(key: ValueKey('counter-return-${r.id}'), onPressed: () => unawaited(_return(context, ref)), child: Text(l10n.counterSaleReturn)),
        for (final t in r.openAuthorizations)
          FilledButton(key: ValueKey('counter-answer-${t.id}'), onPressed: () => unawaited(_answer(context, ref, t)), child: Text(l10n.counterSaleRecordAnswer)),
        for (final t in r.toReconcile)
          OutlinedButton(
            key: ValueKey('counter-reconcile-${t.id}'),
            onPressed: () => unawaited(_act(context, ref, 'reconcile', (id) async {
              await _port(ref).reconcileTender(workspaceId, requestId: id, tenderId: t.id);
              return l10n.counterSaleReconcile;
            })),
            child: Text(l10n.counterSaleReconcile),
          ),
        if (canReverse)
          OutlinedButton(
            key: ValueKey('counter-reverse-${r.id}'),
            onPressed: () => unawaited(_reverse(context, ref, reverser)),
            child: Text(l10n.counterPaymentReverse),
          ),
      ],
    );
    final paid = hanging;
    if (paid == null) return acts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [CounterHangingActs(workspaceId: workspaceId, sale: paid), acts],
    );
  }
}
