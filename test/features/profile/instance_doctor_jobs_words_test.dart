// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The panel of the installation's check says every finding about the jobs of the database in the reader's language, with
// the names of the jobs in words, and the time since when records are stuck as the reader writes it.
import 'package:deskilo/core/instance/installation_job_words.dart';
import 'package:deskilo/core/instance/instance_bundle_asset.dart';
import 'package:deskilo/core/instance/instance_doctor.dart';
import 'package:deskilo/core/instance/instance_jobs_check.dart';
import 'package:deskilo/features/profile/presentation/widgets/instance_doctor_jobs_words.dart';
import 'package:deskilo/features/profile/presentation/widgets/instance_doctor_panel.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_supabase_management.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// A finding [check] about two jobs, stuck since a morning in the reader's zone.
DoctorFinding _finding(JobCheck check) => DoctorFinding.typed(
  check == JobCheck.fine ? DoctorLevel.ok : DoctorLevel.warn,
  DoctorWords.jobs,
  count: 2,
  facts: [
    check,
    // nothing is named where nothing is wrong, or nothing was answered
    <String>[
      if (check != JobCheck.fine && check != JobCheck.unanswered) ...['payment-reminders', 'session-offers'],
    ],
    2,
    if (check == JobCheck.stuck) DateTime(2026, 12, 19, 6, 15),
  ],
);

void main() {
  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('every finding about the jobs is worded in ${locale.languageCode}', (tester) async {
      final l10n = lookupAppLocalizations(locale);
      final findings = [for (final check in JobCheck.values) _finding(check)];
      await pumpApp(
        tester,
        Scaffold(body: SingleChildScrollView(child: InstanceDoctorPanel(api: FakeSupabaseManagement(), projectRef: 'abc'))),
        size: const Size(390, 844),
        locale: locale,
        overrides: [...standardTestOverrides(), instanceDoctorRunnerProvider.overrideWithValue((api, ref) async => findings)],
      );
      await tester.tap(find.byKey(const ValueKey('instance-doctor-run')));
      await tester.pumpAndSettle();
      final passed = find.text(l10n.instanceDoctorPassed(1)); // what is well stands folded
      await tester.ensureVisible(passed);
      await tester.tap(passed);
      await tester.pumpAndSettle();
      expect({for (final f in findings) doctorJobsTitle(l10n, f)}, hasLength(JobCheck.values.length));
      for (final f in findings) {
        expect(find.text(doctorJobsTitle(l10n, f), skipOffstage: false), findsOneWidget, reason: '${f.facts.first}');
      }
      final names = '${installationJobTitle(l10n, 'payment-reminders')}; ${installationJobTitle(l10n, 'session-offers')}';
      expect(find.textContaining(names, skipOffstage: false), findsNWidgets(6));
      expect(tester.takeException(), isNull);
    });
  }

  test('one job, one record: the title is in the singular', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    const one = DoctorFinding.typed(DoctorLevel.warn, DoctorWords.jobs, count: 1, facts: [JobCheck.late, <String>['session-offers'], 1]);
    expect(doctorJobsTitle(l10n, one), '1 job of the database is late');
  });
}
