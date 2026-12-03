// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../l10n/app_localizations.dart';
import '../domain/workspace_application.dart';

String applicationStatusLabel(
  AppLocalizations l10n,
  WorkspaceApplication application,
) => switch (application.outcome) {
  ApplicationOutcome.confirmed => l10n.applicationApproved,
  ApplicationOutcome.rejected => l10n.applicationRefused,
  null => l10n.applicationPending,
};
