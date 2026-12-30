// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A sale the card paid that has no receipt, on the page of receipts: what was paid, and its two ways out, finish the sale
// or give the card payment back. A way that is closed says why, and what to do today, in the place of its button.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/sent_requests.dart';
import '../../../core/failure/app_failure.dart' show Refusal;
import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/counter_book.dart' show TenderKind;
import '../domain/counter_hanging.dart';
import '../domain/counter_till.dart' show TillTender;
import '../domain/till_second_person.dart';
import '../providers/counter_book_providers.dart';
import '../providers/counter_hanging_providers.dart';
import '../providers/till_providers.dart';
import '../providers/till_second_person_providers.dart';
import 'counter_hanging_sheets.dart';
import 'till_second_person_dialog.dart';
import 'till_text.dart';

/// The request id of each act on a paid sale, per content, for as long as the app runs: the same act again after a lost
/// answer is answered by the one already made.
final Map<String, String> _ids = {};

/// Why a way out is closed, as a sentence; a reason of a later server says that the app does not know it.
String counterHangingReason(AppLocalizations l10n, Refusal? refusal) {
  final said = refusal == null ? null : tillProblemText(l10n, refusal);
  return said == null || said == l10n.tillFailed ? l10n.counterHangingReasonUnknown : said;
}

/// What the card paid on [sale] and what is left, with its two ways out.
class CounterHangingActs extends ConsumerWidget {
  const CounterHangingActs({super.key, required this.workspaceId, required this.sale});

  final String workspaceId;
  final HangingSale sale;

  /// Runs [act] under one request id for [content]; null when it went through, the refusal in words otherwise. The page is
  /// read again either way: a refusal may say that somebody else was faster.
  Future<String?> _send(WidgetRef ref, AppLocalizations l10n, String content, Future<void> Function(String requestId) act) async {
    final id = _ids['${sale.id}|${sale.receipt.revision}|$content'] ??= newRequestId();
    try {
      await sentRequests.send(id, () => act(id));
      return null;
    } on Object catch (e, st) {
      TraceLogger.instance.error('money', 'a paid sale was not settled', error: e, stackTrace: st);
      return tillProblemText(l10n, e);
    } finally {
      ref
        ..invalidate(counterBookProvider(workspaceId))
        ..invalidate(counterHangingProvider(workspaceId))
        ..invalidate(tillStockProvider(workspaceId));
    }
  }

  /// Issues the receipt: with the card payments as they are and, when the card paid a part only, the rest asked first.
  Future<void> _finish(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final cards = [
      for (final t in sale.receipt.tenders)
        if (t.settles) TillTender(kind: TenderKind.card.wire, amountMinor: t.amountMinor, tenderId: t.id),
    ];
    var number = '';
    Future<String?> finish([TillTender? rest]) => _send(ref, l10n, 'finish:${rest?.kind}:${rest?.amountMinor}', (id) async {
      final sold = await ref.read(tillPortProvider).finalize(
        workspaceId,
        requestId: id,
        receiptId: sale.id,
        expectedRevision: sale.receipt.revision,
        tenders: [...cards, ?rest],
      );
      number = sold.number;
    });
    final left = sale.leftMinor ?? 0;
    if (left > 0) {
      final done = await showCounterHangingRestSheet(context, sale: sale, leftMinor: left, finish: finish);
      if (!done) return;
    } else if (await finish() case final refused?) {
      if (context.mounted) AppSnack.error(context, refused);
      return;
    }
    if (context.mounted) AppSnack.success(context, l10n.counterSaleCompleted(number));
  }

  /// Records the card payment given back at the terminal, with a second person where the business asks for one.
  Future<void> _giveBack(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    var given = sale.paidMinor;
    final done = await showCounterHangingGiveBackSheet(
      context,
      sale: sale,
      giveBack: (reference) => _send(ref, l10n, 'back:$reference', (id) async {
        given = await sendWithSecondPerson(
          context,
          port: ref.read(tillSecondPersonPortProvider),
          workspaceId: workspaceId,
          ask: TillSecondPersonAsk(requestId: id, action: TillSecondPersonAction.refund, subjectId: sale.id, amountMinor: sale.paidMinor),
          currency: sale.receipt.currency,
          send: (approval) => ref
              .read(counterHangingPortProvider)
              .giveBack(workspaceId, requestId: id, receiptId: sale.id, reference: reference, approvalId: approval),
        );
      }),
    );
    if (done && context.mounted) {
      AppSnack.success(context, l10n.counterHangingGivenBack(appFormatOf(context).moneyIn(sale.receipt.currency).formatMinor(given)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final money = format.moneyIn(sale.receipt.currency);
    final small = Theme.of(context).textTheme.bodySmall;
    final paidAt = sale.paidAt;
    final left = sale.leftMinor ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (paidAt != null) Text(l10n.counterHangingPaid(money.formatMinor(sale.paidMinor), format.dateTime(paidAt)), style: small),
        if (left > 0) Text(l10n.counterHangingLeft(money.formatMinor(left)), key: ValueKey('counter-hanging-left-${sale.id}'), style: small),
        const SizedBox(height: AppSpacing.sm),
        if (sale.finish.open)
          FilledButton(key: ValueKey('counter-finish-${sale.id}'), onPressed: () => unawaited(_finish(context, ref)), child: Text(l10n.counterHangingFinish))
        else if (!sale.ended)
          Text(l10n.counterHangingFinishNo(counterHangingReason(l10n, sale.finish.refusal)), key: ValueKey('counter-finish-no-${sale.id}')),
        const SizedBox(height: AppSpacing.sm),
        if (sale.giveBack.open)
          OutlinedButton(key: ValueKey('counter-give-back-${sale.id}'), onPressed: () => unawaited(_giveBack(context, ref)), child: Text(l10n.counterHangingGiveBack))
        else
          Text(l10n.counterHangingGiveBackNo(counterHangingReason(l10n, sale.giveBack.refusal)), key: ValueKey('counter-give-back-no-${sale.id}')),
      ],
    );
  }
}
