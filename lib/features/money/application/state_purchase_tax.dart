// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Stating the VAT of an approved bill, and asking which bills a return leaves out before it is filed.
import '../../../core/ids/request_id.dart';
import '../domain/purchase_tax_repository.dart';

/// Sends what a person states of one document; the same words sent again are the same request.
class StatePurchaseTax {
  StatePurchaseTax(this._taxes);

  final PurchaseTaxRepository _taxes;
  var _requestId = newRequestId();
  String? _attempted;

  /// States [lines] and, for a document without one, its [date].
  Future<void> call(String workspaceId, String purchaseId, List<PurchaseTaxStatement> lines, {DateTime? date}) async {
    final said = '$workspaceId $purchaseId $date $lines';
    if (_attempted != null && _attempted != said) _requestId = newRequestId();
    _attempted = said;
    await _taxes.stateTax(workspaceId, purchaseId, lines: lines, requestId: _requestId, originalDate: date);
  }

  /// The bills the return of [start] to [end] leaves out, read now.
  Future<List<VatLeftOut>> leftOut(String workspaceId, DateTime start, DateTime end) => _taxes.leftOut(workspaceId, start, end);
}
