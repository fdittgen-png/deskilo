// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the tests of the employment pages share: invented terms in memory, a repository that counts what it is asked and
// loses or refuses an answer on demand, and a page for one reader.
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/members/data/in_memory_employment_repository.dart';
import 'package:deskilo/features/members/domain/employment.dart';
import 'package:deskilo/features/members/domain/employment_overview.dart';
import 'package:deskilo/features/members/domain/employment_repository.dart';
import 'package:deskilo/features/members/providers/employment_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// The business of the tests and the person whose employment is read.
const space = 'ws-1';
const person = 'member-2';

/// The day of the tests.
final today = DateTime(2026, 12, 24);

/// The employment of the tests with what became of each call.
class CountingEmployment implements EmploymentRepository {
  CountingEmployment(this.reach);

  /// How much the reader sees of a member.
  EmploymentReach Function(String memberId) reach;

  late final InMemoryEmploymentRepository store = InMemoryEmploymentRepository(
    now: () => DateTime.utc(2026, 12, 24, 9),
    today: () => today,
    currencyOf: (_) => 'EUR',
    author: 'member-1',
    ibanProblem: (iban) => iban.startsWith('DE') ? null : 'iban_checksum',
    reach: (memberId) => reach(memberId),
  );

  int reads = 0;

  /// The request ids sent, in order.
  final List<String> sent = [];

  /// Loses the answer of the next command after it was written.
  bool loseNext = false;

  /// Refuses the next command with this detail.
  (String code, String detail)? refuseNext;

  /// Fails every read while set.
  Object? readError;

  Future<int> _write(EmploymentChange change, Future<int> Function() act) async {
    sent.add(change.requestId);
    if (refuseNext case (final code, final detail)) {
      refuseNext = null;
      throw PostgrestException(message: detail, code: code, details: detail);
    }
    final answer = await act();
    if (loseNext) {
      loseNext = false;
      throw const _Lost();
    }
    return answer;
  }

  Future<T> _read<T>(Future<T> Function() read) {
    reads++;
    if (readError case final error?) return Future.error(error);
    return read();
  }

  @override
  Future<List<Employment>> all(String workspaceId) => _read(() => store.all(workspaceId));

  @override
  Future<Employment> of(String workspaceId, String memberId) => _read(() => store.of(workspaceId, memberId));

  @override
  Future<int> saveTerm(
    String workspaceId,
    EmploymentChange change, {
    String? termId,
    required DateTime? validFrom,
    DateTime? validUntil,
    EmploymentPay pay = const EmploymentPay(),
  }) => _write(
    change,
    () => store.saveTerm(workspaceId, change, termId: termId, validFrom: validFrom, validUntil: validUntil, pay: pay),
  );

  @override
  Future<int> end(String workspaceId, EmploymentChange change, {required DateTime until}) =>
      _write(change, () => store.end(workspaceId, change, until: until));

  @override
  Future<int> saveAccount(
    String workspaceId,
    EmploymentChange change, {
    required String holder,
    required String iban,
    required String bic,
  }) => _write(change, () => store.saveAccount(workspaceId, change, holder: holder, iban: iban, bic: bic));
}

/// The connection broke before the answer came.
class _Lost implements Exception {
  const _Lost();

  @override
  String toString() => 'ClientException: Connection reset by peer';
}

/// Writes [memberId]'s terms: from June 2025 with 2,400 EUR, and from February 2027 with 2,600 EUR.
Future<void> seedTerms(CountingEmployment kept, {String memberId = person}) async {
  Future<void> term(int follows, DateTime from, int minor) => kept.store.saveTerm(
    space,
    EmploymentChange(memberId: memberId, follows: follows, requestId: 'seed-$memberId-$follows'),
    validFrom: from,
    pay: EmploymentPay(monthlyAmountMinor: minor, currencyCode: 'EUR', basis: '35 h', dueDay: 28, employeeNumber: 'P-17'),
  );
  await term(0, DateTime(2025, 6), 240000);
  await term(1, DateTime(2027, 2), 260000);
}

/// Shows [page] to a reader who holds [held].
Future<void> pumpEmployment(
  WidgetTester tester,
  CountingEmployment kept,
  Widget page, {
  Set<WorkspacePermission> held = const {},
  bool on = true,
  bool filmed = false,
  Size size = const Size(1024, 900),
  double? textScale,
  Locale? locale,
  List<Override> more = const [],
}) async {
  await pumpApp(
    tester,
    page,
    size: size,
    textScale: textScale,
    locale: locale,
    overrides: [
      ...standardTestOverrides(clock: FixedClock(DateTime.utc(2026, 12, 24, 9))),
      businessDateOfProvider.overrideWithValue((_) => today),
      employmentRepositoryProvider.overrideWithValue(kept),
      employmentReachProvider.overrideWith((ref, memberId) => on ? kept.reach(memberId) : EmploymentReach.none),
      enabledFeaturesSyncProvider.overrideWithValue({if (on) WorkspaceFeature.employees}),
      myPermissionsProvider.overrideWithValue(held),
      if (filmed) recordingPrivacyProvider.overrideWithValue(true),
      ...more,
    ],
  );
  await settle(tester);
}

/// A few frames: reads, the opening of a sheet, the closing of one.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The section in a page that scrolls, as the member's record does.
Widget scrolling(Widget child) => Scaffold(body: SingleChildScrollView(child: child));
