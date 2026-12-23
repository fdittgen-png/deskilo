// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A refused roster command in words: a check-in that comes too early says when it opens, on the business's clock.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/failure/problem_report.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/server_answer_text.dart';
import '../../../l10n/app_localizations.dart';
import '../application/session_refusal_reads.dart' show checkInOpensAt;
import 'client_place_lines.dart' show clientDateText;

/// The sentence for [error]: when the check-in opens where the server said it, with the day when it is not today;
/// else the registered sentence, or null for a refusal nobody words.
String? rosterRefusalText(BuildContext context, Object error) {
  final l10n = context.l10n;
  final opens = checkInOpensAt(error);
  if (opens == null) return knownRefusalText(l10n, error);
  final format = businessClockFormatOf(context);
  final now = ProviderScope.containerOf(context, listen: false).read(clockProvider).now();
  return DateUtils.isSameDay(format.wall(opens), format.wall(now))
      ? l10n.sessionRosterOpensAt(format.time(opens))
      : l10n.sessionRosterOpensOn(clientDateText(format, opens));
}

/// What a roster command, a note or a request that failed with [error] says when the refusal has no words of its own:
/// that it is not known whether it was saved when the answer was lost, else that nothing was changed.
String sessionNotDoneText(AppLocalizations l10n, Object error) =>
    unansweredWriteText(l10n, error) ?? causeUnknown(l10n, l10n.sessionRosterFailed);
