// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 (studio S6) -- someone walks in: staff find the person by name, or name a new client, and the person is booked
// into the session and checked in in one step (`session_walk_in_v1`). Online only: the server takes the place and
// what pays for it under the booking's own rules (a priced class takes what the person holds; nothing is sold here). An
// answer that never came is sent again with the same request: the person is never booked twice.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../application/session_roster_commands.dart';
import '../providers/open_places_providers.dart' show openPlacesProvider;
import '../providers/session_roster_providers.dart';
import 'session_client_picker.dart';

/// Opens the walk-in sheet of [sessionId]; true when the person was added and checked in.
Future<bool> showWalkInSheet(BuildContext context, {required String workspaceId, required String sessionId}) {
  final l10n = context.l10n;
  final picker = ClientPickerController();
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.sessionWalkInAction,
      submitLabel: l10n.sessionWalkInSubmit,
      submitKey: const ValueKey('walk-in-submit'),
      onDispose: picker.dispose,
      validate: () => picker.choice == null
          ? {picker.adding ? 'clientFirstName' : 'client': l10n.sessionClientNameNeeded}
          : const {},
      onSubmit: () async {
        final client = picker.choice;
        if (client == null) return l10n.sessionClientNameNeeded;
        final outcome = await ref
            .read(sessionRosterCommandsProvider)
            .walkIn(workspaceId, sessionId: sessionId, client: client);
        switch (outcome) {
          case RosterCommandDone():
            ref
              ..invalidate(sessionRosterProvider)
              ..invalidate(rosterDayProvider)
              ..invalidate(openPlacesProvider);
            if (ref.context.mounted) AppSnack.success(ref.context, l10n.sessionWalkInDone(client.display));
            return null;
          case RosterCommandRefused(:final error):
            return knownRefusalText(l10n, error) ?? l10n.sessionRosterFailed;
          case RosterCommandLost():
            // the same intent keeps its request id: submitting again asks for the first answer
            return l10n.sessionRosterLost;
        }
      },
      builder: (context, refresh) => [
        SessionClientPicker(workspaceId: workspaceId, controller: picker),
      ],
    ),
  );
}
