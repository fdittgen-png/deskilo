// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The employment of the selected business's people: where it is read and written, how much of it the reader sees, and the
// reads of the pages. Whoever may see nothing asks the server nothing.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../application/employment_commands.dart';
import '../domain/employment.dart';
import '../domain/employment_overview.dart';
import '../domain/employment_repository.dart';

/// Where the employment is read and written: the app puts the server of the selected business here, the Demo its own memory.
final employmentRepositoryProvider = Provider<EmploymentRepository>(
  (ref) => throw UnimplementedError('the employment is wired by the app'),
  name: 'employmentRepositoryProvider',
);

/// The reader of an employment: whether the business keeps employees, the reader's own membership in it while it is
/// active, the rights over pay they hold, and whether they act for its owners.
typedef EmploymentReader = ({bool featureOn, String? memberId, bool viewPay, bool managePay, bool ownerSide});

/// Who reads. Until the app says who it is, nobody does, and nothing is asked of the server.
final employmentReaderProvider = Provider<EmploymentReader>(
  (ref) => (featureOn: false, memberId: null, viewPay: false, managePay: false, ownerSide: false),
  name: 'employmentReaderProvider',
);

/// How much the reader sees of the employment of one member.
final employmentReachProvider = Provider.autoDispose.family<EmploymentReach, String>((ref, memberId) {
  final reader = ref.watch(employmentReaderProvider);
  return employmentReach(
    featureOn: reader.featureOn,
    isSelf: reader.memberId == memberId,
    viewPay: reader.viewPay,
    managePay: reader.managePay,
    ownerSide: reader.ownerSide,
  );
}, name: 'employmentReachProvider');

/// Whether the reader changes the employment of the business's people.
final changesEmploymentProvider = Provider<bool>((ref) {
  final reader = ref.watch(employmentReaderProvider);
  return reader.featureOn && reader.managePay;
}, name: 'changesEmploymentProvider');

/// One member of one business.
typedef EmploymentKey = ({String workspaceId, String memberId});

/// The changes of one member's employment.
final employmentCommandsProvider = Provider.autoDispose.family<EmploymentCommands, EmploymentKey>(
  (ref, key) => EmploymentCommands(
    ref.watch(employmentRepositoryProvider),
    workspaceId: key.workspaceId,
    memberId: key.memberId,
  ),
  name: 'employmentCommandsProvider',
);

/// The employment of one member with its history, as far as the reader sees it; null for whoever sees none.
final employmentOfProvider = FutureProvider.autoDispose.family<Employment?, EmploymentKey>((ref, key) async {
  if (ref.watch(employmentReachProvider(key.memberId)) == EmploymentReach.none) return null;
  final filming = ref.watch(recordingPrivacyProvider);
  final read = await ref.watch(employmentRepositoryProvider).of(key.workspaceId, key.memberId);
  return filming ? _recorded(read) : read;
}, retry: _noRetry, name: 'employmentOfProvider');

/// Everybody of a business who has terms or an account.
final employeesProvider = FutureProvider.autoDispose.family<List<Employment>, String>((ref, workspaceId) async {
  final filming = ref.watch(recordingPrivacyProvider);
  final read = await ref.watch(employmentRepositoryProvider).all(workspaceId);
  return filming ? [for (final e in read) _recorded(e)] : read;
}, retry: _noRetry, name: 'employeesProvider');

/// A refused read stays refused: the page says it, with its button to try again.
Duration? _noRetry(int retryCount, Object error) => null;

/// [real] while the app is filmed: the account and the words of the pay office invented, under the member's own id. The
/// amounts stay in it and are masked where they are shown, so that "not given" and "hidden" stay two things.
Employment _recorded(Employment real) => Employment(
  memberId: real.memberId,
  accountGiven: real.accountGiven,
  revision: real.revision,
  employed: real.employed,
  terms: real.terms?.map(_recordedTerm).toList(),
  history: real.history
      ?.map(
        (h) => EmploymentRevision(
          term: _recordedTerm(h.term),
          withdrawn: h.withdrawn,
          changedAt: h.changedAt,
          changedBy: h.changedBy,
        ),
      )
      .toList(),
  accountRevision: real.accountRevision,
  account: switch (real.account) {
    null => null,
    final account => EmployeeAccount(
      holder: recordingName(real.memberId, account.holder),
      iban: recordingAccount(real.memberId, account.iban),
      bic: recordingReference(account.bic),
      valid: account.valid,
      detail: account.detail,
    ),
  },
);

/// [real] with the words of the pay office as references.
EmploymentTerm _recordedTerm(EmploymentTerm real) => EmploymentTerm(
  id: real.id,
  revision: real.revision,
  validFrom: real.validFrom,
  validUntil: real.validUntil,
  standing: real.standing,
  pay: EmploymentPay(
    monthlyAmountMinor: real.pay.monthlyAmountMinor,
    currencyCode: real.pay.currencyCode,
    basis: recordingReference(real.pay.basis),
    dueDay: real.pay.dueDay,
    employeeNumber: recordingReference(real.pay.employeeNumber),
  ),
);
