// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A roster command sent and its end said in a notice: done, refused with the reason, kept on the device, or lost with a
// way to send it again. The roster's rows and the notice of a client just booked use the same one.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/app_snack.dart';
import '../../../l10n/app_localizations.dart';
import '../application/session_roster_commands.dart';
import '../providers/session_roster_providers.dart';
import 'roster_refusal_text.dart';

/// Sends [send] for [person] and says how it ended; [done] words its success. It reads through [container], so a notice
/// may still send it when the row or the sheet it came from is gone.
Future<void> runRosterCommand(
  BuildContext context,
  ProviderContainer container, {
  required String person,
  required Future<RosterCommandOutcome> Function() send,
  required String Function(AppLocalizations l10n) done,
}) async {
  final l10n = context.l10n;
  final outcome = await send();
  if (!context.mounted) return;
  switch (outcome) {
    case RosterCommandDone():
      container
        ..invalidate(sessionRosterProvider)
        ..invalidate(rosterDayProvider);
      AppSnack.success(context, done(l10n));
    case RosterCommandRefused(:final error):
      // a refusal may mean the roster moved (the attendance closed meanwhile): read it again
      container
        ..invalidate(sessionRosterProvider)
        ..invalidate(rosterDayProvider);
      AppSnack.error(context, rosterRefusalText(context, error) ?? sessionNotDoneText(l10n, error));
    case RosterCommandQueued():
      // kept on the device: the place says so, and the roster's next read sends it
      container.invalidate(rosterOutboxEntriesProvider);
      AppSnack.info(context, l10n.sessionRosterQueued(person));
    case RosterCommandLost():
      AppSnack.error(
        context,
        l10n.sessionRosterLost,
        action: SnackBarAction(
          key: const ValueKey('roster-send-again'),
          label: l10n.sessionRosterSendAgain,
          onPressed: () => runRosterCommand(context, container, person: person, send: send, done: done),
        ),
      );
  }
}
