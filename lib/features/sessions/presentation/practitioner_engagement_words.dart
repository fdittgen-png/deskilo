// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4352 -- the words of a practitioner's engagement, as its sheet and its dialog say them.
import '../../../l10n/app_localizations.dart';
import '../domain/practitioner_engagements.dart';

/// The words of an engagement's kind.
String engagementKindWord(AppLocalizations l10n, EngagementKind kind) =>
    switch (kind) {
      EngagementKind.owner => l10n.sessionEngagementKindOwner,
      EngagementKind.employee => l10n.sessionEngagementKindEmployee,
      EngagementKind.contractor => l10n.sessionEngagementKindContractor,
      EngagementKind.supplied => l10n.sessionEngagementKindSupplied,
      EngagementKind.unstated ||
      EngagementKind.unknown => l10n.sessionEngagementNotStated,
    };
