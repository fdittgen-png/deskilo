// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../l10n/app_localizations.dart';
import '../domain/take_on_batch.dart';

/// What became of [batch], in words, with [number] writing a count in the person's own format. A count of 0 is left out.
String takeOnBatchText(AppLocalizations l10n, TakeOnBatch batch, String Function(int count) number) {
  final counts = batch.counts;
  return switch (batch.state) {
    // a file that was only just handed over has no counts yet
    TakeOnState.staged when counts.rows == 0 || counts.open > 0 => l10n.takeOnResultUnchecked,
    TakeOnState.staged => l10n.takeOnResultChecked(_parts(l10n, counts, l10n.takeOnResultAddable, number)),
    TakeOnState.applying => switch (batch.waiting) {
      null => l10n.takeOnResultWaitingSome,
      // the last lines were written between the list and the count
      0 => _parts(l10n, counts, l10n.takeOnResultAdded, number),
      final left => l10n.takeOnResultWaiting(left, number(left)),
    },
    TakeOnState.applied => _parts(l10n, counts, l10n.takeOnResultAdded, number),
    TakeOnState.undoing => l10n.takeOnResultUndoing,
    TakeOnState.undone => l10n.takeOnResultUndone,
    TakeOnState.unknown => l10n.takeOnResultUnknown,
  };
}

/// The [counts] that are not 0 in one line, the accepted ones as [accepted] says them.
String _parts(
  AppLocalizations l10n,
  TakeOnCounts counts,
  String Function(int count, String shown) accepted,
  String Function(int count) number,
) {
  final parts = [
    for (final (count, words) in [
      (counts.accepted, accepted),
      (counts.refused, l10n.takeOnResultRefused),
      (counts.known, l10n.takeOnResultKnown),
    ])
      if (count > 0) words(count, number(count)),
  ];
  return parts.isEmpty ? l10n.takeOnResultNothing : parts.reduce(l10n.commaPair);
}
