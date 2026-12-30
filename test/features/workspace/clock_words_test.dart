// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of the chosen date: each job a day can name, and why a day stopped, in the five languages.
import 'dart:io';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/workspace/domain/workspace_clock.dart';
import 'package:deskilo/features/workspace/presentation/clock_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// The jobs a function of the server names.
List<String> _jobs(String function) => [
  for (final m in RegExp(r"'(deskilo-[\w-]+)'").allMatches(File('supabase/schema/functions/$function.sql').readAsStringSync())) m[1]!,
];

/// The answer of the server about a day that stopped, with [more] beside its day and job.
WorkspaceClock _stopped(Map<String, Object?> more) => WorkspaceClock.fromJson({
  'workspace_id': 'w', 'revision': 3, 'time_zone': 'Europe/Paris', 'now': '2031-01-18T08:00:00Z', 'real_now': '2030-01-01T08:00:00Z',
  'days_left': 2, 'stopped': {'day': '2031-01-19', 'job': 'deskilo-session-attendance', ...more},
});

void main() {
  final minute = _jobs('business_minute_jobs');
  for (final locale in AppLocalizations.supportedLocales) {
    final l10n = lookupAppLocalizations(locale);
    test('every job of a day has a name in ${locale.languageCode}', () {
      expect(minute, hasLength(9));
      final names = {for (final job in {...minute, ..._jobs('workspace_day_jobs')}) job: clockJobName(l10n, job)};
      expect([for (final n in names.entries) if (n.value == l10n.systemDateDayItself || n.value.contains('session-') || n.value == n.key) n.key], isEmpty);
      expect(names.values.toSet(), hasLength(names.length));
      expect(clockJobName(l10n, 'day'), l10n.systemDateDayItself);
    });

    test('why a day stopped is said in ${locale.languageCode}', () {
      String? why(String? code, [String? reason]) => stoppedDayText(l10n, _stopped({'code': code, 'reason': reason}).stopped!);
      expect(why(DkCode.dkt06, 'approval_required'), l10n.systemDateWhyApproval);
      expect(why(DkCode.dkt06, 'issuing_closed'), l10n.systemDateWhyClosed);
      expect(why(DkCode.dkt06, 'business_details_missing'), l10n.systemDateWhyBusiness);
      expect(why(DkCode.dkt06, 'customer_details_missing'), l10n.systemDateWhyCustomer);
      expect(why(DkCode.dkt06, 'vat_number_unverified'), l10n.systemDateWhyVat);
      expect(why(DkCode.dkt06, 'invoice_details_missing'), l10n.systemDateWhyInvoice);
      for (final rule in [DkCode.dkg07, PgCode.raiseException, PgCode.uniqueViolation]) {
        expect(why(DkCode.dkt06, rule), l10n.systemDateWhyRule, reason: rule);
      }
      for (final fault in [PgCode.insufficientPrivilege, 'a word of a newer server']) {
        expect(why(DkCode.dkt06, fault), l10n.systemDateWhyFault, reason: fault);
      }
    });
  }

  test('an older server says neither the reason nor, before that, a code: nothing is made up', () {
    final l10n = lookupAppLocalizations(AppLocalizations.supportedLocales.first);
    expect(stoppedDayText(l10n, _stopped({'code': DkCode.dkt06}).stopped!), isNull);
    expect(stoppedDayText(l10n, _stopped({}).stopped!), isNull);
    expect(stoppedDayCodes(_stopped({'code': DkCode.dkt06}).stopped!), DkCode.dkt06);
    expect(stoppedDayCodes(_stopped({}).stopped!), isNull);
  });

  test('support gets both codes, and no word of the server', () {
    expect(stoppedDayCodes(_stopped({'code': DkCode.dkt06, 'reason': DkCode.dkg07}).stopped!), 'DKT06 · DKG07');
    expect(stoppedDayCodes(_stopped({'code': DkCode.dkt06, 'reason': 'approval_required'}).stopped!), DkCode.dkt06);
  });
}
