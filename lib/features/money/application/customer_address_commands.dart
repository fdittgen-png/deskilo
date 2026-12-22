// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person who manages the billing customers does to a customer's addresses:
// make or edit one, archive it or take it back. The server decides; what it
// refused is told by one of a few reasons, read from the code of its refusal,
// never from its sentence.
import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/guarded.dart';
import '../domain/customer_address.dart';

/// The commands of the customers' addresses. Each answers null when it was done, else why it was not.
class CustomerAddressCommands {
  const CustomerAddressCommands(this._repository);

  final CustomerAddressRepository _repository;

  /// Makes an address of the customer [subjectId], or edits [existing] at the revision it was read. The rules are checked
  /// first; nothing is sent for a draft that breaks one. [requestId] stays the same while the same content is sent again.
  Future<CustomerAddressProblem?> save(
    String workspaceId,
    String subjectId,
    CustomerAddressDraft draft, {
    CustomerAddress? existing,
    required String requestId,
  }) async {
    final broken = validateCustomerAddress(draft).values;
    if (broken.isNotEmpty) return broken.first;
    return _do(
      'save customer address failed',
      () => _repository.save(workspaceId, subjectId, draft, existing: existing, requestId: requestId),
    );
  }

  /// Archives [address], or takes it back.
  Future<CustomerAddressProblem?> setArchived(String workspaceId, CustomerAddress address, {required bool archived}) =>
      _do(
        'archive customer address failed',
        () => _repository.setArchived(workspaceId, address, archived: archived, requestId: newRequestId()),
      );

  /// Runs [action]; null when it was done, else the problem its refusal names.
  Future<CustomerAddressProblem?> _do(String message, Future<void> Function() action) async {
    final problem = await guardSave(
      domain: 'money',
      message: message,
      action: action,
      problem: (e) => _problemOf(serverErrorCode(e), serverErrorDetails(e)).name,
    );
    return problem == null ? null : CustomerAddressProblem.values.byName(problem);
  }

  /// The problem the refusal [code] with its [detail] says.
  static CustomerAddressProblem _problemOf(String? code, Object? detail) => switch ((code, detail)) {
    (DkCode.dku14, 'label') => CustomerAddressProblem.labelInvalid,
    (DkCode.dku14, 'street') => CustomerAddressProblem.placeMissing,
    (DkCode.dku14, 'recipient' || 'phone' || 'note') => CustomerAddressProblem.tooLong,
    (DkCode.dkx08, _) => CustomerAddressProblem.countryUnknown,
    (DkCode.dku15, _) => CustomerAddressProblem.unknown,
    (DkCode.dku16, _) => CustomerAddressProblem.archived,
    (DkCode.dku05, _) => CustomerAddressProblem.stale,
    (DkCode.dku04, _) => CustomerAddressProblem.customerGone,
    (DkCode.dkn01 || DkCode.dku02, _) => CustomerAddressProblem.notAllowed,
    _ => CustomerAddressProblem.failed,
  };
}
