// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The jobs the server names are the jobs the migrations schedule, and each has words of its own in the five languages; so has
// every kind of record a job keeps as stuck, and every reason. A word from a newer server stands as it came.
import 'dart:io';

import 'package:deskilo/core/instance/installation_job_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lint/lint_sources.dart';
import '../../lint/scheduled_jobs.dart';

/// The statement of a function of the database as it stands now.
String _function(String name) => File('supabase/schema/functions/$name.sql').readAsStringSync();

/// The words a function answers with, out of its case.
Set<String> _answers(String name) => {
  for (final m in RegExp(r"(?:then|else)\s+'(\w+)'").allMatches(_function(name))) m[1]!,
};

void main() {
  final files = filesWithExtension('supabase/migrations', '.sql').toList()..sort((a, b) => a.path.compareTo(b.path));
  final migrations = [for (final f in files) f.readAsStringSync()];
  final jobs = scheduledJobs(migrations);

  test('the list of the server is the list of the migrations: name, time and command', () {
    final listed = {
      for (final m in RegExp(r"\('(deskilo-[\w-]+)', '([^']+)', \$job\$(.*?)\$job\$", dotAll: true).allMatches(_function('scheduled_jobs')))
        m[1]!: (schedule: m[2]!, command: m[3]!),
    };
    expect(listed, isNotEmpty);
    String one(String s) => s.replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r';\s*$'), '').trim();
    expect(
      {for (final j in listed.entries) j.key: '${j.value.schedule} ${one(j.value.command)}'},
      {for (final j in jobs.entries) j.key: '${j.value.schedule} ${one(j.value.command)}'},
      reason: 'a migration that adds, changes or removes a job restates public.scheduled_jobs() too',
    );
  });

  final kinds = {
    for (final text in migrations)
      for (final m in RegExp(r"maintenance_failure\(\s*'(\w+)'").allMatches(text)) m[1]!,
    'file',
  };
  final reasons = {..._answers('maintenance_reason'), ..._answers('job_failure_reason'), 'remove_failed', 'not_removed'};

  for (final locale in AppLocalizations.supportedLocales) {
    test('every job, kind and reason has its words in ${locale.languageCode}', () {
      final l10n = lookupAppLocalizations(locale);
      final names = {
        for (final job in jobs.keys)
          job.replaceFirst('deskilo-', ''): installationJobTitle(l10n, job.replaceFirst('deskilo-', '')),
      };
      expect([for (final n in names.entries) if (n.key == n.value) n.key], isEmpty, reason: 'give the job its words in installation_job_words.dart');
      expect(names.values.toSet(), hasLength(names.length), reason: 'two jobs with the same words cannot be told apart');
      expect(kinds.length, greaterThan(10));
      expect([for (final k in kinds) if (stuckRecordKind(l10n, k) == k) k], isEmpty, reason: 'give the kind its words');
      expect(reasons, containsAll(['refused', 'cut_off', 'other']));
      expect([for (final r in reasons) if (r != 'other' && jobReasonText(l10n, r) == l10n.instanceJobReasonOther) r], isEmpty,
          reason: 'give the reason its words');
      expect(installationJobTitle(l10n, 'from-tomorrow'), 'from-tomorrow');
      expect(stuckRecordKind(l10n, 'comet'), 'comet');
      expect(jobReasonText(l10n, 'comet'), l10n.instanceJobReasonOther);
    });
  }
}
