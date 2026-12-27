// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's employees, in the reference business: Chiara with two terms and one to come, and Elise who has given no bank
// account. Ada manages the pay, the accountant sees it, Chiara runs the day and sees only her own. Kept in memory under
// the server's rules for as long as the Demo is open.
import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../core/demo/demo_persona.dart';
import '../../core/demo/demo_space_ids.dart';
import '../../core/time/clock.dart';
import '../../features/members/data/in_memory_employment_repository.dart';
import '../../features/members/domain/employment.dart';
import '../../features/members/domain/employment_overview.dart';
import '../../features/members/domain/employment_repository.dart';
import '../../features/members/providers/employment_providers.dart';
import '../../features/workspace/domain/payment_details_check.dart';
import '../../features/workspace/providers/workspace_providers.dart';

/// The employee of the reference business whose terms change, and the one without a bank account.
@visibleForTesting
final String demoEmployee = DemoPersona.admin.memberId;
@visibleForTesting
const demoEmployeeWithoutAccount = 'member-5';

/// The employment of the Demo in place of the server's: whoever looks at the Demo reads and writes with the rights they
/// hold at that moment. The amounts are in [currency]; [longEmployed] teaches in the studio and was employed before
/// anybody stated terms.
Override employmentFromDemo({required String currency, required String longEmployed}) =>
    employmentRepositoryProvider.overrideWith((ref) {
  ref.keepAlive();
  final clock = ref.read(clockProvider);
  final dateOf = ref.read(businessDateOfProvider);
  return demoEmployment(
    now: clock.now,
    today: () => dateOf(clock.now()),
    currencyOf: (id) => ref.read(currentWorkspaceProvider).value?.currencyCode ?? '',
    reach: (memberId) => ref.read(employmentReachProvider(memberId)),
    currency: currency,
    longEmployed: longEmployed,
  );
});

/// The employment of the Demo, which also tells the Demo itself who is employed: a rule asks that whoever looks, as the
/// server's rules do, while a person reads no more than they may.
class DemoEmployment extends InMemoryEmploymentRepository {
  DemoEmployment({
    required super.now,
    required super.today,
    required super.currencyOf,
    required super.author,
    required super.ibanProblem,
    required super.reach,
  });

  /// Whether a rule asks at this moment and not a person.
  bool _ruleAsks = false;

  @override
  EmploymentReach Function(String memberId) get reach => _ruleAsks ? (_) => EmploymentReach.whole : super.reach;

  /// Everybody who has or had terms or an account in the business, by id.
  Future<Set<String>> employees(String workspaceId) async {
    _ruleAsks = true;
    // the list is whole when the call returns, before its answer is waited for: no person's read comes in between
    final read = all(workspaceId);
    _ruleAsks = false;
    return {for (final employment in await read) employment.memberId};
  }
}

/// Reads who is or was employed by a business of the Demo that [ref] looks at; null where the employment is not the Demo's.
Future<Set<String>> Function(String workspaceId)? demoEmployeesOf(Ref ref) =>
    switch (ref.watch(employmentRepositoryProvider)) {
      final DemoEmployment employment => employment.employees,
      _ => null,
    };

/// The seeded employment, its days counted from [today].
@visibleForTesting
DemoEmployment demoEmployment({
  required DateTime Function() now,
  required DateTime Function() today,
  required String Function(String workspaceId) currencyOf,
  required EmploymentReach Function(String memberId) reach,
  required String currency,
  required String longEmployed,
}) {
  var seeding = true;
  final store = DemoEmployment(
    now: now,
    today: today,
    currencyOf: currencyOf,
    author: DemoPersona.owner.memberId,
    ibanProblem: (iban) =>
        paymentDetailProblems(PaymentInstructions(iban: iban), null).isEmpty ? null : 'iban_checksum',
    // the seed is written before anybody looks
    reach: (memberId) => seeding ? EmploymentReach.whole : reach(memberId),
  );
  _seed(store, today(), currency);
  // since when is unknown, and so is the amount
  store.carryOver(demoStudioSpaceId, longEmployed);
  seeding = false;
  return store;
}

/// Writes the terms of the two employees and one account. The store acts at once, before its answers are waited for, so
/// the seed is whole when this returns.
void _seed(InMemoryEmploymentRepository store, DateTime businessDay, String currency) {
  /// The first day of the month [months] from this one.
  DateTime month(int months) => DateTime(businessDay.year, businessDay.month + months);
  EmploymentChange change(String memberId, int follows, String what) =>
      EmploymentChange(memberId: memberId, follows: follows, requestId: 'demo-employment-$memberId-$what');
  void term(String memberId, int follows, DateTime from, int minor, String basis, String number) => unawaited(
    store.saveTerm(
      demoFirstSpaceId,
      change(memberId, follows, '$follows'),
      validFrom: from,
      pay: EmploymentPay(
        monthlyAmountMinor: minor,
        currencyCode: currency,
        basis: basis,
        dueDay: 28,
        employeeNumber: number,
      ),
    ),
  );

  term(demoEmployee, 0, month(-14), 210000, '35 h', 'P-01');
  term(demoEmployee, 1, month(-5), 225000, '35 h', 'P-01');
  // the terms before were ended by these, which is a revision too
  term(demoEmployee, 3, month(2), 240000, '35 h', 'P-01');
  unawaited(
    store.saveAccount(
      demoFirstSpaceId,
      change(demoEmployee, 0, 'account'),
      holder: DemoPersona.admin.person.name,
      iban: 'FR7630006000011234567890189',
      bic: '',
    ),
  );
  term(demoEmployeeWithoutAccount, 0, month(-9), 115000, '17.5 h', 'P-02');
}
