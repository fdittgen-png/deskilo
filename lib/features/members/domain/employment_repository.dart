// SPDX-License-Identifier: AGPL-3.0-or-later
import 'employment.dart';

/// What every change of an employment carries: whose it is, the last revision its author read (0 before the first), and an
/// id of its own by which it can be sent again without being written twice.
class EmploymentChange {
  const EmploymentChange({required this.memberId, required this.follows, required this.requestId});

  final String memberId;
  final int follows;
  final String requestId;
}

/// Reads and writes the employment of a business's members. The server refuses a change that follows an earlier revision.
abstract interface class EmploymentRepository {
  /// Everybody who has terms or an account, without the history and the accounts.
  Future<List<Employment>> all(String workspaceId);

  /// The employment of one member with its history, as far as the reader may see it.
  Future<Employment> of(String workspaceId, String memberId);

  /// Adds a term, or corrects the one [termId] names; answers the revision written. New terms end the open ones before them.
  Future<int> saveTerm(
    String workspaceId,
    EmploymentChange change, {
    String? termId,
    required DateTime? validFrom,
    DateTime? validUntil,
    EmploymentPay pay = const EmploymentPay(),
  });

  /// Ends the employment: [until] is the first day the person is no longer employed; answers the revision written.
  Future<int> end(String workspaceId, EmploymentChange change, {required DateTime until});

  /// States the bank account, or with three empty texts that there is none any more; answers the account's revision.
  Future<int> saveAccount(
    String workspaceId,
    EmploymentChange change, {
    required String holder,
    required String iban,
    required String bic,
  });
}
