// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4372 -- a counter return refused for a piece it named, in words: the tag that was not sold on the line or is back
// already; without a tag, the pieces named are not as many as come back.
import '../../../core/trace/piece_refusal.dart';
import '../../../l10n/app_localizations.dart';

/// The words of a return refused for its pieces, or null when [error] is not one.
String? counterPieceRefusalText(AppLocalizations l10n, Object error) =>
    switch (pieceRefusalOf(error)) {
      (tag: final String tag) => l10n.counterSaleReturnPieceRefused(tag),
      (tag: null) => l10n.counterSaleReturnPiecesCount,
      null => null,
    };
