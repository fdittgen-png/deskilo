// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the page of a project says of its milestones: their state, their line, and why a change was refused.
import '../../../core/i18n/app_format.dart';
import '../../../l10n/app_localizations.dart';
import '../application/project_refusal.dart';
import '../domain/project.dart';
import '../domain/project_milestone.dart';
import 'project_words.dart';

/// The state of a milestone in words; empty for one this app does not know.
String projectMilestoneStateText(AppLocalizations l10n, ProjectMilestoneState state) => switch (state) {
  ProjectMilestoneState.planned => l10n.projectMilestonePlanned,
  ProjectMilestoneState.achieved => l10n.projectMilestoneAchieved,
  ProjectMilestoneState.awaiting => l10n.projectMilestoneAwaiting,
  ProjectMilestoneState.accepted => l10n.projectMilestoneAccepted,
  ProjectMilestoneState.archived => l10n.projectMilestoneArchived,
  ProjectMilestoneState.unknown => '',
};

/// When [m] was achieved or accepted, by whom and under which reference; null while it is planned.
String? projectMilestoneReachedText(AppLocalizations l10n, AppFormat format, ProjectMilestone m) =>
    switch (m.acceptedOn ?? m.achievedOn) {
      final day? => [format.isoDay(day), ?m.acceptedBy, ?m.acceptedReference].join(' · '),
      null => null,
    };

/// How far the line of [m] is; null while it has none.
String? projectMilestoneLineText(AppLocalizations l10n, ProjectMilestone m) => switch (m.line?.state) {
  ProjectEntryState.ready => l10n.projectMilestoneReady,
  ProjectEntryState.inReview => l10n.projectMilestoneInReview,
  ProjectEntryState.invoiced => l10n.projectMilestoneInvoiced,
  ProjectEntryState.notBillable => l10n.projectMilestoneNotBillable,
  ProjectEntryState.unknown || null => null,
};

/// Why a change of a milestone failed with [error].
String projectMilestoneFailureText(AppLocalizations l10n, Object error) {
  if (projectMilestoneChanged(error)) return l10n.projectMilestoneChanged;
  return switch (ProjectMilestoneRefusal.of(error)) {
    ProjectMilestoneRefusal.priceOnDraft => l10n.projectMilestonePriceOnDraft,
    ProjectMilestoneRefusal.priceInvoiced => l10n.projectMilestonePriceInvoiced,
    ProjectMilestoneRefusal.dayOutside => l10n.projectMilestoneDayOutside,
    ProjectMilestoneRefusal.dayToCome => l10n.projectMilestoneDayToCome,
    ProjectMilestoneRefusal.dayBefore => l10n.projectMilestoneDayBefore,
    ProjectMilestoneRefusal.archived || ProjectMilestoneRefusal.takesNoWork => l10n.projectMilestoneTakesNoWork,
    ProjectMilestoneRefusal.used => l10n.projectMilestoneUsed,
    ProjectMilestoneRefusal.notToAccept => l10n.projectMilestoneNotToAccept,
    ProjectMilestoneRefusal.onDocument => l10n.projectMilestoneOnDocument,
    ProjectMilestoneRefusal.gone => l10n.projectMilestoneGone,
    ProjectMilestoneRefusal.isLine => l10n.projectMilestoneIsLine,
    null => projectFailureText(l10n, error),
  };
}
