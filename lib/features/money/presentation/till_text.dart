// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 -- the till's words: what an operation of the counter is called, and what a refusal of the till says. A
// refusal is the server's (the counter's DKT codes have their sentences in `knownRefusalText`); what the till refuses
// by itself (cash short of the total) is said here.
import '../../../core/trace/refusal_text.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/counter_till.dart';
import '../domain/till_offline.dart';
import '../domain/till_offline_queue.dart';
import 'counter_lots_refusal.dart';
import 'counter_piece_refusal.dart';
import 'till_drawer/drawer_text.dart';
import 'till_offline_mode.dart';
import 'till_price_refusal.dart';
import 'till_session.dart';

/// The name of a counter operation as a country's registry knows it.
String tillOperationName(AppLocalizations l10n, TillOperation operation) => switch (operation.kind) {
  CounterOperation.issueReceipt => l10n.tillOpIssueReceipt,
  CounterOperation.correctReceipt => l10n.tillOpCorrectReceipt,
  CounterOperation.reconcileTender => l10n.tillOpReconcileTender,
  CounterOperation.signFiscal => l10n.tillOpSignFiscal,
  CounterOperation.exportFiscal => l10n.tillOpExportFiscal,
  CounterOperation.settleInvoice => l10n.tillOpSettleInvoice,
  CounterOperation.unknown => operation.operation,
};

/// What the last act's [problem] says, in words: the till's own check, the server's refusal, or a plain failure.
String tillProblemText(AppLocalizations l10n, Object problem) {
  if (problem is String) return problem;
  if (problem is TillCashShort) return l10n.tillCashShort;
  if (problem is TillQuantityMissing) return l10n.tillWeighFirst;
  if (problem is TillReturnOffline) return l10n.tillReturnOffline;
  if (problem is TillNeedsConnection) {
    final line = problem.line;
    return line == null ? l10n.tillNeedsConnectionSale : l10n.tillNeedsConnectionLine(line);
  }
  if (problem is TillPassHolderLeft) return l10n.refusalSessionSaleHolderLeft;
  if (problem is TillCardDeclined) return l10n.counterSaleCardDeclined;
  if (problem is TillOfflineNoPrice) return l10n.tillOfflineNoPrice;
  if (problem is OfflineStoreWriteFailed) return l10n.tillOfflineWriteFailed;
  if (problem is OfflineRecordRefused) {
    return switch (problem.refusal) {
      OfflineRefusal.cashShort => l10n.tillCashShort,
      OfflineRefusal.noPrice => l10n.tillOfflineNoPrice,
      OfflineRefusal.tooLarge => l10n.tillOfflineTooLarge,
      _ => l10n.tillFailed,
    };
  }
  return drawerRefusalText(l10n, problem) ?? tillPriceRefusalText(l10n, problem) ?? counterLotsRefusalText(l10n, problem) ?? counterPieceRefusalText(l10n, problem) ?? knownRefusalText(l10n, problem) ?? l10n.tillFailed;
}

/// #4436 -- the track IDs a sold line took, in words: each lot with its quantity, each piece by its tag.
String tillTracksText(AppLocalizations l10n, List<TillTrack> tracks) => [
  for (final t in tracks)
    if (t.isPiece) l10n.tillTrackPiece(t.code) else l10n.tillTrackLot(t.code, t.quantity ?? ''),
].join(' · ');

/// #4373 -- why the server refused an offline sale, in words (`reason` is what it answered; an unknown one is said plainly).
/// [dated]: the business had a chosen date, which may have been set back after the sale; the clock of the device is not to blame then.
String tillOfflineReasonText(AppLocalizations l10n, OfflineSaleReason reason, {bool dated = false}) => switch (reason) {
  OfflineSaleReason.tooLong => l10n.tillOfflineReasonTooLong,
  OfflineSaleReason.price => l10n.tillOfflineReasonPrice,
  OfflineSaleReason.item => l10n.tillOfflineReasonItem,
  OfflineSaleReason.cash => l10n.tillOfflineReasonCash,
  OfflineSaleReason.tooMany => l10n.tillOfflineReasonTooMany,
  OfflineSaleReason.beforeSession => l10n.tillOfflineReasonBeforeSession,
  OfflineSaleReason.clock when dated => l10n.tillOfflineReasonDateSetBack,
  OfflineSaleReason.clock => l10n.tillOfflineReasonClock,
  OfflineSaleReason.pass => l10n.tillOfflineReasonPass,
  OfflineSaleReason.unknown => l10n.tillOfflineReasonOther,
};
