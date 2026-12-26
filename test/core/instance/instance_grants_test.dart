// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The doctor names a right that is missing and one that no migration gives.
// The database half -- a column right taken from a replayed database and
// another one added -- is supabase/tests/database/1431_public_read_rights.sql,
// which asks the same question word for word (grants_manifest_test).
import 'dart:io';

import 'package:deskilo/core/instance/instance_doctor.dart';
import 'package:deskilo/core/instance/instance_grants.dart';
import 'package:flutter_test/flutter_test.dart';

/// The rows as the installation answers them.
List<Map<String, Object?>> _rows(Iterable<String> lines) => [
  for (final line in lines) {'line': line},
];

void main() {
  final expected = parseInstanceGrants(
    File(instanceGrantsAssetPath).readAsStringSync(),
  );
  const lost = 'installation_identity.personal_home_url anon select';
  const added = 'public_person_cards.bio anon update';

  test('the same rights: one healthy line with their number', () {
    final finding = checkGrantDrift(_rows(expected), expected).single;
    expect(finding.level, DoctorLevel.ok);
    expect(finding.facts, [GrantCheck.match, expected.length]);
    expect(finding.count, expected.length);
  });

  test('one column right taken away and another one added: both are named, '
      'each as an alarm of its own', () {
    expect(expected, contains(lost));
    expect(expected, isNot(contains(added)));
    final findings = checkGrantDrift(
      _rows({...expected, added}..remove(lost)),
      expected,
    );
    expect(
      [for (final f in findings) (f.level, f.count, f.facts[0], f.facts[1])],
      [
        (DoctorLevel.alarm, 1, GrantCheck.missing, lost),
        (DoctorLevel.alarm, 1, GrantCheck.additional, added),
      ],
    );
    expect(findings.first.detail, contains(lost));
    expect(findings.last.detail, contains(added));
  });

  test('the public report prints their number and no name', () {
    final findings = checkGrantDrift(
      _rows({...expected, added}..remove(lost)),
      expected,
    );
    final public = doctorReport('abc', findings, redacted: true);
    expect(public, contains('${findings.first.title} (1)'));
    expect(public, contains('${findings.last.title} (1)'));
    expect(public, isNot(contains('personal_home_url')));
    expect(public, isNot(contains('public_person_cards')));
    final own = doctorReport('abc', findings);
    expect(own, contains(lost));
    expect(own, contains(added));
  });

  test('an installation that answers with no right at all was not read: one '
      'alarm, and not a list of everything', () {
    final finding = checkGrantDrift(const [], expected).single;
    expect(finding.level, DoctorLevel.alarm);
    expect(finding.facts, [GrantCheck.unanswered]);
  });

  test('without the expected list nothing is judged, and that is said', () {
    final finding = checkGrantDrift(_rows(expected), const {}).single;
    expect(finding.level, DoctorLevel.warn);
    expect(finding.facts, [GrantCheck.skipped]);
  });
}
