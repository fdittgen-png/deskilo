// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4372 -- a counter return refused for a piece it named (DKL08, `"reason": "piece"`, 1067), in words: the tag that was not
// sold on the line, or is back already; without a tag, the pieces named are not as many as come back. Never the server's
// sentence.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../l10n/app_localizations.dart';

/// The words of a return refused for its pieces, or null when [error] is not one.
String? counterPieceRefusalText(AppLocalizations l10n, Object error) {
  if (serverErrorCode(error) != DkCode.dkl08) return null;
  final raw = serverErrorDetails(error);
  if (raw == null) return null;
  try {
    final r = JsonReader.of(jsonDecode(raw), context: DkCode.dkl08);
    if (r.stringOrNull('reason') != 'piece') return null;
    final tag = r.stringOrNull('tag');
    return tag == null
        ? l10n.counterSaleReturnPiecesCount
        : l10n.counterSaleReturnPieceRefused(tag);
  } on FormatException {
    // the details are not the keys a piece refusal carries: the general words say it
    return null;
  }
}
