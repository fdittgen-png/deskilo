// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the two documents of a shared order stand to each other, in plain words.
import '../../../../l10n/app_localizations.dart';
import '../../domain/counterpart.dart';

/// How the documents of [order] stand, shared with the business called [name]; null for a state this app does not know.
String? counterpartSyncWords(AppLocalizations l10n, Counterpart order, String name) {
  final sync = order.sync;
  if (sync == null) return null;
  final asksUs = order.side == CounterpartSide.seller
      ? CounterpartSyncState.pendingSeller
      : CounterpartSyncState.pendingBuyer;
  return switch (sync.state) {
    CounterpartSyncState.inSync => l10n.counterpartSyncAgreed,
    CounterpartSyncState.pendingSeller || CounterpartSyncState.pendingBuyer =>
      sync.state == asksUs ? l10n.counterpartSyncAsksUs(name) : l10n.counterpartSyncWaits(name),
    CounterpartSyncState.diverged => _difference(l10n, sync.reason, name),
    CounterpartSyncState.unknown => null,
  };
}

/// Why the two documents differ.
String _difference(AppLocalizations l10n, CounterpartSyncReason? reason, String name) => switch (reason) {
  CounterpartSyncReason.price => l10n.counterpartDiffersPrice,
  CounterpartSyncReason.currency => l10n.counterpartDiffersCurrency(name),
  CounterpartSyncReason.cancelled => l10n.counterpartDiffersCancelled,
  CounterpartSyncReason.received => l10n.counterpartDiffersReceived,
  CounterpartSyncReason.billed => l10n.counterpartDiffersBilled,
  CounterpartSyncReason.closed => l10n.counterpartDiffersClosed,
  CounterpartSyncReason.sending => l10n.counterpartDiffersSending,
  CounterpartSyncReason.delivered => l10n.counterpartDiffersDelivered,
  CounterpartSyncReason.invoiced => l10n.counterpartDiffersInvoiced,
  CounterpartSyncReason.terms || CounterpartSyncReason.unknown || null => l10n.counterpartDiffersTerms,
};

/// Which line, and which bill, holds a change back; null when the server names none.
String? counterpartHeldWords(AppLocalizations l10n, CounterpartSync sync) => switch (sync.lineNo) {
  null => null,
  final line when sync.bill.isEmpty => l10n.counterpartHeldLine('$line'),
  final line => l10n.counterpartHeldBill('$line', sync.bill),
};
