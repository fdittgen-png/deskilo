// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The VAT numbers the Demo's customers have in other countries, with the server's own rules: the right, one number for each
// country, read from the number, and none for the country of the first one. A refusal carries the server's code.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show euCountryCode;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../features/money/domain/customer_vat_number.dart';
import '../../codes/dk_code.dart';
import '../demo_workspace_context.dart' show demoTaxReference;
import 'money/demo_vies_repository.dart' show DemoViesChecks;

/// One kept number: whose it is, where, and the number itself.
typedef _Kept = ({String id, String workspaceId, String subjectId, String country, String vatId});

/// The further VAT numbers of one Demo space, kept in memory.
class FakeCustomerVatNumberRepository implements CustomerVatNumberRepository {
  FakeCustomerVatNumberRepository({required this.mayManage, required this.isCustomer, required this.recordOf});

  /// Whether the signed-in person manages the billing customers.
  final bool Function() mayManage;

  /// Whether a subject is a customer of a business.
  final bool Function(String workspaceId, String subjectId) isCustomer;

  /// The first VAT number of a customer's record and the country the record says; both '' for none.
  final CustomerVatId Function(String workspaceId, String subjectId) recordOf;

  /// Refuses while invoices are off in the business named; unset (the widget tests), nothing is.
  void Function(String workspaceId)? requireInvoices;

  /// What the checking service answered, shared with the check of the first numbers and the answer for goods abroad.
  DemoViesChecks checks = DemoViesChecks();

  /// An error every read raises while it is set, for tests.
  Object? failReads;

  final List<_Kept> _kept = [];
  int _next = 1;

  static String _code(String code) => euCountryCode(code, reference: demoTaxReference());

  /// The first number of the customer with its country, the one it names itself before that of the record; null for none.
  CustomerVatId? _first(String workspaceId, String subjectId) {
    final record = recordOf(workspaceId, subjectId);
    final vatId = record.vatId.trim(), named = vatIdPrefix(vatId);
    return vatId.isEmpty ? null : (vatId: vatId, country: _code(named.isEmpty ? record.country.trim().toUpperCase() : named));
  }

  /// The kept rows of a customer, by country.
  List<_Kept> _of(String workspaceId, String subjectId) =>
      _kept.where((n) => n.workspaceId == workspaceId && n.subjectId == subjectId).toList()
        ..sort((a, b) => a.country.compareTo(b.country));

  /// Every number a document of the customer can be sold with, the first one first: the twin of customer_vat_numbers_of.
  List<CustomerVatId> all(String workspaceId, String subjectId) {
    final first = _first(workspaceId, subjectId);
    return [
      ?first,
      for (final n in _of(workspaceId, subjectId))
        if (n.country != first?.country) (vatId: n.vatId, country: n.country),
    ];
  }

  /// The number [numberId] of the customer [subjectId]; null when it has none by that id.
  String? vatIdOf(String subjectId, String numberId) =>
      _kept.where((n) => n.id == numberId && n.subjectId == subjectId).firstOrNull?.vatId;

  /// The ids of the numbers a joining would move from [subjectId].
  List<String> idsOf(String workspaceId, String subjectId) => [for (final n in _of(workspaceId, subjectId)) n.id];

  /// Whether [subjectId] has a number of the country of the number [id] already, the first one among them.
  bool hasTwin(String workspaceId, String id, String subjectId) {
    final country = _kept.where((n) => n.id == id).firstOrNull?.country;
    return all(workspaceId, subjectId).any((n) => n.country == country);
  }

  /// Gives the number [id] to [subjectId].
  void move(String workspaceId, String id, String subjectId) {
    final at = _kept.indexWhere((n) => n.id == id);
    if (at < 0) return;
    final n = _kept[at];
    _kept[at] = (id: id, workspaceId: workspaceId, subjectId: subjectId, country: n.country, vatId: n.vatId);
  }

  /// How the number [id] stands, '' when it is gone.
  String stands(String workspaceId, String id) => _kept.where((n) => n.id == id).firstOrNull?.vatId ?? '';

  Never _refuse(String code, [String? detail]) =>
      throw PostgrestException(message: 'customer VAT number: $code', code: code, details: detail);

  /// Whether who acts may change the numbers of [subjectId]: a person's own profile is nobody else's to change.
  bool _may(String workspaceId, String subjectId) => mayManage() && isCustomer(workspaceId, subjectId);

  /// The answer of customer_vat_numbers_v1.
  CustomerVatNumbers _answer(String workspaceId, String subjectId) => CustomerVatNumbers(
    may: _may(workspaceId, subjectId),
    firstCountry: _first(workspaceId, subjectId)?.country ?? '',
    numbers: [
      for (final n in _of(workspaceId, subjectId))
        CustomerVatNumber(id: n.id, vatId: n.vatId, country: n.country, check: checks.of(subjectId, n.vatId)),
    ],
  );

  @override
  Future<CustomerVatNumbers> numbers(String workspaceId, String subjectId) async {
    if (failReads case final failure?) Error.throwWithStackTrace(failure, StackTrace.current);
    return _answer(workspaceId, subjectId);
  }

  @override
  Future<CustomerVatNumbers> save(String workspaceId, String subjectId, String vatId) async {
    if (!mayManage()) _refuse(DkCode.dkn01);
    requireInvoices?.call(workspaceId);
    if (!isCustomer(workspaceId, subjectId)) _refuse(DkCode.dku04);
    final number = vatId.trim(), named = vatIdPrefix(number);
    if (named.isEmpty || number.length > 40 || bareVatId(number).length < 4) _refuse(DkCode.dku25, 'country');
    final country = _code(named);
    if (_first(workspaceId, subjectId)?.country == country) _refuse(DkCode.dku25, 'first');
    final at = _kept.indexWhere(
      (n) => n.workspaceId == workspaceId && n.subjectId == subjectId && n.country == country,
    );
    final kept = (
      id: at < 0 ? 'customer-vat-number-${_next++}' : _kept[at].id,
      workspaceId: workspaceId, subjectId: subjectId, country: country, vatId: number, //
    );
    at < 0 ? _kept.add(kept) : _kept[at] = kept;
    return _answer(workspaceId, subjectId);
  }

  @override
  Future<CustomerVatNumbers> remove(String workspaceId, String subjectId, String numberId) async {
    if (!_may(workspaceId, subjectId)) _refuse(DkCode.dkn01);
    _kept.removeWhere((n) => n.id == numberId && n.workspaceId == workspaceId && n.subjectId == subjectId);
    return _answer(workspaceId, subjectId);
  }
}
