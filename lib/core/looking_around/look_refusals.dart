// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a visitor to the made-up businesses is told when a call is refused, by the reason in its details.
import '../../l10n/app_localizations.dart';
import '../codes/dk_code.dart';
import '../data/server_error.dart';
import 'look_client.dart';

/// The sentence for a visitor's refused call, or null for any other error.
String? lookRefusalText(AppLocalizations l10n, Object error) => serverErrorCode(error) != DkCode.dkr38
    ? null
    : switch (lookReasonOf(serverErrorDetails(error))) {
        LookReason.busy => l10n.lookRefusedBusy,
        LookReason.visitOver => l10n.lookEndedOver,
        LookReason.notShown => l10n.lookEndedClosed,
        LookReason.visitsUsed || LookReason.dayFull => l10n.lookRefusedTomorrow,
        _ => l10n.lookRefusedOnly,
      };
