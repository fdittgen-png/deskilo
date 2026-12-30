// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the check of the installation found about the jobs of the database, and about a business that moved and is here again, in the
// reader's language. The jobs are named as the page Diagnostics names them.
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../../../core/i18n/app_format.dart';
import '../../../../core/instance/doctor_finding.dart';
import '../../../../core/instance/installation_job_words.dart';
import '../../../../core/instance/instance_jobs_check.dart';
import '../../../../core/privacy/recording_privacy.dart';
import '../../../../l10n/app_localizations.dart';

/// [finding] for a page that is filmed: a business that came back is under an invented name and address. The others name no business.
DoctorFinding filmedDoctorFinding(DoctorFinding finding) {
  if (finding.words != DoctorWords.movedBack) return finding;
  final [name, address, atRest] = finding.facts;
  return DoctorFinding.typed(finding.level, DoctorWords.movedBack, facts: [recordingName('$name', '$name'), recordingReference('$address'), atRest]);
}

/// The title of a finding about what the database says of itself: its jobs, or a business that a restored backup brought back.
String doctorDatabaseTitle(AppLocalizations l10n, DoctorFinding finding) =>
    finding.words == DoctorWords.jobs ? doctorJobsTitle(l10n, finding) : l10n.instanceDoctorMovedBackTitle;

/// What such a finding says. A business that came back is named with its address now, and whether it is at rest here already.
String doctorDatabaseDetail(AppLocalizations l10n, DoctorFinding finding, AppFormat format) {
  if (finding.words == DoctorWords.jobs) return _doctorJobsDetail(l10n, finding, format);
  final [name, address, atRest] = finding.facts;
  return atRest == true ? l10n.instanceDoctorMovedBackDetail('$name', '$address') : l10n.instanceDoctorMovedBackOpenDetail('$name', '$address');
}

/// The title of a finding about the jobs.
@visibleForTesting
String doctorJobsTitle(AppLocalizations l10n, DoctorFinding finding) {
  final count = finding.count ?? 0;
  return switch (finding.facts[0] as JobCheck) {
    JobCheck.unanswered => l10n.instanceDoctorJobsUnansweredTitle,
    JobCheck.noScheduler => l10n.instanceDoctorJobsNoSchedulerTitle,
    JobCheck.fine => l10n.instanceDoctorJobsFineTitle,
    JobCheck.late => l10n.instanceDoctorJobsLateTitle(count),
    JobCheck.failed => l10n.instanceDoctorJobsFailedTitle(count),
    JobCheck.stuck => l10n.instanceDoctorJobsStuckTitle(count),
    JobCheck.off => l10n.instanceDoctorJobsOffTitle(count),
    JobCheck.missing => l10n.instanceDoctorJobsMissingTitle(count),
  };
}

/// What such a finding says: which jobs it is about, and what to do. [format] writes the time as the reader does.
String _doctorJobsDetail(AppLocalizations l10n, DoctorFinding finding, AppFormat format) {
  final facts = finding.facts;
  final names = [for (final name in facts[1] as List<String>) installationJobTitle(l10n, name)].join('; ');
  return switch (facts[0] as JobCheck) {
    JobCheck.unanswered => l10n.instanceDoctorJobsUnansweredDetail,
    JobCheck.noScheduler => l10n.instanceDoctorJobsNoSchedulerDetail(facts[2] as int, names),
    JobCheck.fine => l10n.instanceDoctorJobsFineDetail(facts[2] as int),
    JobCheck.late => l10n.instanceDoctorJobsLateDetail(names),
    JobCheck.failed => l10n.instanceDoctorJobsFailedDetail(names),
    JobCheck.stuck => l10n.instanceDoctorJobsStuckDetail(names, facts.length > 3 ? format.dateTime(facts[3] as DateTime) : '—'),
    JobCheck.off => l10n.instanceDoctorJobsOffDetail(names),
    JobCheck.missing => l10n.instanceDoctorJobsMissingDetail(names),
  };
}
