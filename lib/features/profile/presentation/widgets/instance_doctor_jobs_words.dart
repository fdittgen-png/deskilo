// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the check of the installation found about the jobs of the database, in the reader's language. The jobs are named as
// the page Diagnostics names them.
import '../../../../core/i18n/app_format.dart';
import '../../../../core/instance/doctor_finding.dart';
import '../../../../core/instance/installation_job_words.dart';
import '../../../../core/instance/instance_jobs_check.dart';
import '../../../../l10n/app_localizations.dart';

/// The title of a finding about the jobs.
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
String doctorJobsDetail(AppLocalizations l10n, DoctorFinding finding, AppFormat format) {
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
